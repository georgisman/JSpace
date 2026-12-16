import SwiftUI

struct Browser: View {
    @EnvironmentObject var model: JSpaceModel
    let snap: Snapshot
    var folder: Bool { model.tab == .folders }
    var cache: Bool { model.tab == .caches }
    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 10) {
                if folder {
                    if let origin = model.previousTab {
                        Button { model.change(origin) } label: {
                            Label(origin.rawValue, systemImage: "chevron.backward")
                        }.buttonStyle(Press(small: true))
                    }
                    ToolButton(symbol: "arrow.up", hint: "На уровень выше (⌘↑)") { model.up() }.disabled(!model.canGoUp)
                    PathBar()
                    FinderButton(path: model.location)
                } else if cache {
                    Text("Кэши").font(.system(size: 18, weight: .semibold))
                    Text(human(snap.cacheSize)).font(.system(size: 17, weight: .semibold)).foregroundStyle(Color.apricot)
                } else {
                    Text("Топ файлов по размеру").font(.system(size: 16, weight: .semibold))
                    Text(grouped(snap.scan.largest.count)).font(.system(size: 13)).foregroundStyle(Color.dim)
                }
                Spacer(minLength: 0)
                SearchBox().frame(width: 188)
                sortMenu
            }.frame(height: 32)
            if cache {
                HStack(spacing: 6) {
                    ForEach(Scope.allCases) { mode in
                        Choice(text: mode.rawValue, chosen: model.scope == mode) { model.setScope(mode) }
                    }
                    Spacer()
                    ToolButton(symbol: "info.circle", hint: "О кэшах и доступе") { model.sheet = .help }
                }
            } else if !folder {
                HStack(spacing: 6) {
                    Choice(text: "Все типы", chosen: model.kind == nil) { model.kind = nil }
                    ForEach(FileKind.allCases.filter { kind in snap.scan.largest.contains { $0.kind == kind } }, id: \.self) { kind in
                        Choice(text: kind.title, chosen: model.kind == kind) { model.kind = kind }
                    }
                }
            }
            VStack(spacing: 0) {
                headers
                Divider()
                if model.folderLoading {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if model.rows.isEmpty {
                    emptyState.frame(maxHeight: .infinity)
                } else {
                    let biggest = max(1, model.rows.reduce(Int64(0)) { max($0, $1.bytes) })
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(model.rows) { item in
                                FileRow(item: item, folder: folder, cache: cache, biggest: biggest)
                            }
                        }.padding(.horizontal, 6)
                    }.id(model.location + model.tab.rawValue + model.query + model.scope.rawValue + model.order.rawValue + (model.kind?.rawValue ?? ""))
                }
                Divider()
                status
            }
            .background(Color.tile, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.line, lineWidth: 0.8))
        }
    }

    private var sortMenu: some View {
        Menu {
            Picker("Сортировка", selection: $model.order) {
                ForEach(Order.allCases.filter { model.tab != .largest || $0 != .count }) { order in
                    Text(order.rawValue).tag(order)
                }
            }
        } label: {
            Label(model.order.rawValue, systemImage: "arrow.up.arrow.down")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(Color.dim)
                .padding(.horizontal, 10).frame(height: 31)
                .background(Color.secondaryTile, in: RoundedRectangle(cornerRadius: 8))
        }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
    }

    private var headers: some View {
        HStack(spacing: 18) {
            SmallTitle(folder ? "Имя" : "Имя и путь")
            Spacer()
            SmallTitle(folder || cache ? "Файлов" : "Тип").frame(width: 114, alignment: .trailing)
            SmallTitle("Размер на диске").frame(width: 152, alignment: .trailing)
            Color.clear.frame(width: 33)
        }.padding(.horizontal, 17).frame(height: 36)
    }

    private var status: some View {
        HStack(spacing: 8) {
            Text("Объектов: " + grouped(model.rows.count))
            if model.rows.count != model.sourceCount { Text("из " + grouped(model.sourceCount)) }
            Text("·")
            Text(human(model.rows.reduce(Int64(0)) { $0 + $1.bytes })).fontWeight(.semibold).foregroundStyle(Color.ink)
            Spacer()
            if cache {
                Text("Кэши уже учтены в объёме файлов").lineLimit(1)
            } else {
                Image(systemName: "arrow.up.forward.square").foregroundStyle(Color.aqua)
                Text("Показать в Finder")
            }
        }.font(.system(size: 11.5)).foregroundStyle(Color.dim).padding(.horizontal, 17).frame(height: 34)
    }

    @ViewBuilder private var emptyState: some View {
        if model.sourceCount > 0 {
            Intro(title: "Ничего не найдено", description: "Попробуй другой запрос или сбрось фильтр.", icon: "magnifyingglass")
        } else if cache {
            Intro(title: "Кэши не найдены", description: "В выбранной области нет распознанных кэшей. Проверить библиотеки macOS можно при анализе встроенного диска.", icon: "square.stack.3d.up")
        } else {
            Intro(title: "Нет доступных файлов", description: "Если папка должна содержать файлы, проверь пропуски внизу окна.", icon: "folder")
        }
    }
}

private struct Choice: View {
    let text: String
    let chosen: Bool
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(text).font(.system(size: 11.5, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
                .padding(.horizontal, 10).frame(height: 27)
                .foregroundStyle(chosen ? Color.aqua : .dim)
                .background(chosen ? Color.aqua.opacity(0.15) : Color.secondaryTile, in: Capsule())
        }.buttonStyle(.plain)
    }
}

private struct PathBar: View {
    @EnvironmentObject var model: JSpaceModel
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
        HStack(spacing: 6) {
            if paths.count > 2 {
                Menu {
                    ForEach(paths.dropLast(2), id: \.self) { p in
                        Button(title(p)) { model.openFolder(p) }
                    }
                } label: { Image(systemName: "ellipsis.circle") }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            }
            ForEach(paths.suffix(2), id: \.self) { p in
                if p != paths.first { Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(Color.quiet) }
                Button(title(p)) { model.openFolder(p) }.buttonStyle(.plain)
                    .font(.system(size: 13, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                    .foregroundStyle(p == model.location ? Color.ink : Color.aqua).help(p)
            }
        }
    }
}

private struct SearchBox: View {
    @EnvironmentObject var model: JSpaceModel
    @FocusState private var active: Bool
    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass").foregroundStyle(Color.quiet)
            TextField(model.tab == .folders ? "Поиск в папке" : "Поиск в списке", text: $model.query)
                .textFieldStyle(.plain).focused($active)
            if !model.query.isEmpty {
                Button { model.query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Color.dim) }.buttonStyle(.plain)
            }
        }.font(.system(size: 12.5)).padding(.horizontal, 10).frame(height: 31)
            .background(Color.secondaryTile, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(active ? Color.aqua : .clear))
            .background(Button("") { active = true }.keyboardShortcut("f").hidden())
    }
}

private struct FileRow: View {
    let item: DiskEntry
    let folder: Bool
    let cache: Bool
    let biggest: Int64
    @EnvironmentObject var model: JSpaceModel
    @State private var hovered = false
    var body: some View {
        HStack(spacing: 14) {
            Button { model.open(item) } label: {
                HStack(spacing: 18) {
                    HStack(spacing: 10) {
                        ItemIcon(item: item, cache: cache, size: 33)
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(cache ? item.cacheName : item.name).font(.system(size: 13, weight: .medium)).lineLimit(1).truncationMode(.middle)
                                if item.isDirectory {
                                    Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(Color.quiet)
                                }
                            }
                            if !folder {
                                Text(item.shortPath).font(.system(size: 11)).lineLimit(1).truncationMode(.head).foregroundStyle(Color.quiet)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                    Text(folder || cache ? item.isDirectory ? grouped(item.fileCount) : "—" : item.kind.title)
                        .font(.system(size: 12)).foregroundStyle(Color.dim).lineLimit(1).frame(width: 114, alignment: .trailing)
                    HStack(spacing: 9) {
                        FillBar(ratio: Double(item.bytes) / Double(biggest), tint: cache ? .apricot : item.isDirectory ? .aqua : item.kind.tint)
                        Text(human(item.bytes)).font(.system(size: 12.5, weight: .semibold)).monospacedDigit()
                            .frame(width: 81, alignment: .trailing).lineLimit(1).minimumScaleFactor(0.8)
                    }.frame(width: 152)
                }.frame(height: folder ? 47 : 54).contentShape(Rectangle())
            }.buttonStyle(.plain).help(item.path)
            FinderButton(path: item.path).frame(width: 37)
        }.padding(.horizontal, 11)
            .background(hovered ? Color.white.opacity(0.055) : .clear, in: RoundedRectangle(cornerRadius: 8))
            .onHover { hovered = $0 }
            .contextMenu { EntryMenu(item: item) }
    }
}
