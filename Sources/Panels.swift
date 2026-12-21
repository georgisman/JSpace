import SwiftUI
import AppKit

struct SheetContent: View {
    @EnvironmentObject var model: JSpaceModel
    let sheet: DetailSheet
    var body: some View {
        Group {
            switch sheet {
            case .access: AccessPanel().interactiveDismissDisabled()
            case .welcome, .changes, .legend: GuidePanel(page: sheet)
            case .uninstall: UninstallPanel()
            case .insights: InsightPanel()
            case .cosmos: CosmosPanel()
            case .speed: SpeedPanel()
            case .settings: OptionsPanel()
            case .history: HistoryPanel()
            case .disk: DiskPanel()
            case .about: AboutPanel()
            case .help, .skips: InfoPanel(skipped: sheet == .skips)
            }
        }.id(model.language).foregroundStyle(Color.ink).background(Color.tile)
    }
}

struct SheetHeader: View {
    let title: String
    @EnvironmentObject var model: JSpaceModel
    init(_ title: String) { self.title = title }
    var body: some View {
        HStack {
            Text(title).font(.system(size:22,weight:.semibold)).tracking(-0.45)
            Spacer()
            ToolButton(symbol:"xmark",hint:tr("Закрыть","Close")) { model.sheet = nil }
        }
    }
}

private struct OptionsPanel: View {
    @AppStorage(CleanupStatistics.consentKey) private var consent = ""
    @EnvironmentObject var model: JSpaceModel
    var body: some View {
        VStack(alignment:.leading,spacing:18) {
            SheetHeader(tr("Настройки","Settings"))
            VStack(alignment:.leading,spacing:9) {
                Text(tr("Оформление", "Appearance")).fontWeight(.medium)
                SwitchStrip(choices:AppTheme.allCases,choice:$model.theme,stretch:true) { choice in
                    Label(choice.title,systemImage:choice.symbol)
                }
            }
            HStack {
                Text(tr("Язык","Language")).fontWeight(.medium)
                Spacer()
                Picker("",selection:$model.language) {
                    Text(tr("Как в macOS","System")).tag(AppLanguage.automatic)
                    Text("Русский").tag(AppLanguage.ru)
                    Text("English").tag(AppLanguage.en)
                }.labelsHidden().frame(width:182)
            }
            Divider()
            HStack {
                Toggle(tr("Измерять скорость при сканировании","Test speed when scanning"),isOn:$model.checkSpeed)
                    .toggleStyle(.switch).controlSize(.small)
                Spacer()
                ToolButton(symbol:"info.circle",hint:tr("О замере скорости","About the speed test")) { model.sheet = .speed }
            }
            Button { model.sheet = .access } label: {
                Label(tr("Доступ к диску","Disk access"),systemImage:"lock.open")
            }.buttonStyle(Press(small:true))
            Divider()
            UpdateSettingsView()
            HStack(spacing: 17) {
                Button(tr("Что нового","What’s new")) { model.sheet = .changes }
                Button(tr("Кнопки и подсказки","Controls and tips")) { model.sheet = .legend }
            }.buttonStyle(.plain).foregroundStyle(Color.aqua)
            Divider()
            if let endpoint = CleanupStatistics.endpoint {
                VStack(alignment: .leading, spacing: 6) {
                    Toggle(tr("Делиться статистикой удаления", "Share removal statistics"),
                           isOn: Binding(get: { consent == endpoint.absoluteString },
                                         set: { consent = $0 ? endpoint.absoluteString : "" }))
                        .toggleStyle(.switch).controlSize(.small)
                    Text(tr("Сервис получит категорию программы и типы перемещённых объектов без имён файлов и путей. Сервер видит IP при подключении.",
                            "Sends app family and item categories without file names or paths. The server sees your IP during the connection.") + " " + (endpoint.host ?? ""))
                        .font(.caption).foregroundStyle(Color.dim).fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Label(tr("Отправка статистики удаления отключена", "Removal reporting is disabled"),
                      systemImage: "lock.shield").font(.caption).foregroundStyle(Color.dim)
            }
            HStack {
                Button(tr("Как это работает","How it works")) { model.sheet = .help }
                    .buttonStyle(.plain).foregroundStyle(Color.aqua)
                Spacer()
                Button(tr("Готово","Done")) { model.sheet = nil }.keyboardShortcut(.defaultAction).buttonStyle(Press(primary:true))
            }
        }.font(.system(size:13)).padding(26).frame(width:480)
    }
}

private struct AboutPanel: View {
    @EnvironmentObject var model: JSpaceModel
    var body: some View {
        VStack(spacing:10) {
            Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:100,height:100)
            Text("JSpace").font(.system(size:29,weight:.bold)).tracking(-0.75)
            Text(UpdateChecker.currentVersion + "   ·   Apple Silicon").font(.system(size:13,weight:.medium)).foregroundStyle(Color.aqua)
            Text(tr("Автор — Георгий Несмеянов","Created by Georgii Nesmeyanov")).padding(.top,10)
            Link("GitHub  ↗",destination:URL(string:"https://github.com/georgisman/JSpace")!)
            Button(tr("Закрыть","Close")) { model.sheet = nil }.keyboardShortcut(.defaultAction)
                .buttonStyle(Press(small:true)).padding(.top,15)
        }.padding(31).frame(width:370)
    }
}

struct AccessPanel: View {
    @EnvironmentObject var model: JSpaceModel
    var body: some View {
        VStack(alignment:.leading,spacing:18) {
            HStack(spacing:13) {
                Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:56,height:56)
                    .onDrag { NSItemProvider(object:Bundle.main.bundleURL as NSURL) }
                VStack(alignment:.leading,spacing:4) {
                    Text(tr("Доступ к диску","Disk access")).font(.system(size:23,weight:.semibold)).tracking(-0.5)
                    Text("JSpace   /   " + UpdateChecker.currentVersion).font(.system(size:12,weight:.medium)).foregroundStyle(Color.aqua)
                }
                Spacer()
                Picker("",selection:$model.language) {
                    Text(tr("Как в macOS","System")).tag(AppLanguage.automatic)
                    Text("Русский").tag(AppLanguage.ru)
                    Text("English").tag(AppLanguage.en)
                }.labelsHidden().frame(width:128)
            }
            Text(tr("JSpace анализирует размеры на этом Mac. Начни с обычными правами или разреши проверку защищённых папок.",
                    "JSpace measures file sizes on this Mac. Start with standard permissions or allow access to protected folders."))
            VStack(alignment:.leading,spacing:14) {
                Text(tr("Полный доступ к диску","Full Disk Access")).fontWeight(.semibold)
                Text(tr("Открой настройки macOS, нажми «+», выбери JSpace в «Программах» и включи доступ. Если macOS предложит перезапустить JSpace, подтверди.",
                        "Open macOS settings, click +, choose JSpace in Applications and enable access. Relaunch JSpace if prompted.")).foregroundStyle(Color.dim)
                Button { model.openPrivacy(true) } label: {
                    Label(tr("Открыть настройки macOS","Open macOS settings"),systemImage:"arrow.up.forward.square")
                }.buttonStyle(Press(primary:true,small:true))
                Divider()
                Text(tr("Обычный доступ","Standard access")).fontWeight(.semibold)
                Text(tr("macOS может отдельно запросить доступ к документам, загрузкам и подключённым дискам.",
                        "macOS may ask separately for access to Documents, Downloads and removable drives.")).foregroundStyle(Color.dim)
                Button(tr("Настройки «Файлы и папки» ↗","Files and Folders settings ↗")) { model.openPrivacy(false) }
                    .buttonStyle(.plain).foregroundStyle(Color.aqua)
            }.padding(18).background(Color.canvas,in:RoundedRectangle(cornerRadius:15))
            HStack {
                VStack(alignment:.leading,spacing:5) {
                    Text(tr("Измерять скорость при сканировании","Test speed when scanning")).fontWeight(.medium)
                    Text(tr("Тест использует временный файл на 64 МиБ.","The test uses a temporary 64 MiB file.")).foregroundStyle(Color.dim).font(.system(size:12))
                }
                Spacer()
                Toggle(tr("Замер скорости","Speed test"),isOn:$model.checkSpeed).labelsHidden().toggleStyle(.switch).controlSize(.small)
            }
            HStack {
                Text(tr("Права можно изменить в настройках.","You can change access in Settings.")).font(.system(size:12)).foregroundStyle(Color.dim)
                Spacer()
                Button(tr("Продолжить","Continue")) { model.closeAccess() }.buttonStyle(Press(primary:true)).keyboardShortcut(.defaultAction)
            }
        }.font(.system(size:13)).lineSpacing(2).padding(25).frame(width:520).fixedSize(horizontal:false,vertical:true)
    }
}

struct SpeedLine: View {
    let result: SpeedResult
    var body: some View {
        HStack(spacing:16) {
            if let r = result.readMBps { reading(tr("Чтение","Read"), "arrow.down", r) }
            if let w = result.writeMBps { reading(tr("Запись","Write"), "arrow.up", w) }
            if let note = result.localizedNote {
                Text(note).foregroundStyle(Color.dim).lineLimit(1).truncationMode(.middle).help(note)
            }
        }.font(.system(size:12.5))
    }
    private func reading(_ title:String,_ symbol:String,_ value:Double) -> some View {
        HStack(spacing:5) {
            Image(systemName:symbol).foregroundStyle(Color.aqua).fontWeight(.semibold)
            Text(title).foregroundStyle(Color.dim)
            Text((value < 1 ? "< 1" : grouped(Int(value.rounded()))) + tr(" МБ/с"," MB/s"))
                .monospacedDigit().foregroundStyle(Color.ink).fontWeight(.semibold)
        }.fixedSize()
    }
}

struct SpeedPanel: View {
    @EnvironmentObject var model: JSpaceModel
    var body: some View {
        VStack(alignment:.leading,spacing:17) {
            SheetHeader(tr("Скорость диска","Drive speed"))
            if let result = model.snapshot?.speed { SpeedLine(result:result) }
            Text(tr("Перед сканированием JSpace записывает и считывает 64 МиБ случайных данных. Временный файл освобождается при закрытии.",
                    "Before each drive scan, JSpace writes and reads 64 MiB of random data in a temporary file. The space is reclaimed when the file closes."))
            Text(tr("На короткий замер влияют нагрузка и кэш диска. При длительном копировании скорость может отличаться.",
                    "System load and disk caches affect short tests. Sustained transfers may have different speeds."))
            Text(tr("Для замера нужен локальный диск с разрешением на запись и минимум 2 ГБ свободного места. При проверке отдельных папок замер пропускается.",
                    "The test requires a writable local drive with at least 2 GB free. Folder scans skip the speed test.")).foregroundStyle(Color.dim)
            Toggle(tr("Измерять скорость","Test speed"),isOn:$model.checkSpeed).toggleStyle(.switch).controlSize(.small)
        }.font(.system(size:13)).lineSpacing(3).padding(25).frame(width:480)
    }
}

private struct InfoPanel: View {
    let skipped: Bool
    @EnvironmentObject var model: JSpaceModel
    var body: some View {
        VStack(alignment:.leading,spacing:17) {
            SheetHeader(skipped ? tr("Пропущенные объекты","Skipped items") : tr("Как работает JSpace","How JSpace works"))
            if skipped, let result = model.snapshot?.scan {
                Text(tr("Пропущено объектов из-за ограничений доступа, изменений на диске или облачного хранения — ",
                        "Items skipped because of permissions, file changes or cloud storage — ") + grouped(result.skippedCount))
                ScrollView {
                    VStack(alignment:.leading,spacing:7) {
                        ForEach(Array(result.skippedPaths.enumerated()),id:\.offset) { _, path in
                            Text(path).textSelection(.enabled).font(.system(size:11,design:.monospaced))
                        }
                    }.frame(maxWidth:.infinity,alignment:.leading)
                }.frame(height:153).padding(12).background(Color.canvas,in:RoundedRectangle(cornerRadius:10))
            } else {
                Text(tr("⌘R запускает анализ, ⌘O открывает выбор папки. Нажми папку, чтобы войти в неё. Стрелка справа выделит объект в Finder.",
                        "Use ⌘R to scan or ⌘O to choose a folder. Click a folder to explore it or use the arrow on the right to reveal it in Finder."))
                Text(tr("Диаграмма показывает объём доступных файлов. Снимки APFS, общие блоки, системные данные и закрытые папки могут давать расхождение с данными macOS.",
                        "The chart shows files JSpace could read. APFS snapshots, shared blocks, system data and restricted folders may cause differences from macOS totals."))
                Text(tr("Кэши уже входят в общий объём. Сначала проверь содержимое и по возможности очищай кэш через само приложение. Системные файлы лучше оставить на месте.",
                        "Caches are included in scan totals. Review their contents and use each app’s cleanup tools where possible. Leave system files in place."))
                Text(tr("История хранит только итоги проверок целых дисков. После изменений в Finder запусти сканирование заново.",
                        "History stores totals for whole drives. Scan again after making changes in Finder."))
            }
            Button(tr("Доступ к диску…","Disk access…")) { model.sheet = .access }.buttonStyle(Press(small:true))
        }.font(.system(size:13)).lineSpacing(3).padding(25).frame(width:520)
    }
}

struct CosmosPanel: View {
    @EnvironmentObject var model: JSpaceModel
    @State private var perFrame = 40
    var body: some View {
        let disk = model.selected
        let reserved = disk?.path == "/" ? disk?.reserve ?? 0 : 0
        let available = max(0,(disk?.free ?? 0)-reserved)
        VStack(spacing:12) {
            NebulaView().frame(height:198)
            Text(tr("Хьюстон, сколько ещё кадров?","Houston, how many more shots?")).font(.system(size:20,weight:.semibold))
            Text("≈ " + grouped(Int(available/Int64(perFrame*1_000_000))) + " RAW")
                .font(.system(size:36,weight:.semibold,design:.rounded)).foregroundStyle(Color.aqua)
            Picker(tr("Размер кадра","File size"),selection:$perFrame) {
                ForEach([25,40,60,100,125],id:\.self) { value in Text(String(value) + tr(" МБ"," MB")).tag(value) }
            }.pickerStyle(.segmented).labelsHidden().frame(width:348)
            Text(reserved > 0 ? tr("С учётом запаса для macOS в ","Allowing for a macOS reserve of ") + human(reserved) : tr("По свободному месту на выбранном диске","Based on available drive space"))
                .font(.system(size:12)).foregroundStyle(Color.dim)
            Button(tr("Вернуться на Землю","Back to Earth")) { model.sheet = nil }.buttonStyle(Press(small:true))
                .keyboardShortcut(.defaultAction).padding(.top,7)
        }.padding(.bottom,26).frame(width:530).background(Color.canvas)
    }
}
