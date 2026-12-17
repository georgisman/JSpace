import Foundation
import Darwin
import IOKit

struct DiskInfo: Equatable, Sendable {
    var identifier: String?
    var mediaName: String?
    var connection: String?
    var fileSystem: String?
    var smart: String?
    var solidState: Bool?
    var readOnly: Bool?

    var smartLabel: String {
        switch smart?.lowercased() {
        case "verified": return tr("Проверен", "Verified")
        case "failing": return tr("Обнаружена неисправность", "Failing")
        case .none: return tr("Нет данных", "Unavailable")
        default: return smart ?? "—"
        }
    }

    /// Keep both synchronous IOKit calls and diskutil waits off the UI and
    /// Swift cooperative executor. Unavailable properties are always nil.
    static func fetch(for target: Target) async -> DiskInfo {
        guard !Task.isCancelled else { return DiskInfo() }
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(returning: read(target))
            }
        }
    }

    private static func read(_ target: Target) -> DiskInfo {
        var fs = statfs()
        guard statfs(target.path, &fs) == 0 else { return DiskInfo() }
        let mount = withUnsafePointer(to: &fs.f_mntonname) {
            String(cString: UnsafeRawPointer($0).assumingMemoryBound(to: CChar.self))
        }
        guard target.isFolder || target.path == mount else { return DiskInfo() }
        let source = withUnsafePointer(to: &fs.f_mntfromname) {
            String(cString: UnsafeRawPointer($0).assumingMemoryBound(to: CChar.self))
        }
        var result = DiskInfo(fileSystem: clean(target.format))
        // The sealed startup snapshot is read-only even when its paired
        // Data volume is writable. Use the physical media flag on "/".
        if mount != "/" { result.readOnly = (fs.f_flags & UInt32(MNT_RDONLY)) != 0 }
        guard source.hasPrefix("/dev/") else { return result }
        let identifier = String(source.dropFirst(5))
        guard validIdentifier(identifier) else { return result }
        result.identifier = identifier
        let disk = result.resolveHardware(identifier) ?? identifier
        if let data = query(disk) {
            let device = parse(data)
            guard device.identifier == nil || device.identifier == disk else { return result }
            result.smart = device.smart
            result.mediaName = result.mediaName ?? device.mediaName
            result.connection = result.connection ?? device.connection
            result.solidState = result.solidState ?? device.solidState
            result.readOnly = result.readOnly ?? device.readOnly
            if disk == identifier { result.fileSystem = result.fileSystem ?? device.fileSystem }
        }
        return result
    }

    private static func validIdentifier(_ value: String) -> Bool {
        value.range(of: #"^disk[0-9]+(s[0-9]+)*$"#, options: .regularExpression) != nil
    }

    private static func clean(_ value: Any?) -> String? {
        guard let string = value as? String else { return nil }
        let text = string.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    /// APFS startup volumes may be snapshots inside a synthesized container.
    /// Walk their actual parents, never assume that the host drive is disk0.
    /// Stop at ambiguous ancestry rather than attributing one member's SMART
    /// status to a multi-device volume.
    private mutating func resolveHardware(_ name: String) -> String? {
        guard let matching = IOBSDNameMatching(kIOMainPortDefault, 0, name) else { return nil }
        var node = IOServiceGetMatchingService(kIOMainPortDefault, matching)
        guard node != IO_OBJECT_NULL else { return nil }
        defer { IOObjectRelease(node) }
        var whole: String?
        var writable: Bool?
        for _ in 0..<32 {
            func property(_ key: String) -> Any? {
                IORegistryEntryCreateCFProperty(node, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
            }
            if property("Whole") as? Bool == true,
               let bsd = Self.clean(property("BSD Name")), Self.validIdentifier(bsd) {
                whole = bsd
                writable = property("Writable") as? Bool
            }
            if let device = property("Device Characteristics") as? [String: Any] {
                mediaName = Self.clean(device["Product Name"])
                let proto = property("Protocol Characteristics") as? [String: Any]
                connection = Self.clean(proto?["Physical Interconnect"])
                switch Self.clean(device["Medium Type"]) {
                case "Solid State": solidState = true
                case "Rotational": solidState = false
                default: break
                }
                if readOnly == nil, let writable { readOnly = !writable }
                return whole
            }
            guard let parent = Self.singleParent(node) else { break }
            IOObjectRelease(node)
            node = parent
        }
        return whole
    }

    private static func singleParent(_ node: io_registry_entry_t) -> io_registry_entry_t? {
        var iterator = io_iterator_t()
        guard IORegistryEntryGetParentIterator(node, kIOServicePlane, &iterator) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }
        let parent = IOIteratorNext(iterator)
        guard parent != IO_OBJECT_NULL else { return nil }
        let another = IOIteratorNext(iterator)
        guard another == IO_OBJECT_NULL else {
            IOObjectRelease(parent)
            IOObjectRelease(another)
            return nil
        }
        return parent
    }

    /// Only the read-only "info" command runs, with a validated BSD device
    /// name. No shell, authorization prompt, or serial number storage.
    private static func query(_ id: String) -> Data? {
        guard validIdentifier(id) else { return nil }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/diskutil")
        process.arguments = ["info", "-plist", id]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let timeout = DispatchWorkItem {
            if process.isRunning { process.terminate() }
        }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 4, execute: timeout)
        defer { timeout.cancel() }
        let data = try? pipe.fileHandleForReading.readToEnd()
        process.waitUntilExit()
        return process.terminationStatus == 0 ? data : nil
    }

    static func parse(_ data: Data) -> DiskInfo {
        guard let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { return DiskInfo() }
        var status = clean(dict["SMARTStatus"])
        if let key = status?.lowercased(), ["not supported", "unsupported", "unknown", "not available", "n/a"].contains(key) {
            status = nil
        }
        let readOnly = dict["ReadOnlyMedia"] as? Bool ?? dict["ReadOnlyVolume"] as? Bool
        return DiskInfo(identifier: clean(dict["DeviceIdentifier"]),
                        mediaName: clean(dict["MediaName"]) ?? clean(dict["IORegistryEntryName"]),
                        connection: clean(dict["BusProtocol"]),
                        fileSystem: clean(dict["FilesystemName"]) ?? clean(dict["FilesystemType"]),
                        smart: status, solidState: dict["SolidState"] as? Bool, readOnly: readOnly)
    }
}
