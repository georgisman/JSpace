import Foundation

struct LocalInsights: Sendable {
    struct Finding: Sendable, Identifiable {
        let entry: DiskEntry
        let isCache: Bool
        let peers: Int
        let distance: Double
        var id: String { entry.path }
    }

    let count: Int
    let trained: Bool
    let findings: [Finding]

    // A two-by-two Kohonen map, fitted afresh on a bounded sample. Only log
    // sizes and counts enter training. Paths stay in the display/filter layer.
    init(caches: [DiskEntry], files: [DiskEntry]) {
        let cachePaths = Set(caches.prefix(1000).map(\.path))
        let rows = (Array(caches.prefix(1000)) + files.prefix(1000).filter { !cachePaths.contains($0.path) })
            .filter { $0.bytes > 0 && [.ordinary, .cache].contains(PathGuide.classify($0.path)) }
            .sorted { $0.bytes == $1.bytes ? $0.path < $1.path : $0.bytes > $1.bytes }
        let n = rows.count
        count = n
        guard n >= 8, let first = rows.first, let last = rows.last,
              first.bytes != last.bytes || rows.contains(where: { $0.fileCount != first.fileCount }) else {
            trained = false
            findings = rows.prefix(6).map { Finding(entry: $0, isCache: cachePaths.contains($0.path), peers: n, distance: 0) }
            return
        }
        trained = true
        typealias Vector = SIMD2<Double>
        let low = log1p(Double(last.bytes))
        let span = max(1, log1p(Double(first.bytes)) - low)
        let counts = max(1, log1p(Double(rows.map(\.fileCount).max() ?? 1)))
        let samples = rows.map { Vector((log1p(Double($0.bytes)) - low) / span, log1p(Double($0.fileCount)) / counts) }
        let grid = [Vector(0,0), Vector(0,1), Vector(1,0), Vector(1,1)]
        var nodes = grid
        func squared(_ v: Vector) -> Double { v.x * v.x + v.y * v.y }
        func winner(_ sample: Vector) -> Int {
            nodes.indices.min { squared(nodes[$0] - sample) < squared(nodes[$1] - sample) }!
        }
        // Batch adaptation avoids bias from iterating a size-sorted list.
        for epoch in 0..<18 {
            var sums = [Vector](repeating: .zero, count: 4)
            var hits = [Double](repeating: 0, count: 4)
            for x in samples {
                let j = winner(x)
                sums[j] += x
                hits[j] += 1
            }
            let radius = 1.1 - Double(epoch) * 0.05
            for i in grid.indices {
                var numerator = Vector.zero, denominator = 0.0
                for j in grid.indices {
                    let weight = exp(-squared(grid[i] - grid[j]) / (2 * radius * radius))
                    numerator += sums[j] * weight
                    denominator += hits[j] * weight
                }
                nodes[i] = numerator / denominator
            }
        }
        let groups = samples.map(winner)
        let countsByGroup = Dictionary(grouping: groups, by: { $0 }).mapValues(\.count)
        // Prefer substantial entries far from their prototype or in a rare group.
        var ranked = [(score: Double, finding: Finding)]()
        for i in rows.indices {
            let group = groups[i]
            let peers = countsByGroup[group] ?? 1
            let distance = sqrt(squared(samples[i] - nodes[group]))
            let score = samples[i].x * (0.25 + 1 / sqrt(Double(peers)) + distance)
            let item = Finding(entry: rows[i], isCache: cachePaths.contains(rows[i].path), peers: peers, distance: distance)
            ranked.append((score, item))
        }
        ranked.sort { a, b in
            if a.score == b.score { return a.finding.entry.path < b.finding.entry.path }
            return a.score > b.score
        }
        findings = ranked.prefix(6).map { $0.finding }
    }
}
