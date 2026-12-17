// Draw artwork at both Finder scales. Icon and title placement is in layout.py.
import AppKit

let args = CommandLine.arguments
guard args.count == 3, let planet = NSImage(contentsOfFile: args[1]) else {
    fatalError("Expected a horizon image and output directory")
}
let output = URL(fileURLWithPath: args[2], isDirectory: true)
let width = 660, height = 430
let box = NSRect(x: 0, y: 0, width: width, height: height)
let ice = NSColor(srgbRed: 0.57, green: 0.87, blue: 0.88, alpha: 1)
let light = NSColor(srgbRed: 0.97, green: 0.98, blue: 1, alpha: 1)

func centered(_ text: String, _ top: CGFloat, _ font: NSFont,
              _ ink: NSColor, _ tracking: CGFloat = 0, _ x: CGFloat = 330) {
    let line = NSAttributedString(string: text, attributes: [
        .font: font, .foregroundColor: ink, .kern: tracking
    ])
    let size = line.size()
    line.draw(at: NSPoint(x: x-size.width/2, y: CGFloat(height)-top-size.height))
}

func render(_ scale: Int) throws {
    guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width * scale,
            pixelsHigh: height * scale, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
            isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
          let ctx = NSGraphicsContext(bitmapImageRep: bitmap) else { fatalError("Bitmap unavailable") }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx
    ctx.cgContext.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
    ctx.imageInterpolation = .high
    planet.draw(in: box, from: .zero, operation: .copy, fraction: 1)
    centered("JSpace", 32, .systemFont(ofSize: 33, weight: .semibold), light, -1.3, 300)
    let badge = NSBezierPath(roundedRect: NSRect(x: 363, y: 366, width: 52, height: 22),
                             xRadius: 7, yRadius: 7)
    ice.withAlphaComponent(0.13).setFill()
    badge.fill()
    centered("BETA", 46.5, .systemFont(ofSize: 10, weight: .semibold), ice, 0.9, 389)
    centered("Перетащите JSpace в папку «Программы»", 85,
             .systemFont(ofSize: 16, weight: .medium), light, -0.22)
    centered("Drag JSpace to Applications", 108,
             .systemFont(ofSize: 13), light.withAlphaComponent(0.7))
    let arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: 293, y: 223))
    arrow.line(to: NSPoint(x: 366, y: 223))
    arrow.move(to: NSPoint(x: 354, y: 235))
    arrow.line(to: NSPoint(x: 366, y: 223))
    arrow.line(to: NSPoint(x: 354, y: 211))
    arrow.lineWidth = 2.8
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    ice.setStroke()
    arrow.stroke()
    // Finder draws black filenames over custom images even in Dark Mode.
    // Leave the actual labels to the system so they follow the Finder language.
    for x: CGFloat in [170, 490] {
        let label = NSRect(x: x - 62, y: CGFloat(height) - 295, width: 124, height: 27)
        light.blended(withFraction: 0.32, of: ice)?.withAlphaComponent(0.86).setFill()
        NSBezierPath(roundedRect: label, xRadius: 13.5, yRadius: 13.5).fill()
    }
    centered("by Nesmeyanov", 348, .systemFont(ofSize: 12, weight: .medium),
             light.withAlphaComponent(0.72), 0.15)
    NSGraphicsContext.restoreGraphicsState()
    bitmap.size = box.size
    guard let tiff = bitmap.representation(using: .tiff, properties: [:]) else {
        fatalError("TIFF encoding failed")
    }
    try tiff.write(to: output.appendingPathComponent("Artwork-\(scale)x.tiff"))
}

try render(1)
try render(2)
