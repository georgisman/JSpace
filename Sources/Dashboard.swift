import SwiftUI

struct Dashboard: View {
    @EnvironmentObject var model: JSpaceModel
    let snap: Snapshot
    @State private var map = false

    var body: some View {
        VStack(spacing:18) {
            GeometryReader { geo in
                let left = (geo.size.width-16)*0.537
                let upper = (geo.size.height-16)*0.53
                VStack(spacing:16) {
                    HStack(spacing:16) {
                        Card(padding:21) {
                            HStack {
                                heading(map ? tr("Карта диска","Disk map") : tr("Что занимает место","Storage breakdown"))
                                Spacer()
                                SwitchStrip(choices:[false,true],choice:$map) { isMap in
                                    Image(systemName:isMap ? "rectangle.split.2x2" : "chart.pie")
                                        .help(isMap ? tr("Карта диска","Disk map") : tr("Типы файлов","File types"))
                                }
                            }.padding(.bottom,12)
                            if map { FolderMap(snap:snap) } else { Breakdown(snap:snap) }
                        }.frame(width:left)
                        if model.selected?.isFolder == true {
                            ListCard(title:tr("Крупные файлы","Large files"),tab:.largest,entries:Array(snap.scan.largest.prefix(4)))
                        } else {
                            TrendCard(snap:snap)
                        }
                    }.frame(height:upper)
                    HStack(spacing:16) {
                        let top = Array(snap.top.lazy.filter(\.isDirectory).prefix(4))
                        if top.isEmpty {
                            ListCard(title:tr("Содержимое","Contents"),tab:.folders,entries:Array(snap.top.prefix(4))).frame(width:left)
                        } else {
                            ListCard(title:tr("Крупные папки","Largest folders"),tab:.folders,entries:top).frame(width:left)
                        }
                        ListCard(title:tr("Кэши приложений","App caches"),tab:.caches,entries:Array(snap.caches.prefix(4)))
                    }
                }
            }
            HStack(spacing:14) {
                if let drive = model.selected, !drive.isFolder {
                    HStack(spacing:6) {
                        Circle().fill(drive.free < drive.reserve ? Color.apricot : Color.mint).frame(width:6,height:6)
                        Text(tr("Свободно ","Free ") + human(drive.free,compact:true))
                    }
                    Divider().frame(height:15)
                    Button { model.sheet = .disk } label: {
                        HStack(spacing:6) {
                            Image(systemName:"waveform.path.ecg").foregroundStyle(Color.aqua)
                            Text("S.M.A.R.T.")
                            Text(model.diskInfo?.smartLabel ?? "—")
                                .fontWeight(.semibold).foregroundStyle(model.diskInfo?.smart?.lowercased() == "failing" ? Color.apricot : Color.ink)
                        }
                    }.buttonStyle(.plain)
                } else {
                    Label(human(snap.scan.root.bytes),systemImage:"folder")
                }
                Spacer(minLength:2)
                if let speed = snap.speed {
                    Button { model.sheet = .speed } label: { SpeedLine(result:speed) }.buttonStyle(.plain)
                } else {
                    Text(fileCountLabel(snap.scan.root.fileCount) + "   ·   " + prettyTime(snap.elapsed))
                }
            }.font(.system(size:12.5)).foregroundStyle(Color.dim).lineLimit(1).minimumScaleFactor(0.8).frame(height:20)
        }
    }
}

private func heading(_ title:String) -> some View {
    Text(title).font(.system(size:18,weight:.semibold)).tracking(-0.4).lineLimit(1).minimumScaleFactor(0.8)
}

private struct ListCard: View {
    @EnvironmentObject var model: JSpaceModel
    let title: String
    let tab: Tab
    let entries: [DiskEntry]
    var body: some View {
        Card(padding:0) {
            VStack(alignment:.leading,spacing:0) {
            HStack(spacing:8) {
                heading(title)
                if tab == .caches && model.cacheSize > 0 {
                    Text(human(model.cacheSize)).foregroundStyle(Color.dim)
                        .font(.system(size:13)).lineLimit(1)
                }
                Spacer(minLength:3)
                Button { model.change(tab) } label: {
                    HStack(spacing:5) {
                        Text(tab == .folders ? tr("Все папки","All folders") : tr("Все","All"))
                        Image(systemName:"arrow.right")
                    }.font(.system(size:13,weight:.medium)).foregroundStyle(Color.aqua)
                }.buttonStyle(.plain)
            }.padding(.top,20).padding(.bottom,9)
            if entries.isEmpty {
                Spacer()
                Text(tab == .caches ? tr("Кэши в доступных папках не найдены","No caches found in accessible folders") : tr("Нет доступных файлов","No accessible files"))
                    .font(.system(size:13)).foregroundStyle(Color.dim).frame(maxWidth:.infinity)
                Spacer()
            } else {
                GeometryReader { geo in
                    VStack(spacing:0) {
                        ForEach(entries) { item in
                            SummaryRow(item:item,cache:tab == .caches)
                                .frame(height:min(geo.size.height/CGFloat(entries.count),max(64,geo.size.height/4)))
                                .overlay(alignment:.bottom) { if item.path != entries.last?.path { Rectangle().fill(Color.line).frame(height:1) } }
                        }
                    }
                }
            }
            }.padding(.horizontal,21).padding(.bottom,10)
        }
    }
}

private struct SummaryRow: View {
    @EnvironmentObject var model: JSpaceModel
    let item: DiskEntry
    let cache: Bool
    @State private var hover = false
    var body: some View {
        HStack(spacing:11) {
            Button { model.open(item) } label: {
                HStack(spacing:11) {
                    ItemIcon(item:item,cache:cache,size:27)
                    Text(cache ? item.cacheTitle : item.name)
                        .font(.system(size:14,weight:.medium)).lineLimit(1).truncationMode(.middle)
                        .foregroundStyle(hover ? Color.aqua : Color.ink)
                    GuideMark(guide: .classify(item.path, cache: cache))
                    Spacer(minLength:3)
                    Text(human(item.bytes)).font(.system(size:14,weight:.medium)).monospacedDigit().fixedSize()
                }.frame(maxHeight:.infinity).contentShape(Rectangle())
            }.buttonStyle(.plain).onHover { hover = $0 }
            FinderButton(path:item.path)
        }.help(item.shortPath + "\n" + PathGuide.classify(item.path, cache: cache).hint).contextMenu { EntryMenu(item:item) }
    }
}

private struct TrendCard: View {
    @EnvironmentObject var model: JSpaceModel
    let snap: Snapshot
    var body: some View {
        let data = model.periodHistory
        Card(padding:21) {
            HStack {
                Button { model.sheet = .history } label: {
                    HStack(spacing:5) {
                        heading(tr("Динамика","Usage history"))
                        Image(systemName:"chevron.right").foregroundStyle(Color.quiet).font(.system(size:12,weight:.medium))
                    }
                }.buttonStyle(.plain)
                Spacer(minLength:6)
                SwitchStrip(choices:[7,30],choice:$model.period) { n in Text(tr("\(n) дней","\(n) days")) }
            }
            if data.count >= 2, let first = data.first, let last = data.last {
                let delta = last.used-first.used
                HStack(spacing:12) {
                    Text((delta < 0 ? "−" : delta > 0 ? "+" : "") + human(abs(delta)))
                        .font(.system(size:34,weight:.semibold)).tracking(-0.9).minimumScaleFactor(0.7)
                    if first.used > 0 && delta != 0 {
                        let pct = Double(abs(delta))/Double(first.used)
                        HStack(spacing:5) {
                            Image(systemName:delta > 0 ? "arrow.up.right":"arrow.down.right")
                            Text(pct.formatted(.percent.precision(.fractionLength(1)).locale(model.language.locale)))
                        }.font(.system(size:12,weight:.medium)).padding(.horizontal,8).padding(.vertical,4)
                            .foregroundStyle(Color.aqua).background(Color.selection,in:RoundedRectangle(cornerRadius:7))
                    }
                }.padding(.top,12).lineLimit(1)
                Text(tr("Изменение занятого места","Change in used space")).font(.system(size:13)).foregroundStyle(Color.dim)
                TrendPlot(samples:data).padding(.top,16)
            } else if let disk = model.selected {
                Spacer(minLength:4)
                Text(human(disk.used,compact:true)).font(.system(size:35,weight:.semibold)).tracking(-1)
                Text(tr("Занято из ","Used out of ") + human(disk.total,compact:true)).foregroundStyle(Color.dim)
                FillBar(ratio:disk.ratio, tint:.lagoon,height:9).padding(.vertical,15)
                HStack {
                    Text(fileCountLabel(snap.scan.root.fileCount))
                    Spacer()
                    Text(prettyTime(snap.elapsed) + "   ·   ") + Text(snap.finished,style:.time)
                }.font(.system(size:13,weight:.medium)).monospacedDigit()
                Spacer(minLength:7)
                Text(tr("График появится после двух сканирований за выбранный период.",
                        "The chart appears after two scans in this period."))
                    .font(.system(size:12.5)).foregroundStyle(Color.dim).fixedSize(horizontal:false,vertical:true)
            }
        }
    }
}

private struct TrendPlot: View {
    let samples: [HistoryEntry]
    @EnvironmentObject var model: JSpaceModel
    @State private var hover: CGFloat?
    private func date(_ d: Date) -> String {
        if let first = samples.first, let last = samples.last, Calendar.current.isDate(first.date,inSameDayAs:last.date) {
            return d.formatted(.dateTime.hour().minute().second().locale(model.language.locale))
        }
        return d.formatted(.dateTime.day().month(.abbreviated).locale(model.language.locale))
    }
    var body: some View {
        GeometryReader { geo in
            let values = samples.map { Double($0.used) }
            let low = values.min() ?? 0
            let high = values.max() ?? 0
            let gap = max(1, (high-low) * 0.13)
            let base = max(0,low-gap)
            let ceiling = high+gap
            let width = max(10,geo.size.width - 68)
            let height = max(10,geo.size.height - 28)
            let times = samples.map { $0.date.timeIntervalSince1970 }
            let start = times.first ?? 0
            let length = max(0.001,(times.last ?? 1)-start)
            let points = samples.indices.map { i in
                CGPoint(x:width*(times[i]-start)/length,y:height*(ceiling-values[i])/(ceiling-base))
            }
            let focus = hover.flatMap { x in points.indices.min { abs(points[$0].x-x) < abs(points[$1].x-x) } } ?? points.count-1
            ZStack(alignment:.topLeading) {
                ForEach(0..<4,id:\.self) { i in
                    let fraction = Double(i)/3
                    let y = fraction * height
                    let value = Int64(min(Double(Int64.max/2),max(0,ceiling-(ceiling-base)*fraction)))
                    Text(human(value)).lineLimit(1).minimumScaleFactor(0.75)
                        .frame(width:56,alignment:.trailing).offset(x:-64,y:y-6)
                        .opacity(high-low < high*0.005 && i != 0 ? 0 : 1)
                    Path { p in p.move(to:CGPoint(x:0,y:y)); p.addLine(to:CGPoint(x:width,y:y)) }
                        .stroke(Color.quiet.opacity(0.32),style:StrokeStyle(lineWidth:0.7,dash:[3,4]))
                }
                Path { p in
                    p.addLines(points)
                    p.addLine(to:CGPoint(x:width,y:height)); p.addLine(to:CGPoint(x:0,y:height)); p.closeSubpath()
                }.fill(LinearGradient(colors:[Color.lagoon.opacity(0.3),Color.lagoon.opacity(0.012)],startPoint:.top,endPoint:.bottom))
                Path { $0.addLines(points) }.stroke(Color.lagoon,style:StrokeStyle(lineWidth:2.7,lineCap:.round,lineJoin:.round))
                if points.count < 20 {
                    ForEach(points.indices,id:\.self) { i in
                        Circle().fill(Color.lagoon).frame(width:5,height:5).position(points[i])
                    }
                }
                Circle().fill(Color.tile).frame(width:9,height:9).overlay(Circle().stroke(Color.aqua,lineWidth:2.5)).position(points[focus])
                HStack {
                    Text(date(samples[0].date))
                    Spacer()
                    if samples.count > 2 { Text(date(Date(timeIntervalSince1970:start+length/2))); Spacer() }
                    Text(date(samples[samples.count-1].date))
                }.offset(y:height+10)
                if hover != nil {
                    Text(date(samples[focus].date)+" · "+human(samples[focus].used))
                        .padding(6).background(Color.activeTile,in:RoundedRectangle(cornerRadius:6))
                        .foregroundStyle(Color.ink).offset(y:4)
                }
            }.font(.system(size:11)).foregroundStyle(Color.dim).frame(width:width,height:geo.size.height,alignment:.topLeading)
                .contentShape(Rectangle()).onContinuousHover { phase in
                    if case .active(let p) = phase { hover = p.x } else { hover = nil }
                }.offset(x:62)
        }
    }
}
