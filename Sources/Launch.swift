import SwiftUI

struct LaunchPanel: View {
    @EnvironmentObject var model: JSpaceModel
    let drive: Target
    @State private var hovered = false

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { geo in
                let h = geo.size.height
                ZStack {
                    Horizon().allowsHitTesting(false)
                    Constellation().frame(width: 134, height: 69)
                        .position(x: geo.size.width * 0.81, y: h * 0.23)
                    VStack(spacing: 4) {
                        Text(drive.isFolder ? "Свободно на диске" : "Свободно")
                            .font(.system(size: 16, weight: .medium)).foregroundStyle(Color.dim)
                        Text(drive.total > 0 ? human(drive.free) : "—")
                            .font(.system(size: min(68, h * 0.152), weight: .semibold)).tracking(-2.2)
                            .foregroundStyle(Color.ink)
                        if drive.total > 0 {
                            Text("из " + human(drive.total) + "  ·  занято " + human(drive.used))
                                .font(.system(size: 13)).foregroundStyle(Color.dim)
                        }
                    }.position(x: geo.size.width / 2, y: h * 0.295)
                    Button { model.startScan(.overview) } label: {
                        HStack(spacing: 11) {
                            Image(systemName: "viewfinder").font(.system(size: 21, weight: .medium))
                            Text("Сканировать").font(.system(size: 20, weight: .semibold)).tracking(-0.2)
                        }.foregroundStyle(Color(0x082120))
                            .frame(width: 246, height: 59)
                            .background(LinearGradient(colors: [Color(0xB6F1EE), .aqua], startPoint: .top, endPoint: .bottom), in: Capsule())
                            .overlay(Capsule().strokeBorder(.white.opacity(0.28), lineWidth: 1))
                            .shadow(color: Color.aqua.opacity(hovered ? 0.35 : 0.14), radius: hovered ? 25 : 16, y: 3)
                            .contentShape(Capsule())
                    }.buttonStyle(.plain)
                        .scaleEffect(hovered ? 1.025 : 1)
                        .animation(.easeOut(duration: 0.18), value: hovered)
                        .onHover { hovered = $0 }.help("Начать анализ (⌘R)")
                        .position(x: geo.size.width / 2, y: h * 0.56)
                    if !drive.isFolder {
                        HStack(spacing: 6) {
                            Toggle("Замер скорости", isOn: $model.checkSpeed)
                                .toggleStyle(.switch).controlSize(.mini)
                                .font(.system(size: 12.5, weight: .medium)).foregroundStyle(Color.ink)
                            ToolButton(symbol: "info.circle", hint: "Как измеряется скорость диска") { model.sheet = .speed }
                        }.position(x: geo.size.width / 2, y: h * 0.56 + 58)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 19))
            .padding(.bottom, 14)
            CapacitySummary(drive: drive)
        }
    }
}

private struct CapacitySummary: View {
    let drive: Target
    private var low: Bool { drive.path == "/" && drive.free < drive.reserve }
    private var title: String {
        if drive.path == "/" { return "Запас для macOS" }
        return drive.isFolder ? "Место на диске с папкой" : "Место на диске"
    }
    private var guidance: String {
        if drive.total == 0 { return "Размер этого тома недоступен. Можно проверить файлы и папки." }
        if drive.path == "/" {
            let reserve = human(drive.reserve)
            return "Для обновлений и временных файлов рекомендуем оставлять свободными около " + reserve + "."
        }
        if drive.isFolder { return "Сканирование охватит только выбранную папку." }
        return "Проверка охватит этот том. Другие подключённые диски сканируются отдельно."
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 8) {
                Image(systemName: low ? "exclamationmark.triangle.fill" : "internaldrive")
                    .foregroundStyle(low ? Color.apricot : Color.aqua)
                Text(title).font(.system(size: 15, weight: .semibold))
                Spacer()
                if drive.path == "/" && drive.total > 0 {
                    Text(low ? "До цели ещё " + human(drive.reserve - drive.free) : "Места достаточно")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(low ? Color.apricot : Color.aqua)
                } else if drive.total > 0 {
                    Text(human(drive.free) + " свободно").font(.system(size: 12, weight: .medium)).foregroundStyle(Color.aqua)
                }
            }
            if drive.total > 0 {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color(0x314344))
                        Capsule().fill(LinearGradient(colors: [Color(0x438F91), low ? .apricot : .aqua],
                                                      startPoint: .leading, endPoint: .trailing))
                            .frame(width: geo.size.width * drive.ratio)
                        if drive.path == "/" {
                            Capsule().fill(Color.ink).frame(width: 2, height: 13)
                                .offset(x: max(0, geo.size.width * (1 - Double(drive.reserve) / Double(drive.total)) - 1))
                                .help("Рекомендуемый запас " + human(drive.reserve))
                        }
                    }.frame(height: 7)
                }.frame(height: 7)
            }
            Text(guidance).font(.system(size: 13)).foregroundStyle(Color.dim).lineLimit(2).fixedSize(horizontal: false, vertical: true)
        }.padding(.horizontal, 22).padding(.vertical, 19)
            .background(Color.tile, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.line, lineWidth: 0.8))
    }
}

/// A curved atmospheric limb. The radial stops track the horizon when resizing.
private struct Horizon: View {
    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            let bounds = CGRect(origin: .zero, size: size)
            let radius = max(w * 0.91, w * w / max(1, h * 1.38))
            let planet = CGPoint(x: w * 0.5, y: h * 0.835 + radius)
            let frame = CGRect(x: planet.x - radius, y: planet.y - radius, width: radius * 2, height: radius * 2)
            let edge = Path(ellipseIn: frame)
            let rect = Path(bounds)
            let glow = CGPoint(x: w * 0.5, y: h * 0.84)
            context.fill(rect, with: .linearGradient(Gradient(colors: [.canvas, Color(0x091212), Color(0x0C1D1C)]),
                                                       startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
            context.fill(rect, with: .radialGradient(Gradient(colors: [Color(0x358A88).opacity(0.35), .clear]),
                                                      center: glow, startRadius: 0, endRadius: h * 0.72))
            var seed: UInt64 = 19770905
            func random() -> Double {
                seed = seed &* 6364136223846793005 &+ 1
                return Double(seed >> 40) / 16777216.0
            }
            for _ in 0..<560 {
                let x = w * random(), y = h * random()
                let p = pow(random(), 3)
                let a = 0.4 + p * 1.35
                let emphasis = min(1.0, abs(x / w - 0.5) * 3.8 + 0.08)
                let alpha = (0.10 + random() * 0.6) * emphasis
                let dot = Path(ellipseIn: CGRect(x: x, y: y, width: a, height: a))
                context.fill(dot, with: .color(Color.ink.opacity(alpha)))
            }
            let atmosphere = Gradient(stops: [
                .init(color: Color(0xCFFFF6).opacity(0.92), location: 0),
                .init(color: Color(0x77E9E0).opacity(0.59), location: 0.022),
                .init(color: Color(0x4DCAC8).opacity(0.24), location: 0.12),
                .init(color: Color(0x278D8B).opacity(0.105), location: 0.36),
                .init(color: .clear, location: 1)
            ])
            context.fill(rect, with: .radialGradient(atmosphere, center: planet, startRadius: radius, endRadius: radius + h * 0.35))
            let ocean = Gradient(stops: [
                .init(color: Color(0x091212), location: 0), .init(color: Color(0x102425), location: 0.66),
                .init(color: Color(0x1B4242), location: 0.91), .init(color: Color(0x518C88), location: 1)
            ])
            context.fill(edge, with: .radialGradient(ocean, center: planet, startRadius: max(1, radius - h * 0.145), endRadius: radius))
            context.stroke(edge, with: .color(Color(0xC5FFF8)), lineWidth: 0.85)
            context.fill(rect, with: .linearGradient(Gradient(colors: [.canvas, .clear, .clear, .clear, .canvas]),
                                                     startPoint: .zero, endPoint: CGPoint(x: w, y: 0)))
            context.fill(rect, with: .linearGradient(Gradient(colors: [.clear, .canvas]),
                                                     startPoint: CGPoint(x: 0, y: h * 0.86), endPoint: CGPoint(x: 0, y: h)))
        }
    }
}

private struct Constellation: View {
    @EnvironmentObject var model: JSpaceModel
    @State private var trace = false
    var body: some View {
        Button { model.sheet = .cosmos } label: {
            Canvas { context,size in
                let stars = [CGPoint(x: 6,y: 11), CGPoint(x: 28,y: 12), CGPoint(x: 46,y: 23),
                             CGPoint(x: 68,y: 27), CGPoint(x: 79,y: 53), CGPoint(x: 115,y: 48), CGPoint(x: 126,y: 21)]
                var line = Path()
                line.addLines(stars + [stars[3]])
                context.stroke(line, with: .color(Color.aqua.opacity(trace ? 0.62 : 0.11)), lineWidth: 0.65)
                for (i,p) in stars.enumerated() {
                    let r: CGFloat = (i == 1 || i == 6) ? 1.42 : 1.04
                    context.fill(Path(ellipseIn: CGRect(x: p.x-6, y: p.y-6, width: 12, height: 12)),
                                 with: .radialGradient(Gradient(colors: [Color.aqua.opacity(trace ? 0.65 : 0.23), .clear]), center: p, startRadius: 0, endRadius: 6))
                    context.fill(Path(ellipseIn: CGRect(x: p.x-r, y: p.y-r, width: r*2, height: r*2)),
                                 with: .color(Color.ink.opacity(trace ? 1 : 0.77)))
                }
            }.contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { trace = $0 }.accessibilityLabel("Большая Медведица")
    }
}
