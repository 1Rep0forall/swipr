import AVKit
import SwiftUI

/// Full-screen view of one photo (pinch to zoom) or video (plays).
struct MediaPreviewView: View {
    let item: MediaItem
    var onKeep: (() -> Void)?
    var onDelete: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?
    @State private var zoom: CGFloat = 1
    @State private var lastZoom: CGFloat = 1

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if item.kind == .video {
                if let player {
                    VideoPlayer(player: player)
                        .ignoresSafeArea(edges: .bottom)
                } else {
                    ProgressView().tint(.white)
                }
            } else {
                AssetImageView(id: item.id, contentMode: .fit)
                    .scaleEffect(zoom)
                    .gesture(
                        MagnifyGesture()
                            .onChanged { value in zoom = min(max(lastZoom * value.magnification, 1), 6) }
                            .onEnded { _ in lastZoom = zoom }
                    )
                    .onTapGesture(count: 2) {
                        withAnimation(.spring) {
                            zoom = zoom > 1 ? 1 : 2.5
                            lastZoom = zoom
                        }
                    }
                    .ignoresSafeArea()
            }

            VStack {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        if !item.fileName.isEmpty {
                            Text(item.fileName).font(.subheadline.weight(.semibold))
                        }
                        Text(item.compactInfoLine).font(.caption).opacity(0.8)
                    }
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title)
                            .symbolRenderingMode(.hierarchical)
                    }
                    .accessibilityLabel("Close")
                }
                .foregroundStyle(.white)
                .padding()
                .background(LinearGradient(colors: [.black.opacity(0.6), .clear], startPoint: .top, endPoint: .bottom))

                Spacer()

                if onKeep != nil || onDelete != nil {
                    HStack(spacing: 16) {
                        if let onDelete {
                            Button(role: .destructive) {
                                dismiss()
                                onDelete()
                            } label: {
                                Label("Delete", systemImage: "xmark")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.red)
                        }
                        if let onKeep {
                            Button {
                                dismiss()
                                onKeep()
                            } label: {
                                Label(onDelete == nil ? "Keep instead" : "Keep", systemImage: "heart.fill")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.green)
                        }
                    }
                    .controlSize(.large)
                    .padding()
                    .padding(.bottom, item.kind == .video ? 60 : 0)
                }
            }
        }
        .statusBarHidden()
        .task {
            guard item.kind == .video, player == nil else { return }
            if let playerItem = await ImageLoader.playerItem(for: item.id) {
                let newPlayer = AVPlayer(playerItem: playerItem)
                player = newPlayer
                newPlayer.play()
            }
        }
        .onDisappear { player?.pause() }
    }
}
