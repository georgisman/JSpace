import SwiftUI

struct InsightPanel: View {
    @EnvironmentObject var model: JSpaceModel
    @State private var result: LocalInsights?
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SheetHeader(tr("Локальный анализ","On-device analysis"))
            if let result {
                Label(result.trained ? tr("Группировка по размеру и числу файлов", "Grouped by size and file count") :
                        tr("Мало разных объектов для обучения. Сортировка по размеру.", "Too little variation to train. Sorted by size."),
                      systemImage: "cpu").foregroundStyle(Color.aqua)
                Text(tr("Выборка из кэшей и крупных файлов", "Sample of caches and large files") + " · \(result.count). " +
                     tr("Системные пути и защищённые категории исключены. Это список для проверки, а не рекомендация удалить.",
                        "System paths and protected categories are filtered out. Review items before making any changes."))
                    .foregroundStyle(Color.dim).fixedSize(horizontal: false, vertical: true)
                if result.findings.isEmpty {
                    Intro(title: tr("Нет подходящих объектов", "No eligible items"), description: tr("Проверь другую папку.", "Try another folder."), icon: "magnifyingglass")
                } else {
                    VStack(spacing: 0) {
                        ForEach(result.findings) { finding in
                            let item = finding.entry
                            HStack(spacing: 12) {
                                ItemIcon(item: item, cache: finding.isCache)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(finding.isCache ? item.cacheTitle : item.name).fontWeight(.semibold)
                                    Text(fileCountLabel(item.fileCount) + (result.trained ? tr("  ·  В группе ", "  ·  Group size ") + grouped(finding.peers) : ""))
                                        .font(.caption).foregroundStyle(Color.dim)
                                }.lineLimit(1).truncationMode(.middle)
                                Spacer()
                                Text(human(item.bytes)).monospacedDigit()
                                FinderButton(path: item.path)
                            }.frame(height: 52).help(item.shortPath + "\n" + PathGuide.classify(item.path, cache: finding.isCache).hint)
                            if item.id != result.findings.last?.id { Divider() }
                        }
                    }.padding(.horizontal, 14).background(Color.canvas, in: RoundedRectangle(cornerRadius: 14))
                }
                Text(tr("Карта Кохонена ищет крупные объекты в редких группах и отклонения от типичных значений. Обработка идёт на Mac без чтения содержимого.",
                        "A Kohonen map highlights large items in small groups and deviations from typical values. Processing stays on this Mac and uses metadata only."))
                    .font(.caption).foregroundStyle(Color.dim).fixedSize(horizontal: false, vertical: true)
            } else { ProgressView().frame(maxWidth: .infinity, minHeight: 140) }
        }.font(.system(size: 13)).padding(24).frame(width: 580)
        .task {
            guard let snap = model.snapshot else { return }
            result = await Task.detached { LocalInsights(caches: snap.caches, files: snap.scan.largest) }.value
        }
    }
}
