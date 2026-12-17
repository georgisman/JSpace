import Foundation
import Darwin

struct SpeedResult: Sendable {
    let readMBps: Double?
    let writeMBps: Double?
    let note: String?

    // Snapshots may outlive the selected interface language.
    var localizedNote: String? {
        guard let note else { return nil }
        let english: String
        let cleanupPrefix = "Не удалось убрать пустой файл "
        switch note {
        case "Замер остановлен": english = "Speed test stopped"
        case "Диск недоступен или отключён": english = "Disk unavailable or disconnected"
        case "Нет доступа для записи тестового файла": english = "No permission to write the test file"
        case "Замер доступен при проверке диска целиком": english = "Speed tests require a full disk scan"
        case "Замер доступен только на локальном диске": english = "Speed tests require a local disk"
        case "Диск доступен только для чтения": english = "This disk is read-only"
        case "Для замера нужно хотя бы 2 ГБ свободного места": english = "The test needs at least 2 GB of free space"
        case "Диск не поддерживает замер без файлового кэша": english = "This disk does not support uncached tests"
        case "Замер занял больше 15 секунд": english = "The test exceeded 15 seconds"
        case "Ошибка тестовой записи": english = "Test write failed"
        case "Ошибка тестового чтения": english = "Test read failed"
        case "Не удалось подтвердить запись": english = "Could not flush the test data to disk"
        case "Недостаточно данных для замера": english = "Insufficient data for a speed test"
        case _ where note.hasPrefix(cleanupPrefix):
            english = "Could not remove the empty file " + note.dropFirst(cleanupPrefix.count)
        default: return note
        }
        return tr(note, english)
    }

    fileprivate static func skipped(_ message: String) -> Self {
        Self(readMBps: nil, writeMBps: nil, note: message)
    }
}

/// Short, local sequential test. The scanner can proceed on any error.
/// Timings exclude allocation and randomization. Write time includes fsync.
enum SpeedTest {
    private static let block = 1 << 20
    private static let length = 64 * block
    private static let stopped = SpeedResult.skipped("Замер остановлен")
    private static let unavailable = SpeedResult.skipped("Диск недоступен или отключён")
    private static let noWrite = SpeedResult.skipped("Нет доступа для записи тестового файла")

    static func run(volumePath: String, cancelled: @escaping @Sendable () -> Bool) -> SpeedResult {
        if cancelled() { return stopped }
        if volumePath == "/" {
            // macOS may report the writable half of the startup disk as Data.
            let temp = FileManager.default.temporaryDirectory.path
            return measure(directory: temp, allowedMounts: ["/", "/System/Volumes/Data"],
                           cancelled: cancelled)
        }
        let prefix = "/Volumes/"
        let name = volumePath.dropFirst(prefix.count)
        guard volumePath.hasPrefix(prefix), !name.isEmpty, name != ".", name != "..",
              !name.contains("/"), !name.utf8.contains(0) else {
            return .skipped("Замер доступен при проверке диска целиком")
        }
        return measure(directory: volumePath, allowedMounts: [volumePath], cancelled: cancelled)
    }

    static func skipReason(local: Bool, readOnly: Bool, freeBytes: Double) -> String? {
        if !local { return "Замер доступен только на локальном диске" }
        if readOnly { return "Диск доступен только для чтения" }
        if freeBytes < 2_000_000_000 { return "Для замера нужно хотя бы 2 ГБ свободного места" }
        return nil
    }

    #if JSPACE_SPEED_TESTS
    // Compiled exclusively into the test runner. Never writes to a volume root.
    static func runFixture(directory: String, allowedMounts: [String]? = nil,
                           cancelled: @escaping @Sendable () -> Bool) -> SpeedResult {
        measure(directory: directory, allowedMounts: allowedMounts, cancelled: cancelled)
    }
    #endif

    private static func measure(directory: String, allowedMounts: [String]?,
                                cancelled: @escaping @Sendable () -> Bool) -> SpeedResult {
        // Foundation may shorten /private/var and /private/tmp. Resolve just
        // these known aliases before opening with O_NOFOLLOW_ANY.
        let path = (directory.hasPrefix("/var/") || directory.hasPrefix("/tmp/")) ? "/private" + directory : directory
        let dir = open(path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW_ANY | O_CLOEXEC)
        guard dir >= 0 else { return errno == EACCES || errno == EPERM ? noWrite : unavailable }
        defer { close(dir) }
        var disk = statfs()
        guard fstatfs(dir, &disk) == 0 else { return unavailable }
        let mount = withUnsafePointer(to: &disk.f_mntonname) {
            String(cString: UnsafeRawPointer($0).assumingMemoryBound(to: CChar.self))
        }
        // Check the open descriptor, then create relative to the same descriptor.
        // An ejected drive's leftover mount directory must never use startup space.
        if let allowedMounts, !allowedMounts.contains(mount) { return unavailable }
        if let reason = skipReason(local: (disk.f_flags & UInt32(MNT_LOCAL)) != 0,
                                   readOnly: (disk.f_flags & UInt32(MNT_RDONLY)) != 0,
                                   freeBytes: Double(disk.f_bavail) * Double(disk.f_bsize)) {
            return .skipped(reason)
        }
        if cancelled() { return stopped }
        let name = ".jspace-" + UUID().uuidString
        let fd = openat(dir, name, O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC | O_RDWR, mode_t(0o600))
        guard fd >= 0 else { return noWrite }
        defer { close(fd) }
        // Unlink while the file is still empty. Closing the final descriptor
        // reclaims the allocation on success, error, cancellation or process exit.
        while unlinkat(dir, name, 0) != 0 {
            if errno == EINTR { continue }
            return .skipped("Не удалось убрать пустой файл " + name)
        }
        guard fcntl(fd, F_NOCACHE, 1) == 0 else {
            return .skipped("Диск не поддерживает замер без файлового кэша")
        }

        let buffer = UnsafeMutableRawPointer.allocate(byteCount: length, alignment: Int(getpagesize()))
        defer { buffer.deallocate() }
        for offset in stride(from: 0, to: length, by: block) {
            if cancelled() { return stopped }
            arc4random_buf(buffer.advanced(by: offset), block)
        }
        var writeSpeed: Double?
        let deadline = DispatchTime.now().uptimeNanoseconds + 15_000_000_000
        for writing in [true, false] {
            let start = DispatchTime.now().uptimeNanoseconds
            var offset = 0
            while offset < length {
                if cancelled() { return stopped }
                if DispatchTime.now().uptimeNanoseconds > deadline {
                    return SpeedResult(readMBps: nil, writeMBps: writeSpeed, note: "Замер занял больше 15 секунд")
                }
                let address = buffer.advanced(by: offset)
                let count = min(block, length - offset)
                let done = writing ? pwrite(fd, address, count, off_t(offset))
                                   : pread(fd, address, count, off_t(offset))
                if done < 0 && errno == EINTR { continue }
                guard done > 0 else {
                    return SpeedResult(readMBps: nil, writeMBps: writeSpeed,
                                       note: writing ? "Ошибка тестовой записи" : "Ошибка тестового чтения")
                }
                offset += done
            }
            if cancelled() { return stopped }
            if writing {
                while fsync(fd) != 0 {
                    if cancelled() { return stopped }
                    if errno != EINTR { return .skipped("Не удалось подтвердить запись") }
                }
            }
            let elapsed = DispatchTime.now().uptimeNanoseconds - start
            guard elapsed > 0 else { return .skipped("Недостаточно данных для замера") }
            let mbps = Double(length) * 1_000 / Double(elapsed)
            if writing { writeSpeed = mbps }
            else { return SpeedResult(readMBps: mbps, writeMBps: writeSpeed, note: nil) }
        }
        return unavailable
    }
}
