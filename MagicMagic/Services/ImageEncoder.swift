import AppKit
import CoreGraphics

enum ImageEncoder {
    /// Claude downsizes images past ~1568 px on the long edge anyway, so do it here and send less data.
    static let defaultMaxLongEdge = 1568

    static func jpeg(
        from image: CGImage,
        maxLongEdge: Int = ImageEncoder.defaultMaxLongEdge,
        quality: CGFloat = 0.85
    ) -> Data? {
        let width = image.width
        let height = image.height
        let scale = min(1.0, Double(maxLongEdge) / Double(max(width, height)))

        var output = image
        if scale < 1 {
            let newWidth = max(1, Int((Double(width) * scale).rounded()))
            let newHeight = max(1, Int((Double(height) * scale).rounded()))
            guard let context = CGContext(
                data: nil,
                width: newWidth,
                height: newHeight,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            ) else { return nil }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: newWidth, height: newHeight))
            guard let scaled = context.makeImage() else { return nil }
            output = scaled
        }

        let rep = NSBitmapImageRep(cgImage: output)
        return rep.representation(using: .jpeg, properties: [.compressionFactor: quality])
    }
}
