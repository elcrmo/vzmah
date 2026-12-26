import Foundation
import RefleksyCore
import Security

/// A copy of the settings, buttons, shortcuts and learned words in the keychain. iOS erases
/// the keyboard's files along with the app, but leaves the keychain alone, so a new install
/// finds them again. Fonts and photos are too big for it.
enum Backup {
    private struct Content: Codable, Equatable {
        /// A property list of the settings.
        var settings: Data
        /// By language.
        var words: [String: Data]
    }

    private static let query: [CFString: Any] = [
        kSecClass: kSecClassGenericPassword,
        kSecAttrService: "refleksy-backup",
        // The app's try-out field and the keyboard have settings of their own.
        kSecAttrAccount: Bundle.main.bundleIdentifier ?? "",
    ]
    private static let marker = "hasRun"
    private static var latest: Content?
    private static var pending: DispatchWorkItem?

    static func wordsURL(_ language: Language) -> URL? {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent("words-\(language.rawValue).json")
    }

    static func pairsURL(_ language: Language) -> URL? {
        wordsURL(language)?.deletingLastPathComponent().appendingPathComponent("pairs-\(language.rawValue).json")
    }

    /// The files in the copy, by their name in it. Learned words keep the name they had before pairs came.
    private static var files: [(name: String, url: URL)] {
        Language.allCases.flatMap { language in
            [(language.rawValue, wordsURL(language)), ("pairs-\(language.rawValue)", pairsURL(language))]
                .compactMap { name, url in url.map { (name, $0) } }
        }
    }

    /// Brings the copy back if this is the first run after an install.
    static func restoreIfNeeded(into store: UserDefaults) {
        #if targetEnvironment(simulator)
        if store.bool(forKey: "startsAfresh") { eraseAll(store) }
        #endif
        guard !store.bool(forKey: marker) else { return }
        store.set(true, forKey: marker)
        guard let content = read() else { return }
        let settings = (try? PropertyListSerialization.propertyList(from: content.settings, format: nil)) as? [String: Any]
        for (key, value) in settings ?? [:] where store.object(forKey: key) == nil { store.set(value, forKey: key) }
        for (name, url) in files {
            guard let data = content.words[name], !FileManager.default.fileExists(atPath: url.path) else { continue }
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: url, options: .atomic)
        }
    }

    /// Saves a moment later, so that dragging a slider does not write every step.
    static func saveSoon() {
        pending?.cancel()
        let work = DispatchWorkItem { save() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: work)
    }

    static func save() {
        pending?.cancel()
        guard let content = current(), content != latest, let data = try? PropertyListEncoder().encode(content) else { return }
        let change: [CFString: Any] = [kSecValueData: data, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlock]
        var status = SecItemUpdate(query as CFDictionary, change as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(query.merging(change) { $1 } as CFDictionary, nil)
        }
        if status == errSecSuccess { latest = content }
    }

    private static func current() -> Content? {
        guard var settings = UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "") else { return nil }
        // What depends on files that are not in the copy, and what iOS itself keeps there.
        if Settings.shared.fonts.contains(where: { $0.id == Settings.shared.font }) { settings["font"] = nil }
        if Settings.shared.background == .photo { settings["background"] = nil }
        for key in ["fonts", "photoVersion", marker] { settings[key] = nil }
        settings = settings.filter { item in !["NS", "Apple", "com.apple", "PK"].contains { item.key.hasPrefix($0) } }
        guard let data = try? PropertyListSerialization.data(fromPropertyList: settings, format: .binary, options: 0) else { return nil }
        var words: [String: Data] = [:]
        for (name, url) in files { words[name] = try? Data(contentsOf: url) }
        return Content(settings: data, words: words)
    }

    private static func read() -> Content? {
        var result: CFTypeRef?
        let search = query.merging([kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]) { $1 }
        guard SecItemCopyMatching(search as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return try? PropertyListDecoder().decode(Content.self, from: data)
    }

    #if targetEnvironment(simulator)
    /// What removing the app does, for the tests.
    private static func eraseAll(_ store: UserDefaults) {
        store.removePersistentDomain(forName: Bundle.main.bundleIdentifier ?? "")
        for (_, url) in files { try? FileManager.default.removeItem(at: url) }
    }
    #endif
}
