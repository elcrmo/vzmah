import Foundation

/// Words the user taught the keyboard, stored as JSON on the device.
public final class PersonalWords {
    public private(set) var words: [String: Int] = [:]
    public var onSave: (() -> Void)?
    private let url: URL?

    public init(url: URL? = nil) {
        self.url = url
        if let url, let data = try? Data(contentsOf: url),
           let saved = try? JSONDecoder().decode([String: Int].self, from: data) {
            words = saved
        }
    }

    public func contains(_ word: String) -> Bool { words[word.lowercased()] != nil }

    public func learn(_ word: String) {
        words[word.lowercased(), default: 0] += 1
        save()
    }

    public func forget(_ word: String) {
        words[word.lowercased()] = nil
        save()
    }

    /// Counts another use of a word that was already learned.
    public func noteUse(_ word: String) {
        if contains(word) { learn(word) }
    }

    public func removeAll() {
        words = [:]
        save()
    }

    private func save() {
        guard let url, let data = try? JSONEncoder().encode(words) else { return }
        // The keyboard's own folder may not have a Documents directory yet.
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
        onSave?()
    }
}
