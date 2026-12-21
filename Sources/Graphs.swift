import SwiftUI

struct Breakdown: View {
    @EnvironmentObject var model: JSpaceModel
    private func view(_ k: FileKind) { model.change(.largest); model.kind = k }
    let snap: Snapshot
    @State private var hovered: FileKind?
    private var kinds: [FileKind] {
        FileKind.allCases.filter { amount($0) > 0 }.sorted { amount($0) > amount($1) }
    }
    private func amount(_ kind: FileKind) -> Int64 { snap.scan.categories[kind, default: 0] }
    private func part(_ k: FileKind) -> Double { Double(amount(k)) / Double(max(1, snap.scan.root.bytes)) }
    private func arc(_ k: FileKind) -> (Double, Double) {
        let start = kinds.prefix(while: { $0 != k }).reduce(0.0) { $0 + part($1) }
        let gap = kinds.count == 1 ? 0.0 : min(0.004, part(k) * 0.15)
        return (start + gap, min(1, start + part(k) - gap))
    }
    private func legend(_ k: FileKind, available: CGFloat) -> some View {
        let rowHeight: CGFloat = min(34, max(19, available / CGFloat(max(1, kinds.count))))
        let percent = String(Int((part(k) * 100).rounded()))
        let tooltip = k.title + " · " + human(amount(k)) + " · " + percent + "%"
        return HStack(spacing: 6) {
            LabelDot(color: k.tint)
            Text(k.title).foregroundStyle(hovered == k ? Color.ink : Color.dim)
            Spacer(minLength: 3)
            Text(human(amount(k))).monospacedDigit().fontWeight(.medium)
        }.font(.system(size: 13)).lineLimit(1).minimumScaleFactor(0.78)
            .frame(height: rowHeight).contentShape(Rectangle())
            .onHover { hovered = $0 ? k : nil }
            .help(tooltip)
            .onTapGesture { view(k) }
            .accessibilityAddTraits(.isButton).accessibilityAction { view(k) }
    }
    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width * 0.47, geo.size.height, 260)
            let line = side * 0.144
            HStack(spacing: 17) {
                ZStack {
                    Circle().stroke(Color.line, lineWidth: line)
                    ForEach(kinds, id: \.self) { k in
                        let slice = arc(k)
                        Circle().trim(from: slice.0, to: slice.1)
                            .stroke(k.tint, style: StrokeStyle(lineWidth: hovered == k ? line + 4 : line, lineCap: .butt))
                            .rotationEffect(.degrees(-90)).opacity(hovered == nil || hovered == k ? 1 : 0.35)
                    }
                    VStack(spacing: 5) {
                        Text(human(hovered.map(amount) ?? snap.scan.root.bytes, compact: true))
                            .font(.system(size: min(30, side * 0.14), weight: .semibold)).tracking(-0.55)
                            .lineLimit(1).minimumScaleFactor(0.75)
                        Text(hovered?.title ?? tr("Найдено","Scanned")).font(.system(size: 11.5)).foregroundStyle(Color.dim)
                            .lineLimit(1).minimumScaleFactor(0.8)
                    }.frame(width: side * 0.70)
                }.frame(width: max(1, side - line - 5), height: max(1, side - line - 5))
                    .frame(width: side, height: side)
                    .contentShape(Circle())
                    .onTapGesture { if let hovered { view(hovered) } }
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let p):
                            let x = p.x - side/2, y = p.y - side/2, r = hypot(x,y)
                            if r < side / 2 - line - 7 || r > side / 2 + 2 { hovered = nil; return }
                            var angle = atan2(y, x) / (2 * .pi) + 0.25
                            if angle < 0 { angle += 1 }
                            hovered = kinds.first { angle >= arc($0).0 && angle <= arc($0).1 }
                        case .ended: hovered = nil
                        }
                    }
                VStack(spacing: 0) {
                    ForEach(kinds, id: \.self) { k in
                        legend(k, available: geo.size.height)
                    }
                    if kinds.isEmpty { Text(tr("Нет данных","No data")).font(.system(size: 12)).foregroundStyle(Color.dim) }
                }.frame(maxWidth: .infinity)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct Region: Identifiable {
    let id: Int
    let entry: DiskEntry?
    let bytes: Int64
    var bounds: CGRect = .zero
    var title: String { entry?.name ?? tr("Остальное","Other") }
    var tint: Color {
        let colors: [Color] = [.lagoon, .seafoam, .apricot, .mint, FileKind.archives.tint, Color(0xED9583), Color(0xA1AB9D), Color(0x9CC8AA)]
        return entry == nil ? .quiet : colors[id % colors.count]
    }
}

struct FolderMap: View {
    @EnvironmentObject var model: JSpaceModel
    let snap: Snapshot

    private func regions(_ size: CGSize) -> [Region] {
        var items = [Region]()
        let total = snap.scan.root.bytes
        var left = total
        for (i, entry) in snap.top.prefix(8).enumerated() {
            if entry.bytes <= 0 || Double(entry.bytes) / Double(max(1, total)) < 0.022 { break }
            items.append(Region(id: i, entry: entry, bytes: entry.bytes))
            left -= entry.bytes
        }
        if left > 0 { items.append(Region(id: items.count, entry: nil, bytes: left)) }
        func place(_ list: ArraySlice<Region>, _ rect: CGRect) -> [Region] {
            guard var first = list.first else { return [] }
            if list.count == 1 { first.bounds = rect; return [first] }
            let total = list.reduce(0.0) { $0 + Double($1.bytes) }
            var sum = Double(first.bytes), split = 1
            for item in list.dropFirst().dropLast() {
                let next = sum + Double(item.bytes)
                if abs(next/total - 0.5) > abs(sum/total - 0.5) { break }
                split += 1
                sum = next
            }
            let wide = rect.width >= rect.height
            let (a,b) = rect.divided(atDistance: (wide ? rect.width : rect.height) * sum / max(1, total), from: wide ? .minXEdge : .minYEdge)
            return place(list.prefix(split), a) + place(list.dropFirst(split), b)
        }
        return place(items[...], CGRect(origin: .zero, size: size))
    }

    var body: some View {
        GeometryReader { geo in
            let pieces = regions(geo.size)
            ZStack(alignment: .topLeading) {
                if pieces.isEmpty {
                    Text(tr("Нет занятых блоков","No allocated blocks")).font(.system(size: 13)).foregroundStyle(Color.dim)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                ForEach(pieces) { region in
                    MapTile(region: region).position(x: region.bounds.midX, y: region.bounds.midY)
                }
            }.frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
    }
}

private struct MapTile: View {
    let region: Region
    @EnvironmentObject var model: JSpaceModel
    @State private var hovered = false
    var body: some View {
        let w = max(0, region.bounds.width - 4), h = max(0, region.bounds.height - 4)
        let roomy = w > 96 && h > 67
        Button {
            if let entry = region.entry { model.open(entry) } else { model.change(.folders) }
        } label: {
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 9)
                    .fill(LinearGradient(colors: [region.tint.opacity(hovered ? 0.44 : 0.31), region.tint.opacity(hovered ? 0.32 : 0.17)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(region.tint.opacity(hovered ? 0.75 : 0.22), lineWidth: 0.8))
                if w > 40 && h > 22 {
                    VStack(alignment: .leading, spacing: 4) {
                        if roomy && h >= 89 {
                            Image(systemName: region.entry.map { $0.isDirectory ? "folder.fill" : $0.kind.icon } ?? "ellipsis")
                                .font(.system(size: 16)).foregroundStyle(region.tint).padding(.bottom, 4)
                        }
                        if w > 60 && h > 41 {
                            Text(region.title).font(.system(size: roomy ? 14 : 11.5, weight: .semibold))
                                .truncationMode(.middle).lineLimit(1)
                        }
                        Text(human(region.bytes, compact: true)).font(.system(size: roomy ? 13 : 10.5, weight: .medium))
                            .foregroundStyle(Color.ink).lineLimit(1).minimumScaleFactor(0.7)
                    }.padding(roomy ? 12 : 5)
                }
            }.frame(width: w, height: h).clipped().contentShape(Rectangle())
        }.buttonStyle(.plain)
            .help((region.entry.map { $0.shortPath + "\n" + PathGuide.classify($0.path).hint } ?? tr("Все объекты","All items")) + " • " + human(region.bytes))
            .onHover { hovered = $0 }
            .contextMenu { if let entry = region.entry { EntryMenu(item: entry) } }
    }
}
