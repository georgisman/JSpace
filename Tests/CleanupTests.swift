import Foundation

@main
struct CleanupTests {
    static func main() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("JSpace-Cleanup-" + UUID().uuidString)
        try fm.createDirectory(at: base, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: base) }
        let home = base.resolvingSymlinksInPath().path
        let root = home + "/Applications", library = home + "/Library"
        let catalog = UninstallCatalog(home: home, roots: [root])
        let identifier = "org.example.Studio"
        func folder(_ path: String) throws { try fm.createDirectory(atPath: path, withIntermediateDirectories: true) }
        func fakeApp(_ name: String, _ id: String) throws {
            let path = root + "/" + name + ".app/Contents"
            try folder(path)
            let data = try PropertyListSerialization.data(fromPropertyList: ["CFBundleIdentifier":id,"CFBundlePackageType":"APPL"], format:.xml,options:0)
            try data.write(to: URL(fileURLWithPath: path + "/Info.plist"))
        }
        try fakeApp("Studio",identifier)
        try fakeApp("JSpace","studio.nesmeyanov.JSpace")
        try fakeApp("Finder","COM.Apple.Finder")
        try fakeApp("Bad","../com.apple.finder")
        try fm.createSymbolicLink(atPath: root + "/Alias.app", withDestinationPath: root + "/Studio.app")
        let cache = library + "/Caches/" + identifier
        let support = library + "/Application Support/" + identifier
        try folder(cache)
        try folder(cache + "2")
        try folder(library + "/Caches/Studio")
        try folder(library + "/Group Containers/" + identifier)
        try folder(support)
        try folder(library + "/Logs")
        try fm.createSymbolicLink(atPath: library + "/Logs/" + identifier, withDestinationPath: support)
        try fm.createSymbolicLink(atPath: library + "/Containers", withDestinationPath: library + "/Caches")
        try Data([1, 2, 3]).write(to: URL(fileURLWithPath: cache + "/file"))
        let apps = catalog.apps()
        precondition(apps.count == 1 && apps[0].bundleID == identifier)
        let plan = try catalog.plan(for: apps[0], among: apps, scanner: DiskScanner())
        precondition(plan.items.map(\.kind) == [.application, .cache, .support])
        precondition(plan.suggestions == [library + "/Caches/Studio"])
        precondition(plan.items[2].kind.sensitive && !plan.items[1].kind.sensitive)
        let selected = Set(plan.items.map(\.path))
        var sent = [String]()
        let running = catalog.execute(plan, selected: selected, isRunning: { _ in true }, trash: { sent.append($0.path) })
        precondition(running.moved.isEmpty && sent.isEmpty)
        let denied = catalog.execute(plan, selected: selected, isRunning: { _ in false }, trash: { u in
            sent.append(u.path)
            throw POSIXError(.EACCES)
        })
        precondition(sent == [apps[0].path] && denied.failed.count == selected.count)
        sent = []
        let partial = catalog.execute(plan, selected: selected, isRunning: { _ in false }, trash: { u in
            if u.path == support { throw POSIXError(.EACCES) }
            sent.append(u.path)
        })
        precondition(partial.failed == [support] && sent == [apps[0].path, cache])
        sent = []
        let forged = catalog.execute(plan, selected: [home], isRunning: { _ in false }, trash: { sent.append($0.path) })
        precondition(forged.moved.isEmpty && sent.isEmpty)
        try fm.moveItem(atPath: cache, toPath: cache + "-old")
        try folder(cache)
        let replaced = catalog.execute(plan, selected: selected, isRunning: { _ in false }, trash: { sent.append($0.path) })
        precondition(replaced.moved.isEmpty && sent.isEmpty)
        try fakeApp("Second", identifier)
        let both = catalog.apps()
        let second = try catalog.plan(for: apps[0], among: both, scanner: DiskScanner())
        precondition(second.duplicate && second.items.count == 1 && second.suggestions.isEmpty)
        let destination = home + "/TestTrash"
        try folder(destination)
        let result = catalog.execute(second, selected: [apps[0].path], isRunning: { _ in false }, trash: { url in
            try fm.moveItem(atPath: url.path, toPath: destination + "/" + url.lastPathComponent)
        })
        precondition(result.moved.count == 1 && fm.fileExists(atPath: destination + "/Studio.app") && fm.fileExists(atPath: support))
        print("PASS  isolated app inventory, exact matches, links, duplicate IDs, stale plans, running apps, partial failures and simulated Trash")

        try fakeApp("Chrome", "com.google.Chrome")
        try folder(library + "/Caches/Google/Chrome")
        try folder(library + "/Application Support/Google/Chrome")
        try folder(library + "/Application Support/Google/Chrome Canary")
        let updatedApps = catalog.apps()
        let chrome = updatedApps.first { $0.bundleID == "com.google.Chrome" }!
        let chromePlan = try catalog.plan(for: chrome, among: updatedApps, scanner: DiskScanner())
        precondition(chromePlan.items.map(\.kind) == [.application, .cache, .support])
        precondition(chromePlan.items.last!.kind.sensitive)
        precondition(chromePlan.items.dropFirst().allSatisfy { $0.path.hasSuffix("/Google/Chrome") })
        print("PASS  exact vendor rules exclude sibling products and protect profiles")

        let data = CleanupStatistics.payload(plan.items, app: identifier)!
        let event = try JSONDecoder().decode(CleanupStatistics.Event.self, from: data)
        precondition(event.family == .other && event.categories == [.application, .cache, .support])
        precondition(CleanupStatistics.payload([], app: identifier) == nil)
        precondition(!String(decoding: data, as: UTF8.self).contains(identifier))
        precondition(!String(decoding: data, as: UTF8.self).contains(home))
        precondition(CleanupStatistics.endpoint == nil)
        print("PASS  reporting is off and the optional payload contains only allowlisted categories")

        for path in ["/System", "/usr/lib/test", "/Library/Caches/thing","/private/var/foo","/Volumes/Other/System/Library"] {
            precondition(PathGuide.classify(path) == .system)
        }
        precondition(PathGuide.classify("/Users/x/Library/Containers/app/Data/Library/Caches", cache: true) == .personal)
        precondition(PathGuide.classify("/Users/x/Library/Caches/app") == .cache)
        precondition(PathGuide.classify("/Users/x/Pictures/L.photoslibrary/A") == .personal)
        precondition(PathGuide.classify("/Users/x/Downloads/Systematic") == .ordinary)
        let samples = (1...30).map { i in
            DiskEntry(path: "/Users/test/Movies/\(i)", isDirectory: false, bytes: Int64(i * 5000), fileCount: 1, kind: .video)
        }
        let outlier = DiskEntry(path:"/Users/test/Library/Caches/editor",isDirectory:true,bytes:9_000_000_000,fileCount:10943,kind:.other)
        let system = DiskEntry(path:"/Library/Caches/mac",isDirectory:true,bytes:99_000_000_000,fileCount:1200,kind:.other)
        let insights = LocalInsights(caches:[system,outlier],files:samples)
        precondition(insights.trained && insights.count == 31 && insights.findings.first?.id == outlier.path)
        precondition(insights.findings.allSatisfy { $0.distance.isFinite && $0.peers > 0 })
        precondition(insights.findings.map(\.id) == LocalInsights(caches:[outlier],files:samples.reversed()).findings.map(\.id))
        precondition(!LocalInsights(caches:[outlier],files:[]).trained)
        print("PASS  protected paths, local Kohonen ranking, repeatability and small-sample fallback")
    }
}
