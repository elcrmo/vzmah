import Foundation

/// A frequency list held in flat buffers: a keyboard extension has a small memory
/// budget, so there is no per-word allocation.
public final class Lexicon {
    public let language: Language
    let codeOf: [Character: UInt8]
    let characters: [Character]
    /// Words grouped by length, most frequent first inside a group.
    private(set) var groups: [Group] = []

    struct Group {
        var codes: [UInt8] = []
        /// Natural log of the word's share of all text.
        var logProbability: [Float] = []
        /// How many words from the start are common enough to be offered. The rest only
        /// count as spelled right, which keeps a big dictionary quick to search.
        var offered = 0
        var spelling: [Spelling] = []
    }

    /// How a word is written; the lists themselves are in lower case.
    enum Spelling: UInt8 {
        case plain
        /// Always with a capital: Анна.
        case name
        /// All capitals: США.
        case abbreviation
        /// A word and a name: роза, Роза.
        case both
    }

    static let maxLength = 24
    private static let offeredFrom = Float(log(1.4e-7))

    /// `data` holds UTF-8 lines "word count", with C, A or E after the count of a word that
    /// takes a capital, is an abbreviation, or can be either a word or a name.
    public init(language: Language, data: Data) {
        self.language = language
        characters = language.alphabet
        var codes: [Character: UInt8] = [:]
        for (index, c) in characters.enumerated() { codes[c] = UInt8(index) }
        codeOf = codes
        groups = Array(repeating: Group(), count: Self.maxLength + 1)
        parse(data)
    }

    public var count: Int { groups.reduce(0) { $0 + $1.logProbability.count } }

    private func parse(_ data: Data) {
        // The alphabets only need one- and two-byte UTF-8 sequences.
        var table = [UInt8](repeating: 255, count: 0x800)
        for (c, code) in codeOf { table[Int(c.unicodeScalars.first!.value)] = code }
        var total: Double = 0
        var word: [UInt8] = []
        data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            var i = 0
            while i < bytes.count {
                word.removeAll(keepingCapacity: true)
                var valid = true
                while i < bytes.count, bytes[i] != 0x20, bytes[i] != 0x0A {
                    var scalar = Int(bytes[i])
                    if scalar >= 0xC0, i + 1 < bytes.count {
                        scalar = ((scalar & 0x1F) << 6) | Int(bytes[i + 1] & 0x3F)
                        i += 1
                    }
                    let code = scalar < table.count ? table[scalar] : 255
                    if code == 255 { valid = false }
                    word.append(code)
                    i += 1
                }
                var number = 0
                var spelling = Spelling.plain
                while i < bytes.count, bytes[i] != 0x0A {
                    switch bytes[i] {
                    case 0x30 ... 0x39: number = number * 10 + Int(bytes[i] - 0x30)
                    case UInt8(ascii: "C"): spelling = .name
                    case UInt8(ascii: "A"): spelling = .abbreviation
                    case UInt8(ascii: "E"): spelling = .both
                    default: break
                    }
                    i += 1
                }
                i += 1
                guard valid, number > 0, !word.isEmpty, word.count <= Self.maxLength else { continue }
                total += Double(number)
                groups[word.count].codes.append(contentsOf: word)
                groups[word.count].logProbability.append(Float(log(Double(number))))
                groups[word.count].spelling.append(spelling)
            }
        }
        let logTotal = Float(log(max(total, 1)))
        for g in groups.indices {
            for i in groups[g].logProbability.indices { groups[g].logProbability[i] -= logTotal }
            groups[g].offered = groups[g].logProbability.firstIndex { $0 < Self.offeredFrom } ?? groups[g].logProbability.count
        }
    }

    func encode(_ word: String) -> [UInt8]? {
        var result: [UInt8] = []
        for c in word {
            guard let code = codeOf[c] else { return nil }
            result.append(code)
        }
        return result
    }

    func decode(length: Int, index: Int) -> String {
        String(groups[length].codes[index * length ..< (index + 1) * length].map { characters[Int($0)] })
    }

    public func logProbability(of word: String) -> Float? {
        index(of: word).map { groups[$0.length].logProbability[$0.index] }
    }

    func spelling(of word: String) -> Spelling {
        index(of: word).map { groups[$0.length].spelling[$0.index] } ?? .plain
    }

    private func index(of word: String) -> (length: Int, index: Int)? {
        guard let codes = encode(word), !codes.isEmpty, codes.count <= Self.maxLength else { return nil }
        let n = codes.count
        return groups[n].codes.withUnsafeBufferPointer { buffer in
            for i in 0 ..< groups[n].logProbability.count {
                var j = 0
                while j < n, buffer[i * n + j] == codes[j] { j += 1 }
                if j == n { return (n, i) }
            }
            return nil
        }
    }

    public func contains(_ word: String) -> Bool { logProbability(of: word) != nil }
}
