import SwiftUI
import AppKit

struct RootView: View {
    @EnvironmentObject var model: JSpaceModel
    var body: some View {
        HStack(spacing: 0) {
            Sidebar().frame(width: 223).background(Color.rail)
            Rectangle().fill(Color.line).frame(width: 1)
            VStack(alignment: .leading, spacing: 0) {
                if let target = model.selected {
                    Header(drive: target)
                        .padding(.top, 36)
                    if model.running {
                        ScanStatus().frame(maxHeight: .infinity)
                    } else if let snap = model.snapshot {
                        Tabs().padding(.top, 17)
                        Group {
                            if model.tab == .overview {
                                Dashboard(snap: snap)
                            } else {
                                Browser(snap: snap)
                            }
                        }.padding(.top, 18).frame(maxHeight: .infinity)
                    } else {
                        LaunchPanel(drive: target).padding(.top, 8).frame(maxHeight: .infinity)
                    }
                    Footer().frame(height: 44)
                } else {
                    Intro(title: "Выбери папку", description: "Не найдено доступных дисков.", icon: "folder")
                }
            }.padding(.horizontal, 26).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color.canvas).foregroundStyle(Color.ink)
        .ignoresSafeArea(.container, edges: .top)
        .overlay(alignment: .bottom) {
            if let message = model.notice {
                Text(message).font(.system(size: 13, weight: .medium)).padding(.horizontal, 18).padding(.vertical, 11)
                    .background(.regularMaterial, in: Capsule()).shadow(radius: 12).padding(.bottom, 42).allowsHitTesting(false)
            }
        }
        .sheet(item: $model.sheet) { sheet in
            Group {
                switch sheet {
                case .access: AccessPanel().interactiveDismissDisabled()
                case .cosmos: CosmosPanel()
                case .speed: SpeedPanel()
                case .help, .skips: InfoPanel(sheet: sheet)
                }
            }.environmentObject(model).preferredColorScheme(.dark).tint(.aqua)
        }
        .alert("JSpace", isPresented: Binding(get: { model.message != nil }, set: { if !$0 { model.message = nil } })) {
            Button("Закрыть", role: .cancel) { model.message = nil }
        } message: { Text(model.message ?? "") }
    }
}

struct Sidebar: View {
    @EnvironmentObject var model: JSpaceModel
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9) {
                Button { model.sheet = .cosmos } label: {
                    Image(nsImage: NSApp.applicationIconImage).resizable().interpolation(.high).frame(width: 44, height: 44)
                }.buttonStyle(.plain).accessibilityLabel("JSpace")
                Text("JSpace").font(.system(size: 22, weight: .semibold)).tracking(-0.7)
                Text("α 01").font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(Color.aqua).padding(.vertical, 3).padding(.horizontal, 6)
                    .background(Color.aqua.opacity(0.10), in: Capsule())
            }.padding(.leading, 17).padding(.top, 45).padding(.bottom, 29)
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        SmallTitle("Диски")
                        Spacer()
                        ToolButton(symbol: "arrow.clockwise", hint: "Обновить список дисков") { model.refreshTargets() }
                    }.padding(.leading, 11).padding(.trailing, 3)
                    ForEach(model.drives) { target in TargetRow(target: target) }
                    SmallTitle("Быстрый доступ").padding(.top, 23).padding(.bottom, 6).padding(.leading, 11)
                    Button { model.chooseFolder(FileManager.default.homeDirectoryForCurrentUser) } label: {
                        Label("Домашняя папка", systemImage: "house").frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    }.buttonStyle(.plain).padding(.horizontal, 12).frame(height: 32).foregroundStyle(Color.dim)
                    Button { model.chooseFolder(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")) } label: {
                        Label("Загрузки", systemImage: "arrow.down.circle").frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    }.buttonStyle(.plain).padding(.horizontal, 12).frame(height: 32).foregroundStyle(Color.dim)
                    Button {
                        if model.snapshot == nil { model.startScan(.caches) }
                        else { model.change(.caches) }
                    } label: {
                        Label("Кэши приложений", systemImage: "square.stack.3d.up").frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    }.buttonStyle(.plain).padding(.horizontal, 12).frame(height: 32).foregroundStyle(Color.dim)
                        .help("Проверить кэши на выбранном диске или в выбранной папке")
                    if !model.folders.isEmpty {
                        SmallTitle("Папки").padding(.top, 14).padding(.bottom, 4).padding(.leading, 11)
                        ForEach(model.folders) { item in TargetRow(target: item) }
                    }
                    Button { model.chooseFolder() } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "plus.circle").font(.system(size: 16))
                            Text("Выбрать папку").font(.system(size: 13, weight: .medium))
                            Spacer()
                            Text("⌘O").font(.system(size: 11)).foregroundStyle(Color.quiet)
                        }.padding(.horizontal, 12).frame(height: 40).foregroundStyle(Color.aqua)
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }.padding(.horizontal, 11)
            }.scrollIndicators(.hidden).disabled(model.running)
            Divider()
            Button { model.sheet = .access } label: {
                Label("Доступ и настройки", systemImage: "slider.horizontal.3")
                    .font(.system(size: 12, weight: .medium))
                    .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()).foregroundStyle(Color.dim)
                    .padding(.horizontal, 23).frame(height: 34)
            }.buttonStyle(.plain).padding(.top, 10).disabled(model.running)
            Button { model.sheet = .help } label: {
                HStack(spacing: 9) {
                    Image(systemName: "questionmark.circle").font(.system(size: 15))
                    Text("Как это работает").font(.system(size: 12, weight: .medium))
                    Spacer()
                }.contentShape(Rectangle()).foregroundStyle(Color.dim).padding(.horizontal, 23).frame(height: 36)
            }.buttonStyle(.plain).padding(.bottom, 11)
        }
    }
}

private struct TargetRow: View {
    let target: Target
    @EnvironmentObject var model: JSpaceModel
    @State private var hovered = false
    var selected: Bool { model.selectedPath == target.path }
    var body: some View {
        HStack(alignment: .center, spacing: 4) {
            Button { model.select(target.path) } label: {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 9) {
                        Image(systemName: target.icon).font(.system(size: 15)).foregroundStyle(selected ? Color.aqua : .dim)
                        Text(target.name).font(.system(size: 13, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                        Spacer(minLength: 0)
                    }
                    if !target.isFolder && target.total > 0 {
                        FillBar(ratio: target.ratio, tint: target.ratio >= 0.92 ? .apricot : selected ? .aqua : .quiet, height: 4)
                        Text("Свободно " + human(target.free, compact: true)).foregroundStyle(Color.dim).font(.system(size: 11.5)).lineLimit(1)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }.buttonStyle(.plain).help(target.path)
            if target.isFolder {
                ToolButton(symbol: "xmark", hint: "Убрать из списка") { model.forget(target.path) }
            }
        }
        .padding(.horizontal, 12).padding(.vertical, target.isFolder ? 5 : 13)
        .background(selected ? Color.aqua.opacity(0.135) : hovered ? Color.white.opacity(0.04) : .clear,
                    in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(selected ? Color.aqua.opacity(0.17) : .clear, lineWidth: 0.8))
        .onHover { hovered = $0 }
    }
}

private struct Header: View {
    @EnvironmentObject var model: JSpaceModel
    let drive: Target
    var subtitle: String {
        if drive.isFolder { return (drive.path as NSString).abbreviatingWithTildeInPath }
        return [drive.type, drive.format, drive.total > 0 ? human(drive.total) : ""].filter { !$0.isEmpty }.joined(separator: "   ·   ")
    }
    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 5) {
                Text(drive.name).font(.system(size: 27, weight: .bold)).tracking(-0.7).lineLimit(1).truncationMode(.middle)
                Text(subtitle).font(.system(size: 12.5)).foregroundStyle(Color.dim).lineLimit(1).truncationMode(.middle)
            }.help(drive.path)
            Spacer(minLength: 8)
            if !model.running {
                Button { model.reveal(drive.path) } label: { Label("В Finder", systemImage: "arrow.up.forward.square") }
                    .buttonStyle(Press())
                if model.snapshot != nil {
                    Button { model.startScan() } label: {
                        Label("Пересканировать", systemImage: "arrow.clockwise")
                    }.buttonStyle(Press(primary: true)).help("Сканировать выбранный диск или папку (⌘R)")
                }
            } else {
                Button { model.stop() } label: {
                    Label(model.cancelling ? "Останавливаю…" : "Остановить", systemImage: "stop.fill")
                }.buttonStyle(Press()).disabled(model.cancelling)
            }
        }
    }
}

private struct Tabs: View {
    @EnvironmentObject var model: JSpaceModel
    var body: some View {
        HStack(spacing: 24) {
            ForEach(Tab.allCases) { tab in
                Button { model.change(tab) } label: {
                    HStack(spacing: 7) {
                        Image(systemName: tab.symbol).font(.system(size: 13, weight: .medium))
                        Text(tab.rawValue).font(.system(size: 13, weight: .semibold))
                        if tab == .caches && model.cacheSize > 0 {
                            Text(human(model.cacheSize, compact: true)).font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Color.apricot)
                                .padding(.vertical, 3).padding(.horizontal, 7).background(Color.apricot.opacity(0.1), in: Capsule())
                        }
                    }.frame(height: 41).contentShape(Rectangle())
                        .foregroundStyle(model.tab == tab ? Color.aqua : .dim)
                        .overlay(alignment: .bottom) {
                            if model.tab == tab { Capsule().fill(Color.aqua).frame(height: 2) }
                        }
                }.buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }.background(alignment: .bottom) { Rectangle().fill(Color.line).frame(height: 1) }
    }
}

private struct Footer: View {
    @EnvironmentObject var model: JSpaceModel
    var body: some View {
        HStack(spacing: 7) {
            if let snap = model.snapshot, !model.running {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.mint)
                Text("Файлов: " + grouped(snap.scan.root.fileCount) + "  ·  " + prettyTime(snap.elapsed))
                Text("·")
                Text(snap.finished, style: .time)
                Spacer()
                if snap.scan.skippedCount > 0 {
                    Button { model.sheet = .skips } label: {
                        Label("Пропущено объектов: " + grouped(snap.scan.skippedCount), systemImage: "exclamationmark.triangle")
                            .foregroundStyle(Color.apricot)
                    }.buttonStyle(.plain)
                } else {
                    Label("Файлы не изменены", systemImage: "lock")
                }
            } else {
                Image(systemName: "lock")
                Text("Анализ на этом Mac")
                Spacer()
                Text("Удаление файлов — через Finder")
            }
        }.font(.system(size: 11.5, weight: .medium)).foregroundStyle(Color.quiet)
    }
}

struct ScanStatus: View {
    @EnvironmentObject var model: JSpaceModel
    var still: Double? = nil
    var body: some View {
        VStack(spacing: 17) {
            Spacer(minLength: 0)
            Flight(still: still).aspectRatio(2.74, contentMode: .fit).frame(maxHeight: 370)
            VStack(spacing: 9) {
                Text(model.cancelling ? "Остановка…" : model.measuring ? "Замер скорости" : "Сканирование")
                    .font(.system(size: 24, weight: .semibold))
                Text(model.measuring ? "Последовательная запись и чтение 64 МиБ" : model.progress.path)
                    .foregroundStyle(Color.dim).font(.system(size: 12.5))
                    .lineLimit(1).truncationMode(.middle).frame(maxWidth: 560)
            }
            HStack(spacing: 0) {
                metric("Файлы", grouped(model.progress.files))
                Divider().frame(height: 33)
                metric("Найдено", human(model.progress.bytes))
                Divider().frame(height: 33)
                TimelineView(.periodic(from: model.start, by: 1)) { context in
                    metric("Прошло", prettyTime(context.date.timeIntervalSince(model.start)))
                }
            }.padding(.top, 8)
            Group {
                if let speed = model.liveSpeed { SpeedLine(result: speed) }
                else { Color.clear.frame(height: 1) }
            }.frame(height: 27)
            Spacer(minLength: 8)
        }.frame(maxWidth: .infinity)
    }
    private func metric(_ key: String, _ text: String) -> some View {
        VStack(spacing: 5) {
            Text(text).font(.system(size: 20, weight: .semibold)).monospacedDigit()
            Text(key).font(.system(size: 12)).foregroundStyle(Color.dim)
        }.frame(width: 155)
    }
}

private struct InfoPanel: View {
    @EnvironmentObject var model: JSpaceModel
    let sheet: DetailSheet
    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            Text(sheet == .help ? "Как работает JSpace" : "Что не удалось проверить").font(.title2.bold())
            if sheet == .help {
                tip("viewfinder", "Выбери диск или папку", "⌘R запускает анализ, ⌘O открывает выбор папки. Подключённые локальные диски появляются слева. Каждый том проверяется отдельно.")
                tip("chart.pie", "Как считаются размеры", "JSpace складывает занятые блоки файлов. Снимки APFS, общие блоки клонов, системные данные и закрытые папки могут давать расхождение с показаниями macOS.")
                tip("square.stack.3d.up", "Кэши уже входят в общий объём", "Некоторые приложения хранят в кэше офлайн-данные. Проверь содержимое и по возможности очищай кэш через само приложение. Системные файлы лучше оставить на месте.")
                tip("arrow.up.forward.square", "Просмотр в Finder", "Нажми на папку, чтобы раскрыть её в JSpace. Стрелка справа выделяет объект в Finder. После очистки запусти сканирование снова. Результаты остаются в памяти до закрытия.")
            }
            if sheet == .skips, let result = model.snapshot?.scan {
                Text("Не удалось прочитать \(grouped(result.skippedCount)) объектов. Размеры могут быть занижены. Причиной могут быть ограничения доступа, недоступные облачные папки или изменения на диске.")
                if !result.skippedPaths.isEmpty {
                    SmallTitle("Первые \(result.skippedPaths.count) путей")
                    ScrollView {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(Array(result.skippedPaths.enumerated()), id: \.offset) { _, path in
                                Text(path).textSelection(.enabled).font(.system(size: 11, design: .monospaced))
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }.frame(height: 153).padding(10).background(Color.canvas, in: RoundedRectangle(cornerRadius: 10))
                }
            }
            Text("Для доступа к защищённым папкам можно включить полный доступ к диску для JSpace в настройках macOS и перезапустить приложение. Некоторые каталоги останутся закрытыми.")
                .font(.system(size: 12)).foregroundStyle(Color.dim).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Настройки доступа…") {
                    model.sheet = .access
                }.buttonStyle(Press(small: true))
                Spacer()
                Button("Готово") { model.sheet = nil }.keyboardShortcut(.defaultAction).buttonStyle(Press(primary: true, small: true))
            }
        }.padding(26).frame(width: 540).foregroundStyle(Color.ink).background(Color.rail)
    }

    private func tip(_ icon: String, _ title: String, _ message: String) -> some View {
        HStack(alignment: .top, spacing: 13) {
            Image(systemName: icon).foregroundStyle(Color.aqua).font(.system(size: 16)).frame(width: 21)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(message).font(.system(size: 12)).foregroundStyle(Color.dim).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
