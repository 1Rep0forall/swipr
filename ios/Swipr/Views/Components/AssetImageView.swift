import AVFoundation
import Photos
import SwiftUI
import UIKit

enum ImageLoader {
    static let manager = PHCachingImageManager()

    /// Streams a fast low-quality image first, then the sharp one.
    /// iCloud-only photos are fetched by iOS's own Photos service, not by this app.
    static func images(for id: String, targetSize: CGSize, contentMode: PHImageContentMode) -> AsyncStream<UIImage> {
        AsyncStream { continuation in
            guard let asset = AssetRegistry.shared.asset(for: id) else {
                continuation.finish()
                return
            }
            let options = PHImageRequestOptions()
            options.isNetworkAccessAllowed = true
            options.deliveryMode = .opportunistic
            options.resizeMode = .fast

            let requestId = manager.requestImage(
                for: asset, targetSize: targetSize, contentMode: contentMode, options: options
            ) { image, info in
                if let image { continuation.yield(image) }
                let degraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
                let cancelled = (info?[PHImageCancelledKey] as? Bool) ?? false
                let failed = info?[PHImageErrorKey] != nil
                if !degraded || cancelled || failed { continuation.finish() }
            }
            continuation.onTermination = { _ in
                manager.cancelImageRequest(requestId)
            }
        }
    }

    static func playerItem(for id: String) async -> AVPlayerItem? {
        guard let asset = AssetRegistry.shared.asset(for: id) else { return nil }
        let options = PHVideoRequestOptions()
        options.isNetworkAccessAllowed = true
        options.deliveryMode = .automatic
        return await withCheckedContinuation { continuation in
            PHImageManager.default().requestPlayerItem(forVideo: asset, options: options) { item, _ in
                continuation.resume(returning: item)
            }
        }
    }
}

/// Shows a photo or video frame from the library, loading it at the size it's displayed.
struct AssetImageView: View {
    let id: String
    var contentMode: ContentMode = .fill

    @State private var image: UIImage?
    @Environment(\.displayScale) private var displayScale

    private struct LoadKey: Equatable {
        let id: String
        let width: Int
        let height: Int
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: contentMode)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                } else {
                    Rectangle()
                        .fill(Color.gray.opacity(0.15))
                }
            }
            .task(id: LoadKey(id: id, width: Int(geo.size.width), height: Int(geo.size.height))) {
                await load(size: geo.size)
            }
        }
    }

    private func load(size: CGSize) async {
        guard size.width > 0, size.height > 0 else { return }
        image = nil
        let target = CGSize(width: size.width * displayScale, height: size.height * displayScale)
        let mode: PHImageContentMode = contentMode == .fill ? .aspectFill : .aspectFit
        for await loaded in ImageLoader.images(for: id, targetSize: target, contentMode: mode) {
            image = loaded
        }
    }
}

enum Haptics {
    @MainActor
    static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle, enabled: Bool) {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }

    @MainActor
    static func success(enabled: Bool) {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}
