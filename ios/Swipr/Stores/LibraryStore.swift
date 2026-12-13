import Foundation
import Observation
import Photos
import UIKit

/// Thread-safe lookup of PHAsset objects by local identifier.
final class AssetRegistry: @unchecked Sendable {
    static let shared = AssetRegistry()

    private var assets: [String: PHAsset] = [:]
    private let lock = NSLock()

    func replaceAll(_ newAssets: [String: PHAsset]) {
        lock.lock()
        assets = newAssets
        lock.unlock()
    }

    func asset(for id: String) -> PHAsset? {
        lock.lock()
        let cached = assets[id]
        lock.unlock()
        if let cached { return cached }

        guard let fetched = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject else {
            return nil
        }
        lock.lock()
        assets[id] = fetched
        lock.unlock()
        return fetched
    }
}

/// File name and size of an asset, cached on device so they're only read once.
struct AssetDetail: Codable, Sendable {
    let name: String
    let size: Int64
    let modified: Double
}

/// Reads the photo library. Runs off the main thread.
enum LibraryScanner {
    struct ScanResult: Sendable {
        let items: [MediaItem]
        let albums: [AlbumInfo]
    }

    static func assetOptions() -> PHFetchOptions {
        let options = PHFetchOptions()
        // Only the person's own library: shared albums and synced items can't be deleted from here.
        options.includeAssetSourceTypes = [.typeUserLibrary]
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.predicate = NSPredicate(
            format: "mediaType == %d OR mediaType == %d",
            PHAssetMediaType.image.rawValue,
            PHAssetMediaType.video.rawValue
        )
        return options
    }

    static func scan(details: [String: AssetDetail]) -> ScanResult {
        let options = assetOptions()
        let result = PHAsset.fetchAssets(with: options)
        var items: [MediaItem] = []
        items.reserveCapacity(result.count)
        var assets: [String: PHAsset] = [:]
        assets.reserveCapacity(result.count)

        result.enumerateObjects { asset, _, _ in
            let id = asset.localIdentifier
            assets[id] = asset
            let detail = details[id]
            let fresh = detail?.modified == (asset.modificationDate?.timeIntervalSince1970 ?? 0)
            items.append(MediaItem(
                id: id,
                kind: asset.mediaType == .video ? .video : .photo,
                creationDate: asset.creationDate,
                width: asset.pixelWidth,
                height: asset.pixelHeight,
                duration: asset.duration,
                isScreenshot: asset.mediaSubtypes.contains(.photoScreenshot),
                burstIdentifier: asset.burstIdentifier,
                fileName: fresh ? (detail?.name ?? "") : "",
                sizeBytes: fresh ? (detail?.size ?? 0) : 0
            ))
        }
        AssetRegistry.shared.replaceAll(assets)

        return ScanResult(items: items, albums: fetchAlbums(options: options))
    }

    private static func fetchAlbums(options: PHFetchOptions) -> [AlbumInfo] {
        var userAlbums: [AlbumInfo] = []
        var smartAlbums: [AlbumInfo] = []

        func makeInfo(_ collection: PHAssetCollection, smart: Bool) -> AlbumInfo? {
            let assets = PHAsset.fetchAssets(in: collection, options: options)
            guard assets.count > 0 else { return nil }
            var ids = Set<String>(minimumCapacity: assets.count)
            assets.enumerateObjects { asset, _, _ in ids.insert(asset.localIdentifier) }
            return AlbumInfo(
                id: collection.localIdentifier,
                title: collection.localizedTitle ?? "Untitled",
                isSmartAlbum: smart,
                assetIds: ids,
                coverId: assets.firstObject?.localIdentifier
            )
        }

        let user = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil)
        user.enumerateObjects { collection, _, _ in
            if let info = makeInfo(collection, smart: false) { userAlbums.append(info) }
        }
        userAlbums.sort { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }

        let smartTypes: [PHAssetCollectionSubtype] = [
            .smartAlbumFavorites, .smartAlbumSelfPortraits, .smartAlbumLivePhotos,
            .smartAlbumDepthEffect, .smartAlbumPanoramas, .smartAlbumBursts,
            .smartAlbumSlomoVideos, .smartAlbumTimelapses, .smartAlbumLongExposures,
            .smartAlbumAnimated, .smartAlbumRAW
        ]
        for type in smartTypes {
            let found = PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: type, options: nil)
            if let collection = found.firstObject, let info = makeInfo(collection, smart: true) {
                smartAlbums.append(info)
            }
        }
        return userAlbums + smartAlbums
    }

    /// Reads file names and sizes. Slow-ish (it asks Photos per asset), so it runs in batches.
    static func details(for ids: [String]) -> [String: AssetDetail] {
        var out: [String: AssetDetail] = [:]
        for id in ids {
            guard let asset = AssetRegistry.shared.asset(for: id) else { continue }
            let resources = PHAssetResource.assetResources(for: asset)
            var total: Int64 = 0
            for resource in resources { total += fileSize(of: resource) }
            let primaryTypes: [PHAssetResourceType] = [.photo, .video, .fullSizePhoto, .fullSizeVideo]
            let primary = resources.first { primaryTypes.contains($0.type) } ?? resources.first
            out[id] = AssetDetail(
                name: primary?.originalFilename ?? "",
                size: total,
                modified: asset.modificationDate?.timeIntervalSince1970 ?? 0
            )
        }
        return out
    }

    private static func fileSize(of resource: PHAssetResource) -> Int64 {
        // Photos has no public size API; "fileSize" is the long-standing way to read it.
        // Guarded so a future iOS without it just reports 0 instead of crashing.
        guard resource.responds(to: NSSelectorFromString("fileSize")) else { return 0 }
        return (resource.value(forKey: "fileSize") as? NSNumber)?.int64Value ?? 0
    }
}

private final class LibraryChangeObserver: NSObject, PHPhotoLibraryChangeObserver {
    let onChange: @Sendable () -> Void
    init(onChange: @escaping @Sendable () -> Void) { self.onChange = onChange }
    func photoLibraryDidChange(_ changeInstance: PHChange) { onChange() }
}

@MainActor
@Observable
final class LibraryStore {
    private(set) var authorization: PHAuthorizationStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    private(set) var items: [MediaItem] = []
    private(set) var itemsById: [String: MediaItem] = [:]
    private(set) var albums: [AlbumInfo] = []
    private(set) var isScanning = false
    private(set) var hasLoadedOnce = false
    private(set) var isLoadingDetails = false
    /// Changes whenever the library contents change; used to cache derived lists.
    private(set) var version = 0

    @ObservationIgnored private var observer: LibraryChangeObserver?
    @ObservationIgnored private var refreshAgain = false
    @ObservationIgnored private var changeTask: Task<Void, Never>?
    @ObservationIgnored private var detailsTask: Task<Void, Never>?
    @ObservationIgnored private var detailCache: [String: AssetDetail] = [:]
    @ObservationIgnored private let detailCacheURL: URL = {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return dir.appendingPathComponent("swipr-asset-details.json")
    }()

    init() {
        if let data = try? Data(contentsOf: detailCacheURL),
           let cache = try? JSONDecoder().decode([String: AssetDetail].self, from: data) {
            detailCache = cache
        }
    }

    var hasAccess: Bool { authorization == .authorized || authorization == .limited }
    var hasFullAccess: Bool { authorization == .authorized }
    var isLimited: Bool { authorization == .limited }

    func checkAuthorization() {
        authorization = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if hasAccess {
            registerObserverIfNeeded()
            if !hasLoadedOnce && !isScanning {
                Task { await refresh() }
            }
        }
    }

    func requestAccess() async {
        authorization = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        checkAuthorization()
    }

    func refresh() async {
        guard hasAccess else { return }
        guard !isScanning else {
            refreshAgain = true
            return
        }
        isScanning = true
        let cache = detailCache
        let result = await Task.detached(priority: .userInitiated) {
            LibraryScanner.scan(details: cache)
        }.value

        items = result.items
        itemsById = Dictionary(result.items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        albums = result.albums
        version += 1
        hasLoadedOnce = true
        isScanning = false
        loadMissingDetails()

        if refreshAgain {
            refreshAgain = false
            await refresh()
        }
    }

    func presentLimitedLibraryPicker() {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard var top = scenes.compactMap({ $0.keyWindow }).first?.rootViewController else { return }
        while let presented = top.presentedViewController { top = presented }
        PHPhotoLibrary.shared().presentLimitedLibraryPicker(from: top)
    }

    /// Asks iOS to delete these items. iOS shows its own confirmation; deleted items go to
    /// Photos › Recently Deleted for 30 days.
    func delete(ids: [String]) async -> (outcome: DeletionOutcome, deletedIds: [String]) {
        guard !ids.isEmpty else { return (.deleted(count: 0, bytes: 0), []) }
        let fetch = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
        var present = Set<String>()
        fetch.enumerateObjects { asset, _, _ in present.insert(asset.localIdentifier) }
        let alreadyGone = ids.filter { !present.contains($0) }

        if fetch.count > 0 {
            do {
                try await PHPhotoLibrary.shared().performChanges {
                    PHAssetChangeRequest.deleteAssets(fetch)
                }
            } catch {
                if let photosError = error as? PHPhotosError, photosError.code == .userCancelled {
                    return (.cancelled, alreadyGone)
                }
                return (.failed("iOS couldn't delete these items. Please try again."), alreadyGone)
            }
        }

        // Confirm which ones are actually gone.
        var stillThere = Set<String>()
        PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
            .enumerateObjects { asset, _, _ in stillThere.insert(asset.localIdentifier) }
        let deleted = ids.filter { !stillThere.contains($0) }
        let bytes = deleted.reduce(Int64(0)) { $0 + (itemsById[$1]?.sizeBytes ?? 0) }

        let deletedSet = Set(deleted)
        items.removeAll { deletedSet.contains($0.id) }
        for id in deleted { itemsById[id] = nil }
        version += 1

        return (.deleted(count: deleted.count - alreadyGone.count, bytes: bytes), deleted)
    }

    // MARK: - Private

    private func registerObserverIfNeeded() {
        guard observer == nil else { return }
        let observer = LibraryChangeObserver { [weak self] in
            Task { @MainActor in self?.libraryChanged() }
        }
        PHPhotoLibrary.shared().register(observer)
        self.observer = observer
    }

    private func libraryChanged() {
        changeTask?.cancel()
        changeTask = Task {
            try? await Task.sleep(for: .milliseconds(800))
            guard !Task.isCancelled else { return }
            authorization = PHPhotoLibrary.authorizationStatus(for: .readWrite)
            await refresh()
        }
    }

    private func loadMissingDetails() {
        let missing = items.compactMap { item -> String? in
            item.sizeBytes == 0 && item.fileName.isEmpty ? item.id : nil
        }
        guard !missing.isEmpty else { return }
        detailsTask?.cancel()
        isLoadingDetails = true

        detailsTask = Task { [weak self] in
            let batchSize = 1000
            var start = 0
            while start < missing.count {
                let batch = Array(missing[start..<min(start + batchSize, missing.count)])
                start += batchSize
                let details = await Task.detached(priority: .utility) {
                    LibraryScanner.details(for: batch)
                }.value
                guard let self, !Task.isCancelled else { return }
                self.apply(details)
            }
            guard let self else { return }
            self.isLoadingDetails = false
            self.saveDetailCache()
        }
    }

    private func apply(_ details: [String: AssetDetail]) {
        guard !details.isEmpty else { return }
        detailCache.merge(details) { _, new in new }
        items = items.map { item in
            guard let detail = details[item.id] else { return item }
            var updated = item
            updated.fileName = detail.name
            updated.sizeBytes = detail.size
            return updated
        }
        for (id, detail) in details {
            itemsById[id]?.fileName = detail.name
            itemsById[id]?.sizeBytes = detail.size
        }
        version += 1
    }

    private func saveDetailCache() {
        let cache = detailCache
        let url = detailCacheURL
        Task.detached(priority: .background) {
            if let data = try? JSONEncoder().encode(cache) {
                try? data.write(to: url, options: .atomic)
            }
        }
    }
}
