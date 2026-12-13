import Foundation

enum MediaKind: String, Codable, Hashable {
    case photo
    case video
}

enum MediaDecision: String, Codable, Hashable {
    case unreviewed
    case keep
    case pendingDelete
}

enum MediaFilter: String, CaseIterable, Identifiable, Codable {
    case all
    case photos
    case videos
    case screenshots
    case recent
    case largeFiles
    case similar
    case album

    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: return "All"
        case .photos: return "Photos"
        case .videos: return "Videos"
        case .screenshots: return "Screenshots"
        case .recent: return "Recent"
        case .largeFiles: return "Large files"
        case .similar: return "Similar"
        case .album: return "Album"
        }
    }

    /// Filters a person can pick directly (album is chosen from the Albums tab).
    static var selectable: [MediaFilter] {
        [.all, .photos, .videos, .screenshots, .recent, .largeFiles, .similar]
    }
}

enum MediaSort: String, CaseIterable, Identifiable, Codable {
    case newestFirst
    case oldestFirst
    case largestFirst
    case smallestFirst
    case filenameAZ

    var id: String { rawValue }

    var label: String {
        switch self {
        case .newestFirst: return "Newest first"
        case .oldestFirst: return "Oldest first"
        case .largestFirst: return "Largest first"
        case .smallestFirst: return "Smallest first"
        case .filenameAZ: return "Filename A–Z"
        }
    }
}

struct MediaItem: Identifiable, Hashable {
    /// PHAsset.localIdentifier
    let id: String
    let kind: MediaKind
    let creationDate: Date?
    let width: Int
    let height: Int
    let duration: TimeInterval
    let isScreenshot: Bool
    let burstIdentifier: String?
    /// Filled in by a background pass; empty until known.
    var fileName: String
    /// Filled in by a background pass; 0 until known.
    var sizeBytes: Int64

    var dateValue: Double { creationDate?.timeIntervalSince1970 ?? 0 }

    var compactInfoLine: String {
        var parts: [String] = [kind == .photo ? (isScreenshot ? "Screenshot" : "Photo") : "Video"]
        if sizeBytes > 0 { parts.append(Formatters.fileSize(sizeBytes)) }
        if kind == .video && duration > 0 { parts.append(Formatters.duration(duration)) }
        if let creationDate { parts.append(Formatters.date(creationDate)) }
        return parts.joined(separator: " · ")
    }
}

struct AlbumInfo: Identifiable, Hashable {
    /// PHAssetCollection.localIdentifier
    let id: String
    let title: String
    let isSmartAlbum: Bool
    let assetIds: Set<String>
    let coverId: String?

    var count: Int { assetIds.count }
}

struct SessionStats: Equatable {
    var total = 0
    var kept = 0
    var pendingDelete = 0
    var remaining = 0

    var reviewed: Int { kept + pendingDelete }
    var progress: Double { total == 0 ? 0 : min(1, Double(reviewed) / Double(total)) }
}

enum DeletionOutcome: Equatable {
    case deleted(count: Int, bytes: Int64)
    case cancelled
    case failed(String)
}

enum Formatters {
    private static let byteFormatter: ByteCountFormatter = {
        let f = ByteCountFormatter()
        f.countStyle = .file
        return f
    }()

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "d MMM yyyy"
        return f
    }()

    static func fileSize(_ bytes: Int64) -> String {
        bytes <= 0 ? "0 KB" : byteFormatter.string(fromByteCount: bytes)
    }

    static func duration(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded())
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    static func date(_ date: Date) -> String {
        dateFormatter.string(from: date)
    }
}
