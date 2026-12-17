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
        VStack(spacing: 0) {
            GeometryReader { geo in
                let h = geo.size.height
                let compact = h < 515
                ZStack {
                    if let image {
                        Image(nsImage: image).resizable().interpolation(.high)
                            .frame(width: geo.size.width, height: h)
                            .accessibilityHidden(true)
                    }
                    VStack(spacing: 0) {
                        Text(drive.isFolder ? tr("Свободно на диске с папкой","Free on this folder’s drive") : tr("Свободно на диске","Available space"))
                            .font(.system(size: 17,weight: .medium)).foregroundStyle(Color.ink.opacity(0.82))
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(known ? free[0] : "—").font(.system(size: compact ? 76 : 92,weight:.semibold)).tracking(-3)
                            if known { Text(free.last ?? "").font(.system(size: compact ? 47 : 57,weight:.medium)).tracking(-1.5) }
                        }.lineLimit(1).minimumScaleFactor(0.7)
                        Text(known ? human(drive.used,compact:true) + tr(" занято из "," used of ") + human(drive.total,compact:true) : tr("Ёмкость недоступна","Capacity unavailable"))
                            .foregroundStyle(Color.dim).font(.system(size:15))
                        Button { model.startScan(.overview) } label: {
                            HStack(spacing: 11) {
                                Image(systemName: "viewfinder").font(.system(size: 19, weight: .medium))
                                Text(tr("Сканировать","Scan")).font(.system(size: 19,weight: .semibold)).tracking(-0.4)
                            }.foregroundStyle(Color(0x10292F)).frame(width: 244, height: compact ? 52 : 58)
                                .background(LinearGradient(colors: [Color(0xA4E7E5), Color(0x78D1D5)],startPoint:.topLeading,endPoint:.bottomTrailing),
                                            in: RoundedRectangle(cornerRadius: 19,style:.continuous))
                                .shadow(color: Color.lagoon.opacity(hovered ? 0.26 : 0.12), radius: 21, y: 7)
                                .scaleEffect(hovered ? 1.02 : 1)
                                .animation(.easeOut(duration: 0.16),value:hovered)
                        }.buttonStyle(.plain).onHover { hovered = $0 }
                            .keyboardShortcut(.return, modifiers: []).padding(.top, compact ? 22 : 32)
                        if !drive.isFolder {
                            HStack(spacing: 8) {
                                Toggle(tr("Замер скорости","Speed test"), isOn:$model.checkSpeed)
                                    .toggleStyle(.switch).controlSize(.small).labelsHidden()
                                Button(tr("Замер скорости","Speed test")) { model.checkSpeed.toggle() }
                                    .buttonStyle(.plain).font(.system(size: 13,weight:.medium)).foregroundStyle(Color.ink.opacity(0.86))
                            }.padding(.top, compact ? 14 : 19)
                            .help(tr("Запись и чтение временного файла на 64 МиБ","Write and read a temporary 64 MiB file"))
                        }
                    }.position(x:geo.size.width/2,y:h * 0.39)
                    Button { model.sheet = .cosmos } label: {
                        Color.clear.frame(width: geo.size.width*0.17, height:h*0.16).contentShape(Rectangle())
                    }.buttonStyle(.plain).position(x:geo.size.width*0.85,y:h*0.26)
                        .accessibilityLabel(tr("Большая Медведица","Ursa Major"))
                }
            }.padding(.horizontal,-30)
            if drive.isFolder {
                Label(tr("Сканируется только выбранная папка. Замер скорости доступен при проверке диска целиком.","Only the selected folder is scanned. Speed tests are available for entire drives."),
                      systemImage:"folder").font(.system(size:13)).foregroundStyle(Color.dim).padding(20)
            } else if known {
                ReservePanel(drive: drive).padding(.top, 6)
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
