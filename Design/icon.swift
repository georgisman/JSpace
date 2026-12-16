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
func point(_ radius: CGFloat, _ angle: CGFloat) -> CGPoint {
    CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
}
func circle(_ radius: CGFloat) -> CGPath {
    CGPath(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius,
                            width: 2 * radius, height: 2 * radius), transform: nil)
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
    func stroke(_ path: CGPath, _ width: CGFloat, _ color: CGColor) {
        g.setStrokeColor(color)
        g.setLineWidth(width)
        g.addPath(path)
        g.strokePath()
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
    func glow(_ c: CGColor, _ at: CGPoint, _ radius: CGFloat) {
        let fade = CGGradient(colorsSpace: space, colors: [c,c.copy(alpha: 0)!] as CFArray, locations: nil)!
        g.drawRadialGradient(fade, startCenter: at, startRadius: 0, endCenter: at, endRadius: radius, options: [])
    }
    func shadow(_ p: CGPath, _ y: CGFloat, _ blur: CGFloat, _ color: CGColor) {
        g.saveGState()
        g.setShadow(offset: CGSize(width: 0, height: y), blur: 2*blur, color: color)
        draw(p, rgb(0x050D0C))
        g.restoreGState()
    }
    func radial(_ p: CGPoint, _ r: CGFloat, _ stops: [(CGFloat, CGColor)]) {
        let grad = CGGradient(colorsSpace: space, colors: stops.map { $0.1 } as CFArray,
                              locations: stops.map { $0.0 })!
        g.drawRadialGradient(grad, startCenter: p, startRadius: 0, endCenter: p, endRadius: r,
                             options: .drawsAfterEndLocation)
    }
    func beam(_ p: CGPoint, _ length: CGFloat, _ width: CGFloat, _ angle: CGFloat, _ color: CGColor) {
        g.saveGState()
        g.translateBy(x: p.x, y: p.y)
        g.rotate(by: angle)
        g.scaleBy(x: length, y: width)
        radial(.zero, 1, [(0, color), (0.25, color.copy(alpha: color.alpha * 0.55)!),
                          (1, color.copy(alpha: 0)!)])
        g.restoreGState()
    }
    func spot(_ at: CGPoint, _ radius: CGFloat, _ color: CGColor) {
        g.setFillColor(color)
        g.fillEllipse(in: CGRect(x: at.x-radius, y: at.y-radius, width: radius*2, height: radius*2))
    }
    let top = CGPoint(x: 318, y: 920), bottom = CGPoint(x: 665, y: 96)
    let frame = shell(0)
    let aqua = 0x85CEC8
    let diskRadius: CGFloat = tiny ? 263 : 254
    let angle = CGFloat.pi * 0.632
    let source = point(diskRadius + 1, angle)
    let tilt = CGFloat.pi * 0.143
    let orbitAxis = CGAffineTransform(translationX: 512, y: 512).rotated(by: tilt)
    let a: CGFloat = tiny ? 425 : 416
    let b: CGFloat = tiny ? 119 : 104
    func orbit(_ scale: CGFloat, _ t: CGFloat) -> CGPoint {
        CGPoint(x: a * scale * cos(t), y: b * scale * sin(t)).applying(orbitAxis)
    }
    // Project concentric orbits into an inclined plane. Draw continuous
    // closed rings first, then restore their foreground arcs on the globe.
    func belt(_ lower: CGFloat, _ upper: CGFloat, _ front: Bool) -> CGPath {
        let path = CGMutablePath()
        let start = front ? CGFloat.pi : 0
        let steps = front ? 384 : 768
        path.move(to: orbit(lower, start))
        for i in 1...steps {
            path.addLine(to: orbit(lower, start + CGFloat(i) * .pi / 384))
        }
        for i in (0...steps).reversed() {
            path.addLine(to: orbit(upper, start + CGFloat(i) * .pi / 384))
        }
        path.closeSubpath()
        return path
    }
    func rings(_ front: Bool) {
        let bands: [(CGFloat,CGFloat,CGFloat)] = tiny
            ? [(0.64,1.02,0.10),(0.73,1.0,1.0)]
            : [(0.70,1.02,0.07),(0.71,0.78,0.15),(0.78,0.8,0.28),
               (0.805,0.84,0.42),(0.85,0.865,0.69),(0.89,0.97,1),
               (0.98,0.99,0.52),(1.00,1.012,0.28)]
        for (lower, upper, opacity) in bands {
            clipped(belt(lower,upper,front)) {
                let tones = [0xCEFFF5, 0xF5FFFD, 0xA9E9DF, 0x65C8BE, 0xB2F3E2]
                gradient(tones.map { rgb($0,opacity) }, orbit(1,.pi),orbit(1,0))
                gradient([rgb(0x051A16,0.74 * opacity),rgb(0x0C6354,0.15 * opacity),
                          rgb(0xAEFFF2,0),rgb(0xE6FFFB,0.08 * opacity)],
                         orbit(1,0.5 * .pi),orbit(1,1.5 * .pi))
            }
        }
        if !tiny {
            draw(belt(0.955,0.973,front), rgb(0xE7FFFD,0.86))
            draw(belt(0.885,0.895,front), rgb(0xD1FFF4,0.38))
        }
    }
    var seed: UInt64 = 0xB25971
    func rng() -> CGFloat {
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        return CGFloat(seed >> 40) / 16777216
    }
    shadow(frame, -14, 21, rgb(0x001610,0.32))
    clipped(frame) {
        gradient([rgb(0xC5F5E9),rgb(0x63A49B),rgb(0x1D3A35),rgb(0x070F0D)],top,bottom)
    }
    clipped(shell(3)) {
        gradient([rgb(0x36554E),rgb(0x122422),rgb(0x091514),rgb(0x071010)],top,bottom)
        glow(rgb(0x000202,0.70),CGPoint(x: 664,y: 187),440)
        glow(rgb(0x28726C,0.49),CGPoint(x: 890,y: 772),352)
        glow(rgb(0x1D524D,0.32),CGPoint(x: 152,y: 194),340)
        glow(rgb(0x3BB8B0,0.6),point(180,angle),520)
        radial(center,diskRadius*1.52,[
            (0.57,rgb(aqua,0.85)),(0.65,rgb(0x64EBD7,0.62)),(0.69,rgb(0x57CEC5,0.23)),
            (0.79,rgb(0x40B5AD,0.07)),(1,rgb(0x52E3D1,0))])
        glow(rgb(0xBBFFF5,0.82),source,317)
        glow(rgb(0xB9FCF1,0.65),source,118)
        if !tiny {
            for _ in 0..<265 {
                let p = CGPoint(x: rng()*824+100, y: rng()*824+100)
                let rad = 0.48 + pow(rng(),4)*1.75
                spot(p,rad,rgb(0xCFEEE8,rng()*0.72+0.12))
            }
            for (p,s) in [(CGPoint(x: 742,y: 836),1.0), (CGPoint(x: 232,y: 569),0.66),
                          (CGPoint(x: 773,y: 272),0.82), (CGPoint(x: 432,y: 183),0.44)] {
                beam(p,12*s,1.8*s,0,rgb(0xE8FFFC,0.68))
                beam(p,17*s,1.8*s,.pi/2,rgb(0xE8FFFC,0.68))
                glow(rgb(aqua,0.45),p,12*s)
                spot(p,2.8*s,rgb(0xFCFFFC))
            }
        }
        rings(false)
        let planet = circle(diskRadius)
        draw(planet,rgb(0x040B0B))
        clipped(planet) {
            gradient([rgb(0xD7FFFA),rgb(aqua),rgb(0x225753),rgb(0x0F2928),rgb(0x06100F)],
                     source,point(diskRadius,angle + .pi))
            let shift: CGFloat = tiny ? 48 : 25
            let focus = point(shift,angle + .pi)
            radial(focus,diskRadius*1.05,[
               (0,rgb(0x020405)),(0.41,rgb(0x030605)),(0.72,rgb(0x030A09,0.995)),
               (0.84,rgb(0x020B0B,0.965)),(0.92,rgb(0x09201D,0.87)),
               (0.96,rgb(0x05342F,0.44)),(1,rgb(0x317062,0))])
            glow(rgb(0x238379,0.17),point(268,-0.26),163)
            glow(rgb(0x54B3A5,0.10),point(253,3.54),135)
            stroke(planet,tiny ? 14 : 4,rgb(aqua,0.33))
            glow(rgb(0xE5FFFC,0.48),source,tiny ? 118 : 76)
            if !tiny {
                for (scale,opacity) in [(0.92,0.055),(0.85,0.048),(0.76,0.036)] {
                    draw(belt(scale-0.09,scale+0.08,true),rgb(0x39BBA6,opacity))
                }
            }
        }
        let edge = point(diskRadius,angle)
        let arc = CGMutablePath()
        arc.addArc(center: center, radius: diskRadius-1, startAngle: angle - 1.53,
                   endAngle: angle + 1.53, clockwise: false)
        clipped(arc.copy(strokingWithWidth: tiny ? 25 : 8, lineCap: .round, lineJoin: .round, miterLimit: 1)) {
            gradient([rgb(0xFBFFFE),rgb(0xC3FFF3,0.83),rgb(0x64DDCA,0)],
                     edge,point(10,angle))
        }
        glow(rgb(0xABFFF5,0.38),edge,100)
        clipped(planet) { rings(true) }
        let highlight = orbit(0.93,4.00)
        beam(highlight,131,19,tilt - 0.2,rgb(0xADFFF7,0.31))
        beam(highlight,115,8,tilt - 0.2,rgb(0xE0FFFA,0.42))
        // Backlight breaks over the limb. The flare echoes the orbital tilt.
        glow(rgb(0xF5FFFC,0.92),source,tiny ? 94 : 55)
        beam(source,203,7,tilt,rgb(0xE2FFFB,0.92))
        beam(source,113,15,tilt,rgb(0xFFFFFF,0.84))
        beam(source,96,4,tilt + .pi/2,rgb(0xFBFFF8,0.91))
        glow(rgb(0xFFFFFF,0.84),source,25)
        spot(source, tiny ? 23 : 9,rgb(0xFFFFFF))
        stroke(shell(4),2,rgb(0xDAFFF7,0.17))
    }
    if !tiny {
        // Restrained dither softens banding in the deep gradients.
        let pixels = g.data!.assumingMemoryBound(to: UInt8.self)
        for i in stride(from: 0, to: g.width * g.height * 4, by: 4) where pixels[i+3] == 255 {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            let value = Int(seed >> 60) - 7
            let delta = value == 8 ? 0 : value
            for c in 0...2 { pixels[i+c] = UInt8(clamping: Int(pixels[i+c]) + delta) }
        }
    }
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
