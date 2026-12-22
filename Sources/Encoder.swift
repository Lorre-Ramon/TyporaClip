import AppKit
import ImageIO
import UniformTypeIdentifiers

struct EmbeddedImage {
    let data: Data
    let mime: String
    let width: Int
    let height: Int

    var markdown: String { "![Image](data:\(mime);base64,\(data.base64EncodedString()))" }
    var summary: String {
        let size = ByteCountFormatter.string(fromByteCount: Int64(markdown.utf8.count), countStyle: .file)
        return "\(width) × \(height) · \(mime.dropFirst(6).uppercased()) · \(size) in Markdown"
    }
}

enum ClipError: String, LocalizedError {
    case empty = "Copy an image or screenshot first."
    case unreadable = "Cannot decode this image."
    case multiple = "Use a single still image. Animations and multi-page files are unsupported."
    case oversized = "Choose an image smaller than 64 MB and 100 megapixels."
    case write = "Could not write to the clipboard."
    case changed = "Clipboard changed. Try again."
    case switched = "Typora lost focus. Conversion cancelled."
    case failed = "Could not compress this image."
    var errorDescription: String? { rawValue }
}

enum Encoder {
    static let limit = 64 * 1024 * 1024

    // Typora 1.3.7 displayed a 110k-character inline image as text in testing.
    // Include the Markdown wrapper and Base64 padding in the output budget.
    static let markdownLimit = 90_000
    private static let byteLimit = ((markdownLimit - 40) / 4) * 3

    static func encode(_ input: Data) throws -> EmbeddedImage {
        guard input.count <= limit else { throw ClipError.oversized }
        guard let source = CGImageSourceCreateWithData(input as CFData, nil),
              let kind = CGImageSourceGetType(source) as String?,
              [UTType.jpeg, .png, .tiff, .heic, .webP, .gif, .bmp].contains(where: { $0.identifier == kind }),
              let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = info[kCGImagePropertyPixelWidth] as? Int, width > 0,
              let height = info[kCGImagePropertyPixelHeight] as? Int, height > 0
        else { throw ClipError.unreadable }
        guard CGImageSourceGetCount(source) == 1 else { throw ClipError.multiple }
        guard width <= 100_000_000 / height else { throw ClipError.oversized }
        var edge = min(1920, max(width, height))
        while edge > 0 {
            let result = try autoreleasepool { try candidate(source, edge: edge) }
            if result.data.count <= byteLimit { return result }
            // Resample from the original instead of recompressing the previous attempt.
            let fraction = sqrt(Double(byteLimit) / Double(result.data.count))
            edge = Int(Double(edge) * min(0.88, max(0.45, fraction)))
        }
        throw ClipError.failed
    }

    private static func candidate(_ source: CGImageSource, edge: Int) throws -> EmbeddedImage {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: edge
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let ctx = CGContext(data: nil, width: image.width, height: image.height,
                  bitsPerComponent: 8, bytesPerRow: image.width * 4,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
        else { throw ClipError.unreadable }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard let raster = ctx.makeImage(), let pixels = ctx.data?.assumingMemoryBound(to: UInt8.self)
        else { throw ClipError.failed }
        let transparent = stride(from: 3, to: image.width * image.height * 4, by: 4).contains { pixels[$0] < 255 }
        let rep = NSBitmapImageRep(cgImage: raster)
        guard let png = rep.representation(using: .png, properties: [:]) else { throw ClipError.failed }
        func result(_ data: Data, _ mime: String) -> EmbeddedImage {
            EmbeddedImage(data: data, mime: mime, width: image.width, height: image.height)
        }
        if transparent { return result(png, "image/png") }
        var smallest = result(png, "image/png")
        for quality in [0.85, 0.74, 0.62] {
            guard let jpeg = rep.representation(using: .jpeg, properties: [.compressionFactor: quality])
            else { continue }
            if png.count <= byteLimit && jpeg.count * 5 > png.count * 4 { return smallest }
            if jpeg.count < smallest.data.count { smallest = result(jpeg, "image/jpeg") }
            if smallest.data.count <= byteLimit { return smallest }
        }
        return smallest
    }
}

enum Clipboard {
    static func image(_ board: NSPasteboard) throws -> Data {
        let formats: [NSPasteboard.PasteboardType] = [.png, .init(UTType.jpeg.identifier),
            .init(UTType.gif.identifier), .init(UTType.webP.identifier), .tiff]
        guard let type = board.availableType(from: formats), let bytes = board.data(forType: type)
        else { throw ClipError.empty }
        return bytes
    }

    static func replace(_ board: NSPasteboard, expected: Int, markdown: String) throws {
        guard board.changeCount == expected else { throw ClipError.changed }
        let item = NSPasteboardItem()
        guard item.setString(markdown, forType: .string) else { throw ClipError.write }
        board.clearContents()
        guard board.writeObjects([item]) else { throw ClipError.write }
    }
}
