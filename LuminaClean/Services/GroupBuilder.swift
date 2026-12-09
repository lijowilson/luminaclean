import os
import Photos
import Vision

/// Clusters analyzed photos into groups of look-alikes.
enum GroupBuilder {
    /// - Parameters:
    ///   - threshold: max feature-print distance for two photos to count as similar.
    ///   - window: only photos taken within this many seconds of each other are compared.
    static func build(photos: [AnalyzedPhoto], threshold: Float, window: TimeInterval) -> [SimilarGroup] {
        let sorted = photos.sorted { $0.date < $1.date }
        let n = sorted.count
        guard n > 1 else {
            AppLog.grouping.notice("Skipping grouping: only \(n) analyzed photo(s)")
            return []
        }

        // Union-find: photos linked by a "similar" pair end up in the same group.
        var parent = Array(0..<n)
        var joiningDistance = Array(repeating: Float.zero, count: n)
        func find(_ index: Int) -> Int {
            var i = index
            while parent[i] != i {
                parent[i] = parent[parent[i]]
                i = parent[i]
            }
            return i
        }

        var comparisons = 0
        var matches = 0
        var distanceErrors = 0

        for i in 0..<(n - 1) {
            if Task.isCancelled {
                AppLog.grouping.notice("Grouping cancelled at photo \(i)/\(n) after \(comparisons) comparisons")
                return []
            }
            for j in (i + 1)..<n {
                if j.isMultiple(of: 256) && Task.isCancelled { return [] }
                if sorted[j].date.timeIntervalSince(sorted[i].date) > window { break }

                comparisons += 1
                var distance: Float = 0
                do {
                    try sorted[i].featurePrint.computeDistance(&distance, to: sorted[j].featurePrint)
                } catch {
                    distanceErrors += 1
                    continue
                }

                if distance <= threshold {
                    matches += 1
                    let a = find(i)
                    let b = find(j)
                    if a != b {
                        parent[b] = a
                        joiningDistance[a] = max(distance, joiningDistance[a], joiningDistance[b])
                    }
                }
            }
        }

        var buckets: [Int: [Int]] = [:]
        for i in 0..<n {
            buckets[find(i), default: []].append(i)
        }

        var result: [SimilarGroup] = []
        for (root, indices) in buckets where indices.count > 1 {
            let items = indices.map { GroupItem(asset: sorted[$0].asset, score: sorted[$0].score) }
            let best = items.max { $0.score < $1.score } ?? items[0]
            result.append(SimilarGroup(items: items, bestID: best.id, joiningDistance: joiningDistance[root]))
        }

        // Newest groups first.
        result.sort {
            ($0.items.first?.asset.creationDate ?? .distantPast) >
            ($1.items.first?.asset.creationDate ?? .distantPast)
        }

        let largest = result.map(\.items.count).max() ?? 0
        AppLog.grouping.notice("Built \(result.count) groups (largest=\(largest), comparisons=\(comparisons), matches=\(matches), distanceErrors=\(distanceErrors))")
        return result
    }
}
