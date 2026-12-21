import AppKit
import SwiftUI

@main
struct JSpaceApp: App {
    @StateObject private var model = JSpaceModel()
    @StateObject private var updates = UpdateChecker()
    @NSApplicationDelegateAdaptor(JSpaceDelegate.self) var delegate
    var body: some Scene {
        Window("JSpace", id: "main") {
            RootView()
                .environmentObject(model)
                .environmentObject(updates)
                .environment(\.locale, model.language.locale)
                .preferredColorScheme(model.theme.scheme)
                .tint(.aqua)
                .frame(minWidth: 1090, minHeight: 710)
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    model.refreshTargets()
                }
                .onAppear { model.presentLaunch(version: UpdateChecker.currentVersion); updates.start() }
        }
        .defaultSize(width: 1280, height: 824)
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button(tr("О JSpace", "About JSpace")) { model.sheet = .about }
                Button(tr("Проверить обновления…", "Check for Updates…")) {
                    model.sheet = .settings
                    updates.check()
                }
            }
            CommandGroup(replacing: .appSettings) {
                Button(tr("Настройки…", "Settings…")) { model.sheet = .settings }.keyboardShortcut(",")
            }
            CommandGroup(replacing: .newItem) {
                Button(tr("Выбрать папку…", "Choose Folder…")) { model.chooseFolder() }.keyboardShortcut("o")
                    .disabled(model.running)
                Button(tr("Сканировать заново", "Rescan")) { model.startScan() }.keyboardShortcut("r")
                    .disabled(model.running)
                Button(tr("Остановить", "Stop")) { model.stop() }.keyboardShortcut(".").disabled(!model.running)
                Divider()
                Button(tr("Показать в Finder", "Show in Finder")) { model.reveal(model.tab == .folders && !model.showStart ? model.location : model.selectedPath) }
                    .keyboardShortcut("f", modifiers: [.command, .shift])
            }
            CommandMenu(tr("Переход", "Go")) {
                ForEach(Array(Tab.allCases.enumerated()), id: \.element.id) { index, tab in
                    Button(tab.title) { model.navigate(tab) }
                        .keyboardShortcut(KeyEquivalent(Character(String(index + 1))))
                        .disabled(model.running)
                }
                Button(tr("Удаление программ", "Uninstall apps")) { model.sheet = .uninstall }
                    .keyboardShortcut("6").disabled(model.running || model.sheet != nil)
                Button(tr("История", "History")) { model.sheet = .history }.keyboardShortcut("5")
                Divider()
                Button(tr("На уровень выше", "Enclosing Folder")) { model.up() }.keyboardShortcut(.upArrow, modifiers: [.command])
                    .disabled(!model.canGoUp || model.running || model.showStart)
                Button(tr("Домашняя папка", "Home")) { model.chooseFolder(FileManager.default.homeDirectoryForCurrentUser) }
                    .disabled(model.running)
                Button(tr("Загрузки", "Downloads")) { model.chooseFolder(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")) }
                    .disabled(model.running)
            }
            CommandGroup(replacing: .help) {
                Button(tr("Кнопки и подсказки","Controls and tips")) { model.sheet = .legend }.keyboardShortcut("/", modifiers: [.command])
                Button(tr("Знакомство с JSpace","Welcome to JSpace")) { model.sheet = .welcome }
                Button(tr("Что нового","What’s new")) { model.sheet = .changes }
                Button(tr("Доступ к диску…","Disk Access…")) { model.sheet = .access }
                Button(tr("Об анализе диска","How JSpace Works")) { model.sheet = .help }
            }
        }
    }
}

final class JSpaceDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
