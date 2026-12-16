import SwiftUI
import CoreGraphics

/// A perspective flight through two twisting dust streams. The cloud has
/// a fixed density field but the actual grains travel independently.
struct Flight: View {
    private let still: TimeInterval?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @State private var epoch = Date()

    init(still: TimeInterval? = nil) { self.still = still }

    var body: some View {
        let frozen = reduceMotion || still != nil
        TimelineView(.animation(minimumInterval: 1 / 30, paused: frozen || phase == .background)) { tick in
            let time = still ?? (reduceMotion ? 1.5 : tick.date.timeIntervalSince(epoch))
            Canvas(opaque: false, rendersAsynchronously: !frozen) { context, size in
                guard size.width > 0, size.height > 0 else { return }
                let rect = CGRect(origin: .zero, size: size)
                context.blendMode = .plusLighter
                if let light = FlightSky.glow {
                    context.draw(Image(decorative: light, scale: 1), in: rect)
                }
                if let stars = FlightSky.frame(time) {
                    context.draw(Image(decorative: stars, scale: 1), in: rect)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private enum FlightSky {
    // Limit both CPU use and memory traffic, even in a full-screen window.
    static let width = 1536
    static let height = 560
    private static let format = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
    private static let space = CGColorSpaceCreateDeviceRGB()
    private static let aspect: Float = Float(width) / Float(height)

    private struct Dust {
        let depth, speed, radius, angle, elevation, power: Float
        let color: SIMD3<Float>
        let field: Bool
    }

    private struct Noise {
        var seed: UInt64 = 0xB700_783F
        mutating func next() -> Float {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Float(seed >> 40) / 16777216
        }
        mutating func bell() -> Float { (next() + next() + next() - 1.5) * 2 }
    }

    private static func particles(_ count: Int) -> [Dust] {
        var n = Noise()
        var grains = [Dust]()
        grains.reserveCapacity(count)
        for i in 0..<count {
            let field = i % 9 == 0
            let arm: Float = i % 2 == 0 ? 0 : .pi
            let band: Float = [0, 0.065, -0.102, 0.31, -0.31, -0.37, 0.53][i % 7]
            let scattered = n.next() < 0.49
            let spread: Float = scattered ? 0.39 : 0.046
            let angle = field ? n.next() * 2 * .pi : arm + band + spread * n.bell()
            let radius = field ? 0.34 + n.next() * 1.25 : 1 + n.bell() * spread * 0.29
            let elevation = field ? n.bell() * 0.28 : spread * n.bell() * 0.15
            let brightness = powf(n.next(), 8)
            let shade = n.next()
            let tint: SIMD3<Float>
            if shade < 0.043 { tint = SIMD3(1, 0.72, 0.48) }
            else if shade < 0.21 { tint = SIMD3(0.9, 1, 0.96) }
            else if shade < 0.5 { tint = SIMD3(0.28, 0.88, 0.89) }
            else { tint = SIMD3(0.56, 1, 0.89) }
            grains.append(Dust(depth: n.next(), speed: (field ? 0.108 : 0.035) + 0.015 * n.next(),
                radius: radius, angle: angle, elevation: elevation,
                power: (0.12 + brightness * 1.55) * (field ? 2 : 1), color: tint, field: field))
        }
        return grains
    }

    private static let stars = particles(21000)

    // q increases from far to near. Perspective expansion and curvature
    // are tied to the same depth, so trails stay tangent to the stream.
    @inline(__always) private static func project(_ star: Dust, _ q: Float) -> SIMD2<Float> {
        let r = (0.053 + 1.36 * q * q) * star.radius
        let angle = star.angle + (star.field ? 0 : 6.6 * (1 - q) * (1 - q))
        let x = cosf(angle) * r
        let y = (-0.41 * sinf(angle) + star.elevation) * r
        return SIMD2<Float>(x + 0.065 * y, (y - 0.065 * x) * aspect)
    }

    @inline(__always) private static func fade(_ p: SIMD2<Float>, _ q: Float) -> Float {
        let edge = (1 - max(abs(p.x), abs(p.y))) * 3.5
        let a = max(0, min(1, min(edge, min(q * 22, (1 - q) * 7))))
        return a * a * (3 - 2 * a)
    }

    /// The low-frequency scattered light is rendered once from many more
    /// dust grains, at lower resolution, then interpolated by the compositor.
    static let glow: CGImage? = {
        let w = width / 4, h = height / 4
        var field = [Float](repeating: 0, count: w * h)
        for star in particles(80000) {
            let q = star.depth
            let p = project(star, q)
            let opacity = fade(p, q)
            if opacity == 0 { continue }
            let x = Int((1 + p.x) * Float(w) / 2)
            let y = Int((1 + p.y) * Float(h) / 2)
            if x >= w || y >= h { continue }
            field[y*w+x] += opacity * (0.025 + 0.65 * q)
        }
        func blur(_ src: [Float], stride: Int, radius: Int) -> [Float] {
            var dst = [Float](repeating: 0, count: src.count)
            let length = stride == 1 ? w : h
            let lines = stride == 1 ? h : w
            for line in 0..<lines {
                let origin = stride == 1 ? line * w : line
                var sum: Float = 0
                for j in -radius..<length {
                    if j + radius < length { sum += src[origin + (j + radius) * stride] }
                    if j > radius { sum -= src[origin + (j - radius - 1) * stride] }
                    if j >= 0 { dst[origin+j*stride] = sum / Float(radius * 2 + 1) }
                }
            }
            return dst
        }
        func diffuse(_ src: [Float], radius: Int) -> [Float] {
            var temp = src
            for _ in 0..<3 { temp = blur(blur(temp, stride: 1, radius: radius), stride: w, radius: radius) }
            return temp
        }
        let fine = diffuse(field, radius: 2)
        let wide = diffuse(field, radius: 11)
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8,
                                  bytesPerRow: w*4, space: space, bitmapInfo: format),
              let data = ctx.data else { return nil }
        let pixels = data.bindMemory(to: SIMD4<UInt8>.self, capacity: w*h)
        for i in field.indices {
            let x = Float(i % w) / Float(w) * 2 - 1
            let y = Float(i / w) / Float(h) * 2 - 1
            let limit = max(0, min(1, 5 * (1 - max(abs(x), abs(y)))))
            let light = max(0, (0.22 * fine[i] + 0.68 * wide[i]) * limit)
            let u = (x + 0.026 * y)
            let z = (y + 0.18 * x)
            let core = expf(-sqrtf(u*u*300 + z*z*125))
            let halo = 1 - expf(-light)
            let v = UInt8(min(255, 112 * halo + 190 * core))
            let r = UInt8(min(255, 42 * halo + 155 * core))
            let b = UInt8(min(255, 108 * halo + 166 * core))
            pixels[i] = SIMD4<UInt8>(r, v, b, v)
        }
        return ctx.makeImage()
    }()

    @inline(__always) private static func add(_ ptr: UnsafeMutablePointer<SIMD4<UInt8>>, _ c: SIMD3<Float>, _ v: Float) {
        let a = min(255, v)
        let color = SIMD4<UInt8>(UInt8(c.x * a), UInt8(c.y * a), UInt8(c.z * a), UInt8(a))
        let sum = ptr.pointee &+ color
        ptr.pointee = sum.replacing(with: SIMD4<UInt8>(repeating: 255), where: sum .< color)
    }

    @inline(__always) private static func grain(_ ptr: UnsafeMutablePointer<SIMD4<UInt8>>, _ xy: SIMD2<Float>, _ tint: SIMD3<Float>, _ v: Float) {
        let x = Int(xy.x), y = Int(xy.y)
        if x < 1 || x >= width - 2 || y < 1 || y >= height - 2 { return }
        let dx = xy.x - Float(x), dy = xy.y - Float(y)
        let p = ptr + (y * width + x)
        add(p, tint, v * (1-dx) * (1-dy))
        add(p+1, tint, v * dx * (1-dy))
        add(p+width, tint, v * (1-dx) * dy)
        add(p+width+1, tint, v * dx * dy)
    }

    static func frame(_ time: Double) -> CGImage? {
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                  bytesPerRow: width*4, space: space, bitmapInfo: format), let data = ctx.data else { return nil }
        let pixels = data.initializeMemory(as: SIMD4<UInt8>.self, repeating: .zero, count: width * height)
        let scale = SIMD2<Float>(Float(width) / 2, Float(height) / 2)
        for star in stars {
            let depth = star.depth + Float(time) * star.speed
            let q = depth - floorf(depth)
            let p = project(star, q)
            let alpha = fade(p, q)
            if alpha == 0 { continue }
            let pos = p * scale + scale
            let intensity = alpha * star.power * (135 + 387 * q * q)
            grain(pixels, pos, star.color, intensity)
            if intensity > 136 {
                let tail = (project(star, q - star.speed * 0.046) - p) * scale
                for sample in 1...4 {
                    let k = Float(sample) * 0.25
                    grain(pixels, pos + tail * k, star.color, (intensity - 136) * (1 - 0.84 * k))
                }
            }
            // Only high-energy grains get a diffraction bloom, keeping
            // the common case to a single antialiased subpixel splat.
            if intensity > 360 {
                let light = min(165, (intensity - 360) * 0.6)
                for j in -4...4 {
                    for i in -4...4 {
                        let r2 = i*i + j*j
                        if r2 <= 16 && r2 != 0 {
                            grain(pixels, pos + SIMD2(Float(i),Float(j)), star.color, light / Float(1 + r2))
                        }
                    }
                }
            }
            if intensity > 760 {
                let ray = min(84, (intensity - 760) * 0.55)
                for j in 2...10 {
                    let k = Float(j)
                    let v = ray * (1 - 0.09 * k)
                    let d = SIMD2<Float>(k, -0.22 * k)
                    let h = SIMD2<Float>(0.16 * k, 0.66 * k)
                    grain(pixels, pos + d, star.color, v)
                    grain(pixels, pos - d, star.color, v)
                    grain(pixels, pos + h, star.color, v)
                    grain(pixels, pos - h, star.color, v)
                }
            }
        }
        return ctx.makeImage()
    }
}
