import AppKit
import Darwin

struct InstalledApp: Identifiable, Hashable, Sendable {
    let path: String
    let bundleID: String
    let version: String
    let identity: FileIdentity
    var id: String { path }
    var name: String { ((path as NSString).lastPathComponent as NSString).deletingPathExtension }
}

enum RemovalKind: String, CaseIterable, Codable, Sendable {
    case application, cache, logs, savedState, preferences, support, container, webKit, cookies, httpStorage, scripts
    var label: String {
        switch self {
        case .application: return tr("Программа","Application")
        case .cache: return tr("Кэш","Cache")
        case .logs: return tr("Журналы","Logs")
        case .savedState: return tr("Состояние окон","Saved windows")
        case .preferences: return tr("Настройки","Preferences")
        case .support: return tr("Данные приложения","Application data")
        case .container: return tr("Контейнер с данными","Data container")
        case .webKit: return tr("Данные сайтов","Website data")
        case .cookies: return tr("Файлы cookie","Cookies")
        case .httpStorage: return tr("Данные сети","Network storage")
        case .scripts: return tr("Скрипты","Scripts")
        }
    }
    var sensitive: Bool { ![.application, .cache, .logs, .savedState].contains(self) }
}

struct FileIdentity: Hashable, Sendable {
    let device: dev_t
    let inode: ino_t
    let directory: Bool

    // Inspect ancestors as well as the leaf. Do not follow a redirected
    // Library subtree, an alias to another app, or a mounted volume.
    static func read(_ path: String, below root: String) -> Self? {
        guard path.hasPrefix(root + "/"), !path.utf8.contains(0) else { return nil }
        var attrs = stat()
        guard lstat(root, &attrs) == 0, attrs.st_mode & S_IFMT == S_IFDIR,
              URL(fileURLWithPath: root).resolvingSymlinksInPath().path == root else { return nil }
        let device = attrs.st_dev
        var current = root
        for part in path.dropFirst(root.count + 1).split(separator: "/", omittingEmptySubsequences: false) {
            guard part != ".", part != "..", !part.isEmpty else { return nil }
            current += "/" + part
            guard lstat(current, &attrs) == 0, attrs.st_dev == device else { return nil }
            let type = attrs.st_mode & S_IFMT
            guard type == S_IFDIR || (type == S_IFREG && current == path && attrs.st_nlink == 1) else { return nil }
        }
        return Self(device: device, inode: attrs.st_ino, directory: attrs.st_mode & S_IFMT == S_IFDIR)
    }
}

struct RemovalItem: Identifiable, Sendable {
    let path: String
    let kind: RemovalKind
    let identity: FileIdentity
    let bytes: Int64?
    var id: String { path }
}

struct RemovalPlan: Sendable {
    let app: InstalledApp
    let items: [RemovalItem]
    let duplicate: Bool
    let suggestions: [String]
}

struct RemovalResult: Sendable {
    var moved = [RemovalItem]()
    var failed = [String]()
}

struct UninstallCatalog: Sendable {
    let home: String
    let roots: [String]
    static let local: Self = {
        let home = FileManager.default.homeDirectoryForCurrentUser.resolvingSymlinksInPath().path
        return Self(home: home, roots: ["/Applications", home + "/Applications"])
    }()

    static func permitted(_ identifier: String) -> Bool {
        let id = identifier.lowercased()
        let components = id.split(separator: ".", omittingEmptySubsequences: false)
        return components.count >= 2 && !components.contains("") && id.utf8.count <= 200 &&
            id.utf8.allSatisfy { (97...122).contains($0) || (48...57).contains($0) || $0 == 45 || $0 == 46 || $0 == 95 } &&
            id != "com.apple" && !id.hasPrefix("com.apple.") && id != "studio.nesmeyanov.jspace"
    }

    private func readApp(_ path: String) -> InstalledApp? {
        guard let root = roots.first(where: { path.hasPrefix($0 + "/") }),
              path.lowercased().hasSuffix(".app"), path != Bundle.main.bundlePath,
              let file = FileIdentity.read(path, below: root), file.directory,
              FileIdentity.read(path + "/Contents/Info.plist", below: root)?.directory == false,
              let data = try? Data(contentsOf: URL(fileURLWithPath: path + "/Contents/Info.plist")),
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String:Any],
              info["CFBundlePackageType"] as? String == "APPL",
              let identifier = info["CFBundleIdentifier"] as? String, Self.permitted(identifier) else { return nil }
        return InstalledApp(path: path, bundleID: identifier,
                            version: info["CFBundleShortVersionString"] as? String ?? "", identity: file)
    }

    func apps() -> [InstalledApp] {
        let fm = FileManager.default
        var results = [InstalledApp]()
        func visit(_ base: String, root: String) {
            for name in (try? fm.contentsOfDirectory(atPath: base)) ?? [] where !name.hasPrefix(".") {
                let path = base + "/" + name
                if name.lowercased().hasSuffix(".app") {
                    if let app = readApp(path) { results.append(app) }
                } else if base == root, FileIdentity.read(path, below: root)?.directory == true,
                          (try? URL(fileURLWithPath: path).resourceValues(forKeys: [.isPackageKey]))?.isPackage != true {
                    visit(path, root: root)
                }
            }
        }
        for root in roots { visit(root, root: root) }
        return results.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private func paths(for app: InstalledApp) -> [(String, RemovalKind)] {
        let id = app.bundleID
        var paths: [(String, RemovalKind)] = [
            ("Caches/" + id, .cache), ("Logs/" + id, .logs),
            ("Saved Application State/" + id + ".savedState", .savedState),
            ("Preferences/" + id + ".plist", .preferences),
            ("Application Support/" + id, .support), ("Containers/" + id, .container),
            ("WebKit/" + id, .webKit), ("Cookies/" + id + ".binarycookies", .cookies),
            ("HTTPStorages/" + id, .httpStorage), ("HTTPStorages/" + id + ".binarycookies", .cookies),
            ("Application Scripts/" + id, .scripts)
        ]
        // Product-specific paths must be scoped to one app. Never include a
        // vendor parent, shared extension directories or a profile by default.
        switch id.lowercased() {
        case "com.google.chrome":
            paths.append(("Caches/Google/Chrome", .cache))
            paths.append(("Application Support/Google/Chrome", .support))
        case "com.microsoft.vscode":
            paths.append(("Application Support/Code", .support))
        default: break
        }
        return paths.map { (home + "/Library/" + $0.0, $0.1) }
    }

    private func identity(_ path: String, _ kind: RemovalKind) -> FileIdentity? {
        if kind == .application { return readApp(path)?.identity }
        guard let file = FileIdentity.read(path, below: home),
              file.directory == (kind != .preferences && kind != .cookies) else { return nil }
        return file
    }

    func plan(for app: InstalledApp, among apps: [InstalledApp], scanner: DiskScanner) throws -> RemovalPlan {
        guard apps.contains(app), readApp(app.path) == app else { throw POSIXError(.ESTALE) }
        let duplicate = apps.contains { $0.path != app.path && $0.bundleID.lowercased() == app.bundleID.lowercased() }
        var items = [RemovalItem]()
        let candidates = [(app.path, RemovalKind.application)] + (duplicate ? [] : paths(for: app))
        for (path, kind) in candidates {
            if scanner.isCancelled { throw CancellationError() }
            guard let file = identity(path, kind) else { continue }
            let bytes: Int64?
            if file.directory {
                let scan = try? scanner.scan(path: path) { _ in }
                bytes = scan?.skippedCount == 0 ? scan?.root.bytes : nil
            } else {
                var attrs = stat()
                bytes = lstat(path, &attrs) == 0 ? attrs.st_size : nil
            }
            items.append(.init(path: path, kind: kind, identity: file, bytes: bytes))
        }
        guard items.first?.kind == .application else { throw POSIXError(.ESTALE) }
        // Display-name matches can be shared by unrelated apps. Finder only.
        let suggestions = ["Caches", "Application Support", "Logs"].compactMap { folder -> String? in
            let path = home + "/Library/" + folder + "/" + app.name
            guard !duplicate, !items.contains(where: { $0.path.lowercased() == path.lowercased() }),
                  FileIdentity.read(path, below: home)?.directory == true else { return nil }
            return path
        }
        return .init(app: app, items: items, duplicate: duplicate, suggestions: suggestions)
    }

    func execute(_ plan: RemovalPlan, selected: Set<String>,
                 isRunning: (String) -> Bool = { !NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty },
                 trash: (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }) -> RemovalResult {
        var result = RemovalResult()
        let app = plan.app
        let current = apps()
        let shared = current.contains { $0.path != app.path && $0.bundleID.lowercased() == app.bundleID.lowercased() }
        let allowed = Dictionary(uniqueKeysWithValues: paths(for: app))
        let chosen = plan.items.filter { selected.contains($0.path) }
        guard current.contains(app), !chosen.isEmpty, selected.count == chosen.count,
              !isRunning(app.bundleID), chosen.allSatisfy({ item in
                  let allowedPath = item.kind == .application ? item.path == app.path :
                      !plan.duplicate && !shared && allowed[item.path] == item.kind
                  return allowedPath && identity(item.path, item.kind) == item.identity
              }) else {
            result.failed = Array(selected)
            return result
        }
        // The bundle goes first. Never remove its data if moving the app failed.
        for item in chosen {
            do {
                guard !isRunning(app.bundleID), identity(item.path, item.kind) == item.identity else { throw POSIXError(.ESTALE) }
                try trash(URL(fileURLWithPath: item.path))
                result.moved.append(item)
            } catch {
                result.failed.append(item.path)
                if item.kind == .application {
                    result.failed = chosen.map(\.path)
                    break
                }
            }
        }
        return result
    }
}
