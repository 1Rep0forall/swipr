import SwiftUI

struct AlbumsView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(DecisionStore.self) private var decisions
    @Environment(AppState.self) private var appState
    @Environment(SettingsStore.self) private var settings
    @Environment(\.colorScheme) private var colorScheme

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 14)]

    var body: some View {
        let userAlbums = library.albums.filter { !$0.isSmartAlbum }
        let smartAlbums = library.albums.filter { $0.isSmartAlbum }

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if library.albums.isEmpty {
                        ContentUnavailableView(
                            library.isScanning ? "Loading albums…" : "No albums",
                            systemImage: "rectangle.stack",
                            description: Text("Albums you create in Photos appear here.")
                        )
                        .padding(.top, 60)
                    }
                    if !userAlbums.isEmpty {
                        section(title: "My Albums", albums: userAlbums)
                    }
                    if !smartAlbums.isEmpty {
                        section(title: "Collections", albums: smartAlbums)
                    }
                }
                .padding()
            }
            .background(settings.background(for: colorScheme).ignoresSafeArea())
            .navigationTitle("Albums")
            .refreshable { await library.refresh() }
        }
    }

    private func section(title: String, albums: [AlbumInfo]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.title3.weight(.bold))
            LazyVGrid(columns: columns, spacing: 16) {
                ForEach(albums) { album in
                    Button {
                        appState.selectAlbum(album.id)
                    } label: {
                        albumCell(album)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func albumCell(_ album: AlbumInfo) -> some View {
        let reviewed = album.assetIds.reduce(0) { $0 + (decisions.decision(for: $1) == .unreviewed ? 0 : 1) }
        return VStack(alignment: .leading, spacing: 6) {
            Group {
                if let cover = album.coverId {
                    AssetImageView(id: cover)
                } else {
                    Rectangle().fill(Color.secondary.opacity(0.15))
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 14))

            Text(album.title)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
            HStack(spacing: 6) {
                Text("\(album.count) items")
                if reviewed > 0 {
                    Text("· \(reviewed) sorted")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            ProgressView(value: album.count == 0 ? 0 : Double(reviewed) / Double(album.count))
                .tint(.accentColor)
        }
        .contentShape(Rectangle())
    }
}
