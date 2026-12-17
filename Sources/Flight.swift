import AppKit
import SwiftUI
import simd

/// The scanner's cloud is decorative. It owns its own display clock, independent
/// of the progress events and the main window's SwiftUI layout.
struct NebulaView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let still: TimeInterval?

    init(still: TimeInterval? = nil) { self.still = still }

    var body: some View {
        ParticleSurface(dark: colorScheme == .dark, still: still ?? (reduceMotion ? 0 : nil))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct ParticleSurface: NSViewRepresentable {
    let dark: Bool
    let still: TimeInterval?

    func makeNSView(context: Context) -> NebulaCanvas { NebulaCanvas() }

    func updateNSView(_ canvas: NebulaCanvas, context: Context) {
        canvas.configure(dark: dark, still: still)
    }

    static func dismantleNSView(_ canvas: NebulaCanvas, coordinator: ()) {
        canvas.stop()
    }
}

private final class NebulaCanvas: NSView {
    private let queue = DispatchQueue(label: "JSpace.Nebula", qos: .utility)
    private let start = ProcessInfo.processInfo.systemUptime
    private var timer: Timer?
    private var dark = true
    private var still: TimeInterval?
    private var busy = false
    private var frameImage: NebulaFrame?
    private var lastTarget: RasterTarget?

    func configure(dark: Bool, still: TimeInterval?) {
        guard self.dark != dark || self.still != still else { return }
        self.dark = dark
        self.still = still
        lastTarget = nil
        frameImage = nil
        needsDisplay = true
        schedule()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        schedule()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func schedule() {
        stop()
        guard window != nil, still == nil else { return }
        let rate = ProcessInfo.processInfo.isLowPowerModeEnabled ? 20.0 : 30.0
        let tick = Timer(timeInterval: 1.0 / rate, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.advance() }
        }
        timer = tick
        RunLoop.main.add(tick, forMode: .common)
        advance()
    }

    private var target: RasterTarget? {
        RasterTarget(bounds.size, scale: window?.backingScaleFactor ?? 1, dark: dark)
    }

    private func advance() {
        // Never enqueue a second frame while the previous one is rendering.
        guard !busy, !isHiddenOrHasHiddenAncestor, !inLiveResize,
              window?.occlusionState.contains(.visible) == true, let target else { return }
        busy = true
        let elapsed = ProcessInfo.processInfo.systemUptime - start
        queue.async { [weak self] in
            let image = NebulaFrame.render(target, seconds: elapsed)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.busy = false
                guard self.still == nil, self.window != nil, self.target == target else { return }
                self.frameImage = image
                self.lastTarget = target
                self.needsDisplay = true
            }
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext, let target else { return }
        // A single frame also covers offscreen previews and Reduce Motion.
        if (lastTarget != target && !inLiveResize) || frameImage == nil {
            if still != nil || window == nil || window?.occlusionState.contains(.visible) == false {
                frameImage = NebulaFrame.render(target, seconds: still ?? 0)
                lastTarget = target
            } else {
                advance()
            }
        }
        guard let image = frameImage else { return }
        context.saveGState()
        let box = image.fitted(in: bounds)
        context.interpolationQuality = .low
        context.draw(image.haze, in: box)
        if dark { context.setBlendMode(.plusLighter) }
        context.draw(image.stars, in: box)
        context.restoreGState()
    }
}

private struct RasterTarget: Equatable {
    let width: Int
    let height: Int
    let dark: Bool

    init?(_ size: CGSize, scale: CGFloat, dark: Bool) {
        guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else { return nil }
        // The cloud fades before the borders, so ultra-wide windows do not
        // need a full-width backing store. Preserve circular projections.
        let w = min(size.width, 3.2 * size.height)
        let h = min(size.height, 1.5 * size.width)
        let factor = min(scale, 2304 / w, 1280 / h)
        self.width = max(1, Int((w * factor).rounded()))
        self.height = max(1, Int((h * factor).rounded()))
        self.dark = dark
    }
}

private struct NebulaFrame {
    let stars: CGImage
    let haze: CGImage

    func fitted(in bounds: CGRect) -> CGRect {
        let scale = min(bounds.width / CGFloat(stars.width), bounds.height / CGFloat(stars.height))
        let w = CGFloat(stars.width) * scale, h = CGFloat(stars.height) * scale
        return CGRect(x: bounds.midX - w / 2, y: bounds.midY - h / 2, width: w, height: h)
    }

    private typealias Pixel = SIMD4<UInt8>
    private static let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    private static let format = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue

    private static func bitmap(_ w: Int, _ h: Int) -> CGContext? {
        CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                  space: space, bitmapInfo: format)
    }

    private struct Dust {
        let azimuth, latitude, y, offset, phase: Float
        let size, weight, luminance: Float
        let wing, glint: Bool
    }

    // Stable seeds and material coordinates prevent flicker across frames,
    // appearance changes, screen resolutions and view resizes.
    private static let dust: [[Dust]] = {
        var seed: UInt32 = 871065
        func random() -> Double {
            seed = seed &* 1664525 &+ 1013904223
            return Double(seed) / 4294967296
        }
        func scatter() -> Double { random() + random() + random() - 1.5 }
        var groups = [[Dust]](repeating: [], count: 4)
        for i in 0..<25_000 {
            let u = random() * 2 * Double.pi
            let band = i % 10, wing = band == 0, wisp = i >= 19_500
            var y = random() * 2 - 1
            var spread = 0.024 * scatter()
            switch band {
            case 0: spread = 0.09 + 0.76 * pow(random(), 2.4)
            case 1...3:
                let k = floor(random() * 7)
                y = (k - 3) * 0.242 + 0.035 * scatter() + 0.116 * sin(u * 3 + 0.8 * k)
            case 4: spread = -0.66 * pow(random(), 1.5)
            case 5: spread = 0.23 * scatter()
            default: break
            }
            if wisp {
                let strand = 0.54 * sin(u * 2 + 0.45) + 0.26 * cos(3 * u)
                y = strand + 0.014 * scatter() + 0.026 * Double(i % 3)
                if i.isMultiple(of: 2) { y = -y }
                spread = 0.025 * scatter()
            }
            let hot = pow(random(), 6)
            let size = 0.43 + random() * 0.98 + hot * 1.06
            let luminance = (0.26 + 0.66 * random()) * (band <= 3 ? 1.2 : 0.8)
            let color = random()
            let tone = color > 0.94 ? 3 : color > 0.65 ? 2 : color > 0.25 ? 1 : 0
            let weight = size * (wing ? 0.34 : wisp ? 1.28 : 1.22)
            groups[tone].append(Dust(azimuth: Float(u + y * 0.41), latitude: Float(sqrt(max(0, 1 - y * y))),
                y: Float(y), offset: Float(spread), phase: Float(random() * 2 * Double.pi),
                size: wisp ? 1.06 : Float(size), weight: Float(weight), luminance: wisp ? 1.1 : Float(luminance),
                wing: wing, glint: random() > 0.989))
        }
        return groups
    }()

    private static let darkPalette: [SIMD4<Float>] = [
        [64, 226, 210, 255], [145, 245, 243, 255], [238, 254, 255, 255], [135, 186, 255, 255]
    ]
    private static let lightPalette: [SIMD4<Float>] = [
        [0, 153, 143, 255], [6, 125, 134, 255], [20, 72, 87, 255], [73, 108, 182, 255]
    ]

    // Coverage of subpixel rectangles. No paths or allocation per particle.
    @inline(__always) private static func splat(_ pixels: UnsafeMutablePointer<Pixel>, _ target: RasterTarget,
            _ x: Float, _ y: Float, _ w: Float, _ h: Float, _ tint: SIMD4<Float>, _ opacity: Float) {
        let left = x - w * 0.5, top = y - h * 0.5
        let right = left + w, bottom = top + h
        let x0 = max(0, Int(left)), x1 = min(target.width, Int(ceilf(right)))
        let y0 = max(0, Int(top)), y1 = min(target.height, Int(ceilf(bottom)))
        guard x0 < x1, y0 < y1 else { return }
        for j in y0..<y1 {
            let coverage = min(bottom, Float(j + 1)) - max(top, Float(j))
            let row = pixels + j * target.width
            for i in x0..<x1 {
                let width = min(right, Float(i + 1)) - max(left, Float(i))
                let a = max(0, min(1, width * coverage * opacity))
                let original = simd_float(row[i])
                // Additive light on graphite, source-over ink on pearl.
                let light = target.dark ? tint : tint - original
                row[i] = simd_uchar_sat(original + light * a)
            }
        }
    }

    static func render(_ target: RasterTarget, seconds: TimeInterval) -> NebulaFrame? {
        let width = target.width, height = target.height
        guard let stars = bitmap(width, height), let data = stars.data else { return nil }
        let pixels = data.initializeMemory(as: Pixel.self, repeating: .zero, count: width * height)
        let w = Float(width), h = Float(height)
        let s = min(w, h) * 0.455
        let unit = s / 254
        let mx = Int(ceilf(w * 54 / s)), my = Int(ceilf(h * 54 / s))
        var field = [Float](repeating: 0, count: mx * my)
        let palette = target.dark ? darkPalette : lightPalette
        let t = 13.55 + Float(seconds) * 0.54
        let tilt = -0.53 + 0.24 * sinf(t * 0.43), orbit = 0.42 * t
        let tilt3 = 0.12 + 0.53 * sinf(t * 0.55)
        let ct = cosf(tilt), st = sinf(tilt), co = cosf(tilt3), so = sinf(tilt3)

        for (tone, group) in dust.enumerated() {
            let color = palette[tone]
            for p in group {
                let v = p.y
                let angle = p.azimuth + orbit + 0.34 * sinf(t * 0.71 + v * 3.1)
                let x = cosf(angle) * p.latitude, z = sinf(angle) * p.latitude
                let a = sinf(3.2 * v + 2.5 * z - t * 0.94)
                let b = sinf(4.5 * x - 3.9 * z + t * 1.28)
                let c = sinf(7.5 * z + 4.1 * v + 2.9 * a + 1.7 * x + t * 0.78)
                let d = cosf(11 * x - 5 * v + 3.1 * b - 1.1 * t)
                let wave = sinf(16 * v + 5.2 * z + 4 * b + 2 * d + t * 0.99)
                let noise = 0.091 * a + 0.073 * b + 0.061 * c + 0.032 * d + 0.014 * wave
                let r = 0.846 + noise + p.offset + (p.wing ? 0.09 * sinf(p.phase + t) : 0)
                // Fold in object space, rotate in depth, then project.
                let twist = z * 1.36 + 0.46 * a + 0.21 * b + 0.18 * c
                let k = sinf(twist), l = cosf(twist)
                let u = (x * l - v * k) * r, bent = x * k + v * l
                let y = (bent * co - z * so) * r, depth = (bent * so + z * co) * r
                let mag = 1 / (1 - depth * 0.17)
                let dx = s * (u * ct - y * st) * mag * (p.wing ? 1.38 : 1.04)
                let dy = s * (u * st + y * ct) * mag
                let px = w * 0.5 + dx, py = h * 0.5 + dy
                guard px >= 0, py >= 0, px < w, py < h else { continue }
                let border = min(1, (h - abs(dy) * 2) / (s * 0.22), (w - abs(dx) * 2) / (s * 0.4))
                let fade = border * min(1, min(py, h - py) / (h * 0.09))
                let sparkle = 0.5 + 0.5 * sinf(p.phase + t * 3.1 + 4 * c)
                let brightness = (0.74 + 0.4 * depth + 0.19 * a + 0.14 * d) * (0.67 + 0.47 * sparkle)
                let glint = p.glint ? 0.78 * sparkle * sparkle * sparkle : 0
                let opacity = min(1, max(0.035, p.luminance * brightness + glint)) * fade * (p.wing ? 0.58 : 1)
                let size = unit * (target.dark ? 1 : 1.13) * p.size * mag * (0.96 + 0.16 * depth) * (p.glint ? 1 + sparkle : 1)
                let ix = min(mx - 1, Int(px * Float(mx) / w)), iy = min(my - 1, Int(py * Float(my) / h))
                field[iy * mx + ix] += opacity * p.weight
                splat(pixels, target, px, py, size, size, color, opacity)
                if p.glint && opacity > 0.65 {
                    splat(pixels, target, px, py, size * 3.6, unit * 0.64, color, opacity * 0.25)
                    splat(pixels, target, px, py, unit * 0.64, size * 3.6, color, opacity * 0.25)
                }
            }
        }

        guard let glow = scatter(field, width: mx, height: my, dark: target.dark),
              let image = stars.makeImage() else { return nil }
        return NebulaFrame(stars: image, haze: glow)
    }

    // Rebuild the diffuse glow from this frame's projected density. A low
    // resolution five-tap filter keeps the cost independent of Retina scale.
    private static func scatter(_ density: [Float], width w: Int, height h: Int, dark: Bool) -> CGImage? {
        guard let bitmap = bitmap(w, h), let data = bitmap.data else { return nil }
        let pixels = data.bindMemory(to: Pixel.self, capacity: w * h)
        var field = density
        var tmp = [Float](repeating: 0, count: w * h)
        for _ in 0..<3 {
            for y in 0..<h {
                let start = y * w
                var total: Float = 0
                for x in 0..<(w + 2) {
                    if x < w { total += field[start + x] }
                    if x > 4 { total -= field[start + x - 5] }
                    if x >= 2 { tmp[start + x - 2] = total * 0.2 }
                }
            }
            for x in 0..<w {
                var total: Float = 0
                for y in 0..<(h + 2) {
                    if y < h { total += tmp[y * w + x] }
                    if y > 4 { total -= tmp[(y - 5) * w + x] }
                    if y >= 2 { field[(y - 2) * w + x] = total * 0.2 }
                }
            }
        }

        let core: SIMD4<Float> = dark ? [26, 144, 157, 255] : [95, 202, 210, 255]
        let rim: SIMD4<Float> = dark ? [40, 190, 199, 255] : [74, 203, 195, 255]
        let r = Float(min(w, h)) * 0.455 * 1.38
        for y in 0..<h {
            let dy = Float(y) + 0.5 - Float(h) * 0.5
            let fade = min(1, (Float(h) * 0.5 - abs(dy)) / (Float(h) * 0.09))
            for x in 0..<w {
                let i = y * w + x, l = max(0, field[i])
                let dx = Float(x) + 0.5 - Float(w) * 0.5
                let d = sqrtf(dx * dx + dy * dy) / r
                let a = min(d / 0.64, 1), b = max(0, (1 - d) / 0.36)
                let halo = core * ((1 - a) * (dark ? 0.19 : 0.17)) + rim * (a * min(1, b) * (dark ? 0.09 : 0.1))
                let tint: SIMD4<Float> = dark ? [min(255, 35 + l * 10), 222, 219, 255] : [10, 167, 173, 255]
                let opacity = min(180, l * (dark ? 31 : 24)) / 255
                let mixed = (halo * (dark ? 1 : 1 - opacity) + tint * opacity) * fade
                pixels[i] = simd_uchar_sat(mixed)
            }
        }
        return bitmap.makeImage()
    }
}
