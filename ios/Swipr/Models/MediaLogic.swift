import Foundation

/// Pure filtering / sorting / statistics logic, ported from the Android MediaRepository.
enum MediaLogic {
    static let largeFileThresholdBytes: Int64 = 5 * 1024 * 1024
    static let recentWindow: TimeInterval = 7 * 24 * 60 * 60

    static func filter(
        _ items: [MediaItem],
        filter: MediaFilter,
        includeVideos: Bool,
        includeScreenshots: Bool,
        albumAssetIds: Set<String>? = nil,
        now: Date = Date()
    ) -> [MediaItem] {
        let recentCutoff = now.addingTimeInterval(-recentWindow)
        let similarIds = filter == .similar ? findSimilarIds(items) : []

        return items.filter { item in
            if !includeVideos && item.kind == .video && filter != .videos && filter != .album {
                return false
            }
            if !includeScreenshots && item.isScreenshot && filter != .screenshots && filter != .album {
                return false
            }
            switch filter {
            case .all: return true
            case .photos: return item.kind == .photo
            case .videos: return item.kind == .video
            case .screenshots: return item.isScreenshot
            case .recent: return (item.creationDate ?? .distantPast) >= recentCutoff
            case .largeFiles: return item.sizeBytes >= largeFileThresholdBytes
            case .similar: return similarIds.contains(item.id)
            case .album: return albumAssetIds?.contains(item.id) ?? false
            }
        }
    }

    /// Exact size + resolution duplicates, burst groups, and rapid shots taken
    /// within 4 seconds at the same resolution. Entirely on-device.
    static func findSimilarIds(_ items: [MediaItem]) -> Set<String> {
        let photos = items.filter { $0.kind == .photo }
        guard photos.count >= 2 else { return [] }
        var result = Set<String>()

        struct SizeKey: Hashable { let size: Int64; let w: Int; let h: Int }
        let bySize = Dictionary(grouping: photos.filter { $0.sizeBytes > 0 && $0.width > 0 && $0.height > 0 }) {
            SizeKey(size: $0.sizeBytes, w: $0.width, h: $0.height)
        }
        for group in bySize.values where group.count >= 2 {
            group.forEach { result.insert($0.id) }
        }

        let byBurst = Dictionary(grouping: photos.filter { $0.burstIdentifier != nil }) { $0.burstIdentifier! }
        for group in byBurst.values where group.count >= 2 {
            group.forEach { result.insert($0.id) }
        }

        struct DimKey: Hashable { let w: Int; let h: Int }
        let byDims = Dictionary(grouping: photos) { DimKey(w: $0.width, h: $0.height) }
        for group in byDims.values where group.count >= 2 {
            let sorted = group.sorted { $0.dateValue < $1.dateValue }
            for i in 0..<(sorted.count - 1) {
                let a = sorted[i], b = sorted[i + 1]
                guard a.creationDate != nil, b.creationDate != nil else { continue }
                let timeDiff = abs(b.dateValue - a.dateValue)
                let maxBytes = max(max(a.sizeBytes, b.sizeBytes), 1)
                let sizeRatio = Double(abs(a.sizeBytes - b.sizeBytes)) / Double(maxBytes)
                // When sizes aren't known yet, rely on time + resolution alone.
                let sizesKnown = a.sizeBytes > 0 && b.sizeBytes > 0
                if timeDiff <= 4 && (!sizesKnown || sizeRatio <= 0.35) {
                    result.insert(a.id)
                    result.insert(b.id)
                }
            }
        }
        return result
    }

    static func sort(_ items: [MediaItem], by sort: MediaSort) -> [MediaItem] {
        switch sort {
        case .newestFirst:
            return items.sorted { ($0.dateValue, $0.id) > ($1.dateValue, $1.id) }
        case .oldestFirst:
            return items.sorted { ($0.dateValue, $0.id) < ($1.dateValue, $1.id) }
        case .largestFirst:
            return items.sorted { ($0.sizeBytes, $0.id) > ($1.sizeBytes, $1.id) }
        case .smallestFirst:
            return items.sorted { ($0.sizeBytes, $0.id) < ($1.sizeBytes, $1.id) }
        case .filenameAZ:
            return items.sorted { ($0.fileName.lowercased(), $0.id) < ($1.fileName.lowercased(), $1.id) }
        }
    }

    static func stats(_ items: [MediaItem], decisions: [String: MediaDecision]) -> SessionStats {
        var stats = SessionStats(total: items.count)
        for item in items {
            switch decisions[item.id] ?? .unreviewed {
            case .keep: stats.kept += 1
            case .pendingDelete: stats.pendingDelete += 1
            case .unreviewed: stats.remaining += 1
            }
        }
        return stats
    }
}
