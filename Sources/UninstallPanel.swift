import SwiftUI
import AppKit

struct UninstallPanel: View {
    @EnvironmentObject var model: JSpaceModel
    @State private var apps: [InstalledApp]?
    @State private var query = ""
    @State private var selectedApp: InstalledApp?
    @State private var plan: RemovalPlan?
    @State private var selected = Set<String>()
    @State private var error: String?
    @State private var confirming = false
    @State private var working = false
    @State private var report: RemovalResult?
    @State private var refresh = UUID()
    private let catalog = UninstallCatalog.local

    private var filtered: [InstalledApp] {
        (apps ?? []).filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) ||
            $0.bundleID.localizedCaseInsensitiveContains(query) }
    }
    private var chosen: [RemovalItem] { plan?.items.filter { selected.contains($0.path) } ?? [] }
    private var total: String {
        let size = human(chosen.reduce(0) { $0 + ($1.bytes ?? 0) })
        return chosen.contains { $0.bytes == nil } ? "≥ " + size : size
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "square.stack.3d.up.fill").font(.title2).foregroundStyle(Color.aqua)
                Text(tr("Удаление программ","Uninstall apps")).font(.system(size: 21, weight: .semibold))
                Spacer()
                ToolButton(symbol: "arrow.clockwise", hint: tr("Обновить список","Refresh list")) { reload() }
                ToolButton(symbol: "xmark", hint: tr("Закрыть","Close")) { model.sheet = nil }
            }.padding(.horizontal, 22).frame(height: 65).disabled(working)
            Divider()
            HStack(spacing: 0) {
                appList.frame(width: 254).background(Color.rail).disabled(working)
                Divider()
                VStack(spacing: 0) {
                    if let report {
                        receipt(report)
                    } else if let app = selectedApp {
                        appHeader(app)
                        if let plan { review(plan) }
                        else if let error { Intro(title: tr("Не удалось проверить", "Check failed"), description: error, icon: "exclamationmark.triangle").frame(maxHeight:.infinity) }
                        else { ProgressView(tr("Ищем связанные файлы…","Looking for related files…")).frame(maxHeight:.infinity) }
                    } else {
                        Intro(title: tr("Выбери программу", "Choose an app"),
                              description: tr("Покажем кэш, настройки и другие данные из твоей Библиотеки. Программы Apple, системные службы и общие контейнеры исключены.",
                                              "Review caches, preferences and other user Library data. Apple apps, system services and shared containers are excluded."),
                              icon: "app.dashed").padding(32).frame(maxHeight: .infinity)
                    }
                }.frame(maxWidth: .infinity).background(Color.canvas)
            }
        }.frame(width: 872, height: 565).interactiveDismissDisabled(working)
        .task(id: refresh) {
            let list = await Task.detached { catalog.apps() }.value
            guard !Task.isCancelled else { return }
            apps = list
        }
        .task(id: selectedApp) {
            guard let app = selectedApp, let apps else { return }
            let scanner = DiskScanner()
            do {
                let found = try await withTaskCancellationHandler {
                    try await Task.detached { try catalog.plan(for: app, among: apps, scanner: scanner) }.value
                } onCancel: { scanner.cancel() }
                guard !Task.isCancelled else { return }
                plan = found
                selected = Set(found.items.filter { $0.kind == .application || (!$0.kind.sensitive && $0.bytes != nil) }.map(\.path))
            } catch {
                if !Task.isCancelled { self.error = tr("Проверь доступ и обнови список.", "Check permissions and refresh the list.") }
            }
        }
        .alert(tr("Переместить в Корзину?", "Move to Trash?"), isPresented: $confirming) {
            Button(tr("Отмена", "Cancel"), role: .cancel) {}
            Button(tr("В Корзину", "Move to Trash"), role: .destructive) { move() }
        } message: {
            Text((selectedApp?.name ?? "") + "  ·  " + total + "\n" +
                 chosen.map { $0.kind.label }.joined(separator: ", ") + "\n" +
                 (chosen.contains { $0.kind.sensitive } ?
                    tr("В выборке могут быть документы, учётные записи и настройки. Проверь резервную копию.",
                       "This selection can include documents, accounts and settings. Check your backup.") :
                    tr("Программа должна быть закрыта. Место освободится после очистки Корзины.", "Quit the app first. Space is reclaimed after emptying Trash.")))
        }
    }

    private func reload() {
        apps = nil; selectedApp = nil; report = nil; plan = nil; selected = []; error = nil; refresh = UUID()
    }

    private func move() {
        guard let plan, !working else { return }
        let paths = selected
        working = true
        Task {
            let result = await Task.detached { catalog.execute(plan, selected: paths) }.value
            if !result.moved.isEmpty {
                model.invalidateResults()
                CleanupStatistics.record(result.moved, app: plan.app.bundleID)
            }
            report = result
            working = false
            self.plan = nil
            selectedApp = nil
            apps = await Task.detached { catalog.apps() }.value
        }
    }

    private var appList: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(Color.dim)
                TextField(tr("Найти программу","Find an app"), text: $query).textFieldStyle(.plain)
            }.padding(10).background(Color.canvas, in: RoundedRectangle(cornerRadius: 10)).padding(.horizontal, 4)
            if apps == nil { ProgressView().frame(maxWidth: .infinity); Spacer() }
            else if filtered.isEmpty { Text(tr("Ничего не найдено","No matches")).foregroundStyle(Color.dim).padding(); Spacer() }
            else {
                ScrollView {
                    LazyVStack(spacing: 3) {
                        ForEach(filtered) { app in
                            Button {
                                guard app != selectedApp else { return }
                                plan = nil; selected = []; error = nil; report = nil; selectedApp = app
                            } label: {
                                HStack(spacing: 9) {
                                    Image(nsImage: NSWorkspace.shared.icon(forFile: app.path)).resizable().frame(width: 31, height: 31)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(app.name).fontWeight(.medium)
                                        Text(app.version.isEmpty ? app.bundleID : app.version).font(.caption).foregroundStyle(Color.dim)
                                    }.lineLimit(1).truncationMode(.middle)
                                    Spacer(minLength: 0)
                                }.padding(8).background(selectedApp == app ? Color.selection : .clear, in: RoundedRectangle(cornerRadius: 10))
                                    .contentShape(Rectangle())
                            }.buttonStyle(.plain).help(app.path)
                        }
                    }
                }
            }
        }.padding(.horizontal, 10).padding(.top, 14)
    }

    private func appHeader(_ app: InstalledApp) -> some View {
        HStack(spacing: 12) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: app.path)).resizable().frame(width: 52, height: 52)
            VStack(alignment: .leading, spacing: 4) {
                Text(app.name).font(.system(size: 21, weight: .semibold))
                Text(app.bundleID).font(.system(size: 12, design: .monospaced)).foregroundStyle(Color.dim)
            }.lineLimit(1).truncationMode(.middle)
            Spacer()
            FinderButton(path: app.path)
        }.padding(.horizontal, 22).padding(.vertical, 16)
    }

    private func review(_ plan: RemovalPlan) -> some View {
        VStack(spacing: 12) {
            Label(plan.duplicate ? tr("Найдена другая копия. Совместные данные исключены.", "Another copy exists. Shared data is excluded.") :
                    tr("Оранжевым отмечены настройки, профили и возможные документы. Проверь их перед удалением. Список зависит от прав доступа.",
                       "Orange rows may contain documents, profiles and settings. Review before removing. Permissions can limit results."),
                  systemImage: "shield.lefthalf.filled").font(.system(size: 12)).foregroundStyle(Color.apricot)
                .frame(maxWidth: .infinity, alignment: .leading).padding(11)
                .background(Color.apricot.opacity(0.09), in: RoundedRectangle(cornerRadius: 10))
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(plan.items) { item in
                        HStack(spacing: 10) {
                            Toggle(item.kind.label, isOn: Binding(get: { selected.contains(item.path) }, set: {
                                if $0 { selected.insert(item.path) } else { selected.remove(item.path) }
                            })).toggleStyle(.checkbox).labelsHidden()
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.kind.label).fontWeight(.medium).foregroundStyle(item.kind.sensitive ? Color.apricot : Color.ink)
                                Text((item.path as NSString).abbreviatingWithTildeInPath).lineLimit(1).truncationMode(.middle)
                                    .font(.system(size: 11)).foregroundStyle(Color.dim).help(item.path)
                            }
                            Spacer(minLength: 0)
                            Text(item.bytes.map { human($0) } ?? "—").monospacedDigit().fixedSize()
                                .help(item.bytes == nil ? tr("Размер неизвестен. Часть файлов недоступна.", "Size unknown. Some files are inaccessible.") : item.kind.label)
                            FinderButton(path: item.path)
                        }.padding(.vertical, 9)
                        Divider()
                    }
                    if !plan.suggestions.isEmpty {
                        Text(tr("Совпало только имя · проверь в Finder", "Name match only · review in Finder"))
                            .font(.caption).foregroundStyle(Color.dim).padding(.top, 12)
                        ForEach(plan.suggestions, id: \.self) { path in
                            HStack {
                                Text((path as NSString).abbreviatingWithTildeInPath).lineLimit(1).truncationMode(.middle)
                                Spacer()
                                FinderButton(path: path)
                            }
                        }
                    }
                }.padding(.horizontal, 13).padding(.bottom, 8)
            }.background(Color.tile, in: RoundedRectangle(cornerRadius: 13))
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(tr("Выбрано", "Selected") + " · \(chosen.count)").foregroundStyle(Color.dim).font(.caption)
                    Text(total).font(.system(size: 18, weight: .semibold)).monospacedDigit()
                }
                Spacer()
                if working { ProgressView().controlSize(.small) }
                Button { confirming = true } label: {
                    Label(tr("В Корзину…", "Move to Trash…"), systemImage: "trash")
                }.buttonStyle(Press(primary: true)).disabled(selected.isEmpty)
            }
        }.padding(.horizontal, 22).padding(.bottom, 18).disabled(working)
    }

    private func receipt(_ result: RemovalResult) -> some View {
        VStack(spacing: 16) {
            Image(systemName: result.failed.isEmpty ? "checkmark.circle.fill" : "exclamationmark.triangle")
                .font(.system(size: 36)).foregroundStyle(result.failed.isEmpty ? Color.mint : Color.apricot)
            Text(tr("Перемещено в Корзину", "Moved to Trash") + " · \(result.moved.count)").font(.title2.bold())
            if !result.failed.isEmpty {
                Text(tr("Не удалось переместить эти объекты. Закрой программу, проверь права и обнови список.",
                        "Could not move these items. Quit the app, check permissions and refresh."))
                ScrollView {
                    ForEach(result.failed, id: \.self) { path in Text(path).textSelection(.enabled).font(.caption) }
                }.frame(maxHeight: 140)
            }
            Text(tr("До очистки Корзины объекты можно вернуть через Finder. После очистки повтори сканирование.",
                    "Restore items in Finder before emptying Trash. Scan again after emptying it.")).foregroundStyle(Color.dim)
            Button(tr("Готово", "Done")) { model.sheet = nil }.buttonStyle(Press(primary:true))
        }.multilineTextAlignment(.center).padding(36).frame(maxHeight:.infinity)
    }
}
