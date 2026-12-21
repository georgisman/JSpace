import SwiftUI

struct BrowserView: View {
    @EnvironmentObject private var model: JSpaceModel
    @State private var reverseOrder = false
    private var folder: Bool { model.tab == .folders }
    private var cache: Bool { model.tab == .caches }

    var body: some View {
        GeometryReader { area in
            let columns = BrowserColumns(width: area.size.width)
            let total = model.sourceBytes
            let shown = model.rows.count == model.sourceCount ? total : model.rows.reduce(Int64(0)) { $0 + $1.bytes }
            VStack(spacing: 16) {
                toolbar
                VStack(spacing: 0) {
                    summary(total: total)
                    if folder && model.location != "/" && PathGuide.classify(model.location) != .ordinary {
                        let guide = PathGuide.classify(model.location)
                        Label(guide.advice, systemImage: guide.symbol)
                            .font(.system(size: 12, weight: .medium)).foregroundStyle(guide.color)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 22).padding(.vertical, 9)
                            .background(guide.color.opacity(0.08))
                    }
                    headers(columns)
                    if model.folderLoading {
                        ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if model.rows.isEmpty {
                        emptyState.frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ScrollView {
                            if reverseOrder {
                                rowList(model.rows.reversed(), columns: columns, total: total)
                            } else {
                                rowList(model.rows, columns: columns, total: total)
                            }
                        }
                        .id(ListPosition(tab: model.tab, location: model.location, order: model.order,
                                          reverse: reverseOrder, scope: model.scope, kind: model.kind, query: model.query))
                    }
                    footer(shown)
                }
                .background(Color.tile)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.line))
            }
        }
        .onChange(of: model.location) { reverseOrder = false }
        .onChange(of: model.tab) { reverseOrder = false }
        .onChange(of: model.selectedPath) { reverseOrder = false }
    }

    private struct ListPosition: Hashable {
        let tab: Tab
        let location: String
        let order: Order
        let reverse: Bool
        let scope: Scope
        let kind: FileKind?
        let query: String
    }

    private func rowList<Rows: RandomAccessCollection>(_ rows: Rows, columns: BrowserColumns, total: Int64) -> some View where Rows.Element == DiskEntry {
        LazyVStack(spacing: 0) {
            ForEach(rows) { item in
                BrowserRow(item: item, columns: columns, total: total, tab: model.tab, countColumn: model.order == .count)
            }
        }
    }

    private var toolbar: some View {
        HStack(spacing: 12) {
            if cache {
                Text(tr("Кэши приложений", "App caches")).font(.system(size: 21, weight: .semibold))
            } else {
                HStack(spacing: 2) {
                    modeButton(.folders)
                    modeButton(.largest)
                }
                .padding(3).background(Color.pair(0x262B32, 0xECEFF2), in: RoundedRectangle(cornerRadius: 10))
            }
            Spacer(minLength: 4)
            if cache {
                Menu {
                    Picker(tr("Источник кэша", "Cache source"), selection: Binding(get: { model.scope }, set: model.setScope)) {
                        ForEach(Scope.allCases) { scope in Text(scope.title).tag(scope) }
                    }
                } label: {
                    filterLabel(model.scope.title, active: model.scope != .all)
                }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            } else if !folder {
                Menu {
                    Picker(tr("Тип файла", "File type"), selection: $model.kind) {
                        Text(tr("Все типы", "All types")).tag(FileKind?.none)
                        ForEach(FileKind.allCases.filter { kind in
                            model.snapshot?.scan.largestByKind[kind]?.isEmpty == false
                        }, id: \.self) { kind in
                            Text(kind.title).tag(Optional(kind))
                        }
                    }
                } label: {
                    filterLabel(model.kind?.title ?? tr("Все типы", "All types"), active: model.kind != nil)
                }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            }
            BrowserSearch().frame(width: 223)
            Menu {
                Picker(tr("Сортировка", "Sort by"), selection: Binding(get: { model.order }, set: { choice in
                    model.order = choice
                    reverseOrder = false
                })) {
                    ForEach(Order.allCases.filter { model.tab != .largest || $0 != .count }) { order in
                        Text(order.title).tag(order)
                    }
                }
                Divider()
                Button(tr("Обратный порядок", "Reverse order")) { reverseOrder.toggle() }
            } label: {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.system(size: 14, weight: .medium)).foregroundStyle(Color.dim)
                    .frame(width: 32, height: 34)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .help(tr("Сортировка", "Sort by"))
            .accessibilityLabel(tr("Сортировка", "Sort by"))
        }.frame(height: 42)
    }

    private func modeButton(_ tab: Tab) -> some View {
        let chosen = model.tab == tab
        return Button {
            if !chosen { model.change(tab) }
        } label: {
            Text(tab.title).font(.system(size: 13, weight: .medium))
                .foregroundStyle(chosen ? Color.ink : Color.dim)
                .lineLimit(1).padding(.horizontal, 15).frame(height: 30)
                .background(chosen ? Color.thumb : .clear, in: RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    private func filterLabel(_ text: String, active: Bool) -> some View {
        HStack(spacing: 7) {
            Image(systemName: "line.3.horizontal.decrease.circle")
            Text(text)
            Image(systemName: "chevron.down").font(.system(size: 10, weight: .medium))
        }.font(.system(size: 13, weight: .medium))
            .foregroundStyle(active ? Color.aqua : Color.dim)
            .padding(.horizontal, 9).frame(height: 34)
            .background(active ? Color.aqua.opacity(0.10) : .clear, in: RoundedRectangle(cornerRadius: 9))
    }

    private func summary(total: Int64) -> some View {
        HStack(spacing: 10) {
            if folder {
                BrowserPath()
            } else if cache {
                ToolButton(symbol: "info.circle", hint: tr("О кэшах и доступе", "Caches and access"), color: .aqua) { model.sheet = .help }
                Text(tr("Кэши учтены в общем объёме. Для очистки используйте настройки приложения.",
                        "Caches are included in the total. Use each app’s settings to clear its cache."))
                    .font(.system(size: 13)).foregroundStyle(Color.dim).lineLimit(2)
            } else {
                Image(systemName: "doc.on.doc").foregroundStyle(Color.aqua)
                Text(tr("До 1 000 крупнейших файлов в выбранной категории", "Up to 1,000 largest files in the selected category"))
                    .font(.system(size: 14, weight: .medium)).foregroundStyle(Color.dim)
            }
            Spacer(minLength: 4)
            if !model.folderLoading {
                Text(human(total)).font(.system(size: 14, weight: .semibold)).monospacedDigit().fixedSize()
                    .help(tr("Общий размер до фильтрации", "Total size before filters"))
            }
        }.padding(.horizontal, 23).frame(height: 62)
    }

    private func sortButton(_ order: Order, _ text: String) -> some View {
        let chosen = model.order == order
        let ascending = (order == .name) != reverseOrder
        return Button {
            if chosen { reverseOrder.toggle() }
            else {
                model.order = order
                reverseOrder = false
            }
        } label: {
            HStack(spacing: 5) {
                Text(text)
                if chosen {
                    Image(systemName: ascending ? "arrow.up" : "arrow.down")
                        .font(.system(size: 11, weight: .medium))
                }
            }.foregroundStyle(chosen ? Color.ink : .dim)
                .frame(height: 36).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    private func headers(_ columns: BrowserColumns) -> some View {
        HStack(spacing: columns.gap) {
            sortButton(.name, cache ? tr("Приложение", "Application") : tr("Имя", "Name"))
                .frame(maxWidth: .infinity, alignment: .leading)
            Group {
                if model.order == .count {
                    sortButton(.count, tr("Файлов", "Files"))
                } else {
                    Text(cache ? tr("Кэш", "Cache") : tr("Тип", "Type"))
                }
            }.frame(width: columns.kind, alignment: .leading)
            sortButton(.size, tr("Размер", "Size")).frame(width: columns.size, alignment: .trailing)
            Text(tr("Доля объёма", "Share of total")).frame(width: columns.share, alignment: .leading)
                .help(tr("Доля от объёма всего списка до применения фильтров", "Share of the full list before filters"))
            Text("Finder").frame(width: columns.finder)
        }
        .font(.system(size: 12, weight: .medium)).foregroundStyle(Color.dim)
        .padding(.horizontal, columns.inset).frame(height: 37)
        .background(Color.hoverFill.opacity(0.75))
        .overlay(alignment: .top) { Color.line.frame(height: 0.7) }
        .overlay(alignment: .bottom) { Color.line.frame(height: 0.7) }
    }

    private func footer(_ bytes: Int64) -> some View {
        HStack(spacing: 7) {
            if !model.folderLoading {
                Text(tr("В списке ", "Showing ") + grouped(model.rows.count) + tr(" из ", " of ") + grouped(model.sourceCount))
                Text("·")
                Text(human(bytes))
            }
            Spacer()
            Button { model.sheet = .legend } label: {
                Label(tr("Обозначения", "Legend"), systemImage: "questionmark.circle")
            }.buttonStyle(.plain).foregroundStyle(Color.aqua)
        }.font(.system(size: 13)).monospacedDigit().foregroundStyle(Color.dim)
            .frame(height: 48)
            .overlay(alignment: .top) { Color.line.frame(height: 0.7) }
            .padding(.horizontal, 23)
    }

    @ViewBuilder private var emptyState: some View {
        if model.sourceCount > 0 {
            VStack(spacing: 14) {
                Intro(title: tr("Ничего не найдено", "No matches"),
                      description: tr("Попробуйте другой запрос или сбросьте фильтр.", "Try another search or reset the filters."),
                      icon: "magnifyingglass")
                Button(tr("Сбросить фильтры", "Reset filters")) {
                    model.query = ""
                    model.kind = nil
                    model.setScope(.all)
                }.buttonStyle(Press(small: true))
            }
        } else if cache {
            Intro(title: tr("Кэши не найдены", "No caches found"),
                  description: tr("Для проверки библиотек macOS просканируйте встроенный диск.", "Scan the internal drive to check macOS libraries."),
                  icon: "square.stack.3d.up")
        } else {
            Intro(title: tr("Нет доступных файлов", "No accessible files"),
                  description: tr("Если вы ожидали увидеть файлы, проверьте доступ и список пропусков.", "If you expected files here, check access and skipped items."),
                  icon: "folder")
        }
    }
}

private struct BrowserColumns {
    let inset: CGFloat = 23
    let gap: CGFloat
    let kind: CGFloat
    let size: CGFloat = 91
    let share: CGFloat
    let finder: CGFloat = 40
    init(width: CGFloat) {
        gap = min(23, max(13, (width - 750) / 9))
        kind = max(124, min(160, width * 0.153))
        share = max(140, min(275, width * 0.22))
    }
}

private struct BrowserPath: View {
    @EnvironmentObject private var model: JSpaceModel
    @State private var forward = [String]()

    private var trail: [String] {
        var path = model.location
        var paths = [path]
        while path != model.selectedPath && path != "/" && !path.isEmpty {
            path = (path as NSString).deletingLastPathComponent
            paths.append(path)
        }
        return paths.reversed()
    }
    private func title(_ path: String) -> String {
        path == model.selectedPath ? model.selected?.name ?? path : (path as NSString).lastPathComponent
    }

    var body: some View {
        let paths = trail
        HStack(spacing: 5) {
            if let origin = model.previousTab {
                ToolButton(symbol: origin.symbol, hint: tr("Вернуться • ", "Return • ") + origin.title, color: .aqua) { model.change(origin) }
            }
            ToolButton(symbol: "chevron.left", hint: tr("На уровень выше (⌘↑)", "Enclosing folder (⌘↑)")) { model.up() }
                .disabled(!model.canGoUp).opacity(model.canGoUp ? 1 : 0.45)
            ToolButton(symbol: "chevron.right", hint: tr("Вперёд", "Forward")) {
                if let path = forward.last { model.openFolder(path) }
            }.disabled(forward.isEmpty).opacity(forward.isEmpty ? 0.45 : 1)
            Color.line.frame(width: 1, height: 16).padding(.horizontal, 6)
            crumb(paths[0])
            if paths.count > 4 {
                arrow
                Menu {
                    ForEach(paths.dropFirst().dropLast(2), id: \.self) { path in
                        Button(title(path)) { model.openFolder(path) }
                    }
                } label: { Image(systemName: "ellipsis") }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            }
            ForEach(paths.dropFirst().suffix(paths.count > 4 ? 2 : 3), id: \.self) { path in
                arrow
                crumb(path)
            }
        }
        .onChange(of: model.location) { previous, current in
            if previous.hasPrefix(current == "/" ? current : current + "/") {
                forward.append(previous)
            } else if current == forward.last {
                forward.removeLast()
            } else {
                forward.removeAll()
            }
        }
        .onChange(of: model.selectedPath) { forward.removeAll() }
    }

    private var arrow: some View {
        Image(systemName: "chevron.right").font(.system(size: 10, weight: .medium)).foregroundStyle(Color.quiet)
    }

    private func crumb(_ path: String) -> some View {
        let active = path == model.location
        return Button {
            if active { model.reveal(path) } else { model.openFolder(path) }
        } label: {
            HStack(spacing: 7) {
                if path == model.selectedPath {
                    Image(systemName: model.selected?.isFolder == true ? "folder" : "internaldrive")
                }
                Text(title(path)).lineLimit(1).truncationMode(.middle)
            }
            .font(.system(size: 14, weight: active ? .semibold : .regular))
            .foregroundStyle(active ? Color.ink : Color.dim)
            .padding(.horizontal, 4).frame(height: 32).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(active ? tr("Показать в Finder", "Show in Finder") + " · " + path : path)
        .contextMenu {
            Button(tr("Показать в Finder", "Show in Finder")) { model.reveal(path) }
            Button(tr("Скопировать путь", "Copy path")) { model.copy(path) }
        }
    }
}

private struct BrowserSearch: View {
    @EnvironmentObject private var model: JSpaceModel
    @FocusState private var active: Bool
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Color.dim)
            TextField(tr("Поиск", "Search"), text: $model.query)
                .textFieldStyle(.plain).focused($active)
                .onExitCommand { model.query = ""; active = false }
            if !model.query.isEmpty {
                Button { model.query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Color.dim)
                }.buttonStyle(.plain).accessibilityLabel(tr("Очистить поиск", "Clear search"))
            } else if !active {
                Text("⌘ F").font(.system(size: 11)).foregroundStyle(Color.quiet)
            }
        }.font(.system(size: 13)).padding(.horizontal, 12).frame(height: 36)
            .background(Color.tile, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(active ? Color.aqua : Color.line))
            .background(Button("") { active = true }.keyboardShortcut("f").frame(width: 0, height: 0).opacity(0).accessibilityHidden(true))
    }
}

private struct BrowserRow: View {
    @EnvironmentObject private var model: JSpaceModel
    @State private var hovered = false
    let item: DiskEntry
    let columns: BrowserColumns
    let total: Int64
    let tab: Tab
    let countColumn: Bool

    private var guide: PathGuide { .classify(item.path, cache: tab == .caches) }

    private var kind: String {
        if countColumn { return grouped(item.fileCount) }
        if tab == .caches { return item.systemCache ? tr("Системный", "System") : tr("Пользовательский", "User") }
        let ext = (item.name as NSString).pathExtension
        if item.isDirectory {
            switch ext.lowercased() {
            case "app": return tr("Программа", "Application")
            case "photoslibrary": return tr("Медиатека", "Photo library")
            default: return tr("Папка", "Folder")
            }
        }
        return ext.isEmpty || ext.count > 10 ? item.kind.title : ext.uppercased()
    }

    var body: some View {
        let ratio = total > 0 ? min(1, Double(item.bytes) / Double(total)) : 0
        HStack(spacing: columns.gap) {
            Button { model.open(item) } label: {
                HStack(spacing: columns.gap) {
                    name.frame(maxWidth: .infinity, alignment: .leading)
                    Text(kind).font(.system(size: 13)).foregroundStyle(Color.dim)
                        .lineLimit(1).minimumScaleFactor(0.9)
                        .frame(width: columns.kind, alignment: .leading)
                    Text(human(item.bytes)).font(.system(size: 14, weight: .medium)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.85)
                        .frame(width: columns.size, alignment: .trailing)
                    HStack(spacing: 10) {
                        GeometryReader { area in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.track)
                                Capsule().fill(Color.lagoon).frame(width: ratio > 0 ? max(2, ratio * area.size.width) : 0)
                            }
                        }.frame(height: 6)
                        Text(percentage(ratio)).font(.system(size: 13)).monospacedDigit().foregroundStyle(Color.dim)
                            .frame(width: 58, alignment: .trailing).lineLimit(1)
                    }.frame(width: columns.share)
                }
                .frame(height: 60).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(item.path + "\n" + guide.hint + (item.isDirectory ? "\n" + fileCountLabel(item.fileCount) : ""))
            FinderButton(path: item.path).frame(width: columns.finder)
        }
        .overlay(alignment: .bottom) { Color.line.frame(height: 0.7) }
        .padding(.horizontal, columns.inset)
        .background(hovered ? Color.hoverFill : .clear)
        .onHover { hovered = $0 }
        .contextMenu { EntryMenu(item: item) }
    }

    private func percentage(_ ratio: Double) -> String {
        if ratio > 0, ratio < 0.001 { return tr("<0,1%", "<0.1%") }
        return ratio.formatted(.percent.precision(.fractionLength(1)).locale(Locale(identifier: tr("ru_RU", "en_US"))))
    }

    private var name: some View {
        HStack(spacing: 10) {
            ItemIcon(item: item, cache: tab == .caches)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(tab == .caches ? item.cacheTitle : item.name)
                        .font(.system(size: 14, weight: .medium)).lineLimit(1).truncationMode(.middle)
                    GuideMark(guide: guide)
                    if item.isDirectory && tab == .folders {
                        Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold)).foregroundStyle(Color.quiet)
                    }
                }
                if tab != .folders {
                    Text(item.shortPath).font(.system(size: 11.5)).lineLimit(1)
                        .truncationMode(.head).foregroundStyle(Color.quiet)
                }
            }
        }
    }
}

struct ItemIcon: View {
    let item: DiskEntry
    let cache: Bool
    var size: CGFloat = 27

    var body: some View {
        Group {
            if cache {
                cacheBadge
            } else if item.isDirectory {
                ZStack(alignment: .bottom) {
                    Image(systemName: "folder.fill").resizable().scaledToFit()
                        .foregroundStyle(Color(0x398BC6))
                    RoundedRectangle(cornerRadius: size * 0.09)
                        .fill(Color(0xC6E9FF)).frame(width: size * 0.93, height: size * 0.59)
                    RoundedRectangle(cornerRadius: size * 0.092)
                        .fill(LinearGradient(colors: [Color(0x8ADAFB), Color(0x4CA4DA)], startPoint: .top, endPoint: .bottom))
                        .frame(width: size, height: size * 0.54)
                }
            } else {
                Image(systemName: item.kind.icon).font(.system(size: size * 0.7, weight: .regular))
                    .foregroundStyle(item.kind.tint)
            }
        }.frame(width: size, height: size)
    }

    private var badge: (text: String?, symbol: String, ink: Color, fill: Color) {
        switch item.cacheTitle {
        case "Lightroom Classic": return ("Lr", "", Color(0x48B8FF), Color(0x071D35))
        case "Camera Raw": return ("Cr", "", Color(0x73D0FF), Color(0x133355))
        case "Premiere Pro": return ("Pr", "", Color(0xBA9BFF), Color(0x1B1042))
        case "Adobe Media Cache": return ("Ad", "", Color(0xCFCAFF), Color(0x27244B))
        case "Capture One": return ("C1", "", .white, Color(0x2366AB))
        case "DaVinci Resolve": return ("Da", "", Color(0xFFC280), Color(0x242D44))
        case "Safari": return (nil, "safari", .white, Color(0x299DE1))
        case "Final Cut Pro": return (nil, "film", .white, Color(0x655EBF))
        case "Xcode · DerivedData": return (nil, "hammer", .white, Color(0x2171C4))
        default: return item.systemCache
            ? (nil, "gearshape", .dim, .secondaryTile)
            : (nil, "square.stack.3d.up", .aqua, .aqua.opacity(0.12))
        }
    }

    private var cacheBadge: some View {
        let style = badge
        return ZStack {
            if let text = style.text {
                Text(text).font(.system(size: size * 0.5, weight: .semibold))
            } else {
                Image(systemName: style.symbol).font(.system(size: size * 0.57, weight: .medium))
            }
        }.foregroundStyle(style.ink)
            .frame(width: size, height: size)
            .background(style.fill, in: RoundedRectangle(cornerRadius: size * 0.26))
            .overlay(RoundedRectangle(cornerRadius: size * 0.26).strokeBorder(Color.line))
    }
}
