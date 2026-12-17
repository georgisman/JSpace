import Foundation
import Darwin

enum FileKind: String, CaseIterable, Sendable {
    case photo, video, audio, archives, documents, apps, other
    static let extensions: [String:FileKind] = {
        var ext = [String:FileKind]()
        func register(_ kind: FileKind, _ items: String) {
            for item in items.split(separator: " ") { ext[String(item)] = kind }
        }
        register(.photo, "jpg jpeg heic heif tiff tif crw cr2 cr3 png gif arw raw dng nef nrw raf rw2 orf srw sr2 pef x3f rwl 3fr iiq fff mos mrw srf dcr erf mef kdc jpg2 jp2 bmp webp avif psd psb jxl hdr exr ico")
        register(.video, "mov mp4 avi mpg mpeg vob mkv mts m2ts m4v webm braw r3d lrv flv wmv mxf dv m2v 3gp hevc h264 h265 ts")
        register(.audio, "mp3 wav ogg flac alac aac m4a m4b aif aiff ape opus dts ac3 cda caf dsf dff wma")
        register(.archives, "zip rar 7z tar bz2 gz xz zst tgz dmg iso pkg xip vmdk vdi sparseimage img")
        register(.documents, "doc docx xls xlsx ppt pptx pdf key numbers pages txt csv rtf md json html xml ppt odt epub ai eps indd svg xmp")
        register(.apps, "dylib ipa app exe framework bundle kext")
        return ext
    }()
    static func classify(_ cName: UnsafePointer<CChar>, _ inApp: Bool) -> FileKind {
        if inApp { return .apps }
        guard let dot = strrchr(cName, 46), strlen(dot) <= 14 else { return .other }
        return extensions[String(cString: dot.advanced(by: 1)).lowercased()] ?? .other
    }
}
struct DiskEntry: Sendable {
    let path: String
    let isDirectory: Bool
    let bytes: Int64
    let fileCount: Int
    let kind: FileKind
}
struct ScanProgress: Sendable { let path: String; let files: Int; let bytes: Int64 }
private func appendName(_ parent: String, _ name: String) -> String {
    parent == "/" ? parent + name : parent + "/" + name
}
private func isIgnored(_ path: String) -> Bool {
    switch path {
    case "/System/Volumes", "/dev", "/net", "/Volumes", "/home", "/Network", "/automount": return true
    default: return false
    }
}

private struct Folder {
    let path: String
    let parent: Int
    let isApp: Bool
    let isCache: Bool
    let splitCache: Bool
    var bytes: Int64 = 0
    var count = 0
    func entry() -> DiskEntry {
        DiskEntry(path: path, isDirectory: true, bytes: bytes, fileCount: count, kind: isApp ? .apps : .other)
    }
}

private final class Listing {
    let result: ScanResult
    let path: String
    let app: Bool
    var rows = [DiskEntry]()
    init(result: ScanResult, path: String, app: Bool) { self.result = result; self.path = path; self.app = app }
}

final class ScanResult: @unchecked Sendable {
    let root: DiskEntry
    let categories: [FileKind:Int64]
    let largest: [DiskEntry]
    let largestByKind: [FileKind:[DiskEntry]]
    let caches: [DiskEntry]
    let skippedCount: Int
    let skippedPaths: [String]
    fileprivate let volume: Int32
    fileprivate let lookup: [String:Int]
    fileprivate let dirs: [Folder]
    fileprivate let links: [UInt64:String]
    fileprivate init(_ state: WalkState) {
        root = state.dirs[0].entry()
        categories = state.categories
        largestByKind = state.heaps.mapValues { $0.largest.sorted { $0.bytes > $1.bytes } }
        largest = Array(largestByKind.values.flatMap { $0 }.sorted { $0.bytes > $1.bytes }.prefix(1000))
        caches = state.caches.sorted { $0.bytes > $1.bytes }
        skippedCount = state.skipped
        skippedPaths = state.skips
        volume = state.volume
        lookup = state.lookup
        dirs = state.dirs
        links = state.links
    }
    func children(of path: String) -> [DiskEntry] {
        guard let index = lookup[path] else { return [] }
        let listing = Listing(result: self, path: path, app: dirs[index].isApp)
        _ = jspace_list(path, volume, Unmanaged.passUnretained(listing).toOpaque()) { ctx, cName, type, bytes, link in
            guard let cName, let ctx else { return 1 }
            let listing = Unmanaged<Listing>.fromOpaque(ctx).takeUnretainedValue()
            let full = appendName(listing.path, String(cString: cName))
            if type == JSPACE_DIR, let idx = listing.result.lookup[full] {
                listing.rows.append(listing.result.dirs[idx].entry())
            } else if type == JSPACE_FILE {
                if link != 0, let first = listing.result.links[link], first != full { return 1 }
                listing.rows.append(DiskEntry(path: full, isDirectory: false, bytes: bytes, fileCount: 1,
                                              kind: FileKind.classify(cName, listing.app)))
            }
            return 1
        }
        return listing.rows
    }
}

// Retain the biggest files per category. A drive full of video should not
// make its photos invisible when opening the photo segment in the chart.
private final class LargestFiles {
    var largest = [DiskEntry]()
    func accepts(_ bytes: Int64) -> Bool { largest.count < 1000 || bytes > largest[0].bytes }
    func addLargest(_ item: DiskEntry) {
        if largest.count < 1000 {
            var j = largest.count
            largest.append(item)
            while j > 0 && largest[(j-1)/2].bytes > item.bytes {
                largest[j] = largest[(j-1)/2]
                j = (j-1)/2
            }
            largest[j] = item
        } else if item.bytes > largest[0].bytes {
            var j = 0
            while j * 2 + 1 < largest.count {
                var child = j * 2 + 1
                if child + 1 < largest.count && largest[child+1].bytes < largest[child].bytes { child += 1 }
                if largest[child].bytes >= item.bytes { break }
                largest[j] = largest[child]
                j = child
            }
            largest[j] = item
        }
    }
}

private final class WalkState {
    let volume: Int32
    let scanner: DiskScanner
    let progress: @Sendable (ScanProgress) -> Void
    var dirs = [Folder]()
    var lookup = [String:Int]()
    var links = [UInt64:String]()
    let heaps = Dictionary(uniqueKeysWithValues: FileKind.allCases.map { ($0, LargestFiles()) })
    var categories = [FileKind:Int64]()
    var caches = [DiskEntry]()
    var skipped = 0
    var skips = [String]()
    var total: Int64 = 0
    var files = 0
    var last: Double = 0
    var index = 0
    var current: Folder
    var localBytes: Int64 = 0
    var localFiles = 0
    var touched = 0
    init(_ device: Int32, _ root: String, _ scanner: DiskScanner, _ callback: @escaping @Sendable (ScanProgress) -> Void) {
        volume = device
        self.scanner = scanner
        progress = callback
        current = Self.folder(root, parent: nil, index: -1)
        dirs = [current]
        lookup[root] = 0
    }
    static func folder(_ path: String, parent: Folder?, index: Int) -> Folder {
        let p = path.lowercased()
        let split = p.hasSuffix("/library/caches") || (p.hasSuffix("/c") && p.contains("/var/folders/"))
        let container = p.hasSuffix("/data/library/caches") && p.contains("/library/containers/")
        let preview = p.hasSuffix("previews.lrdata") && !p.hasSuffix("smart previews.lrdata")
        let insideCache = parent == nil && (p.contains("/library/caches/") || p.contains("/.cache/"))
        let known = container || preview || insideCache || p.hasSuffix("/media cache files") || p.hasSuffix("/media cache") ||
            p.hasSuffix("/adobe/cameraraw/cache") || p.hasSuffix("/camera raw/cache") ||
            p.hasSuffix("/cacheclip") || p.hasSuffix("/peak files") && p.contains("/adobe/") ||
            p.contains("/adobe/") && p.contains("/disk cache - ") ||
            p.hasSuffix("/captureone/cache") || p.hasSuffix("/capture one/cache") ||
            p.hasSuffix("/render files") && p.contains(".fcpbundle/") ||
            p.hasSuffix("/deriveddata") && p.contains("/developer/xcode/") ||
            (p.hasSuffix("/cache") || p.hasSuffix("/code cache") || p.hasSuffix("/gpucache")) &&
                (p.contains("/application support/") || p.contains("/.cache/")) ||
            p.hasSuffix("/.cache") || p.hasSuffix("/var/cache") ||
            p.hasSuffix("/caches") && p.contains("/library/group containers/")
        let cache = (parent?.isCache ?? false) || (parent?.splitCache ?? false) || known
        return Folder(path: path, parent: index, isApp: (parent?.isApp ?? false) || p.hasSuffix(".app"),
                      isCache: cache, splitCache: !cache && split)
    }
    func skip(_ path: String) {
        skipped += 1
        if skips.count < 150 { skips.append(path) }
    }
    func tick() -> Bool {
        if scanner.isCancelled { return false }
        let now = ProcessInfo.processInfo.systemUptime
        if now - last >= 0.18 {
            last = now
            progress(ScanProgress(path: current.path, files: files, bytes: total))
        }
        return true
    }
    func visit(_ name: UnsafePointer<CChar>, _ type: Int32, _ bytes: Int64, _ link: UInt64) -> Int32 {
        touched &+= 1
        if touched % 2048 == 0 && !tick() { return 0 }
        if type != JSPACE_FILE {
            let path = appendName(current.path, String(cString: name))
            if type != JSPACE_DIR { skip(path); return 1 }
            if isIgnored(path) || lookup[path] != nil { return 1 }
            let next = Self.folder(path, parent: current, index: index)
            lookup[path] = dirs.count
            dirs.append(next)
            return 1
        }
        if link != 0 {
            if links[link] != nil { return 1 }
            links[link] = appendName(current.path, String(cString: name))
        }
        let kind = FileKind.classify(name, current.isApp)
        categories[kind, default: 0] += bytes
        files += 1
        total += bytes
        localBytes += bytes
        localFiles += 1
        let heap = heaps[kind]!
        if current.splitCache || heap.accepts(bytes) {
            let row = DiskEntry(path: appendName(current.path, String(cString: name)),
                                isDirectory: false, bytes: bytes, fileCount: 1, kind: kind)
            if current.splitCache { caches.append(row) }
            heap.addLargest(row)
        }
        return 1
    }
    func run() throws -> ScanResult {
        // Parents always precede their children. Enumerate once, then add
        // directory totals in reverse order without retaining every filename.
        while index < dirs.count {
            current = dirs[index]
            if index % 32 == 0 && !tick() { throw CancellationError() }
            localFiles = 0
            localBytes = 0
            let code = jspace_list(current.path, volume, Unmanaged.passUnretained(self).toOpaque()) { ctx, name, type, bytes, link in
                guard let ctx, let name else { return 1 }
                return Unmanaged<WalkState>.fromOpaque(ctx).takeUnretainedValue().visit(name, type, bytes, link)
            }
            if code == ECANCELED { throw CancellationError() }
            if code != 0 && (index == 0 || code != EXDEV) {
                if index == 0 { throw NSError(domain: NSPOSIXErrorDomain, code: Int(code)) }
                skip(current.path)
            }
            dirs[index].bytes = localBytes
            dirs[index].count = localFiles
            index += 1
        }
        for i in dirs.indices.reversed() {
            if i % 2048 == 0 && !tick() { throw CancellationError() }
            let child = dirs[i]
            if child.isCache && child.count > 0 && (i == 0 || !dirs[child.parent].isCache) {
                caches.append(child.entry())
            }
            if i != 0 {
                dirs[child.parent].bytes += child.bytes
                dirs[child.parent].count += child.count
            }
        }
        progress(ScanProgress(path: dirs[0].path, files: files, bytes: total))
        return ScanResult(self)
    }
}

final class DiskScanner: @unchecked Sendable {
    private let guardLock = NSLock()
    private var stopped = false
    var isCancelled: Bool { guardLock.withLock { stopped } }
    func cancel() { guardLock.withLock { stopped = true } }
    func scan(path: String, progress: @escaping @Sendable (ScanProgress)->Void) throws -> ScanResult {
        if isCancelled { throw CancellationError() }
        var attrs = stat()
        let physical = ["/var", "/tmp", "/etc"].contains(path) ? "/private" + path : path
        guard lstat(physical, &attrs) == 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
        guard attrs.st_mode & S_IFMT == S_IFDIR else { throw POSIXError(.ENOTDIR) }
        return try WalkState(attrs.st_dev, path, self, progress).run()
    }
}
