import SwiftUI
import AppKit

struct LaunchPanel: View {
    @EnvironmentObject var model: JSpaceModel
    @Environment(\.colorScheme) var scheme
    @State private var hovered = false
    let drive: Target

    private var known: Bool { drive.total > 0 }
    private var free: [String] { human(drive.free, compact: true).components(separatedBy: " ") }
    private var image: NSImage? {
        let name = scheme == .dark ? "horizon-dark" : "horizon-light"
        return Bundle.main.url(forResource: name, withExtension: "jpg").flatMap(NSImage.init(contentsOf:))
    }

    var body: some View {
        VStack(spacing: 16) {
            GeometryReader { geo in
                let h = geo.size.height
                let compact = h < 485 || geo.size.width < 850
                let diameter = min(h * 0.62, geo.size.width * 0.34, 340)
                ZStack {
                    if let image {
                        Image(nsImage: image).resizable().interpolation(.high)
                            .frame(width: geo.size.width, height: h).accessibilityHidden(true)
                    }
                    LinearGradient(colors: [Color.canvas.opacity(0.52), .clear], startPoint: .topLeading, endPoint: .bottomTrailing)
                    HStack(spacing: 22) {
                        VStack(alignment: .leading, spacing: 0) {
                            HStack(spacing: 8) {
                                Circle().fill(drive.free >= drive.reserve ? Color.mint : Color.apricot)
                                    .frame(width: 7, height: 7).shadow(color: Color.mint.opacity(0.5), radius: 5)
                                Text(drive.isFolder ? tr("Свободно на диске с папкой","Free on this folder’s drive") : tr("Свободно на диске","Available space"))
                                    .font(.system(size: 16, weight: .medium)).foregroundStyle(Color.ink.opacity(0.88))
                            }
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                Text(known ? free[0] : "—").font(.system(size: compact ? 75 : 98, weight: .semibold, design: .rounded)).tracking(-3)
                                if known {
                                    Text(free.last ?? "").font(.system(size: compact ? 38 : 50,weight:.medium,design:.rounded))
                                        .foregroundStyle(Color.aqua)
                                }
                            }.lineLimit(1).minimumScaleFactor(0.7).padding(.bottom, 2)
                            Text(known ? human(drive.used,compact:true) + tr(" занято из "," used of ") + human(drive.total,compact:true) : tr("Ёмкость недоступна","Capacity unavailable"))
                                .foregroundStyle(Color.dim).font(.system(size: 15, weight: .medium))
                            Button { model.startScan(.overview) } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "viewfinder").font(.system(size: 19, weight: .medium))
                                    Text(tr("Сканировать","Scan")).lineLimit(1).minimumScaleFactor(0.9).font(.system(size: 17, weight: .semibold))
                                    Spacer(minLength: 10)
                                    Image(systemName: "return").font(.system(size: 13, weight: .semibold)).opacity(0.68)
                                }.foregroundStyle(Color(0x09272C)).padding(.horizontal, 21).frame(width: 252, height: compact ? 50 : 56)
                                    .background(LinearGradient(colors: [Color(0xB0F6E1), Color(0x76D6EC)], startPoint:.leading,endPoint:.trailing),
                                                in: RoundedRectangle(cornerRadius: 16,style:.continuous))
                                    .shadow(color: Color.lagoon.opacity(hovered ? 0.32 : 0.14), radius: 18, y: 7)
                                    .scaleEffect(hovered ? 1.02 : 1)
                                    .animation(.easeOut(duration: 0.16),value:hovered)
                            }.buttonStyle(.plain).onHover { hovered = $0 }
                                .keyboardShortcut(.return, modifiers: []).padding(.top, compact ? 23 : 32)
                            if !drive.isFolder {
                                HStack(spacing: 8) {
                                    Toggle(tr("Замер скорости","Speed test"), isOn:$model.checkSpeed)
                                        .toggleStyle(.switch).controlSize(.small).labelsHidden()
                                    Button(tr("Замер скорости","Speed test")) { model.checkSpeed.toggle() }
                                        .buttonStyle(.plain).font(.system(size: 13,weight:.medium))
                                    ToolButton(symbol:"info.circle",hint:tr("О замере скорости","About the speed test")) { model.sheet = .speed }
                                }.padding(.top, 12)
                                .help(tr("Запись и чтение временного файла на 64 МиБ","Write and read a temporary 64 MiB file"))
                            }
                        }
                        Spacer(minLength: 0)
                        if known {
                            Button { model.sheet = .cosmos } label: {
                                CapacityDial(drive: drive).frame(width: diameter, height: diameter)
                            }.buttonStyle(.plain).help(tr("Сколько ещё снимков RAW поместится?","How many more RAW photos fit?"))
                        }
                    }.padding(.horizontal, compact ? 42 : 62).offset(y: -h * 0.105)
                }.frame(width: geo.size.width, height: h)
                    .clipShape(RoundedRectangle(cornerRadius: 25, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 25, style: .continuous).strokeBorder(Color.line))
            }
            if drive.isFolder {
                Label(tr("Сканируется только выбранная папка. Замер скорости доступен при проверке диска целиком.","Only the selected folder is scanned. Speed tests are available for entire drives."),
                      systemImage:"folder").font(.system(size:13)).foregroundStyle(Color.dim).padding(20)
            } else if known {
                ReservePanel(drive: drive)
            }
        }
    }
}

private struct CapacityDial: View {
    let drive: Target
    private var ratio: Double { drive.ratio }
    private var accent: Color { drive.free < drive.reserve ? .apricot : .aqua }
    var body: some View {
        GeometryReader { geo in
            let d = geo.size.width
            let width = d * 0.044
            ZStack {
                Circle().fill(RadialGradient(colors: [Color.canvas.opacity(0.97),Color.tile.opacity(0.77)],center:.center,startRadius:0,endRadius:d/2))
                Circle().strokeBorder(Color.line)
                Canvas { ctx, size in
                    let r = size.width/2
                    for i in 0..<100 {
                        let angle = Double(i) * .pi / 50 - .pi/2
                        var path = Path()
                        let outer = r - 6, inner = outer - (i % 5 == 0 ? 11 : 5)
                        path.move(to:.init(x:r+inner*cos(angle), y:r+inner*sin(angle)))
                        path.addLine(to:.init(x:r+outer*cos(angle), y:r+outer*sin(angle)))
                        ctx.stroke(path, with:.color(Double(i)/100 < ratio ? accent.opacity(0.75) : Color.dim.opacity(0.32)), lineWidth: 1.2)
                    }
                }
                Circle().stroke(Color.track.opacity(0.66),lineWidth:width).padding(d * 0.11)
                Circle().trim(from: 0, to: ratio)
                    .stroke(AngularGradient(colors: [Color.seafoam, Color.lagoon, accent, Color.seafoam],center:.center),
                            style: StrokeStyle(lineWidth:width,lineCap:.round))
                    .rotationEffect(.degrees(-90)).padding(d * 0.11)
                Circle().fill(Color.ink).frame(width:width * 0.67,height:width * 0.67)
                    .shadow(color:accent,radius:5).offset(y: -d * 0.39).rotationEffect(.degrees(ratio * 360))
                VStack(spacing: 6) {
                    Image(systemName:drive.icon).font(.system(size:d * 0.079)).foregroundStyle(accent)
                    Text(ratio.formatted(.percent.precision(.fractionLength(0))))
                        .font(.system(size:d * 0.163, weight:.semibold, design:.rounded)).tracking(-1.5)
                    SmallTitle(tr("Занято","Used"))
                }
            }
        }
    }
}


private struct ReservePanel: View {
    let drive: Target
    private var system: Bool { drive.path == "/" }
    private var enough: Bool { drive.free >= drive.reserve }
    private var note: String {
        if system {
            return tr("Для обновлений и временных файлов macOS рекомендуем оставлять свободными около ",
                      "For macOS updates and temporary files, aim to keep about ") + human(drive.reserve,compact:true) + tr(".", " free.")
        }
        return tr("Место на томе по данным macOS. Каждый подключённый диск сканируется отдельно.",
                  "Space reported by macOS. Each connected drive is scanned separately.")
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(system ? tr("Запас для macOS","Space for macOS") : tr("Заполнение диска","Drive usage")).font(.system(size:16,weight:.semibold))
                Spacer()
                if system {
                    HStack(spacing: 7) {
                        Circle().frame(width:6,height:6)
                        Text(enough ? tr("Места достаточно","Enough space") : tr("Освободи ещё ","Free up ") + human(drive.reserve - drive.free,compact:true))
                    }.foregroundStyle(enough ? Color.mint : Color.apricot)
                } else {
                    Text(human(drive.free,compact:true) + tr(" свободно"," free")).foregroundStyle(Color.dim)
                }
            }
            GeometryReader { geo in
                ZStack(alignment:.leading) {
                    FillBar(ratio: drive.ratio,tint: system && !enough ? .apricot : .lagoon,height:8)
                    if system {
                        let proportion = 1 - min(1,Double(drive.reserve)/Double(max(drive.total,1)))
                        Capsule().fill(Color.ink).frame(width:2,height:16)
                            .background(Capsule().fill(Color.tile).padding(-2))
                            .offset(x: proportion * geo.size.width)
                    }
                }
            }.frame(height:system ? 16 : 8)
            Text(note).foregroundStyle(Color.dim).fixedSize(horizontal:false,vertical:true)
        }.font(.system(size:13)).padding(.horizontal,24).padding(.vertical,20)
            .background(Color.tile,in:RoundedRectangle(cornerRadius:18))
            .overlay(RoundedRectangle(cornerRadius:18).stroke(Color.line))
    }
}

struct ScanStatus: View {
    @EnvironmentObject var model: JSpaceModel
    var still: Double? = nil
    private var label: String {
        if model.cancelling { return tr("Остановка…","Stopping…") }
        return model.measuring ? tr("Замер скорости","Speed test") : tr("Сканирование","Scanning")
    }
    private func speed(_ value: Double?) -> String {
        guard let value else { return model.measuring ? "…" : "—" }
        return (value < 1 ? "< 1" : grouped(Int(value.rounded()))) + tr(" МБ/с"," MB/s")
    }
    var body: some View {
        VStack(spacing:0) {
            NebulaView(still: still).padding(.horizontal,-30).padding(.top,-24)
            Text(label).font(.system(size:24,weight:.semibold)).tracking(-0.5).padding(.top,4)
            Text(model.measuring ? tr("Последовательная запись и чтение 64 МиБ","Sequential write and read · 64 MiB") : model.progress.path)
                .foregroundStyle(Color.dim).font(.system(size:12.5,design:.monospaced))
                .lineLimit(1).truncationMode(.middle).padding(.top,8).frame(maxWidth:760)
            HStack(spacing:0) {
                metric(tr("Файлов","Files"), grouped(model.progress.files))
                Divider().frame(height:43)
                metric(tr("Найдено","Found"), human(model.progress.bytes,compact:true))
                Divider().frame(height:43)
                TimelineView(.periodic(from: model.start, by: 1)) { context in
                    metric(tr("Прошло","Elapsed"), prettyTime(max(0, context.date.timeIntervalSince(model.start))))
                }
                if model.measuring || model.liveSpeed != nil {
                    Divider().frame(height:43)
                    metric(tr("Чтение","Read"),speed(model.liveSpeed?.readMBps),"arrow.down")
                    Divider().frame(height:43)
                    metric(tr("Запись","Write"),speed(model.liveSpeed?.writeMBps),"arrow.up")
                }
            }.padding(.vertical,19).background(Color.tile,in:RoundedRectangle(cornerRadius:18))
                .overlay(RoundedRectangle(cornerRadius:18).stroke(Color.line)).padding(.top,24)
                .help(model.liveSpeed?.localizedNote ?? "")
            if let note = model.liveSpeed?.localizedNote {
                Text(note).foregroundStyle(Color.dim).font(.caption).padding(.top,6)
            }
        }.frame(maxWidth:.infinity)
    }
    private func metric(_ key:String, _ value:String, _ icon:String? = nil) -> some View {
        let parts = value.split(separator:" ",maxSplits:1)
        return VStack(spacing:7) {
            HStack(spacing:4) {
                if let icon { Image(systemName:icon).foregroundStyle(Color.aqua) }
                Text(key).foregroundStyle(Color.dim)
            }.font(.system(size:13,weight:.medium))
            HStack(alignment:.firstTextBaseline,spacing:4) {
                Text(String(parts.first ?? "")).font(.system(size:24,weight:.semibold))
                if parts.count > 1 { Text(String(parts[1])).font(.system(size:17,weight:.medium)) }
            }.monospacedDigit().lineLimit(1).minimumScaleFactor(0.72)
        }.frame(maxWidth:.infinity)
    }
}
