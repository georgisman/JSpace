import SwiftUI
import AppKit

extension AppTheme {
    var scheme: ColorScheme? {
        switch self {
        case .automatic: return nil
        case .dark: return .dark
        case .light: return .light
        }
    }
}

struct RootView: View {
    @EnvironmentObject var model: JSpaceModel
    @EnvironmentObject var updates: UpdateChecker
    @State private var dismissedVersion: String?
    var body: some View {
        HStack(spacing: 0) {
            Sidebar().frame(width: 243).background(
                LinearGradient(colors: [Color.aqua.opacity(0.055), Color.clear, Color.seafoam.opacity(0.05)],
                               startPoint: .topLeading, endPoint: .bottomTrailing).background(Color.rail))
            Rectangle().fill(Color.line).frame(width: 1)
            VStack(alignment: .leading, spacing: 0) {
                if let target = model.selected {
                    Header(drive: target).frame(height: 102)
                    if model.running {
                        ScanStatus().frame(maxHeight: .infinity)
                    } else if let snap = model.snapshot, !model.showStart {
                        if model.tab == .overview {
                            Dashboard(snap: snap)
                        } else {
                            BrowserView().frame(maxHeight: .infinity)
                        }
                    } else {
                        LaunchPanel(drive: target).frame(maxHeight: .infinity)
                    }
                } else {
                    Intro(title: tr("Выбери папку","Choose a folder"), description: tr("Не найдено доступных дисков.","No available disks."), icon: "folder")
                }
            }.padding(.horizontal, 30).padding(.bottom, 25).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .id(model.language)
        .background(Color.canvas).foregroundStyle(Color.ink)
        .ignoresSafeArea(.container, edges: .top)
        .task(id: model.selectedPath + (model.selected?.volumeID ?? "")) { await model.refreshDiskInfo() }
        .overlay(alignment: .bottom) {
            if let message = model.notice {
                Text(message).font(.system(size: 13, weight: .medium)).padding(.horizontal, 18).padding(.vertical, 11)
                    .background(.regularMaterial, in: Capsule()).shadow(radius: 12).padding(.bottom, 42).allowsHitTesting(false)
            } else if let version = updates.available, version != dismissedVersion, !model.running {
                HStack(spacing: 12) {
                    Button(tr("Доступна JSpace ","JSpace update available · ") + version) { updates.openRelease() }
                        .buttonStyle(.plain).foregroundStyle(Color.aqua)
                    ToolButton(symbol:"xmark",hint:tr("Скрыть","Dismiss")) { dismissedVersion = version }
                }.padding(.horizontal, 16).padding(.vertical, 6)
                    .background(.regularMaterial, in: Capsule()).shadow(radius: 6).padding(.bottom, 48)
            }
        }
        .sheet(item: $model.sheet) { sheet in
            SheetContent(sheet: sheet)
                .environmentObject(model).environmentObject(updates)
                .environment(\.locale, model.language.locale)
                .preferredColorScheme(model.theme.scheme).tint(.aqua)
        }
        .alert("JSpace", isPresented: Binding(get: { model.message != nil }, set: { if !$0 { model.message = nil } })) {
            Button(tr("Закрыть", "Close"), role: .cancel) { model.message = nil }
        } message: { Text(model.message ?? "") }
    }
}

struct Sidebar: View {
    @EnvironmentObject var model: JSpaceModel
    var results: Bool { model.snapshot != nil && !model.showStart && !model.running }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { model.sheet = .about } label: {
                HStack(spacing: 10) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().interpolation(.high).frame(width: 47, height: 47)
                    Text("JSpace").font(.system(size: 25, weight: .bold)).tracking(-0.75)
                    Text("BETA").font(.system(size: 10, weight: .semibold)).tracking(0.9)
                        .foregroundStyle(Color.aqua).padding(.vertical, 4).padding(.horizontal, 7)
                        .background(Color.selection, in: RoundedRectangle(cornerRadius: 6))
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).padding(.leading, 3).padding(.top, 42).padding(.bottom, 17)
            ScrollView {
                VStack(spacing: 3) {
                    NavItem(text: tr("Сканирование", "Scan"), symbol: "viewfinder", active: !results) {
                        if !model.running { model.showStart = true }
                    }
                    NavItem(text: Tab.overview.title, symbol: "square.grid.2x2", active: results && model.tab == .overview) { model.navigate(.overview) }
                    NavItem(text: tr("Файлы и папки","Files and folders"), symbol: "folder", active: results && [.folders,.largest].contains(model.tab)) { model.navigate(.folders) }
                    NavItem(text: Tab.caches.title, symbol: "square.3.layers.3d", active: results && model.tab == .caches) { model.navigate(.caches) }
                    NavItem(text: tr("Удаление программ","Uninstall apps"), symbol: "trash", active: model.sheet == .uninstall) { model.sheet = .uninstall }
                    NavItem(text: tr("История","History"), symbol: "clock.arrow.circlepath", active: model.sheet == .history) { model.sheet = .history }
                    HStack {
                        SmallTitle(tr("Диски","Drives"))
                        Spacer()
                        ToolButton(symbol: "arrow.clockwise", hint: tr("Обновить список дисков","Refresh drives")) { model.refreshTargets() }
                    }.padding(.leading, 13).padding(.trailing, 3).padding(.top, 17)
                    ForEach(model.drives) { target in TargetRow(target: target) }
                    ForEach(model.folders) { item in TargetRow(target: item) }
                    NavItem(text: tr("Выбрать папку","Choose folder"), symbol: "folder.badge.plus", shortcut: "⌘O") { model.chooseFolder() }
                        .padding(.top, 5)
                }
            }.scrollIndicators(.hidden).disabled(model.running)
            NavItem(text: tr("Подсказки","Controls and tips"), symbol: "questionmark.circle", shortcut: "⌘/") { model.sheet = .legend }
            NavItem(text: tr("Настройки","Settings"), symbol: "slider.horizontal.3", shortcut: "⌘ ,") { model.sheet = .settings }
                .padding(.bottom, 10)
            SwitchStrip(choices: AppTheme.allCases, choice: $model.theme, stretch: true) { theme in
                Image(systemName: theme.symbol).font(.system(size: 15)).help(theme.title).accessibilityLabel(theme.title)
            }.padding(.horizontal, 6)
            Button { model.sheet = .about } label: {
                Text("by Nesmeyanov").font(.system(size: 12,weight:.medium)).foregroundStyle(Color.quiet)
                    .frame(maxWidth: .infinity).contentShape(Rectangle())
            }.buttonStyle(.plain).padding(.top, 12).padding(.bottom, 14)
        }.padding(.horizontal, 15)
    }
}

private struct NavItem: View {
    let text: String
    let symbol: String
    var active = false
    var shortcut: String? = nil
    let action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Image(systemName: symbol).font(.system(size: 16, weight: .regular)).frame(width: 20)
                Text(text).font(.system(size: 14, weight: active ? .semibold : .medium)).lineLimit(1).minimumScaleFactor(0.86)
                Spacer(minLength: 0)
                if let shortcut { Text(shortcut).foregroundStyle(Color.quiet).font(.system(size: 12)) }
            }.padding(.horizontal, 13).frame(height: 37).contentShape(Rectangle())
                .background(active ? Color.selection : hover ? .hoverFill : .clear, in: RoundedRectangle(cornerRadius: 10))
                .foregroundStyle(active ? Color.aqua : Color.ink.opacity(0.86))
        }.buttonStyle(.plain).onHover { hover = $0 }
    }
}

private struct TargetRow: View {
    let target: Target
    @EnvironmentObject var model: JSpaceModel
    @State private var hovered = false
    var selected: Bool { model.selectedPath == target.path }
    var body: some View {
        HStack(spacing: 3) {
            Button { model.select(target.path) } label: {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 9) {
                        Image(systemName: target.isFolder ? "folder" : target.inside ? "internaldrive" : "externaldrive").font(.system(size: 15)).foregroundStyle(selected ? Color.aqua : .dim)
                        Text(target.name).font(.system(size: 14, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                        Spacer(minLength: 0)
                        if selected { Circle().fill(Color.lagoon).frame(width: 6,height: 6) }
                    }
                    if !target.isFolder && target.total > 0 {
                        FillBar(ratio: target.ratio, tint: target.ratio >= 0.92 ? .apricot : selected ? .lagoon : .quiet, height: 4)
                        Text(human(target.free, compact: true) + tr(" свободно из "," free of ") + human(target.total, compact: true))
                            .foregroundStyle(Color.dim).font(.system(size: 12)).lineLimit(1).minimumScaleFactor(0.83)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }.buttonStyle(.plain).help(target.path)
            if target.isFolder {
                ToolButton(symbol: "xmark", hint: tr("Убрать из списка","Remove from list")) { model.forget(target.path) }
            }
        }.padding(.horizontal, 13).padding(.vertical, target.isFolder ? 5 : 12)
        .background(selected ? Color.activeTile : hovered ? .hoverFill : .clear, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(selected ? Color.line : .clear, lineWidth: 0.8))
        .onHover { hovered = $0 }
    }
}

private struct Header: View {
    @EnvironmentObject var model: JSpaceModel
    let drive: Target
    var subtitle: String {
        if drive.isFolder { return (drive.path as NSString).abbreviatingWithTildeInPath }
        let label = model.diskInfo?.solidState == true ? (drive.inside ? tr("Встроенный SSD","Internal SSD") : tr("Внешний SSD","External SSD")) : drive.type
        return [label, drive.format, drive.total > 0 ? human(drive.total) : ""].filter { !$0.isEmpty }.joined(separator: "   ·   ")
    }
    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 9) {
                    Text(drive.name).font(.system(size: 29, weight: .semibold)).tracking(-0.8).lineLimit(1).truncationMode(.middle)
                    if !drive.isFolder {
                        ToolButton(symbol: "info.circle", hint: tr("Информация о диске","Disk information")) { model.sheet = .disk }
                    }
                }
                Text(subtitle).font(.system(size: 13)).foregroundStyle(Color.dim).lineLimit(1).truncationMode(.middle)
            }.help(drive.path)
            Spacer(minLength: 8)
            if !model.running {
                if let snap = model.snapshot, !model.showStart, snap.scan.skippedCount > 0 {
                    Button { model.sheet = .skips } label: {
                        Label(grouped(snap.scan.skippedCount),systemImage:"exclamationmark.triangle")
                            .font(.system(size: 12, weight: .medium)).foregroundStyle(Color.apricot)
                    }.buttonStyle(.plain).help(tr("Не удалось прочитать некоторые объекты","Some items could not be read"))
                }
                if model.snapshot != nil && !model.showStart {
                    Button { model.sheet = .insights } label: {
                        Label(tr("Анализ", "Insights"), systemImage: "cpu")
                    }.buttonStyle(Press()).help(tr("Локальный анализ", "On-device analysis"))
                }
                Button { model.reveal(model.tab == .folders && !model.showStart ? model.location : drive.path) } label: {
                    Label(tr("В Finder", "Show in Finder"), systemImage: "arrow.up.forward.square")
                }.buttonStyle(Press())
                if model.snapshot != nil && !model.showStart {
                    Button { model.startScan() } label: {
                        Label(tr("Сканировать снова", "Rescan"), systemImage: "arrow.clockwise")
                    }.buttonStyle(Press(primary: true))
                }
            } else {
                Button { model.stop() } label: {
                    Label(model.cancelling ? tr("Останавливаю…","Stopping…") : tr("Остановить","Stop"), systemImage: "stop.fill")
                }.buttonStyle(Press()).disabled(model.cancelling)
            }
        }
    }
}
