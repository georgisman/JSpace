import AppKit
import SwiftUI

@main
struct JSpaceApp: App {
    @StateObject private var model = JSpaceModel()
    @NSApplicationDelegateAdaptor(JSpaceDelegate.self) var delegate
    var body: some Scene {
        Window("JSpace", id: "main") {
            RootView()
                .environmentObject(model)
                .environment(\.locale, Locale(identifier: "ru_RU"))
                .preferredColorScheme(.dark)
                .tint(.aqua)
                .frame(minWidth: 1010, minHeight: 676)
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    model.refreshTargets()
                }
                .onAppear { model.offerAccess() }
        }
        .defaultSize(width: 1180, height: 775)
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Выбрать папку…") { model.chooseFolder() }.keyboardShortcut("o")
                    .disabled(model.running)
                Button("Сканировать заново") { model.startScan() }.keyboardShortcut("r")
                    .disabled(model.running)
                Button("Остановить") { model.stop() }.keyboardShortcut(".").disabled(!model.running)
                Divider()
                Button("Показать в Finder") { model.reveal(model.tab == .folders ? model.location : model.selectedPath) }
                    .keyboardShortcut("f", modifiers: [.command, .shift])
            }
            CommandMenu("Переход") {
                ForEach(Array(Tab.allCases.enumerated()), id: \.element.id) { index, tab in
                    Button(tab.rawValue) { model.change(tab) }
                        .keyboardShortcut(KeyEquivalent(Character(String(index + 1))))
                        .disabled(model.running || model.snapshot == nil)
                }
                Divider()
                Button("На уровень выше") { model.up() }.keyboardShortcut(.upArrow, modifiers: [.command])
                    .disabled(!model.canGoUp || model.running)
            }
            CommandGroup(replacing: .help) {
                Button("Доступ и замер скорости…") { model.sheet = .access }.keyboardShortcut(",")
                Button("Об анализе диска") { model.sheet = .help }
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
