import AppKit

func check(_ condition: Bool, _ name: String) {
    guard condition else { fatalError(name) }
    print("PASS \(name)")
}

func sample(_ width: Int, _ height: Int, alpha: Bool, noise: Bool) -> Data {
    let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: width * 4, bitsPerPixel: 32)!
    var seed: UInt64 = 1024
    let p = image.bitmapData!
    for i in 0..<(width * height) {
        seed = seed &* 6364136223846793005 &+ 1
        let color = i % width < width / 2
        p[4*i] = noise ? UInt8(truncatingIfNeeded: seed >> 48) : (color ? 24 : 235)
        p[4*i+1] = noise ? UInt8(truncatingIfNeeded: seed >> 24) : (color ? 118 : 174)
        p[4*i+2] = noise ? UInt8(truncatingIfNeeded: seed >> 32) : (color ? 106 : 68)
        p[4*i+3] = 255
    }
    if alpha { for i in 0..<(width * 4 * max(1, height / 12)) { p[i] = 0 } }
    return image.representation(using: .png, properties: [:])!
}

let flat = try Encoder.encode(sample(3840, 2160, alpha: false, noise: false))
check(flat.width == 1920 && flat.height == 1080 && flat.mime == "image/png", "screen bounds and sharp PNG")
let input = sample(640, 480, alpha: false, noise: true)
let photo = try Encoder.encode(input)
check(photo.mime == "image/jpeg" && photo.data.count < input.count && photo.width <= 640 && photo.markdown.utf8.count <= Encoder.markdownLimit, "JPEG savings and Typora preview budget")
print("\(input.count) to \(photo.data.count) bytes")
let transparent = try Encoder.encode(sample(110, 100, alpha: true, noise: true))
check(transparent.mime == "image/png" && NSBitmapImageRep(data: transparent.data)?.colorAt(x: 0, y: 0)?.alphaComponent == 0, "transparent pixels preserved")
let payload = String(photo.markdown.split(separator: ",")[1].dropLast())
check(Data(base64Encoded: payload) == photo.data && photo.markdown.hasPrefix("![Image](data:image/jpeg;base64,"), "Markdown round trip")
do { _ = try Encoder.encode(Data([1,2])); fatalError() } catch ClipError.unreadable { print("PASS invalid image") }
let board = NSPasteboard.withUniqueName()
defer { board.releaseGlobally() }
board.clearContents()
board.setString("unchanged", forType: .string)
do { _ = try Clipboard.image(board); fatalError() } catch ClipError.empty {}
check(board.string(forType: .string) == "unchanged", "non-image clipboard unchanged")
board.clearContents()
board.setData(input, forType: .png)
let initial = board.changeCount
let pasted = try Clipboard.image(board)
check(input == pasted, "PNG clipboard input")
board.clearContents()
board.setString("newer", forType: .string)
do { try Clipboard.replace(board, expected: initial, markdown: photo.markdown); fatalError() } catch ClipError.changed {}
check(board.string(forType: .string) == "newer", "changed clipboard preserved")
try Clipboard.replace(board, expected: board.changeCount, markdown: photo.markdown)
check(board.string(forType: .string) == photo.markdown, "clipboard output")
let largeAlpha = try Encoder.encode(sample(720, 720, alpha: true, noise: true))
check(largeAlpha.mime == "image/png" && largeAlpha.markdown.utf8.count <= Encoder.markdownLimit, "alpha PNG size budget")
let compact = try Encoder.encode(sample(80, 48, alpha: false, noise: false))
check(compact.width == 80 && compact.height == 48, "no upscaling")
