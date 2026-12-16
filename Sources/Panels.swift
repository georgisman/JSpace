import SwiftUI
import AppKit

struct AccessPanel: View {
    @EnvironmentObject var model: JSpaceModel
    @State private var opened = false
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 13) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 56, height: 56)
                    .onDrag { NSItemProvider(object: Bundle.main.bundleURL as NSURL) }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Доступ к диску").font(.system(size: 23, weight: .semibold)).tracking(-0.4)
                    Text("JSpace   /   Alpha 01").font(.system(size: 12, weight: .medium)).foregroundStyle(Color.aqua)
                }
            }
            Text("JSpace считает размеры на этом Mac. Файлы остаются на диске. Можно начать с обычным доступом или разрешить проверку защищённых папок.")
                .lineSpacing(3).fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "lock.open").foregroundStyle(Color.aqua).font(.system(size: 17)).frame(width: 22)
                    VStack(alignment: .leading, spacing: 7) {
                        Text("Полный доступ к диску").fontWeight(.semibold)
                        Text("В настройках macOS нажми «+», выбери JSpace в «Программах» и включи доступ. Если macOS предложит перезапустить JSpace, подтверди.")
                            .foregroundStyle(Color.dim).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                        Button { model.openPrivacy(true); opened = true } label: {
                            Label("Открыть настройки macOS", systemImage: "arrow.up.forward.square")
                        }.buttonStyle(Press(primary: true, small: true)).padding(.top, 3)
                    }
                }
                Divider()
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "folder").foregroundStyle(Color.aqua).font(.system(size: 17)).frame(width: 22)
                    VStack(alignment: .leading, spacing: 7) {
                        Text("Только доступные папки").fontWeight(.semibold)
                        Text("Для «Документов», «Загрузок» и внешних дисков macOS может отдельно запросить разрешение при первом обращении.")
                            .foregroundStyle(Color.dim).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                        Button("Настройки «Файлы и папки» ↗") { model.openPrivacy(false); opened = true }
                            .buttonStyle(.plain).foregroundStyle(Color.aqua)
                    }
                }
            }.padding(17).background(Color.secondaryTile, in: RoundedRectangle(cornerRadius: 15))
            HStack(spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Измерять скорость при сканировании").fontWeight(.medium)
                    Text("Тест использует временный файл на 64 МиБ.").foregroundStyle(Color.dim).font(.system(size: 12))
                }
                Spacer()
                Toggle("Замер скорости", isOn: $model.checkSpeed).labelsHidden().toggleStyle(.switch).controlSize(.small)
            }
            HStack {
                Text("Изменить позже можно в «Доступ и настройки».").foregroundStyle(Color.dim).font(.system(size: 11.5))
                Spacer()
                Button(opened ? "Готово" : "Продолжить") { model.closeAccess() }.buttonStyle(Press(primary: true))
                    .keyboardShortcut(.defaultAction)
            }
        }.font(.system(size: 13)).padding(25).frame(width: 512)
            .foregroundStyle(Color.ink).background(Color.rail).tint(.aqua)
    }
}

struct SpeedLine: View {
    let result: SpeedResult
    var body: some View {
        HStack(spacing: 15) {
            if let r = result.readMBps { reading("Чтение", "arrow.down", r) }
            if let w = result.writeMBps { reading("Запись", "arrow.up", w) }
            if let note = result.note {
                Text(note).foregroundStyle(Color.dim).lineLimit(1).truncationMode(.middle).help(note)
            }
        }.font(.system(size: 12))
    }

    private func reading(_ title: String, _ symbol: String, _ value: Double) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).foregroundStyle(Color.aqua).fontWeight(.semibold)
            Text(title).foregroundStyle(Color.dim)
            Text((value < 1 ? "< 1" : grouped(Int(value.rounded()))) + " МБ/с")
                .monospacedDigit().foregroundStyle(Color.ink).fontWeight(.semibold)
        }.fixedSize()
    }
}

struct SpeedPanel: View {
    @EnvironmentObject var model: JSpaceModel
    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            Image(systemName: "speedometer").font(.system(size: 27)).foregroundStyle(Color.aqua)
            Text("Скорость диска").font(.system(size: 22, weight: .semibold))
            if let result = model.snapshot?.speed { SpeedLine(result: result) }
            Text("Перед обходом папок JSpace записывает и считывает 64 МиБ случайных данных. Для теста создаётся отдельный временный файл на выбранном диске. Его место освобождается при закрытии файла.")
            Text("Это короткий замер последовательного чтения и записи в МБ/с. На него влияют нагрузка и кэш накопителя. При длительном копировании скорость может отличаться.")
            Text("Для замера нужен локальный диск с разрешением на запись и минимум 2 ГБ свободного места. При проверке отдельных папок замер пропускается.")
                .foregroundStyle(Color.dim)
            HStack {
                Toggle("Измерять скорость", isOn: $model.checkSpeed).toggleStyle(.switch).controlSize(.small)
                Spacer()
                Button("Готово") { model.sheet = nil }.keyboardShortcut(.defaultAction).buttonStyle(Press(primary: true))
            }
        }.font(.system(size: 13)).lineSpacing(3).padding(25).frame(width: 480)
            .foregroundStyle(Color.ink).background(Color.rail).tint(.aqua)
    }
}

/// Hidden behind the seven stars on the launch screen and the application mark.
struct CosmosPanel: View {
    @EnvironmentObject var model: JSpaceModel
    @State private var perFrame = 40
    var body: some View {
        let disk = model.selected
        let reserved = disk?.path == "/" ? disk?.reserve ?? 0 : 0
        let available = max(0, (disk?.free ?? 0) - reserved)
        VStack(spacing: 12) {
            Flight().frame(height: 175)
            Text("Хьюстон, сколько ещё кадров?").font(.system(size: 20, weight: .semibold))
            Text("≈ " + grouped(Int(available / Int64(perFrame * 1_000_000))) + " RAW")
                .font(.system(size: 36, weight: .semibold, design: .rounded)).foregroundStyle(Color.aqua)
            Picker("Размер кадра", selection: $perFrame) {
                ForEach([25, 40, 60, 100, 125], id: \.self) { value in Text("\(value) МБ").tag(value) }
            }.pickerStyle(.segmented).labelsHidden().frame(width: 348)
            Text(reserved > 0 ? "С учётом запаса для macOS в " + human(reserved) : "По свободному месту на выбранном диске")
                .font(.system(size: 12)).foregroundStyle(Color.dim)
            Button("Вернуться на Землю") { model.sheet = nil }.buttonStyle(Press(small: true))
                .keyboardShortcut(.defaultAction).padding(.top, 7)
        }.padding(.bottom, 26).frame(width: 530).foregroundStyle(Color.ink).background(Color.canvas)
    }
}
