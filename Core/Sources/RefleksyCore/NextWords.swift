import Foundation

/// Words that tend to come next: common pairs from books, and the user's own pairs, which
/// count more and are kept on the device.
public final class NextWords {
    public let language: Language
    private var common: [String: [(word: String, count: Double)]] = [:]
    public private(set) var own: [String: [String: Int]] = [:]
    public var onSave: (() -> Void)?
    private let url: URL?
    private var pending: DispatchWorkItem?

    /// `pairs` holds UTF-8 lines "word next count".
    public init(language: Language, pairs: Data?, url: URL? = nil) {
        self.language = language
        self.url = url
        if let pairs, let text = String(data: pairs, encoding: .utf8) {
            for line in text.split(separator: "\n") {
                let parts = line.split(separator: " ")
                guard parts.count == 3, let count = Double(parts[2]) else { continue }
                common[String(parts[0]), default: []].append((String(parts[1]), count))
            }
        }
        if let url, let data = try? Data(contentsOf: url),
           let saved = try? JSONDecoder().decode([String: [String: Int]].self, from: data) {
            own = saved
        }
    }

    /// Lowercase words, likeliest first.
    public func after(_ word: String, limit: Int = 3) -> [String] {
        let word = word.lowercased()
        var scores: [String: Double] = [:]
        let known = common[word] ?? []
        let total = known.reduce(0) { $0 + $1.count }
        for item in known { scores[item.word, default: 0] += item.count / max(total, 1) }
        let mine = own[word] ?? [:]
        let uses = Double(mine.values.reduce(0, +))
        // The user's own habit wins once it has been seen a couple of times.
        for (next, count) in mine where count > 1 || known.isEmpty {
            scores[next, default: 0] += 2 * Double(count) / max(uses, 1)
        }
        return scores.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(limit).map(\.key)
    }

    public func note(_ word: String, then next: String) {
        let word = word.lowercased(), next = next.lowercased()
        guard word.count <= 24, next.count <= 24 else { return }
        own[word, default: [:]][next, default: 0] += 1
        // A long-used keyboard should not keep growing: the rarest pairs go first.
        if own.count > 3000, let rare = own.min(by: { $0.value.values.reduce(0, +) < $1.value.values.reduce(0, +) }) {
            own[rare.key] = nil
        }
        saveSoon()
    }

    public func removeAll() {
        own = [:]
        save()
    }

    private func saveSoon() {
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.save() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: work)
    }

    public func save() {
        pending?.cancel()
        guard let url, let data = try? JSONEncoder().encode(own) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
        onSave?()
    }
}
