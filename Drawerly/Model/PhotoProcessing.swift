import UIKit

enum PhotoProcessing {
    struct Encoded {
        let full: Data
        let thumbnail: Data
    }

    static let fullLongEdge: CGFloat = 1600
    static let thumbnailLongEdge: CGFloat = 240

    static func reduced(_ image: UIImage) async -> UIImage {
        await image.byPreparingThumbnail(ofSize: scaledSize(image.size, longEdge: fullLongEdge)) ?? image
    }

    static func encode(_ image: UIImage) -> Encoded? {
        guard let full = jpeg(image, longEdge: fullLongEdge, quality: 0.75),
            let thumbnail = jpeg(image, longEdge: thumbnailLongEdge, quality: 0.7)
        else { return nil }
        return Encoded(full: full, thumbnail: thumbnail)
    }

    static func scaledSize(_ size: CGSize, longEdge: CGFloat) -> CGSize {
        let longest = max(size.width, size.height)
        guard longest > longEdge, longest > 0 else { return size }
        let scale = longEdge / longest
        return CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
    }

    private static func jpeg(_ image: UIImage, longEdge: CGFloat, quality: CGFloat) -> Data? {
        let size = scaledSize(image.size, longEdge: longEdge)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        return resized.jpegData(compressionQuality: quality)
    }
}
