import AppKit
import SwiftUI
import Darwin

struct Target: Identifiable, Hashable, Sendable {
    let path: String
    let name: String
    let volumeID: String
    let total: Int64
    let free: Int64
    let format: String
    let isFolder: Bool
    let inside: Bool
    var id: String { path }
    var used: Int64 { max(0, total - free) }
    var ratio: Double { total > 0 ? min(1, Double(used) / Double(total)) : 0 }
    var reserve: Int64 {
        // JSpace planning target, not a system requirement. Use whole decimal GB.
        let gb = 1_000_000_000.0
        let capacity = Double(total) / gb
        return Int64(min(capacity * 0.25, max(30, min(200, 0.15 * capacity))).rounded(.up)) * 1_000_000_000
    }
    var icon: String { isFolder ? "folder.fill" : (inside ? "internaldrive.fill" : "externaldrive.fill") }
    var type: String { isFolder ? tr("Папка", "Folder") : (inside ? tr("Встроенный диск", "Internal drive") : tr("Подключённый диск", "External drive")) }
    static let keys: Set<URLResourceKey> = [.volumeNameKey, .volumeLocalizedNameKey, .volumeUUIDStringKey,
        .volumeTotalCapacityKey, .volumeAvailableCapacityKey, .volumeIsInternalKey, .volumeIsLocalKey,
        .volumeIsBrowsableKey, .volumeIsRootFileSystemKey, .volumeLocalizedFormatDescriptionKey]

    static func make(_ url: URL, folder: Bool = false) -> Target? {
        let data = try? url.resourceValues(forKeys: keys)
        var info = statfs()
        let found = statfs(url.path, &info) == 0
        if folder && !found && data == nil { return nil }
        let name = folder ? url.lastPathComponent : (data?.volumeLocalizedName ?? data?.volumeName ?? url.lastPathComponent)
        let total = data?.volumeTotalCapacity.map { Int64($0) } ?? (Int64(info.f_blocks) * Int64(info.f_bsize))
        let available = data?.volumeAvailableCapacity.map { Int64($0) } ?? (Int64(info.f_bavail) * Int64(info.f_bsize))
        let free = max(0, min(total, available))
        var format = data?.volumeLocalizedFormatDescription ?? ""
        if found {
            format = withUnsafePointer(to: &info.f_fstypename) {
                String(cString: UnsafeRawPointer($0).assumingMemoryBound(to: CChar.self)).uppercased()
            }
        }
        let key = data?.volumeUUIDString ?? (url.path + "#" + String(info.f_fsid.val.0))
        return Target(path: url.path, name: name, volumeID: key,
                      total: total, free: free, format: format, isFolder: folder,
                      inside: data?.volumeIsInternal ?? (url.path == "/"))
    }

    static func list() -> [Target] {
        // Query the local mount table. This also covers disks not reported
        // by NSWorkspace before the user's GUI session finishes mounting.
        var table: UnsafeMutablePointer<statfs>?
        let count = getmntinfo(&table, MNT_NOWAIT)
        var paths = ["/"]
        if let table {
            for i in 0..<Int(count) {
                var volume = table[i]
                guard (volume.f_flags & UInt32(MNT_LOCAL)) != 0,
                      (volume.f_flags & UInt32(MNT_DONTBROWSE)) == 0 else { continue }
                let path = withUnsafePointer(to: &volume.f_mntonname) {
                    String(cString: UnsafeRawPointer($0).assumingMemoryBound(to: CChar.self))
                }
                if path.hasPrefix("/Volumes/"), !paths.contains(path) { paths.append(path) }
            }
        }
        return paths.compactMap { make(URL(fileURLWithPath: $0, isDirectory: true)) }
    }
}

enum Tab: String, CaseIterable, Identifiable {
    case overview = "Обзор", folders = "По папкам", largest = "Крупные файлы", caches = "Кэши"
    var id: String { rawValue }
    var title: String {
        switch self {
        case .overview: return tr("Обзор", "Overview")
        case .folders: return tr("По папкам", "Folders")
        case .largest: return tr("Крупные файлы", "Large files")
        case .caches: return tr("Кэши приложений", "App caches")
        }
    }
    var symbol: String {
        switch self {
        case .overview: return "square.grid.2x2"
        case .folders: return "folder"
        case .largest: return "doc.on.doc"
        case .caches: return "square.stack.3d.up"
        }
    }
}

enum Scope: String, CaseIterable, Identifiable {
    case all = "Все", user = "Пользовательские", system = "Системные", creative = "Фото и видео"
    var id: String { rawValue }
}

enum Order: String, CaseIterable, Identifiable {
    case size = "По размеру", name = "По имени", count = "По числу файлов"
    var id: String { rawValue }
}

extension Scope {
    var title: String {
        switch self {
        case .all: return tr("Все", "All")
        case .user: return tr("Пользовательские", "User")
        case .system: return tr("Системные", "System")
        case .creative: return tr("Фото и видео", "Photo and video")
        }
    }
}
extension Order {
    var title: String {
        switch self {
        case .size: return tr("По размеру", "Size")
        case .name: return tr("По имени", "Name")
        case .count: return tr("По числу файлов", "File count")
        }
    }
}

enum DetailSheet: String, Identifiable {
    case help, skips, access, cosmos, speed, settings, history, disk, about, welcome, legend, changes, uninstall, insights
    var id: String { rawValue }
}

extension DiskEntry: Identifiable {
    var id: String { path }
    var name: String { (path as NSString).lastPathComponent }
    var parent: String { (path as NSString).deletingLastPathComponent }
    var shortPath: String { (path as NSString).abbreviatingWithTildeInPath }
    var systemCache: Bool {
        let p = path.lowercased()
        return !p.contains("/users/") && (p.hasPrefix("/library/") || p.contains("/system/library/") ||
             p.contains("/private/var/") || p.contains("/var/folders/") || p.contains("/library/caches/"))
    }
    var creativeCache: Bool {
        let p = path.lowercased()
        return ["adobe", "cameraraw", "camera raw", "lightroom", ".lrdata", "captureone", "capture one",
                "cacheclip", "blackmagic", "davinci", "final cut", "photoshop", "premiere", "media cache", "after effects", "capcut"].contains { p.contains($0) }
    }
    var cacheTitle: String {
        let p = path.lowercased()
        if p.hasSuffix("previews.lrdata") || p.contains("lightroom") { return "Lightroom Classic" }
        if p.contains("cameraraw") || p.contains("camera raw") { return "Camera Raw" }
        if p.contains("premiere") { return "Premiere Pro" }
        if p.contains("adobe/") && p.contains("media cache") { return "Adobe Media Cache" }
        if p.contains("captureone") || p.contains("capture one") { return "Capture One" }
        if p.hasSuffix("/cacheclip") { return "DaVinci Resolve" }
        if p.contains(".fcpbundle/") { return "Final Cut Pro" }
        if p.hasSuffix("/com.apple.safari") { return "Safari" }
        if p.hasSuffix("/xcode/deriveddata") { return "Xcode · DerivedData" }
        return cacheName
    }
    var cacheName: String {
        if name == "Caches", let id = path.components(separatedBy: "/Data/Library/").first, id != path {
            return (id as NSString).lastPathComponent
        }
        if name == "Caches", let group = path.components(separatedBy: "/Group Containers/").last, group != path {
            return String(group.split(separator: "/").first ?? "Caches")
        }
        if name.lowercased() == "cache" { return ((parent as NSString).lastPathComponent) + " / Cache" }
        return name
    }
}

func human(_ value: Int64, compact: Bool = false) -> String {
    let units = tr("Б КБ МБ ГБ ТБ ПБ","B KB MB GB TB PB").components(separatedBy: " ")
    var n = Double(max(0, value))
    var i = 0
    while n >= 1000 && i < units.count - 1 { n /= 1000; i += 1 }
    let digits = (i == 0 || (compact && n >= 10) || n >= 1000) ? 0 : (n < 10 && !compact ? 2 : 1)
    let factor = pow(10.0, Double(digits))
    n = (n * factor).rounded() / factor
    if n >= 1000 && i < units.count - 1 { n /= 1000; i += 1 }
    let number = n.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(n)) : String(n).replacingOccurrences(of: ".", with: tr(",", "."))
    return number + " " + units[i]
}

func grouped(_ n: Int) -> String { n.formatted(.number.locale(Locale(identifier: tr("ru_RU", "en_US")))) }
func fileCountLabel(_ n: Int) -> String {
    let ru: String
    switch (n % 100, n % 10) {
    case (11...14, _): ru = "файлов"
    case (_, 1): ru = "файл"
    case (_, 2...4): ru = "файла"
    default: ru = "файлов"
    }
    return grouped(n) + " " + tr(ru, n == 1 ? "file" : "files")
}

func prettyTime(_ interval: TimeInterval) -> String {
    if interval < 1 { return tr("< 1 с", "< 1 s") }
    let t = Int(interval)
    if t >= 60 { return tr("\(t / 60) мин \(t % 60) с", "\(t / 60) m \(t % 60) s") }
    return tr("\(t) с", "\(t) s")
}

struct Snapshot: Sendable {
    let speed: SpeedResult?
    let scan: ScanResult
    let top: [DiskEntry]
    let caches: [DiskEntry]
    let cacheSize: Int64
    let elapsed: TimeInterval
    let finished: Date
    let volumeID: String
}

func sortedEntries(_ items: [DiskEntry], order: Order = .size) -> [DiskEntry] {
    items.sorted { a,b in
        if order == .count, a.fileCount != b.fileCount { return a.fileCount > b.fileCount }
        if order != .name {
            if a.bytes != b.bytes { return a.bytes > b.bytes }
            return a.path < b.path
        }
        let comparison = a.name.localizedStandardCompare(b.name)
        return comparison == .orderedSame ? a.path < b.path : comparison == .orderedAscending
    }
}

@MainActor
final class JSpaceModel: ObservableObject {
    @Published var theme: AppTheme {
        didSet { defaults.set(theme.rawValue, forKey: "appearance") }
    }
    @Published var language: AppLanguage {
        didSet { defaults.set(language.rawValue, forKey: "interfaceLanguage"); useLanguage(language) }
    }
    @Published var showStart = true
    @Published private(set) var history = [HistoryEntry]()
    @Published private(set) var diskInfo: DiskInfo?
    @Published var period = 7
    private let historyStore: ScanHistory
    var periodHistory: [HistoryEntry] {
        let start = Calendar.current.date(byAdding: .day, value: 1-period, to: Calendar.current.startOfDay(for: Date())) ?? .distantPast
        return history.filter { $0.date >= start }
    }
    func clearHistory() {
        guard let selected, !selected.isFolder else { return }
        historyStore.clear(for: selected)
        history = []
    }
    func refreshDiskInfo() async {
        guard let target = selected, !target.isFolder else { diskInfo = nil; return }
        let info = await DiskInfo.fetch(for: target)
        guard !Task.isCancelled, target.volumeID == selected?.volumeID, target.path == selectedPath else { return }
        diskInfo = info
    }
    @Published private(set) var drives = Target.list()
    @Published private(set) var folders = [Target]()
    @Published private(set) var selectedPath = "/"
    @Published private(set) var snapshot: Snapshot?
    @Published private(set) var tab: Tab = .overview
    @Published private(set) var running = false
    @Published private(set) var cancelling = false
    @Published private(set) var progress = ScanProgress(path: "", files: 0, bytes: 0)
    @Published private(set) var start = Date()
    @Published private(set) var location = "/"
    @Published private(set) var rows = [DiskEntry]()
    @Published private(set) var folderLoading = false
    @Published private(set) var scope: Scope = .all
    @Published private(set) var previousTab: Tab?
    @Published var query = "" { didSet { if query != oldValue { updateRows() } } }
    @Published var order: Order = .size { didSet { if order != oldValue { updateRows() } } }
    @Published var message: String?
    @Published var sheet: DetailSheet?
    @Published var notice: String?
    @Published var kind: FileKind? {
        didSet {
            if kind != oldValue, tab == .largest {
                if let kind { raw = snapshot?.scan.largestByKind[kind] ?? [] }
                else { raw = snapshot?.scan.largest ?? [] }
                updateRows()
            }
        }
    }

    @Published private(set) var measuring = false
    @Published private(set) var liveSpeed: SpeedResult?
    @Published var checkSpeed: Bool {
        didSet { defaults.set(checkSpeed, forKey: "checkSpeed") }
    }
    private let defaults: UserDefaults
    private var scanID = UUID()
    private var listingID = UUID()
    private var filterID = UUID()
    private var scanner: DiskScanner?
    private var raw = [DiskEntry]()
    private var recent = [String: Snapshot]()
    private var noticeTask: Task<Void,Never>?
    private var filterTask: Task<Void,Never>?
    private var mountObservers = [NSObjectProtocol]()
    var selected: Target? { (drives + folders).first { $0.path == selectedPath } }
    var canGoUp: Bool { tab == .folders && location != selectedPath }
    var cacheSize: Int64 { snapshot?.cacheSize ?? 0 }
    var sourceCount: Int { raw.count }
    var sourceBytes: Int64 { raw.reduce(0) { $0 + $1.bytes } }

    private let presentInFinder: (URL) -> Void
    init(defaults: UserDefaults = .standard, presentInFinder: ((URL) -> Void)? = nil) {
        self.presentInFinder = presentInFinder ?? { url in
            if url.path == "/" { NSWorkspace.shared.open(url) }
            else { NSWorkspace.shared.activateFileViewerSelecting([url]) }
        }
        self.defaults = defaults
        historyStore = ScanHistory(defaults: defaults)
        theme = AppTheme(rawValue: defaults.string(forKey: "appearance") ?? "") ?? .automatic
        language = AppLanguage(rawValue: defaults.string(forKey: "interfaceLanguage") ?? "") ?? .automatic
        checkSpeed = defaults.object(forKey: "checkSpeed") as? Bool ?? true
        useLanguage(language)
        let center = NSWorkspace.shared.notificationCenter
        for event in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification, NSWorkspace.didRenameVolumeNotification] {
            mountObservers.append(center.addObserver(forName: event, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.refreshTargets() }
            })
        }
        if selected == nil, let first = drives.first { selectedPath = first.path }
        if let selected { history = historyStore.entries(for: selected) }
    }

    func presentLaunch(version: String) {
        guard !running, sheet == nil, let current = ReleaseVersion(version) else { return }
        let last = defaults.string(forKey: "lastPresentedVersion").flatMap(ReleaseVersion.init)
        if let last {
            guard last < current else { return }
            sheet = .changes
        } else {
            // Previous releases recorded only whether the access panel was seen.
            sheet = defaults.bool(forKey: "reviewedAccess") ? .changes : .welcome
        }
        defaults.set(version, forKey: "lastPresentedVersion")
    }

    func invalidateResults() {
        recent.removeAll()
        snapshot = nil
        location = selectedPath
        change(.overview)
        refreshTargets()
    }

    func closeAccess() {
        defaults.set(true, forKey: "reviewedAccess")
        sheet = nil
    }

    func openPrivacy(_ allFiles: Bool) {
        let pane = allFiles ? "Privacy_AllFiles" : "Privacy_FilesAndFolders"
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?" + pane),
              NSWorkspace.shared.open(url) else {
            message = tr("Открой «Системные настройки» → «Конфиденциальность и безопасность» и выбери настройки доступа.", "Open System Settings → Privacy & Security to change access.")
            return
        }
        // macOS may require an immediate relaunch when the user grants access.
        defaults.set(true, forKey: "reviewedAccess")
    }

    func refreshTargets() {
        let old = selected
        drives = Target.list()
        folders = folders.compactMap { item in
            guard FileManager.default.fileExists(atPath: item.path) else { return nil }
            return Target.make(URL(fileURLWithPath: item.path, isDirectory: true), folder: true)
        }
        let available = (drives + folders)
        recent = recent.filter { key, snap in available.contains { $0.path == key && $0.volumeID == snap.volumeID } }
        if selected == nil || selected?.volumeID != old?.volumeID {
            scanner?.cancel()
            scanID = UUID()
            endScan()
            select(drives.first?.path ?? "/", force: true)
            toast(tr("Диск или папка больше недоступны", "Drive or folder is no longer available"))
        }
    }

    func select(_ path: String, force: Bool = false) {
        guard !running, force || path != selectedPath else { return }
        selectedPath = path
        snapshot = recent[path]
        diskInfo = nil
        history = selected.map { historyStore.entries(for: $0) } ?? []
        location = path
        change(.overview)
    }

    func chooseFolder(_ url: URL? = nil) {
        guard !running else { return }
        if let url { addFolder(url); return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.prompt = tr("Сканировать", "Scan")
        panel.message = tr("Выбери папку для анализа", "Choose a folder to scan")
        panel.begin { [weak self] response in
            if response == .OK, let url = panel.url { self?.addFolder(url) }
        }
    }

    private func addFolder(_ url: URL) {
        guard !running else { return }
        let real = url.resolvingSymlinksInPath().standardizedFileURL
        var directory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: real.path, isDirectory: &directory), directory.boolValue,
              let item = Target.make(real, folder: true) else {
            message = tr("Не удалось открыть выбранную папку. Проверь доступ к ней.", "Could not open the selected folder. Check access permissions.")
            return
        }
        if !drives.contains(where: { $0.path == item.path }) {
            folders.removeAll { $0.path == item.path }
            folders.insert(item, at: 0)
        }
        select(item.path)
        startScan()
    }

    func forget(_ path: String) {
        guard !running else { return }
        folders.removeAll { $0.path == path }
        recent[path] = nil
        if selectedPath == path { select(drives.first?.path ?? "/") }
    }

    func startScan(_ destination: Tab? = nil) {
        guard !running, sheet == nil, let target = selected else { return }
        let path = target.path
        let requested = destination ?? (showStart ? .overview : tab)
        let lastLocation = location
        let worker = DiskScanner()
        scanner = worker
        let id = UUID()
        scanID = id
        start = Date()
        progress = ScanProgress(path: path, files: 0, bytes: 0)
        cancelling = false
        let performTest = checkSpeed && !target.isFolder
        measuring = performTest
        liveSpeed = nil
        running = true
        notice = nil
        let started = ProcessInfo.processInfo.systemUptime
        let report: @Sendable (ScanProgress)->Void = { [weak self] update in
            Task { @MainActor in
                if let self, self.scanID == id, self.running { self.progress = update }
            }
        }
        Task { [weak self] in
            do {
                var speed: SpeedResult?
                if performTest {
                    speed = await Task.detached(priority: .userInitiated) {
                        SpeedTest.run(volumePath: path) { worker.isCancelled }
                    }.value
                    guard let model = self, model.scanID == id else { return }
                    if worker.isCancelled { throw CancellationError() }
                    model.measuring = false
                    model.liveSpeed = speed
                }
                let measurement = speed
                let snap = try await Task.detached(priority: .userInitiated) {
                    let result = try worker.scan(path: path, progress: report)
                    let top = sortedEntries(result.children(of: path))
                    let caches = sortedEntries(result.caches)
                    return Snapshot(speed: measurement, scan: result, top: top, caches: caches, cacheSize: caches.reduce(0) { $0 + $1.bytes },
                                    elapsed: ProcessInfo.processInfo.systemUptime - started, finished: Date(), volumeID: target.volumeID)
                }.value
                guard let self, self.scanID == id else { return }
                if self.cancelling { self.endScan(); self.toast(tr("Сканирование остановлено", "Scan stopped")); return }
                self.endScan()
                self.refreshTargets()
                guard self.selectedPath == path, self.selected?.volumeID == target.volumeID else { return }
                self.snapshot = snap
                if let current = self.selected, !current.isFolder {
                    self.historyStore.record(target: current, snapshot: snap)
                    self.history = self.historyStore.entries(for: current)
                }
                self.recent[path] = snap
                if self.recent.count > 2, let oldest = self.recent.min(by: { $0.value.finished < $1.value.finished })?.key {
                    self.recent.removeValue(forKey: oldest)
                }
                self.location = path
                if requested == .folders, lastLocation != path, FileManager.default.fileExists(atPath: lastLocation) {
                    self.openFolder(lastLocation)
                } else { self.change(requested) }
            } catch {
                guard let self, self.scanID == id else { return }
                let cancelled = self.cancelling || error is CancellationError
                self.endScan()
                if cancelled { self.toast(tr("Сканирование остановлено", "Scan stopped")) }
                else { self.message = tr("Не удалось проверить \(target.name). \(error.localizedDescription)", "Could not scan \(target.name). \(error.localizedDescription)") }
            }
        }
    }

    private func endScan() {
        measuring = false
        liveSpeed = nil
        running = false
        cancelling = false
        scanner = nil
    }
    func stop() { if running { cancelling = true; scanner?.cancel() } }

    func navigate(_ destination: Tab) {
        if snapshot == nil { startScan(destination) } else { change(destination) }
    }

    func change(_ new: Tab) {
        guard !running else { return }
        listingID = UUID()
        folderLoading = false
        showStart = snapshot == nil
        tab = new
        previousTab = nil
        location = selectedPath
        raw = []
        resetFilter()
        switch new {
        case .overview: break
        case .caches: raw = snapshot?.caches ?? []
        case .largest: raw = snapshot?.scan.largest ?? []
        case .folders: raw = snapshot?.top ?? []
        }
        updateRows()
    }

    func open(_ item: DiskEntry) {
        if item.isDirectory { openFolder(item.path) } else { reveal(item.path) }
    }

    func openFolder(_ path: String) {
        guard let snapshot, !running else { return }
        if tab != .folders { previousTab = tab }
        showStart = false
        tab = .folders
        raw = []
        resetFilter()
        location = path
        let request = UUID()
        listingID = request
        if path == selectedPath {
            folderLoading = false
            raw = snapshot.top
            updateRows()
            return
        }
        folderLoading = true
        Task { [weak self] in
            let entries = await Task.detached(priority: .userInitiated) {
                sortedEntries(snapshot.scan.children(of: path))
            }.value
            guard let self, self.listingID == request else { return }
            self.raw = entries
            self.folderLoading = false
            self.updateRows()
        }
    }

    func up() {
        if canGoUp { openFolder((location as NSString).deletingLastPathComponent) }
    }

    func setScope(_ next: Scope) { scope = next; updateRows() }
    private func resetFilter() { query = ""; order = .size; scope = .all; kind = nil; rows = [] }
    private func updateRows() {
        let source = raw, term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let category = kind, filter = scope, sort = order, mode = tab
        let id = UUID()
        filterID = id
        filterTask?.cancel()
        if term.isEmpty, category == nil, filter == .all, sort == .size {
            rows = source; return
        }
        filterTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 100_000_000)
            guard !Task.isCancelled else { return }
            let filtered = await Task.detached(priority: .userInitiated) {
                let matches = source.filter { item in
                    if let category, category != item.kind { return false }
                    if !term.isEmpty && !(mode == .folders ? item.name : item.path).localizedCaseInsensitiveContains(term)
                        && !(mode == .caches && item.cacheTitle.localizedCaseInsensitiveContains(term)) { return false }
                    switch filter {
                    case .all: return true
                    case .system: return item.systemCache
                    case .user: return !item.systemCache
                    case .creative: return item.creativeCache
                    }
                }
                if mode == .caches && sort == .name {
                    return matches.sorted { a,b in
                        let comparison = a.cacheTitle.localizedStandardCompare(b.cacheTitle)
                        return comparison == .orderedSame ? a.path < b.path : comparison == .orderedAscending
                    }
                }
                return sort == .size ? matches : sortedEntries(matches, order: sort)
            }.value
            guard let self, self.filterID == id else { return }
            self.rows = filtered
        }
    }

    func reveal(_ path: String) {
        guard FileManager.default.fileExists(atPath: path) else {
            message = tr("Объект больше не найден. Возможно, он был перемещён. Запусти сканирование снова.", "Item not found. It may have moved. Scan again.")
            return
        }
        presentInFinder(URL(fileURLWithPath: path))
    }

    func copy(_ path: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(path, forType: .string)
        toast(tr("Путь скопирован", "Path copied"))
    }

    func toast(_ text: String) {
        noticeTask?.cancel()
        notice = text
        noticeTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            if !Task.isCancelled { self?.notice = nil }
        }
    }
}
