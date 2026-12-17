// Build with build-icon.sh. All dimensions below are in 1024 pt canvas coordinates.
import AppKit
import CoreGraphics

let output = URL(fileURLWithPath: CommandLine.arguments[1])
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let center = CGPoint(x: 512, y: 512)

func rgb(_ n: Int, _ a: CGFloat = 1) -> CGColor {
    func component(_ shift: Int) -> CGFloat { CGFloat(n >> shift & 255) / 255 }
    return CGColor(colorSpace: space, components: [component(16), component(8), component(0), a])!
}
// Continuous curvature at the join between a side and a corner.
func shell(_ inset: CGFloat) -> CGPath {
    let path = CGMutablePath()
    let h = 412 - inset
    let r = h * 0.62
    for i in 0..<4 {
        let angle = CGFloat(i) * .pi / 2
        let t = CGAffineTransform(translationX: center.x, y: center.y).rotated(by: angle)
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: h - r*x, y: h - r*y).applying(t)
        }
        let start = p(0, 1)
        if i == 0 { path.move(to: start) } else { path.addLine(to: start) }
        path.addCurve(to: p(0.151, 0.151), control1: p(0, 0.478), control2: p(0.009, 0.292))
        path.addCurve(to: p(1, 0), control1: p(0.292, 0.009), control2: p(0.478, 0))
    }
    path.closeSubpath()
    return path
}

func bitmap(_ size: Int) -> CGContext {
    CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size*4,
              space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}

func render(tiny: Bool) -> CGImage {
    let g = bitmap(2048)
    g.scaleBy(x: 2, y: 2)
    func draw(_ path: CGPath, _ color: CGColor) {
        g.setFillColor(color)
        g.addPath(path)
        g.fillPath()
    }
    func clipped(_ path: CGPath, _ block: () -> Void) {
        g.saveGState()
        g.addPath(path)
        g.clip()
        block()
        g.restoreGState()
    }
    func gradient(_ colors: [CGColor], _ start: CGPoint, _ end: CGPoint) {
        let gradient = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil)!
        g.drawLinearGradient(gradient, start: start, end: end,
                             options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }
    let top = CGPoint(x: 396, y: 920), bottom = CGPoint(x: 620, y: 100)
    let frame = shell(0)
    g.saveGState()
    g.setShadow(offset: CGSize(width: 0, height: -15), blur: 39, color: rgb(0x040608, 0.28))
    draw(frame, rgb(0x13151b))
    g.restoreGState()
    clipped(frame) {
        gradient([rgb(0x575F6C), rgb(0x272d36), rgb(0x101419)], top, bottom)
    }
    func graphite() {
        gradient([rgb(0x282E37), rgb(0x101318)], top, bottom)
    }
    clipped(shell(3)) { graphite() }
    func mark(_ p: CGPath) {
        clipped(p) {
            gradient([rgb(0xB3EFEB), rgb(0x76CED0)],
                     CGPoint(x: 344, y: 745), CGPoint(x: 670, y: 261))
        }
    }
    func disk(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) -> CGPath {
        CGPath(ellipseIn: CGRect(x: x-radius, y: y-radius, width: radius*2, height: radius*2),transform: nil)
    }

    // The crescent is a circular cutout. Enlarge the satellite slightly so
    // it stays distinct at toolbar and sidebar sizes.
    mark(disk(512, 512, 233))
    clipped(disk(624, 640, 206)) { graphite() }
    mark(disk(633, 646, tiny ? 83 : 74))
    return g.makeImage()!
}

// Store the ten representations as standard ICNS chunks. Tiny non-Retina
// entries use the classic planar RGB and alpha-mask format, which Finder
// and iconutil can both read at 16 and 32 pixels.
func chunk(_ code: String, _ contents: Data) -> Data {
    var data = Data(code.utf8)
    var length = UInt32(contents.count + 8).bigEndian
    withUnsafeBytes(of: &length) { data.append(contentsOf: $0) }
    data.append(contents)
    return data
}
let detailed = render(tiny: false), compact = render(tiny: true)
let sizes = [("is32",16),("il32",32),("ic07",128),("ic08",256),("ic09",512),
             ("ic11",32),("ic12",64),("ic13",256),("ic14",512),("ic10",1024)]
var contents = Data()
for (code,side) in sizes {
    let context = bitmap(side)
    context.interpolationQuality = .high
    context.draw(side <= 64 ? compact : detailed, in: CGRect(x: 0, y: 0, width: side, height: side))
    if code == "is32" || code == "il32" {
        let n = side * side
        let rgba = context.data!.assumingMemoryBound(to: UInt8.self)
        let mask = Data((0..<n).map { rgba[4*$0+3] })
        var planes = Data()
        for channel in 0..<3 {
            for block in stride(from: 0, to: n, by: 128) {
                // A literal 128-byte packet in the ICNS variant of PackBits.
                planes.append(127)
                for i in block..<(block+128) {
                    let alpha = max(1, Int(mask[i]))
                    let c = (255 * Int(rgba[4*i + channel]) + alpha/2) / alpha
                    planes.append(UInt8(clamping: c))
                }
            }
        }
        contents.append(chunk(code,planes))
        contents.append(chunk(side == 16 ? "s8mk" : "l8mk",mask))
    } else {
        let rep = NSBitmapImageRep(cgImage: context.makeImage()!)
        let png = rep.representation(using: .png, properties: [:])!
        contents.append(chunk(code,png))
    }
}
let icon = chunk("icns",contents)
precondition(NSImage(data: icon)?.isValid == true, "Icon could not be decoded")
try icon.write(to: output, options: .atomic)
