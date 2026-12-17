import Foundation

@main
struct HistoryTests {
    @MainActor static func main() async throws {
        let suite = "test.jspace.history." + UUID().uuidString
        let preferences = UserDefaults(suiteName: suite)!
        defer { preferences.removePersistentDomain(forName: suite) }
        let history = ScanHistory(defaults: preferences)
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("history-test-" + UUID().uuidString)
        let file = root.appendingPathComponent("Library/Caches/secret-photo/editor.bin")
        try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        func target(_ id: String, _ free: Int64 = 70_000_000, folder: Bool = false) -> Target {
            Target(path: root.path, name: "private-name", volumeID: id, total: 100_000_000,
                   free: free, format: "APFS", isFolder: folder, inside: true)
        }
        let id = "/Volumes/private-name#1122"
        let first = target(id)
        let second = target(id, 74_000_000)
        let other = target("other")
        let folder = target(id, folder: true)
        try Data(repeating: 3, count: 8192).write(to: file)
        let a = try DiskScanner().scan(path: root.path) { _ in }
        try Data(repeating: 1, count: 65_536).write(to: file)
        let b = try DiskScanner().scan(path: root.path) { _ in }

        func snapshot(_ scan: ScanResult, _ target: Target, _ tick: Int) -> Snapshot {
            Snapshot(speed: nil, scan: scan, top: [], caches: scan.caches,
                     cacheSize: scan.caches.reduce(0) { $0 + $1.bytes }, elapsed: 0.1,
                     finished: Date(timeIntervalSinceReferenceDate: Double(tick)), volumeID: target.volumeID)
        }
        history.record(target: first, snapshot: snapshot(a, first, 1))
        history.record(target: second, snapshot: snapshot(b, second, 2))
        history.record(target: second, snapshot: snapshot(b, second, 2)) // same completion
        history.record(target: first, snapshot: snapshot(a, other, 3)) // disconnected target
        history.record(target: folder, snapshot: snapshot(a, folder, 4))
        let rows = ScanHistory(defaults: preferences).entries(for: first)
        precondition(rows.count == 2 && rows[0].files == 1 && rows[0].date < rows[1].date)
        precondition(rows[0].usedDelta == nil && rows[0].scannedDelta == nil && rows[0].cachesDelta == nil)
        precondition(rows[1].usedDelta == -4_000_000)
        precondition(rows[1].scannedDelta == b.root.bytes - a.root.bytes)
        precondition(rows[1].cachesDelta == b.root.bytes - a.root.bytes)
        precondition(history.entries(for: folder).isEmpty && history.entries(for: other).isEmpty)
        guard let raw = preferences.data(forKey: "scanHistory.v1") else { fatalError("Missing history") }
        for sensitive in [id, root.path, "private-name", "secret-photo", "editor.bin"] {
            precondition(raw.range(of: Data(sensitive.utf8)) == nil)
        }
        history.record(target: other, snapshot: snapshot(a, other, 3))
        history.clear(for: first)
        precondition(history.entries(for: first).isEmpty && history.entries(for: other).count == 1)
        for i in 0...120 { history.record(target: first, snapshot: snapshot(b, first, i)) }
        let limited = history.entries(for: first)
        precondition(limited.count == 120 && limited[0].date.timeIntervalSinceReferenceDate == 1)
        precondition(limited[0].usedDelta == nil && limited[1].usedDelta == 0)
        for i in 0..<16 {
            let recent = target("recent-\(i)")
            history.record(target: recent, snapshot: snapshot(a, recent, i))
        }
        precondition(history.entries(for: first).isEmpty)
        precondition(history.entries(for: target("recent-15")).count == 1)
        preferences.set(Data([0]), forKey: "scanHistory.v1")
        precondition(history.entries(for: first).isEmpty)
        history.record(target: first, snapshot: snapshot(a, first, 1))
        precondition(history.entries(for: first).count == 1)
        print("PASS  per-volume scan history, deltas, privacy, retention and clearing")

        func parse(_ values: [String:Any], format: PropertyListSerialization.PropertyListFormat = .xml) throws -> DiskInfo {
            DiskInfo.parse(try PropertyListSerialization.data(fromPropertyList: values, format: format, options: 0))
        }
        let disk = try parse(["DeviceIdentifier": "disk0", "FilesystemName": "APFS",
                              "BusProtocol": "PCI-Express", "SolidState": true, "ReadOnlyMedia": false,
                              "MediaName": "Sample SSD", "SMARTStatus": "Verified"])
        precondition(disk.identifier == "disk0" && disk.fileSystem == "APFS")
        precondition(disk.solidState == true && disk.readOnly == false && disk.smart == "Verified")
        precondition(disk.connection == "PCI-Express" && disk.mediaName == "Sample SSD")
        let warning = try parse(["SMARTStatus": "Failing"], format: .binary)
        precondition(warning.smart == "Failing")
        for value in ["Not Supported", "unknown", "  ", "Unsupported"] {
            let unavailable = try parse(["SMARTStatus": value])
            precondition(unavailable.smart == nil)
        }
        precondition(DiskInfo.parse(Data([1, 0])) == DiskInfo())
        print("PASS  diskutil plist parsing, unavailable and failing SMART status")
    }
}
