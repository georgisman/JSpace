import Foundation
import CryptoKit

/// Occupied space from macOS and the bytes visible to the scanner can differ,
/// e.g. because of APFS snapshots, shared blocks or restricted directories.
struct HistoryEntry: Identifiable, Codable, Equatable, Sendable {
    let date: Date
    let used: Int64
    let total: Int64
    let scanned: Int64
    let caches: Int64
    let files: Int
    var id: Date { date }
    var usedDelta: Int64?
    var scannedDelta: Int64?
    var cachesDelta: Int64?

    // Compute differences after loading. The oldest retained record has no baseline.
    enum CodingKeys: String, CodingKey { case date, used, total, scanned, caches, files }
}

/// Only aggregate counters for completed, whole-volume scans. The preferences
/// never contain file names, paths, volume labels, or raw device identifiers.
@MainActor
struct ScanHistory {
    private static let key = "scanHistory.v1"
    private static let maxVolumes = 16
    private static let maxScans = 120
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    private struct Bucket: Codable {
        let volume: Data
        let records: Data
    }

    private func key(for target: Target) -> Data? {
        guard !target.isFolder, !target.volumeID.isEmpty else { return nil }
        return Data(SHA256.hash(data: Data(target.volumeID.utf8)))
    }

    private var buckets: [Bucket] {
        guard let data = defaults.data(forKey: Self.key),
              let items = try? PropertyListDecoder().decode([Bucket].self, from: data) else { return [] }
        return items
    }

    private func save(_ items: [Bucket]) {
        if items.isEmpty {
            defaults.removeObject(forKey: Self.key)
        } else if let data = try? PropertyListEncoder().encode(Array(items.prefix(Self.maxVolumes))) {
            defaults.set(data, forKey: Self.key)
        }
    }

    private func records(in items: [Bucket], for key: Data) -> [HistoryEntry] {
        guard let data = items.first(where: { $0.volume == key })?.records,
              let rows = try? PropertyListDecoder().decode([HistoryEntry].self, from: data) else { return [] }
        return rows.filter {
            $0.date.timeIntervalSinceReferenceDate.isFinite && $0.total > 0 &&
            $0.used >= 0 && $0.used <= $0.total && $0.scanned >= 0 && $0.caches >= 0 && $0.files >= 0
        }.sorted { $0.date < $1.date }
    }

    func entries(for target: Target) -> [HistoryEntry] {
        guard let key = key(for: target) else { return [] }
        var rows = records(in: buckets, for: key)
        for i in rows.indices.dropFirst() {
            let previous = rows[i-1]
            rows[i].usedDelta = rows[i].used - previous.used
            rows[i].scannedDelta = rows[i].scanned - previous.scanned
            rows[i].cachesDelta = rows[i].caches - previous.caches
        }
        return rows
    }

    func record(target: Target, snapshot: Snapshot) {
        let root = snapshot.scan.root
        guard let key = key(for: target), target.volumeID == snapshot.volumeID,
              root.path == target.path, target.total > 0 else { return }
        var items = buckets
        var rows = records(in: items, for: key)
        rows.removeAll { $0.date == snapshot.finished }
        rows.append(HistoryEntry(date: snapshot.finished, used: target.used, total: target.total,
                                 scanned: root.bytes, caches: snapshot.cacheSize, files: root.fileCount))
        rows.sort { $0.date < $1.date }
        guard let data = try? PropertyListEncoder().encode(Array(rows.suffix(Self.maxScans))) else { return }
        items.removeAll { $0.volume == key }
        items.insert(Bucket(volume: key, records: data), at: 0)
        save(items)
    }

    func clear(for target: Target) {
        guard let key = key(for: target) else { return }
        save(buckets.filter { $0.volume != key })
    }
}
