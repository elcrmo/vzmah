import Foundation

/// Finds the words whose way over the keys looks most like the way a finger went.
public final class GlideDecoder {
    /// Shorter ways are taps that slipped.
    public static let shortestWay: Float = 0.6

    // Costs are negative log likelihoods, as in Corrector.
    /// How far the line strays from the letters, in key units.
    var spread: Float = 0.35
    /// The start and the end are aimed at; the letters between are often cut short.
    var endWeight: Float = 1
    var frequencyWeight: Float = 0.8
    /// How far the first and last letters may be from the ends of the line.
    var reach: Float = 1.7

    private static let samples = 32
    /// How many samples one line may run ahead of the other.
    private static let slack = 4

    public let lexicon: Lexicon
    /// By letter code; nil for the marks, which a finger skips.
    private let centres: [KeyPoint?]

    public init(lexicon: Lexicon) {
        self.lexicon = lexicon
        let byCharacter = Layout.centres(for: lexicon.language)
        centres = lexicon.characters.map { byCharacter[$0] }
    }

    /// Lowercase words, best first. `personal` maps the user's own words to how often they were used.
    public func words(along way: [KeyPoint], personal: [String: Int] = [:], limit: Int = 6) -> [String] {
        let length = Self.length(way)
        guard length >= Self.shortestWay, let first = way.first, let last = way.last else { return [] }
        var search = Search(line: Self.resample(way, length), weight: (2 + length / 2) / (2 * spread * spread))
        let starts = endCosts(first), ends = endCosts(last)
        var best: [(score: Float, word: String)] = []

        func offer(_ score: Float, _ word: @autoclosure () -> String) {
            let word = word()
            if let known = best.firstIndex(where: { $0.word == word }) {
                guard best[known].score > score else { return }
                best.remove(at: known)
            }
            best.insert((score, word), at: best.firstIndex { $0.score > score } ?? best.count)
            if best.count > limit { best.removeLast() }
        }
        func score(_ word: UnsafeBufferPointer<UInt8>, prior: Float) -> Float? {
            let bound = best.count < limit ? Float.infinity : best[best.count - 1].score
            let known = prior + starts[Int(word[0])] + ends[Int(word[word.count - 1])]
            guard known < bound, known < .infinity,
                  let distance = search.distance(to: word, centres, limit: bound - known) else { return nil }
            return known + distance
        }

        for size in 2 ... Lexicon.maxLength {
            let group = lexicon.groups[size]
            group.codes.withUnsafeBufferPointer { codes in
                for i in 0 ..< group.offered {
                    let prior = -group.logProbability[i] * frequencyWeight
                    // Sorted by frequency, so nothing further down can win either.
                    if best.count == limit, prior >= best[limit - 1].score { break }
                    let word = UnsafeBufferPointer(rebasing: codes[i * size ..< (i + 1) * size])
                    if let score = score(word, prior: prior) { offer(score, lexicon.decode(length: size, index: i)) }
                }
            }
        }
        for (word, uses) in personal {
            guard let codes = lexicon.encode(word), codes.count > 1 else { continue }
            let prior = max(10 - log(Float(max(uses, 1))), 6) * frequencyWeight
            if let score = codes.withUnsafeBufferPointer({ score($0, prior: prior) }) { offer(score, word) }
        }
        return best.map(\.word)
    }

    /// Cost of each letter as the start or the end; infinite if it is out of reach.
    private func endCosts(_ point: KeyPoint) -> [Float] {
        centres.map { centre in
            guard let centre else { return .infinity }
            let square = Self.square(point, centre)
            return square > reach * reach ? .infinity : square / (2 * spread * spread) * endWeight
        }
    }

    private static func square(_ a: KeyPoint, _ b: KeyPoint) -> Float {
        let dx = a.x - b.x, dy = a.y - b.y
        return dx * dx + dy * dy
    }

    private static func distance(_ a: KeyPoint, _ b: KeyPoint) -> Float { square(a, b).squareRoot() }

    public static func length(_ way: [KeyPoint]) -> Float {
        zip(way, way.dropFirst()).reduce(0) { $0 + distance($1.0, $1.1) }
    }

    /// Points at equal steps along the way.
    private static func resample(_ way: [KeyPoint], _ length: Float) -> [KeyPoint] {
        var result = [KeyPoint](repeating: way[0], count: samples)
        fill(&result, way, count: way.count, length)
        return result
    }

    private static func fill(_ result: inout [KeyPoint], _ way: [KeyPoint], count: Int, _ length: Float) {
        let step = length / Float(samples - 1)
        var segment = 1, passed: Float = 0
        var size = distance(way[0], way[1])
        for i in 0 ..< samples {
            let goal = step * Float(i)
            while segment < count - 1, passed + size < goal {
                passed += size
                segment += 1
                size = distance(way[segment - 1], way[segment])
            }
            let part = size > 0 ? min((goal - passed) / size, 1) : 0
            let a = way[segment - 1], b = way[segment]
            result[i] = KeyPoint(x: a.x + (b.x - a.x) * part, y: a.y + (b.y - a.y) * part)
        }
    }

    private struct Search {
        let line: [KeyPoint]
        let weight: Float
        private var corners = [KeyPoint](repeating: KeyPoint(x: 0, y: 0), count: Lexicon.maxLength)
        private var ideal: [KeyPoint]
        private var previous: [Float]
        private var current: [Float]

        init(line: [KeyPoint], weight: Float) {
            self.line = line
            self.weight = weight / Float(line.count)
            ideal = line
            previous = Array(repeating: .infinity, count: line.count + 1)
            current = previous
        }

        /// Dynamic time warping within `slack`. Nil once it is certain to pass `limit`.
        mutating func distance(to word: UnsafeBufferPointer<UInt8>, _ centres: [KeyPoint?], limit: Float) -> Float? {
            var count = 0
            var length: Float = 0
            for code in word {
                guard let centre = centres[Int(code)] else { continue }
                if count > 0 {
                    if corners[count - 1] == centre { continue }
                    length += GlideDecoder.distance(corners[count - 1], centre)
                }
                corners[count] = centre
                count += 1
            }
            guard count > 1 else { return nil }
            GlideDecoder.fill(&ideal, corners, count: count, length)
            let n = line.count, slack = GlideDecoder.slack, most = limit / weight
            for i in 0 ... n { previous[i] = .infinity }
            previous[0] = 0
            for i in 1 ... n {
                let from = max(1, i - slack), to = min(n, i + slack)
                current[from - 1] = .infinity
                if to < n { current[to + 1] = .infinity }
                var lowest = Float.infinity
                for j in from ... to {
                    let cost = GlideDecoder.square(ideal[i - 1], line[j - 1])
                        + min(previous[j - 1], previous[j], current[j - 1])
                    current[j] = cost
                    lowest = min(lowest, cost)
                }
                if lowest > most { return nil }
                swap(&previous, &current)
            }
            return previous[n] * weight
        }
    }
}
