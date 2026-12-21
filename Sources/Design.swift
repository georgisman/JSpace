import SwiftUI
import AppKit

extension Color {
    init(_ hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
    static func pair(_ dark: UInt32, _ light: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.darkAqua,.aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat((hex >> 16) & 255)/255, green: CGFloat((hex >> 8) & 255)/255, blue: CGFloat(hex & 255)/255, alpha: 1)
        })
    }
    static let canvas = pair(0x101216,0xF7F8FA)
    static let rail = pair(0x151B24,0xEAF0F5)
    static let tile = pair(0x181F2A,0xFFFFFF)
    static let secondaryTile = pair(0x202A37,0xFFFFFF)
    static let hoverFill = pair(0x292E36,0xE2E7EB)
    static let track = pair(0x353A42,0xDCE1E7)
    static let ink = pair(0xF6F7FA,0x161D26)
    static let dim = pair(0xA3AAB6,0x586472)
    static let quiet = pair(0x919AA7,0x636F7C)
    static let line = pair(0xDEE7FF,0x152635).opacity(0.10)
    static let aqua = pair(0x8DE6E5,0x11777F)
    static let accentFill = pair(0x8BDBDB,0x83D6D7)
    static let lagoon = pair(0x77D8D4,0x58B7BC)
    static let seafoam = pair(0xA19BFA,0x777FCF)
    static let apricot = pair(0xEDB585,0xAE5B1D)
    static let mint = pair(0x82D8B2,0x187350)
    static let selection = pair(0x1E3944,0xCDE9EF)
    static let activeTile = pair(0x212D39,0xFFFFFF)
    static let segment = pair(0x101216,0xE0E5EA)
    static let thumb = pair(0x363B44,0xFFFFFF)
}

extension FileKind {
    var title: String {
        switch self {
        case .photo: return tr("Фото и RAW", "Photos & RAW")
        case .video: return tr("Видео", "Video")
        case .audio: return tr("Аудио", "Audio")
        case .documents: return tr("Документы", "Documents")
        case .apps: return tr("Приложения", "Apps")
        case .archives: return tr("Архивы и образы", "Archives & images")
        case .other: return tr("Остальное", "Other")
        }
    }
    var tint: Color {
        switch self {
        case .photo: return .lagoon
        case .video: return .seafoam
        case .audio: return .mint
        case .documents: return .pair(0xA6C4EE,0x739ED3)
        case .apps: return Color.pair(0xEDB585,0xD99358)
        case .archives: return Color.pair(0xC49DDD,0xB48AD0)
        case .other: return Color.pair(0x768699,0x94A0AC)
        }
    }
    var icon: String {
        switch self {
        case .photo: return "photo"
        case .video: return "film"
        case .audio: return "waveform"
        case .documents: return "doc.text.fill"
        case .apps: return "app.dashed"
        case .archives: return "doc.zipper"
        case .other: return "doc.fill"
        }
    }
}

struct Press: ButtonStyle {
    var primary = false
    var small = false
    func makeBody(configuration: Configuration) -> some View {
        PressBody(configuration: configuration, primary: primary, small: small)
    }
    struct PressBody: View {
        let configuration: ButtonStyle.Configuration
        var primary: Bool
        var small: Bool
        @State var hover = false
        @Environment(\.isEnabled) var enabled
        var body: some View {
            configuration.label
                .font(.system(size: small ? 12 : 13, weight: .semibold))
                .foregroundStyle(primary ? Color(0x082120) : .ink)
                .padding(.horizontal, small ? 11 : 15)
                .frame(height: small ? 29 : 38)
                .background(primary ? Color.accentFill : .secondaryTile, in: RoundedRectangle(cornerRadius: 11))
                .overlay(RoundedRectangle(cornerRadius: 11).stroke(Color.line))
                .brightness(hover && enabled ? 0.05 : 0)
                .opacity(!enabled ? 0.4 : configuration.isPressed ? 0.7 : 1)
                .contentShape(Rectangle()).onHover { hover = $0 }
        }
    }
}

struct ToolButton: View {
    let symbol: String
    let hint: String
    var color: Color = .dim
    var action: () -> Void
    @State private var hovered = false
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 14, weight: .medium))
                .foregroundStyle(hovered ? Color.ink : color).frame(width: 29, height: 29)
                .background(hovered ? Color.hoverFill : .clear, in: RoundedRectangle(cornerRadius: 7))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { hovered = $0 }.help(hint).accessibilityLabel(hint)
    }
}

struct Card<Content: View>: View {
    var padding: CGFloat = 18
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content() }
            .padding(padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(LinearGradient(colors:[Color.secondaryTile.opacity(0.72), Color.tile], startPoint:.topLeading, endPoint:.bottomTrailing), in: RoundedRectangle(cornerRadius: 17, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).stroke(Color.line, lineWidth: 0.8))
    }
}

struct LabelDot: View {
    let color: Color
    var body: some View { Circle().fill(color).frame(width: 8, height: 8) }
}

struct SmallTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text.uppercased()).font(.system(size: 10.5, weight: .semibold)).tracking(1.05).foregroundStyle(Color.quiet)
    }
}

struct FillBar: View {
    let ratio: Double
    var tint: Color = .aqua
    var height: CGFloat = 5
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.track)
                Capsule().fill(tint).frame(width: min(1, max(ratio, 0)) * geo.size.width)
            }
        }.frame(height: height)
    }
}

struct Intro: View {
    let title: String
    let description: String
    let icon: String
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 29, weight: .regular)).foregroundStyle(Color.aqua)
                .padding(.bottom, 6)
            Text(title).font(.system(size: 18, weight: .semibold))
            Text(description).font(.system(size: 13)).foregroundStyle(Color.dim)
                .multilineTextAlignment(.center).lineSpacing(3).frame(maxWidth: 410)
        }.frame(maxWidth: .infinity)
    }
}

struct FinderButton: View {
    @EnvironmentObject var model: JSpaceModel
    let path: String
    var body: some View {
        ToolButton(symbol: "arrow.up.forward.square", hint: tr("Показать в Finder", "Show in Finder"), color: .aqua) { model.reveal(path) }
    }
}

struct EntryMenu: View {
    let item: DiskEntry
    @EnvironmentObject var model: JSpaceModel
    var body: some View {
        if item.isDirectory {
            Button(tr("Открыть в JSpace", "Open in JSpace")) { model.openFolder(item.path) }
        } else if model.tab != .folders {
            Button(tr("К папке в JSpace", "Go to parent folder")) { model.openFolder(item.parent) }
        }
        Button(tr("Показать в Finder", "Show in Finder")) { model.reveal(item.path) }
        Button(tr("Скопировать путь", "Copy path")) { model.copy(item.path) }
    }
}

struct SwitchStrip<Key: Hashable, Content: View>: View {
    let choices: [Key]
    @Binding var choice: Key
    var stretch = false
    @ViewBuilder let item: (Key) -> Content
    var body: some View {
        HStack(spacing: 1) {
            ForEach(choices, id: \.self) { value in
                Button { choice = value } label: {
                    item(value).font(.system(size: 12, weight: .medium))
                        .foregroundStyle(choice == value ? Color.ink : .dim)
                        .padding(.horizontal, 10).frame(maxWidth: stretch ? .infinity : nil)
                        .frame(height: stretch ? 28 : 26)
                        .background(value == choice ? Color.thumb : .clear, in: RoundedRectangle(cornerRadius: 7))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }.padding(3).background(Color.segment, in: RoundedRectangle(cornerRadius: 10))
    }
}

extension PathGuide {
    var color: Color {
        switch self {
        case .system: return .pair(0xFFA38F, 0xAD392F)
        case .personal, .library: return .apricot
        case .cache, .program: return .aqua
        case .ordinary: return .dim
        }
    }
}

struct GuideMark: View {
    let guide: PathGuide
    var body: some View {
        if guide != .ordinary {
            Image(systemName: guide.symbol).font(.system(size: 12, weight: .medium))
                .foregroundStyle(guide.color).help(guide.hint).accessibilityLabel(guide.hint)
        }
    }
}
