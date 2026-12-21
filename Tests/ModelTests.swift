import AppKit
import Foundation

@main
struct ModelTests {
    @MainActor static func waitFor(_ condition: () -> Bool) async throws {
        for _ in 0..<500 {
            if condition() { return }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        throw POSIXError(.ETIMEDOUT)
    }
    @MainActor static func main() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("JSpace-UI-" + UUID().uuidString)
        let key = "test." + UUID().uuidString
        let preferences = UserDefaults(suiteName: key)!
        defer { preferences.removePersistentDomain(forName: key) }
        var requests: [URL] = []
        let model = JSpaceModel(defaults: preferences, presentInFinder: { requests.append($0) })
        model.language = .en
        model.theme = .light
        precondition(human(45_200_000_000) == "45.2 GB" && Tab.caches.title == "App caches")
        precondition(fileCountLabel(1) == "1 file" && fileCountLabel(21) == "21 files")
        model.presentLaunch(version: "0.3.0-beta.1")
        precondition(model.sheet == .welcome && model.checkSpeed)
        model.checkSpeed = false
        model.closeAccess()
        let nextLaunch = JSpaceModel(defaults: preferences)
        precondition(nextLaunch.language == .en && nextLaunch.theme == .light)
        model.language = .ru
        precondition(human(45_200_000_000) == "45,2 ГБ" && Tab.caches.title == "Кэши приложений")
        for (n, expected) in [(0, "файлов"), (1, "файл"), (3, "файла"), (11, "файлов"),
                              (14, "файлов"), (21, "файл"), (24, "файла"), (113, "файлов")] {
            precondition(fileCountLabel(n) == "\(n) \(expected)")
        }
        print("PASS  file count grammar in Russian and English")
        nextLaunch.presentLaunch(version: "0.3.0-beta.1")
        precondition(nextLaunch.sheet == nil && !nextLaunch.checkSpeed)
        nextLaunch.presentLaunch(version: "0.3.0-beta.2")
        precondition(nextLaunch.sheet == .changes)
        nextLaunch.sheet = nil
        nextLaunch.presentLaunch(version: "0.2.0")
        precondition(nextLaunch.sheet == nil)
        preferences.removeObject(forKey: "lastPresentedVersion")
        nextLaunch.presentLaunch(version: "0.3.0-beta.1")
        precondition(nextLaunch.sheet == .changes)
        model.checkSpeed = true
        let sample = Target(path: "/", name: "Test", volumeID: "test", total: 995_000_000_000, free: 55_000_000_000,
                            format: "APFS", isFolder: false, inside: true)
        precondition(sample.reserve == 150_000_000_000)
        print("PASS  first launch access, preference retention, system reserve")
        let files = ["Library/Caches/com.apple.Test/tmp.dat", "Library/Containers/com.jspace.edit/Data/Library/Caches/Items/cache.db",
                     "Library/Application Support/Adobe/Common/Media Cache Files/sample.cfa", "Session/CacheClip/clip.bin",
                     "Session/Full Previews.lrdata/a.dat", "Session/Full Smart Previews.lrdata/b.dat", "Photo/Frame.ARW"]
        defer { try? fm.removeItem(at: root) }
        for (i,p) in files.enumerated() {
            let item = root.appendingPathComponent(p)
            try fm.createDirectory(at: item.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(repeating: 1, count: (i+1)*8192).write(to: item)
        }
        model.chooseFolder(root)
        try await waitFor { !model.running }
        guard let snap = model.snapshot else { fatalError(model.message ?? "No result") }
        precondition(snap.scan.root.fileCount == files.count && snap.speed == nil)
        precondition(snap.caches.count == 5)
        precondition(snap.caches.contains { $0.cacheName == "com.jspace.edit" })
        precondition(!snap.caches.contains { $0.name.contains("Smart Previews") })
        model.change(.caches)
        model.setScope(.creative)
        try await waitFor { model.rows.count == 3 }
        model.query = "adobe"
        try await waitFor { model.rows.count == 1 }
        model.open(model.rows[0])
        try await waitFor { !model.folderLoading }
        precondition(model.tab == .folders && model.rows.first?.name == "sample.cfa")
        precondition(model.previousTab == .caches && model.canGoUp)
        model.up()
        try await waitFor { !model.folderLoading }
        precondition(model.rows.first?.name == "Media Cache Files")
        model.change(.largest)
        model.kind = .photo
        try await waitFor { model.rows.count == 1 }
        precondition(model.rows[0].name == "Frame.ARW")
        model.open(model.rows[0])
        model.reveal(snap.caches[0].path)
        model.reveal("/")
        model.reveal(root.appendingPathComponent("does-not-exist").path)
        precondition(requests.map(\.path) == [model.rows[0].path, snap.caches[0].path, "/"] && model.message != nil)
        model.message = nil
        print("PASS  appearance, languages, Finder handoff for files, folders and startup disk, missing path")
        model.change(.folders)
        precondition(!model.canGoUp && model.rows.count == 3)
        let selected = model.selectedPath
        model.select("/")
        model.select(selected)
        precondition(model.snapshot?.scan === snap.scan)
        model.startScan()
        model.stop()
        try await waitFor { !model.running }
        precondition(model.snapshot?.scan === snap.scan)
        print("PASS  cache groups, Smart Preview exclusion, search, filters, nested navigation, result retention and cancellation")
    }
}
