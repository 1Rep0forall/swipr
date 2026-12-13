import Foundation
import Observation

enum AppTab: Hashable {
    case swipe, albums, review, settings
}

/// Navigation and the current swipe selection (filter, sort, album).
@MainActor
@Observable
final class AppState {
    var selectedTab: AppTab = .swipe
    var filterOverride: MediaFilter?
    var sortOverride: MediaSort?
    var selectedAlbumId: String?

    private struct QueueKey: Equatable {
        let version: Int
        let filter: MediaFilter
        let sort: MediaSort
        let albumId: String?
        let includeVideos: Bool
        let includeScreenshots: Bool
    }

    @ObservationIgnored private var cacheKey: QueueKey?
    @ObservationIgnored private var cachedList: [MediaItem] = []

    func activeFilter(_ settings: SettingsStore) -> MediaFilter {
        filterOverride ?? settings.defaultFilter
    }

    func activeSort(_ settings: SettingsStore) -> MediaSort {
        sortOverride ?? settings.defaultSort
    }

    func selectedAlbum(in library: LibraryStore) -> AlbumInfo? {
        guard filterOverride == .album, let id = selectedAlbumId else { return nil }
        return library.albums.first { $0.id == id }
    }

    /// Items matching the current filter, in the current sort order (decisions not applied).
    func filteredSorted(library: LibraryStore, settings: SettingsStore) -> [MediaItem] {
        var filter = activeFilter(settings)
        let album = selectedAlbum(in: library)
        if filter == .album && album == nil { filter = .all }

        let key = QueueKey(
            version: library.version,
            filter: filter,
            sort: activeSort(settings),
            albumId: album?.id,
            includeVideos: settings.includeVideos,
            includeScreenshots: settings.includeScreenshots
        )
        if key == cacheKey { return cachedList }

        let filtered = MediaLogic.filter(
            library.items,
            filter: filter,
            includeVideos: key.includeVideos,
            includeScreenshots: key.includeScreenshots,
            albumAssetIds: album?.assetIds
        )
        let sorted = MediaLogic.sort(filtered, by: key.sort)
        cacheKey = key
        cachedList = sorted
        return sorted
    }

    func selectFilter(_ filter: MediaFilter) {
        filterOverride = filter
        if filter != .album { selectedAlbumId = nil }
    }

    func selectAlbum(_ id: String) {
        selectedAlbumId = id
        filterOverride = .album
        selectedTab = .swipe
    }

    func clearAlbum() {
        selectedAlbumId = nil
        filterOverride = .all
    }
}
