import CoreText
import UIKit

/// The user's own font files. The app hands a file over through the clipboard, because
/// it shares no storage with the keyboard.
enum FontStore {
    static let system = "system"
    static let rounded = "rounded"
    /// The clipboard type the app uses for a font file.
    static let clipboardType = "app.refleksy.font"

    struct Item: Codable, Equatable {
        /// The PostScript name; it also names the file and stands for the choice in the settings.
        let id: String
        let title: String
    }

    private static var registered: Set<String> = []

    private static func url(_ id: String) -> URL? {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent("font-\(id)")
    }

    static func font(_ id: String, size: CGFloat, weight: UIFont.Weight) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        if id == system { return base }
        if id == rounded {
            return base.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: size) } ?? base
        }
        if !registered.contains(id), let url = url(id) {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            registered.insert(id)
        }
        return UIFont(name: id, size: size) ?? base
    }

    /// Nil if the data is not a font.
    static func save(_ data: Data) -> Item? {
        guard let provider = CGDataProvider(data: data as CFData), let font = CGFont(provider),
              let name = font.postScriptName as String?, !name.contains("/"), let url = url(name),
              (try? data.write(to: url, options: .atomic)) != nil else { return nil }
        return Item(id: name, title: (font.fullName as String?) ?? name)
    }

    static func delete(_ id: String) {
        guard let url = url(id) else { return }
        CTFontManagerUnregisterFontsForURL(url as CFURL, .process, nil)
        registered.remove(id)
        try? FileManager.default.removeItem(at: url)
    }

    static func fromClipboard() -> Data? {
        let types = [clipboardType, "public.truetype-ttf-font", "public.opentype-font", "public.font"]
        return types.lazy.compactMap { UIPasteboard.general.data(forPasteboardType: $0) }.first
    }
}
