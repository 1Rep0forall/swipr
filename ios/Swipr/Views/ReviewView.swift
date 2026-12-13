import SwiftUI

struct ReviewView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(DecisionStore.self) private var decisions
    @Environment(SettingsStore.self) private var settings
    @Environment(\.colorScheme) private var colorScheme

    @State private var selection = Set<String>()
    @State private var isDeleting = false
    @State private var resultMessage: String?
    @State private var previewItem: MediaItem?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 3), count: 3)

    var body: some View {
        let pending = decisions.pendingDeleteIds
            .compactMap { library.itemsById[$0] }
            .sorted { $0.dateValue > $1.dateValue }
        let targets = selection.isEmpty ? pending : pending.filter { selection.contains($0.id) }
        let targetBytes = targets.reduce(Int64(0)) { $0 + $1.sizeBytes }

        NavigationStack {
            Group {
                if pending.isEmpty {
                    ContentUnavailableView(
                        "Nothing to delete",
                        systemImage: "trash.slash",
                        description: Text("Photos you swipe left show up here. Nothing is deleted until you confirm.")
                    )
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(summary(count: pending.count, bytes: pending.reduce(Int64(0)) { $0 + $1.sizeBytes }))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal)

                            LazyVGrid(columns: columns, spacing: 3) {
                                ForEach(pending) { item in
                                    cell(for: item)
                                }
                            }
                        }
                        .padding(.vertical)
                    }
                    .safeAreaInset(edge: .bottom) {
                        bottomBar(targets: targets, bytes: targetBytes)
                    }
                }
            }
            .background(settings.background(for: colorScheme).ignoresSafeArea())
            .navigationTitle("Review")
            .toolbar {
                if !pending.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(selection.isEmpty ? "Select All" : "Clear") {
                            selection = selection.isEmpty ? Set(pending.map(\.id)) : []
                        }
                    }
                }
            }
            .alert(
                "Done",
                isPresented: Binding(get: { resultMessage != nil }, set: { if !$0 { resultMessage = nil } })
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(resultMessage ?? "")
            }
            .fullScreenCover(item: $previewItem) { item in
                MediaPreviewView(item: item, onKeep: { decisions.markKeep([item.id]) }, onDelete: nil)
            }
        }
    }

    private func summary(count: Int, bytes: Int64) -> String {
        let size = bytes > 0 ? " · \(Formatters.fileSize(bytes))" : ""
        return "\(count) marked for deletion\(size). Tap to select, press and hold for more options."
    }

    private func cell(for item: MediaItem) -> some View {
        let selected = selection.contains(item.id)
        return AssetImageView(id: item.id)
            .aspectRatio(1, contentMode: .fit)
            .overlay(alignment: .bottomLeading) {
                if item.kind == .video {
                    Label(Formatters.duration(item.duration), systemImage: "video.fill")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(5)
                        .shadow(radius: 2)
                }
            }
            .overlay(alignment: .topTrailing) {
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.white, Color.accentColor)
                        .padding(5)
                }
            }
            .overlay {
                if selected { Color.black.opacity(0.25).allowsHitTesting(false) }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                if selected { selection.remove(item.id) } else { selection.insert(item.id) }
            }
            .contextMenu {
                Button {
                    previewItem = item
                } label: {
                    Label("Preview", systemImage: "eye")
                }
                Button {
                    decisions.markKeep([item.id])
                    selection.remove(item.id)
                } label: {
                    Label("Keep instead", systemImage: "heart")
                }
            }
    }

    private func bottomBar(targets: [MediaItem], bytes: Int64) -> some View {
        let label = selection.isEmpty ? "all \(targets.count)" : "\(targets.count)"
        return VStack(spacing: 8) {
            Button(role: .destructive) {
                Task { await delete(targets) }
            } label: {
                HStack {
                    if isDeleting { ProgressView().tint(.white) }
                    Text("Delete \(label)" + (bytes > 0 ? " · \(Formatters.fileSize(bytes))" : ""))
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)

            Button {
                decisions.markKeep(targets.map(\.id))
                selection = []
            } label: {
                Text("Keep \(label) instead")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
        .disabled(isDeleting || targets.isEmpty)
        .padding()
        .background(.bar)
    }

    private func delete(_ targets: [MediaItem]) async {
        isDeleting = true
        defer { isDeleting = false }
        let (outcome, deletedIds) = await library.delete(ids: targets.map(\.id))
        decisions.reset(deletedIds)
        selection.subtract(deletedIds)

        switch outcome {
        case let .deleted(count, bytes):
            Haptics.success(enabled: settings.hapticsEnabled)
            let size = bytes > 0 ? " (\(Formatters.fileSize(bytes)))" : ""
            resultMessage = "Moved \(count) item\(count == 1 ? "" : "s")\(size) to Recently Deleted. "
                + "They stay recoverable for 30 days. To free the space right away, empty "
                + "Photos › Albums › Recently Deleted."
        case .cancelled:
            break
        case let .failed(message):
            resultMessage = message
        }
    }
}
