import SwiftUI

private struct StoragePanelTitle: View {
    @EnvironmentObject var model: JSpaceModel
    let text: String
    var body: some View {
        HStack {
            Text(text).font(.system(size: 21, weight: .semibold)).tracking(-0.45)
            Spacer()
            ToolButton(symbol: "xmark", hint: tr("Закрыть", "Close")) { model.sheet = nil }
                .keyboardShortcut(.cancelAction)
        }
    }
}

struct HistoryPanel: View {
    @EnvironmentObject var model: JSpaceModel
    @State private var clearing = false
    @State private var volumeToClear: String?

    var body: some View {
        let entries = model.periodHistory
        VStack(alignment: .leading, spacing: 16) {
            StoragePanelTitle(text: tr("История сканирований", "Scan history"))
            HStack(spacing: 16) {
                Text(model.selected?.name ?? "—")
                    .foregroundStyle(Color.dim).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 0)
                SwitchStrip(choices: [7, 30], choice: $model.period) { n in
                    Text(tr("\(n) дней", "\(n) days"))
                }.fixedSize()
            }
            if entries.isEmpty {
                emptyMessage.frame(height: 180)
            } else {
                table(entries)
                Text(entries.count == 1
                     ? tr("Изменения появятся после второго сканирования диска за выбранный период.",
                          "Changes will appear after a second scan of this drive in the selected period.")
                     : tr("Изменения указаны относительно предыдущего сканирования в этом периоде. Кэши входят в занятое место.",
                          "Changes are relative to the previous scan in this period. Caches are included in used space."))
                    .font(.system(size: 12)).foregroundStyle(Color.dim).lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                if !model.history.isEmpty {
                    Button(tr("Очистить историю…", "Clear history…")) {
                        volumeToClear = model.selected?.volumeID
                        clearing = true
                    }.buttonStyle(.plain).foregroundStyle(Color.dim)
                }
                Spacer()
                Button(tr("Закрыть", "Close")) { model.sheet = nil }
                    .buttonStyle(Press(primary: true, small: true)).keyboardShortcut(.defaultAction)
            }
        }
        .padding(25).frame(width: 578).font(.system(size: 13))
        .foregroundStyle(Color.ink).background(Color.tile)
        .alert(tr("Очистить историю диска?", "Clear this drive’s history?"), isPresented: $clearing) {
            Button(tr("Отмена", "Cancel"), role: .cancel) {}
            Button(tr("Очистить", "Clear"), role: .destructive) {
                if let volumeToClear, model.selected?.volumeID == volumeToClear { model.clearHistory() }
            }
        } message: {
            Text(tr("Все записи за все периоды для этого диска будут удалены из JSpace. Файлы на диске останутся на месте.",
                    "JSpace will remove all scan records for this drive across all dates. Files on the drive will stay untouched."))
        }
        .onChange(of: model.selectedPath) { _, _ in clearing = false }
    }

    @ViewBuilder private var emptyMessage: some View {
        if model.selected?.isFolder != false {
            Intro(title: tr("Выбери диск", "Select a drive"),
                  description: tr("История сохраняется только при сканировании диска целиком. Выбери диск в боковой панели и запусти сканирование.",
                                  "History is saved for whole drives. Choose a drive in the sidebar and run a scan."),
                  icon: "externaldrive")
        } else if model.history.isEmpty {
            Intro(title: tr("Пока нет сканирований", "No scans yet"),
                  description: tr("Нажми «Сканировать» на стартовом экране. После завершения здесь появится первая запись.",
                                  "Click Scan on the start screen. The first entry will appear here when the scan finishes."),
                  icon: "clock.arrow.circlepath")
        } else {
            Intro(title: tr("За этот период записей нет", "No scans in this period"),
                  description: tr("Запусти новое сканирование диска, чтобы обновить историю.",
                                  "Scan the drive again to add a recent entry."),
                  icon: "calendar")
        }
    }

    private func table(_ entries: [HistoryEntry]) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 9) {
                Text(tr("Дата", "Date")).frame(maxWidth: .infinity, alignment: .leading)
                Text(tr("Занято", "Used")).frame(width: 103, alignment: .trailing)
                Text(tr("Изменение", "Change")).frame(width: 89, alignment: .trailing)
                Text(tr("Кэши", "Caches")).frame(width: 91, alignment: .trailing)
                Text(tr("Изменение", "Change")).frame(width: 89, alignment: .trailing)
            }.font(.system(size: 12)).foregroundStyle(Color.dim).padding(.bottom, 8)
            Rectangle().fill(Color.line).frame(height: 1)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(entries.reversed()) { entry in
                        row(entry, baseline: entry.id == entries.first?.id)
                        Rectangle().fill(Color.line).frame(height: 1)
                    }
                }
            }.frame(height: CGFloat(min(7, entries.count)) * 48)
            if let first = entries.first, let last = entries.last, first.id != last.id {
                HStack(spacing: 9) {
                    Text(tr("За период", "Total change")).frame(maxWidth: .infinity, alignment: .leading)
                    delta(last.used - first.used)
                    Text(tr("Кэши", "Caches")).frame(width: 91, alignment: .trailing).foregroundStyle(Color.dim)
                    delta(last.caches - first.caches)
                }.fontWeight(.semibold).padding(.top, 13)
            }
        }.monospacedDigit().lineLimit(1).minimumScaleFactor(0.82)
    }

    private func row(_ entry: HistoryEntry, baseline: Bool) -> some View {
        let date = entry.date.formatted(.dateTime.locale(model.language.locale).day().month(.abbreviated).year())
        let time = entry.date.formatted(.dateTime.locale(model.language.locale).hour().minute().second())
        let ratio = entry.total > 0 ? Double(entry.used) / Double(entry.total) : 0
        return HStack(spacing: 9) {
            VStack(alignment: .leading, spacing: 2) {
                Text(date)
                Text(time).font(.system(size: 11)).foregroundStyle(Color.dim)
            }.frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 6) {
                Text(human(entry.used)).fontWeight(.medium)
                FillBar(ratio: ratio, height: 3).accessibilityHidden(true)
            }.frame(width: 103)
            delta(baseline ? nil : entry.usedDelta)
            Text(human(entry.caches)).frame(width: 91, alignment: .trailing)
            delta(baseline ? nil : entry.cachesDelta)
        }.frame(height: 47)
        .help(tr("Найдено ", "Scanned ") + human(entry.scanned) + " · " + tr("Файлов ", "Files ") + grouped(entry.files))
    }

    private func delta(_ value: Int64?) -> some View {
        let label = value.map { ($0 < 0 ? "−" : $0 > 0 ? "+" : "") + human(abs($0)) } ?? "—"
        let color: Color = (value ?? 0) < 0 ? .mint : (value ?? 0) > 0 ? .ink : .dim
        return Text(label).foregroundStyle(color).frame(width: 89, alignment: .trailing)
    }
}

struct DiskPanel: View {
    @EnvironmentObject var model: JSpaceModel
    @State private var loading = false

    var body: some View {
        VStack(alignment: .leading, spacing: 19) {
            StoragePanelTitle(text: tr("Информация о диске", "Drive information"))
            if let drive = model.selected {
                HStack(spacing: 13) {
                    Image(systemName: drive.icon).font(.system(size: 28)).foregroundStyle(Color.aqua)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(drive.name).font(.system(size: 18, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                        Text(drive.type).foregroundStyle(Color.dim)
                    }
                    Spacer()
                    if loading { ProgressView().controlSize(.small) }
                }
                capacity(drive)
                details(drive, model.diskInfo)
                if !drive.isFolder && !loading && model.diskInfo?.smart == nil {
                    Text(tr("macOS не сообщила статус S.M.A.R.T. для этого диска.",
                            "macOS did not report a S.M.A.R.T. status for this drive."))
                        .font(.system(size: 12)).foregroundStyle(Color.dim)
                }
            } else {
                Text(tr("Диск недоступен.", "Drive unavailable.")).foregroundStyle(Color.dim)
            }
            HStack {
                Spacer()
                Button(tr("Закрыть", "Close")) { model.sheet = nil }
                    .buttonStyle(Press(primary: true, small: true)).keyboardShortcut(.defaultAction)
            }
        }
        .padding(25).frame(width: 520).font(.system(size: 13))
        .foregroundStyle(Color.ink).background(Color.tile)
        .task(id: model.selected?.volumeID) {
            loading = true
            await model.refreshDiskInfo()
            if !Task.isCancelled { loading = false }
        }
    }

    private func capacity(_ drive: Target) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(tr("Ёмкость диска", "Drive capacity"))
                Spacer()
                Text(drive.total > 0 ? human(drive.total) : "—").fontWeight(.semibold)
            }
            if drive.total > 0 {
                FillBar(ratio: drive.ratio, height: 7)
                HStack {
                    Text(tr("Занято ", "Used ") + human(drive.used))
                    Spacer()
                    Text(tr("Свободно ", "Free ") + human(drive.free))
                }.foregroundStyle(Color.dim).font(.system(size: 12))
            }
        }.padding(15).background(Color.rail, in: RoundedRectangle(cornerRadius: 13))
    }

    private func details(_ drive: Target, _ info: DiskInfo?) -> some View {
        let unavailable = loading ? "…" : "—"
        return VStack(spacing: 0) {
            if !drive.isFolder {
                field(tr("Модель", "Model"), info?.mediaName ?? unavailable)
                field(tr("Подключение", "Connection"), info?.connection ?? unavailable)
                if let ssd = info?.solidState {
                    field(tr("Тип накопителя", "Media type"), ssd ? tr("SSD", "SSD") : tr("HDD", "HDD"))
                }
            }
            field(tr("Файловая система", "File system"), info?.fileSystem ?? (drive.format.isEmpty ? unavailable : drive.format))
            if !drive.isFolder {
                if let readOnly = info?.readOnly {
                    field(tr("Режим диска", "Drive mode"), readOnly ? tr("Только чтение", "Read only") : tr("Чтение и запись", "Read and write"))
                }
                let status: Color = info?.smart?.lowercased() == "verified" ? .mint : info?.smart?.lowercased() == "failing" ? .apricot : .dim
                field(tr("S.M.A.R.T.", "S.M.A.R.T."), info?.smartLabel ?? unavailable, color: status)
                field(tr("Идентификатор", "Identifier"), info?.identifier ?? unavailable)
            }
            field(drive.isFolder ? tr("Путь", "Path") : tr("Точка монтирования", "Mount point"), drive.path)
        }
    }

    private func field(_ name: String, _ value: String, color: Color = .ink) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 18) {
                Text(name).foregroundStyle(Color.dim).fixedSize()
                Spacer(minLength: 0)
                Text(value).fontWeight(.medium).foregroundStyle(color).lineLimit(1).truncationMode(.middle)
                    .textSelection(.enabled).help(value)
            }.frame(height: 35)
            Rectangle().fill(Color.line).frame(height: 1)
        }
    }
}
