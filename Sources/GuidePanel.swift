import SwiftUI

struct GuidePanel: View {
    @EnvironmentObject var model: JSpaceModel
    @EnvironmentObject var updates: UpdateChecker
    let page: DetailSheet
    private var welcome: Bool { page == .welcome }
    private var changes: Bool { page == .changes }
    private var title: String {
        if welcome { return tr("Знакомство с JSpace", "Welcome to JSpace") }
        if changes { return tr("Что нового", "What’s new") }
        return tr("Кнопки и подсказки", "Controls and tips")
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                if let url = Bundle.main.url(forResource: "horizon-dark", withExtension: "jpg"),
                   let sky = NSImage(contentsOf: url) {
                    Image(nsImage: sky).resizable().scaledToFill().frame(width: 574, height: 128, alignment: .bottom).clipped()
                }
                LinearGradient(colors: [Color(0x0B1826), Color(0x0C1726).opacity(0.10)], startPoint: .leading, endPoint: .trailing)
                VStack(alignment: .leading, spacing: 9) {
                    Text("JSPACE    /    " + UpdateChecker.currentVersion.uppercased())
                        .font(.system(size: 11, weight: .semibold, design: .monospaced)).tracking(1).foregroundStyle(Color(0x9DE6E5))
                    Text(title).font(.system(size: 26, weight: .semibold)).tracking(-0.65).foregroundStyle(.white)
                }.padding(.top, 30).padding(.leading, 26)
                HStack {
                    Spacer()
                    if welcome {
                        Picker("",selection:$model.language) {
                            Text(tr("Как в macOS","System")).tag(AppLanguage.automatic)
                            Text("Русский").tag(AppLanguage.ru)
                            Text("English").tag(AppLanguage.en)
                        }.labelsHidden().frame(width: 124).environment(\.colorScheme, .dark)
                    } else {
                        ToolButton(symbol:"xmark",hint:tr("Закрыть","Close"),color: .white) { model.sheet = nil }
                            .environment(\.colorScheme, .dark)
                    }
                }.padding(16)
            }.frame(width: 574, height: 128).clipped()

            if welcome {
                VStack(alignment: .leading, spacing: 18) {
                    Text(tr("Узнай, что занимает место на Mac и внешних дисках. JSpace считает размеры локально, без чтения содержимого документов.",
                            "See what takes up space on your Mac and external drives. JSpace measures sizes locally without reading document contents."))
                        .font(.system(size: 15, weight: .medium)).lineSpacing(3)
                    row("viewfinder", tr("Выбери диск или папку", "Pick a drive or folder"),
                        tr("Начни с обычным доступом. Права на защищённые папки можно дать позже.", "Start with standard access. You can allow access to protected folders later."))
                    row("chart.pie", tr("Посмотри разбивку", "Explore the breakdown"),
                        tr("Нажми сектор диаграммы или открой папку. Стрелка справа покажет объект в Finder.", "Select a chart segment or open a folder. The arrow reveals the item in Finder."))
                    row("trash", tr("Проверь перед удалением", "Review before removing"),
                        tr("Сканирование ничего не удаляет. В разделе «Удаление программ» ты сам выбираешь, что переместить в Корзину.",
                           "Scanning leaves your files in place. In Uninstall apps you choose what goes to Trash."), color: .apricot)
                }.padding(26)
            } else if changes {
                VStack(alignment: .leading, spacing: 17) {
                    row("app.badge", tr("Удаление программ", "Uninstall apps"), tr("Проверь программу и её данные по отдельности. Выбранные объекты можно вернуть из Корзины.", "Review apps and their data separately. Restore selected items from Trash."))
                    row("lock.shield", tr("Подсказки о папках", "Folder guidance"), tr("Метки выделяют системные папки, медиатеки и кэши. Наведи курсор на значок, чтобы узнать подробности.", "Icons mark system folders, libraries and caches. Hover for details."))
                    row("cpu", tr("Локальный анализ", "On-device analysis"), tr("После сканирования посмотри, какие файлы и кэши выделяются размером. JSpace теперь только для Apple Silicon.", "After scanning, see which files and caches stand out. JSpace now requires Apple silicon."))
                    if let notes = updates.installedNotes {
                        Divider()
                        SmallTitle("GitHub Releases")
                        ScrollView { Text(verbatim: notes).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
                            .frame(height: 100).font(.system(size: 12)).foregroundStyle(Color.dim)
                    }
                }.padding(26)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        row("viewfinder", tr("Сканировать  ·  ⌘R", "Scan  ·  ⌘R"), tr("Повторить анализ диска. ⌘O выбирает папку, ⌘. останавливает проверку.", "Scan the drive again. ⌘O chooses a folder. ⌘. stops a scan."))
                        row("internaldrive.fill", tr("Шкала заполнения", "Capacity dial"), tr("Показывает долю занятого места. Нажми шкалу, чтобы оценить, сколько ещё снимков RAW поместится.", "The dial shows used space. Click it to estimate how many more RAW photos fit."))
                        row("info.circle", tr("Сведения о диске", "Drive information"), tr("Формат, ёмкость и статус S.M.A.R.T., если он доступен.", "Format, capacity and S.M.A.R.T. status when available."))
                        row("chart.pie", tr("Обзор  ·  ⌘1", "Overview  ·  ⌘1"), tr("Круг показывает типы файлов. Соседняя кнопка открывает карту папок.", "The ring shows file types. The adjacent button opens the folder map."))
                        row("folder", tr("Папки  ·  ⌘2", "Folders  ·  ⌘2"), tr("Нажми папку, чтобы войти. ⌘↑ поднимает на уровень выше, ⌘3 показывает крупные файлы.", "Click a folder to explore. ⌘↑ goes up a level. ⌘3 shows large files."))
                        row("arrow.up.forward.square", tr("Показать в Finder", "Show in Finder"), tr("Выделить объект. Правый клик по строке открывает меню с копированием пути.", "Reveal an item. Right-click a row to copy its path."))
                        row("square.3.layers.3d", tr("Кэши  ·  ⌘4", "Caches  ·  ⌘4"), tr("Фильтры разделяют системные кэши, пользовательские кэши и кэши фото- и видеоредакторов. Их размеры уже включены в итог.", "Filter system, user or creative caches. Their sizes are already included in totals."))
                        row("exclamationmark.triangle", tr("Пропущенные объекты", "Skipped items"), tr("Число рядом с предупреждением показывает, сколько объектов не удалось прочитать. Нажми, чтобы увидеть список.", "Click the warning count to see a sample of items that could not be read."))
                        row("clock.arrow.circlepath", tr("История  ·  ⌘5", "History  ·  ⌘5"), tr("Сравнить замеры на выбранном диске.", "Compare scans for the selected drive."))
                        row("trash", tr("Удаление программ  ·  ⌘6", "Uninstall apps  ·  ⌘6"), tr("Выбери программу и связанные объекты. Подтверди перенос в Корзину.", "Choose an app and related items. Confirm moving to Trash."))
                        row("cpu", tr("Локальный анализ", "On-device analysis"), tr("После сканирования ищет необычные объекты по размеру и числу файлов.", "After a scan, find unusual items by size and file count."))
                        row("slider.horizontal.3", tr("Настройки  ·  ⌘,", "Settings  ·  ⌘,"), tr("Язык, оформление, замер скорости, обновления и доступ. Солнце, полукруг и луна переключают светлую, системную и тёмную темы.", "Language, appearance, speed test, updates and access. Sun, semicircle and moon select light, system and dark themes."))
                        Divider()
                        SmallTitle(tr("Метки в результатах", "Result markers"))
                        ForEach([PathGuide.system, .personal, .library, .cache, .program], id: \.self) { guide in
                            row(guide.symbol, guide.label, guide.advice, color: guide.color)
                        }
                        Text(tr("Метки зависят от пути. Отсутствие значка не гарантирует безопасность удаления.", "Markers use path rules. An unmarked item can still contain important data.")).foregroundStyle(Color.dim)
                    }.padding(24)
                }.frame(height: 378)
            }

            Divider()
            HStack(spacing: 15) {
                if welcome {
                    Button(tr("Настроить доступ", "Manage access")) { model.sheet = .access }
                } else if changes {
                    let url = updates.installedTag.flatMap(GitHubRelease.page) ?? URL(string: "https://github.com/georgisman/JSpace/releases")!
                    Link("GitHub Releases ↗", destination: url)
                } else {
                    Button(tr("Как работает JSpace", "How JSpace works")) { model.sheet = .help }
                }
                if page != .legend {
                    Button(tr("Кнопки и подсказки", "Controls and tips")) { model.sheet = .legend }
                }
                Spacer()
                Button(welcome ? tr("Начать", "Get started") : tr("Готово", "Done")) { model.sheet = nil }
                    .buttonStyle(Press(primary: true)).keyboardShortcut(.defaultAction)
            }.buttonStyle(.plain).foregroundStyle(Color.aqua).padding(.horizontal, 24).frame(height: 72)
        }.font(.system(size: 13)).frame(width: 574)
    }

    private func row(_ symbol: String, _ title: String, _ text: String, color: Color = .aqua) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol).font(.system(size: 17, weight: .medium)).foregroundStyle(color)
                .frame(width: 36, height: 36).background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 11))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 14, weight: .semibold))
                Text(text).font(.system(size: 13)).lineSpacing(2).foregroundStyle(Color.dim)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
