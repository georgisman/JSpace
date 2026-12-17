import Foundation

private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var calls = 0
    func increment() -> Int {
        lock.withLock {
            calls += 1
            return calls
        }
    }
}

@main
struct SpeedTests {
    static func main() throws {
        let fm = FileManager.default
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
            .appendingPathComponent("Тест-" + UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: root) }
        let control = root.appendingPathComponent("control")
        let bytes = Data("untouched".utf8)
        try bytes.write(to: control)
        func checkClean() throws {
            let names = try fm.contentsOfDirectory(atPath: root.path)
            let data = try Data(contentsOf: control)
            precondition(names == ["control"] && data == bytes)
        }
        func skipped(_ result: SpeedResult) {
            precondition(result.note != nil && result.readMBps == nil && result.writeMBps == nil)
        }
        let stopped = SpeedTest.run(volumePath: "/") { true }
        let readOnly = SpeedResult(readMBps: nil, writeMBps: nil,
                                   note: SpeedTest.skipReason(local: true, readOnly: true, freeBytes: 5e9))
        let cleanup = SpeedResult(readMBps: nil, writeMBps: nil, note: "Не удалось убрать пустой файл .jspace-example")
        useLanguage(.en)
        precondition(stopped.localizedNote == "Speed test stopped" && stopped.note == "Замер остановлен")
        precondition(readOnly.localizedNote == "This disk is read-only")
        precondition(cleanup.localizedNote == "Could not remove the empty file .jspace-example")
        useLanguage(.ru)
        for saved in [stopped, readOnly, cleanup] {
            precondition(saved.localizedNote == saved.note)
        }
        print("PASS  stored speed results follow the selected language and retain the original note")
        precondition(SpeedTest.skipReason(local: true, readOnly: false, freeBytes: 2e9) == nil)
        precondition(SpeedTest.skipReason(local: true, readOnly: false, freeBytes: 2e9 - 1) != nil)
        precondition(SpeedTest.skipReason(local: true, readOnly: true, freeBytes: 5e9) != nil)
        precondition(SpeedTest.skipReason(local: false, readOnly: false, freeBytes: 5e9) != nil)
        for path in [root.path, "/Volumes/", "/Volumes/..", "/Volumes/.", "/Volumes/a/b", "/Volumes/a\0b"] {
            skipped(SpeedTest.run(volumePath: path) { false })
        }
        skipped(SpeedTest.runFixture(directory: root.path, allowedMounts: ["/wrong"]) { false })
        skipped(SpeedTest.runFixture(directory: root.appendingPathComponent("missing").path) { false })
        try checkClean()
        print("PASS  low space, read-only, remote, invalid root, missing and mismatched volume")
        for threshold in [1, 8, 72, 140] {
            let calls = Counter()
            let result = SpeedTest.runFixture(directory: root.path) {
                let step = calls.increment()
                if step == 5 {
                    let names = try? FileManager.default.contentsOfDirectory(atPath: root.path)
                    precondition(names == ["control"], "File must be unlinked before any writes")
                }
                return step >= threshold
            }
            skipped(result)
            precondition(result.note == "Замер остановлен")
            try checkClean()
        }
        print("PASS  preflight, preparation, write and read cancellation, no residue")
        let result = SpeedTest.runFixture(directory: root.path) { false }
        guard let write = result.writeMBps, let read = result.readMBps,
              write > 0, read > 0, write.isFinite, read.isFinite, result.note == nil, result.localizedNote == nil else {
            fatalError(result.note ?? "Invalid speeds")
        }
        try checkClean()
        print("PASS  64 MiB sequential write + fsync and read, positive MB/s, existing data unchanged")
    }
}
