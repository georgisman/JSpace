import SwiftUI

struct Dashboard: View {
    @EnvironmentObject var model: JSpaceModel
    let snap: Snapshot
    private var showLeaders: Bool {
        guard let first = snap.top.first, snap.scan.root.bytes > 0 else { return false }
        return Double(first.bytes) / Double(snap.scan.root.bytes) < 0.1
    }
    var body: some View {
        VStack(spacing: 10) {
            if let speed = snap.speed {
                Button { model.sheet = .speed } label: {
                    HStack {
                        Image(systemName: "speedometer").foregroundStyle(Color.aqua)
                        Text("Скорость диска").font(.system(size: 12.5, weight: .medium))
                        Spacer()
                        SpeedLine(result: speed)
                        Image(systemName: "info.circle").foregroundStyle(Color.dim).padding(.leading, 5)
                    }.padding(.horizontal, 15).frame(height: 37)
                        .background(Color.tile, in: RoundedRectangle(cornerRadius: 11))
                }.buttonStyle(.plain)
            }
            mapAndLists
        }
    }
    private var mapAndLists: some View {
        GeometryReader { geo in
            let top = min(305, max(213, geo.size.height * 0.49))
            VStack(spacing: 14) {
                HStack(spacing: 14) {
                    Card {
                        CardTitle(title: "Типы файлов")
                        Breakdown(snap: snap).padding(.top, 13)
                    }
                    Card {
                        CardTitle(title: showLeaders ? "Крупнейшие объекты" : (model.selected?.isFolder == true ? "Карта папки" : "Карта диска"), destination: .folders)
                        if showLeaders {
                            CompactLeaders(snap: snap).padding(.top, 13)
                        } else {
                            FolderMap(snap: snap).padding(.top, 13)
                        }
                    }
                }.frame(height: top)
                HStack(spacing: 14) {
                    Highlights(snap: snap, cache: false)
                    Highlights(snap: snap, cache: true)
                }
            }
        }
    }
}

struct CardTitle: View {
    @EnvironmentObject var model: JSpaceModel
    let title: String
    var badge: String? = nil
    var destination: Tab? = nil
    var body: some View {
        HStack(spacing: 9) {
            Text(title).font(.system(size: 16, weight: .semibold)).tracking(-0.15)
            if let badge {
                Text(badge).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.apricot)
            }
            Spacer(minLength: 0)
            if let destination {
                Button { model.change(destination) } label: {
                    HStack(spacing: 4) {
                        Text(destination == .folders ? "По папкам" : "Все")
                        Image(systemName: "arrow.right").font(.system(size: 11, weight: .semibold))
                    }.foregroundStyle(Color.aqua).font(.system(size: 12, weight: .medium))
                }.buttonStyle(.plain)
            }
        }.frame(height: 22)
    }
}

struct ItemIcon: View {
    let item: DiskEntry
    var cache: Bool
    var size: CGFloat = 31
    var tint: Color { cache ? .apricot : item.isDirectory ? .aqua : item.kind.tint }
    var body: some View {
        Image(systemName: cache ? "square.stack.3d.up.fill" : item.isDirectory ? "folder.fill" : item.kind.icon)
            .font(.system(size: size * 0.47, weight: .medium)).foregroundStyle(tint)
            .frame(width: size, height: size).background(tint.opacity(0.115), in: RoundedRectangle(cornerRadius: 8))
    }
}

private struct CompactLeaders: View {
    @EnvironmentObject var model: JSpaceModel
    let snap: Snapshot
    var body: some View {
        GeometryReader { geo in
            let count = min(6, max(3, Int(geo.size.height / 38)))
            let peak = Double(max(1, snap.top.first?.bytes ?? 0))
            VStack(spacing: 0) {
                ForEach(snap.top.prefix(count)) { item in
                    Button { model.open(item) } label: {
                        VStack(spacing: 5) {
                            HStack {
                                Text(item.name).lineLimit(1).truncationMode(.middle)
                                Spacer()
                                Text(human(item.bytes)).fixedSize().monospacedDigit()
                            }.font(.system(size: 12, weight: .medium))
                            FillBar(ratio: Double(item.bytes) / peak, tint: item.isDirectory ? .aqua : item.kind.tint)
                        }.frame(height: geo.size.height / CGFloat(count)).contentShape(Rectangle())
                    }.buttonStyle(.plain).help(item.path).contextMenu { EntryMenu(item: item) }
                }
            }
        }
    }
}

private struct Highlights: View {
    let snap: Snapshot
    let cache: Bool
    @EnvironmentObject var model: JSpaceModel
    private func relativeParent(_ item: DiskEntry) -> String {
        if let source = model.selected, source.isFolder {
            if item.parent == source.path { return source.name }
            if item.parent.hasPrefix(source.path + "/") { return String(item.parent.dropFirst(source.path.count + 1)) }
        }
        return (item.parent as NSString).abbreviatingWithTildeInPath
    }
    var body: some View {
        let entries = cache ? snap.caches : snap.scan.largest
        Card {
            CardTitle(title: cache ? "Кэши" : "Крупные файлы",
                      badge: cache ? human(snap.cacheSize) : nil, destination: cache ? .caches : .largest)
            GeometryReader { geo in
                let maxRows = min(7, max(3, Int(geo.size.height / 46)))
                let h = min(59, max(40, geo.size.height / CGFloat(maxRows)))
                if entries.isEmpty {
                    Text(cache ? "В этой области кэши не найдены" : "Здесь нет файлов")
                        .font(.system(size: 13)).foregroundStyle(Color.dim)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    VStack(spacing: 0) {
                        ForEach(entries.prefix(maxRows)) { item in
                            HStack(spacing: 7) {
                                Button { model.open(item) } label: {
                                    HStack(spacing: 9) {
                                        ItemIcon(item: item, cache: cache)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(cache ? item.cacheName : item.name).font(.system(size: 12.5, weight: .medium)).truncationMode(.middle)
                                            Text(relativeParent(item))
                                                .font(.system(size: 10.5)).foregroundStyle(Color.quiet).truncationMode(.head)
                                        }.lineLimit(1)
                                        Spacer(minLength: 4)
                                        Text(human(item.bytes, compact: true)).font(.system(size: 12, weight: .semibold)).monospacedDigit()
                                            .fixedSize()
                                    }.contentShape(Rectangle())
                                }.buttonStyle(.plain).help(item.path)
                                FinderButton(path: item.path)
                            }.frame(height: h)
                                .contextMenu { EntryMenu(item: item) }
                        }
                    }
                }
            }.padding(.top, 8)
        }
    }
}
