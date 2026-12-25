import CoreImage
import ImageIO
import UIKit

/// The photo behind the keys. Like fonts, it comes through the clipboard: from the app,
/// or copied anywhere else.
enum PhotoStore {
    /// The clipboard type the app uses for a photo.
    static let clipboardType = "app.refleksy.photo"
    /// Keyboards get little memory, so photos are kept no larger than the screen is wide.
    private static let side = 1300

    private static let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
        .appendingPathComponent("background.jpg")

    static func fromClipboard() -> Data? {
        let types = [clipboardType, "public.jpeg", "public.png", "public.heic", "public.image"]
        return types.lazy.compactMap { UIPasteboard.general.data(forPasteboardType: $0) }.first
    }

    /// False if the data is not a picture.
    static func save(_ data: Data) -> Bool {
        guard let url, let small = shrink(data) else { return false }
        return (try? small.write(to: url, options: .atomic)) != nil
    }

    static func delete() {
        if let url { try? FileManager.default.removeItem(at: url) }
    }

    /// `blur` is 0 to 100.
    static func image(blur: Int) -> UIImage? {
        // Blurred details need no pixels.
        guard let url, let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let photo = thumbnail(source, side: blur == 0 ? side : 500) else { return nil }
        guard blur > 0 else { return UIImage(cgImage: photo) }
        let picture = CIImage(cgImage: photo)
        let blurred = picture.clampedToExtent().applyingGaussianBlur(sigma: Double(blur) * 0.2)
        return CIContext().createCGImage(blurred, from: picture.extent).map { UIImage(cgImage: $0) }
    }

    /// A smaller JPEG, turned the right way up.
    static func shrink(_ data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let image = thumbnail(source, side: side) else { return nil }
        return UIImage(cgImage: image).jpegData(compressionQuality: 0.85)
    }

    private static func thumbnail(_ source: CGImageSource, side: Int) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: side,
        ] as CFDictionary)
    }
}

/// Shows the photo, if the look has one, under everything else.
final class BackgroundView: UIImageView {
    private var shown: Look.Photo?

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentMode = .scaleAspectFill
        clipsToBounds = true
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func apply(_ look: Look) {
        guard look.photo != shown else { return }
        shown = look.photo
        guard let photo = look.photo else { return image = nil }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            // A slider may have moved on while this one waited.
            guard DispatchQueue.main.sync(execute: { self?.shown == photo }) else { return }
            let image = PhotoStore.image(blur: photo.blur)
            DispatchQueue.main.async { if self?.shown == photo { self?.image = image } }
        }
    }
}
