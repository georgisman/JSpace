import Foundation
import Darwin

/// Integration tests use only disposable files and compare actual allocated blocks.
@main
struct ScannerTests {
    struct Failure: Error, CustomStringConvertible {
        let description: String
        init(_ message: String) { description = message }
    }

    static func check(_ condition: Bool, _ message: String) throws {
        if !condition { throw Failure(message) }
    }

    static func directory(_ root: URL, _ name: String) throws -> URL {
        let url = root.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func write(_ url: URL, kib: Int) throws -> Int64 {
        // Sizes are deliberately different, including files with unaligned lengths.
        try Data(repeating: 0x75, count: kib * 1024 + 19).write(to: url)
        var info = stat()
        guard lstat(url.path, &info) == 0, info.st_blocks > 0 else {
            throw Failure("Could not measure allocation for \(url.lastPathComponent)")
        }
        return Int64(info.st_blocks) * 512
    }

    static func scan(_ url: URL) throws -> ScanResult {
        try DiskScanner().scan(path: url.path, progress: { _ in })
    }

    static func testTree(_ root: URL) throws {
        let album = try directory(root, "Архив • Bali 🌴")
        let empty = try directory(album, "Пустая")
        let cache = try directory(root, "Library/Caches/com.jspace.test")
        let nested = try directory(cache, "Previews")
        let photo = album.appendingPathComponent("Лето.JpG")
        let video = album.appendingPathComponent("night.mov")
        let hidden = root.appendingPathComponent(".metadata.pdf")
        let jpg = try write(photo, kib: 70)
        let mov = try write(video, kib: 420)
        let pdf = try write(hidden, kib: 33)
        let cached = try write(nested.appendingPathComponent("blob.bin"), kib: 150)
        try FileManager.default.createSymbolicLink(at: album.appendingPathComponent("loop"),
                                                    withDestinationURL: root)

        let result = try scan(root)
        let total = jpg + mov + pdf + cached
        try check(result.root.bytes == total, "Wrong recursive allocation or symlink traversal")
        try check(result.root.fileCount == 4, "Expected four regular files")
        try check(result.skippedCount == 0, "Unexpected failure reading test folders")
        try check(result.categories.values.reduce(0, +) == total, "Categories must balance")
        try check(result.categories[.photo] == jpg, "Mixed-case JPEG classification")
        try check(result.categories[.video] == mov, "Video classification")
        try check(result.categories[.documents] == pdf, "Hidden PDF classification")
        try check(result.largest.first?.path == video.path, "Wrong largest file")
        try check(result.largest.map(\.bytes) == [mov, cached, jpg, pdf], "Largest files out of order")
        try check(result.caches.reduce(Int64(0)) { $0 + $1.bytes } == cached, "Cache total")
        try check(result.caches.contains { $0.path == cache.path && $0.isDirectory }, "Per-app cache")

        let entries = result.children(of: root.path)
        try check(entries.contains { $0.path == hidden.path && !$0.isDirectory && $0.bytes == pdf },
                  "Hidden file missing from folder view")
        try check(entries.contains { $0.path == album.path && $0.isDirectory &&
                                     $0.bytes == jpg + mov && $0.fileCount == 2 }, "Album subtotal")
        let children = result.children(of: album.path)
        try check(children.contains { $0.path == photo.path && $0.bytes == jpg }, "Unicode file path")
        try check(children.contains { $0.path == empty.path && $0.isDirectory && $0.bytes == 0 },
                  "Empty directory missing")
        try check(result.children(of: empty.path).isEmpty, "Unexpected items in empty directory")
        print("PASS  folders, files, allocated sizes, categories, caches, symlink cycle")
    }

    static func testHardLinks(_ root: URL) throws {
        let left = try directory(root, "A")
        let right = try directory(root, "B")
        let original = left.appendingPathComponent("original.zip")
        let bytes = try write(original, kib: 100)
        try FileManager.default.linkItem(at: original, to: right.appendingPathComponent("copy.zip"))
        let result = try scan(root)
        try check(result.root.bytes == bytes, "Hard link counted twice")
        try check(result.categories[.archives] == bytes, "Hard link duplicated in categories")
        try check(result.children(of: root.path).reduce(Int64(0)) { $0 + $1.bytes } == bytes,
                  "Hard link duplicated in folder totals")
        print("PASS  hard links across folders")
    }

    static func run() throws {
        let fm = FileManager.default
        let base = try directory(fm.temporaryDirectory.resolvingSymlinksInPath(),
                                 "jspace-tests-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: base) }
        try testTree(directory(base, "Tree"))
        try testHardLinks(directory(base, "Links"))
        let mixed = try directory(base, "Mixed")
        for i in 0...1001 { _ = try write(mixed.appendingPathComponent("movie-\(i).mov"), kib: 20) }
        _ = try write(mixed.appendingPathComponent("tiny.arw"), kib: 3)
        let many = try scan(mixed)
        try check(many.largest.count == 1000 && many.largestByKind[.video]?.count == 1000, "Bounded file lists")
        try check(many.largestByKind[.photo]?.count == 1, "Rare category missing in large library")
        print("PASS  separate top 1000 by file type")
        let empty = try scan(directory(base, "Empty"))
        try check(empty.root.bytes == 0 && empty.root.fileCount == 0 &&
                  empty.caches.isEmpty && empty.largest.isEmpty, "Empty scan")
        print("PASS  empty root")
        let cancelled = DiskScanner()
        cancelled.cancel()
        do {
            _ = try cancelled.scan(path: base.path, progress: { _ in })
            throw Failure("A cancelled scan completed successfully")
        } catch is CancellationError {
            print("PASS  cancellation")
        }
    }

    static func main() {
        do { try run() }
        catch {
            FileHandle.standardError.write(Data("FAIL  \(error)\n".utf8))
            exit(1)
        }
    }
}
