import Foundation

public struct Tap: Equatable {
    public var character: Character
    /// Where the finger landed. Nil when unknown, for example for text that was
    /// already in the field; the key's centre is used then.
    public var point: KeyPoint?
    public init(_ character: Character, at point: KeyPoint? = nil) {
        self.character = character
        self.point = point
    }
}

/// Finds dictionary words that best explain a series of taps: a weighted edit
/// distance over tap positions, plus how common the word is.
public final class Corrector {
    public struct Candidate: Equatable {
        public var word: String
        public var score: Float
    }

    public struct Result: Equatable {
        /// Dictionary words, best first. May include the typed word.
        public var candidates: [Candidate]
        /// The word to put in place of the typed one, if any.
        public var replacement: String?
    }

    // Costs are negative log likelihoods.
    var spread: Float = 0.42          // finger scatter, in key units
    var substitutionCap: Float = 9    // a tap nowhere near the key
    var extraTap: Float = 6
    var missedTap: Float = 6
    var missedDouble: Float = 3
    var swappedTaps: Float = 4.5
    var hostedLetter: Float = 0.7     // е typed for ё, ь for ъ
    var missedMark: Float = 1.2       // apostrophe or hyphen left out
    var frequencyWeight: Float = 0.8
    var unknownWordPenalty: Float = 15.5

    public let lexicon: Lexicon
    private let centres: [KeyPoint?]
    private let hostOf: [UInt8?]
    private let marks: Set<UInt8>

    public init(lexicon: Lexicon) {
        self.lexicon = lexicon
        let byCharacter = Layout.centres(for: lexicon.language)
        centres = lexicon.characters.map { byCharacter[$0] }
        hostOf = lexicon.characters.map { c in
            lexicon.language.hosted[c].flatMap { lexicon.codeOf[$0] }
        }
        marks = Set(["-", "'"].compactMap { lexicon.codeOf[$0] })
    }

    /// `personal` maps the user's own lowercase words to how often they were used.
    public func correct(_ taps: [Tap], personal: [String: Int] = [:], limit: Int = 6) -> Result {
        let lowered = taps.map { Tap(Character($0.character.lowercased()), at: $0.point) }
        let typed = String(lowered.map(\.character))
        guard !taps.isEmpty, taps.count <= Lexicon.maxLength,
              let typedCodes = lexicon.encode(typed) else {
            return Result(candidates: [], replacement: nil)
        }
        let table = costTable(lowered, typedCodes)
        var best: [(score: Float, length: Int, index: Int)] = []
        let n = taps.count
        var search = Search(corrector: self, table: table, typed: typedCodes)

        // The likeliest lengths first: good matches found early rule out most other words.
        for length in [n, n + 1, n - 1, n + 2, n - 2] where (1 ... Lexicon.maxLength).contains(length) {
            let group = lexicon.groups[length]
            group.codes.withUnsafeBufferPointer { codes in
                for i in 0 ..< group.offered {
                    let prior = -group.logProbability[i] * frequencyWeight
                    let bound = best.count < limit ? Float.infinity : best[best.count - 1].score
                    // Sorted by frequency, so nothing further down can win either.
                    if prior >= bound { break }
                    let word = UnsafeBufferPointer(rebasing: codes[i * length ..< (i + 1) * length])
                    guard let distance = search.distance(to: word, limit: min(bound - prior, 24)) else { continue }
                    let score = prior + distance
                    let at = best.firstIndex { $0.score > score } ?? best.count
                    best.insert((score, length, i), at: at)
                    if best.count > limit { best.removeLast() }
                }
            }
        }

        var candidates = best.map { Candidate(word: lexicon.decode(length: $0.length, index: $0.index), score: $0.score) }
        for (word, uses) in personal {
            guard abs(word.count - n) <= 2, let codes = lexicon.encode(word) else { continue }
            // A word the user has added counts as fairly common, and more so with use.
            let prior = max(10 - log(Float(max(uses, 1))), 6) * frequencyWeight
            guard let distance = codes.withUnsafeBufferPointer({ search.distance(to: $0, limit: 24) }) else { continue }
            if let known = candidates.firstIndex(where: { $0.word == word }) {
                candidates[known].score = min(candidates[known].score, prior + distance)
            } else {
                candidates.append(Candidate(word: word, score: prior + distance))
            }
        }
        candidates.sort { $0.score < $1.score }
        candidates = Array(candidates.prefix(limit))

        return Result(candidates: candidates,
                      replacement: replacement(typed, typedCodes, table, candidates, personal))
    }

    private func replacement(_ typed: String, _ codes: [UInt8], _ table: [Float],
                             _ candidates: [Candidate], _ personal: [String: Int]) -> String? {
        guard let first = candidates.first, first.word != typed, personal[typed] == nil else { return nil }
        let width = centres.count
        let literal = codes.enumerated().reduce(Float(0)) { $0 + table[$1.offset * width + Int($1.element)] }
        if let known = lexicon.logProbability(of: typed) {
            // Real words are left alone unless they are rare and the taps point elsewhere.
            let own = literal - known * frequencyWeight
            return known < -12.5 && own - first.score > 5 ? first.word : nil
        }
        if typed.count == 1 { return nil }
        // A near match to a long word is hardly a coincidence, however rare the word is.
        let trust = Float(min(max(typed.count - 7, 0), 4))
        return first.score < literal + unknownWordPenalty + trust ? first.word : nil
    }

    /// Cost of reading tap i as letter c, at [i * alphabet + c].
    private func costTable(_ taps: [Tap], _ codes: [UInt8]) -> [Float] {
        let width = centres.count
        var table = [Float](repeating: substitutionCap, count: taps.count * width)
        for (i, tap) in taps.enumerated() {
            let typed = codes[i]
            let point = tap.point ?? centres[Int(typed)]
            for c in 0 ..< width {
                guard let point, let centre = centres[c] else { continue }
                let dx = point.x - centre.x, dy = point.y - centre.y
                table[i * width + c] = min((dx * dx + dy * dy) / (2 * spread * spread), substitutionCap)
            }
            table[i * width + Int(typed)] = min(table[i * width + Int(typed)], substitutionCap / 2)
            for c in 0 ..< width where hostOf[c] != nil && UInt8(c) != typed {
                table[i * width + c] += hostedLetter
            }
            // A letter picked by long press was deliberate.
            if hostOf[Int(typed)] != nil {
                for c in 0 ..< width { table[i * width + c] = UInt8(c) == typed ? 0 : substitutionCap }
            }
        }
        return table
    }

    private struct Search {
        let corrector: Corrector
        let table: [Float]
        let typed: [UInt8]
        let width: Int
        var previous2: [Float]
        var previous: [Float]
        var current: [Float]

        init(corrector: Corrector, table: [Float], typed: [UInt8]) {
            self.corrector = corrector
            self.table = table
            self.typed = typed
            width = corrector.centres.count
            previous2 = Array(repeating: 0, count: typed.count + 1)
            previous = previous2
            current = previous2
        }

        /// Restricted Damerau-Levenshtein. Nil once it is certain to pass `limit`.
        mutating func distance(to word: UnsafeBufferPointer<UInt8>, limit: Float) -> Float? {
            let n = typed.count
            previous[0] = 0
            for i in 1 ... n { previous[i] = previous[i - 1] + corrector.extraTap }
            var previousLowest: Float = 0
            for j in 0 ..< word.count {
                let c = word[j]
                let missed: Float
                if corrector.marks.contains(c) {
                    missed = corrector.missedMark
                } else if j > 0, word[j - 1] == c {
                    missed = corrector.missedDouble
                } else {
                    missed = corrector.missedTap
                }
                current[0] = previous[0] + missed
                var lowest = current[0]
                for i in 1 ... n {
                    var cost = previous[i - 1] + table[(i - 1) * width + Int(c)]
                    cost = min(cost, previous[i] + missed, current[i - 1] + corrector.extraTap)
                    if i > 1, j > 0, typed[i - 1] == word[j - 1], typed[i - 2] == c, typed[i - 1] != c {
                        cost = min(cost, previous2[i - 2] + corrector.swappedTaps)
                    }
                    current[i] = cost
                    lowest = min(lowest, cost)
                }
                // Swaps reach back two rows, so both must be over the limit.
                if lowest > limit, previousLowest > limit { return nil }
                previousLowest = lowest
                swap(&previous2, &previous)
                swap(&previous, &current)
            }
            return previous[n] <= limit ? previous[n] : nil
        }
    }
}
