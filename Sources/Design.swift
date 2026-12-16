import SwiftUI
import AppKit

extension Color {
    init(_ hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
    static let canvas = Color(0x0C1313)
    static let rail = Color(0x111B1C)
    static let tile = Color(0x162122)
    static let secondaryTile = Color(0x1F3030)
    static let ink = Color(0xEFF8F5)
    static let dim = Color(0xA6BDB9)
    static let quiet = Color(0x89A5A2)
    static let line = Color.white.opacity(0.083)
    static let aqua = Color(0x85CED1)
    static let lagoon = Color(0x56D1C1)
    static let seafoam = Color(0xA9E9DE)
    static let apricot = Color(0xEFB989)
    static let mint = Color(0xBAD58F)
}

extension FileKind {
    var title: String {
        switch self {
        case .photo: return "Фото и RAW"
        case .video: return "Видео"
        case .audio: return "Аудио"
        case .documents: return "Документы"
        case .apps: return "Приложения"
        case .archives: return "Архивы и образы"
        case .other: return "Остальное"
        }
    }
    var tint: Color {
        switch self {
        case .photo: return .lagoon
        case .video: return .seafoam
        case .audio: return .mint
        case .documents: return .apricot
        case .apps: return Color(0x43A3AC)
        case .archives: return Color(0xDB938D)
        case .other: return Color(0x7B9595)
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
                .frame(height: small ? 29 : 36)
                .background(primary ? Color.aqua : .secondaryTile, in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(.white.opacity(primary ? 0.1 : 0.065)))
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
                .foregroundStyle(hovered ? .white : color).frame(width: 29, height: 29)
                .background(hovered ? Color.white.opacity(0.095) : .clear, in: RoundedRectangle(cornerRadius: 7))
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
            .background(Color.tile, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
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
                Capsule().fill(.white.opacity(0.09))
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
        ToolButton(symbol: "arrow.up.forward.square", hint: "Показать в Finder", color: .aqua) { model.reveal(path) }
    }
}

struct EntryMenu: View {
    let item: DiskEntry
    @EnvironmentObject var model: JSpaceModel
    var body: some View {
        if item.isDirectory {
            Button("Открыть в JSpace") { model.openFolder(item.path) }
        } else if model.tab != .folders {
            Button("К папке в JSpace") { model.openFolder(item.parent) }
        }
        Button("Показать в Finder") { model.reveal(item.path) }
        Button("Скопировать путь") { model.copy(item.path) }
    }
}
