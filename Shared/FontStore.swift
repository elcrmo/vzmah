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

    /// Free variable fonts in the Fonts folder, by file name. Mulish is the closest to Gilroy.
    static let bundled = ["Mulish"]
    /// Fonts that iOS already has. Futura and Avenir have no Russian letters: iOS takes those from its own font.
    static let builtIn = ["Helvetica Neue", "Menlo", "Avenir", "Futura"]
    private static var bundledFonts: [String: CTFontDescriptor] = [:]

    private static func bundledFont(_ id: String, size: CGFloat, weight: UIFont.Weight) -> UIFont? {
        if bundledFonts[id] == nil, let url = Bundle.main.url(forResource: id, withExtension: "ttf") {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            bundledFonts[id] = (CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor])?.first
        }
        guard let font = bundledFonts[id] else { return nil }
        // The weights of Look, on the scale that font files use; "wght" is the name of that scale.
        let value = ((Look.weights.firstIndex(of: weight) ?? 3) + 1) * 100
        let variation = [kCTFontVariationAttribute: [0x7767_6874: value]] as CFDictionary
        return CTFontCreateWithFontDescriptor(CTFontDescriptorCreateCopyWithAttributes(font, variation), size, nil) as UIFont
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
        if id == "Futura" { return UIFont(name: "Futura-MediumItalic", size: size) ?? base }
        if builtIn.contains(id) {
            let traits: [UIFontDescriptor.TraitKey: Any] = [.weight: weight]
            return UIFont(descriptor: UIFontDescriptor(fontAttributes: [.family: id, .traits: traits]), size: size)
        }
        if bundled.contains(id) { return bundledFont(id, size: size, weight: weight) ?? base }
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
