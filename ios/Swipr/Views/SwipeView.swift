import SwiftUI

struct SwipeView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(DecisionStore.self) private var decisions
    @Environment(SettingsStore.self) private var settings
    @Environment(AppState.self) private var appState
    @Environment(\.colorScheme) private var colorScheme

    @State private var dragOffset: CGSize = .zero
    @State private var isFlyingOut = false
    @State private var pastThreshold = false
    @State private var cardWidth: CGFloat = 320
    @State private var previewItem: MediaItem?

    var body: some View {
        let list = appState.filteredSorted(library: library, settings: settings)
        let queue = Array(list.lazy.filter { decisions.decision(for: $0.id) == .unreviewed }.prefix(2))
        let stats = MediaLogic.stats(list, decisions: decisions.decisions)

        VStack(spacing: 14) {
            header(stats: stats)
            FilterBar()
            if library.isLimited {
                limitedAccessBanner
            }
            cardArea(queue: queue, stats: stats)
            actionButtons(current: queue.first)
        }
        .padding(.horizontal)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .background(settings.background(for: colorScheme).ignoresSafeArea())
        .fullScreenCover(item: $previewItem) { item in
            MediaPreviewView(
                item: item,
                onKeep: { commit(.keep, item: item) },
                onDelete: { commit(.pendingDelete, item: item) }
            )
        }
    }

    // MARK: - Header

    private func header(stats: SessionStats) -> some View {
        let album = appState.selectedAlbum(in: library)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(album?.title ?? "Swipr")
                    .font(.largeTitle.weight(.bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Spacer()
                Button {
                    if decisions.undo() != nil {
                        Haptics.impact(.light, enabled: settings.hapticsEnabled)
                    }
                } label: {
                    Image(systemName: "arrow.uturn.backward.circle")
                        .font(.title2)
                }
                .disabled(!decisions.canUndo)
                .accessibilityLabel("Undo")

                sortMenu
            }

            HStack(spacing: 8) {
                StatPill(value: stats.remaining, label: "left", color: .secondary)
                StatPill(value: stats.kept, label: "kept", color: .green)
                StatPill(value: stats.pendingDelete, label: "to delete", color: .red)
                Spacer()
                if library.isScanning || library.isLoadingDetails {
                    ProgressView().controlSize(.small)
                }
            }

            ProgressView(value: stats.progress)
                .tint(.accentColor)
        }
    }

    private var sortMenu: some View {
        Menu {
            Picker("Sort", selection: Binding(
                get: { appState.activeSort(settings) },
                set: { appState.sortOverride = $0 }
            )) {
                ForEach(MediaSort.allCases) { sort in
                    Text(sort.label).tag(sort)
                }
            }
        } label: {
            Image(systemName: "arrow.up.arrow.down.circle")
                .font(.title2)
        }
        .accessibilityLabel("Sort")
    }

    private var limitedAccessBanner: some View {
        HStack {
            Image(systemName: "photo.badge.exclamationmark")
            Text("Swipr can only see the photos you picked.")
                .font(.footnote)
            Spacer()
            Button("Change") { library.presentLimitedLibraryPicker() }
                .font(.footnote.weight(.semibold))
        }
        .padding(10)
        .background(settings.cardBackground(for: colorScheme), in: RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Cards

    private func cardArea(queue: [MediaItem], stats: SessionStats) -> some View {
        GeometryReader { geo in
            ZStack {
                if queue.isEmpty {
                    if library.isScanning && !library.hasLoadedOnce {
                        ProgressView("Loading your library…")
                    } else {
                        EmptyQueueView(stats: stats)
                    }
                } else {
                    ForEach(Array(queue.enumerated().reversed()), id: \.element.id) { index, item in
                        card(for: item, isTop: index == 0, width: geo.size.width)
                    }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .onAppear { cardWidth = geo.size.width }
            .onChange(of: geo.size.width) { _, width in cardWidth = width }
        }
    }

    private func card(for item: MediaItem, isTop: Bool, width: CGFloat) -> some View {
        let threshold = width * settings.swipeSensitivity.distanceFraction
        return MediaCardView(item: item, showInfo: settings.showMediaInfo)
            .background(settings.cardBackground(for: colorScheme), in: RoundedRectangle(cornerRadius: 24))
            .overlay {
                if isTop && settings.swipeIndicatorEnabled {
                    SwipeIndicatorOverlay(offset: dragOffset.width, threshold: threshold)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .shadow(color: .black.opacity(isTop ? 0.18 : 0.05), radius: 12, y: 6)
            .scaleEffect(isTop ? 1 : 0.94)
            .offset(isTop ? dragOffset : CGSize(width: 0, height: 10))
            .rotationEffect(.degrees(isTop ? Double(dragOffset.width / 22) : 0), anchor: .bottom)
            .allowsHitTesting(isTop)
            .onTapGesture { previewItem = item }
            .gesture(dragGesture(for: item, width: width, threshold: threshold))
            .accessibilityElement(children: .combine)
            .accessibilityHint("Swipe right to keep, left to mark for deletion")
            .accessibilityAction(named: "Keep") { commit(.keep, item: item) }
            .accessibilityAction(named: "Mark for deletion") { commit(.pendingDelete, item: item) }
    }

    private func dragGesture(for item: MediaItem, width: CGFloat, threshold: CGFloat) -> some Gesture {
        DragGesture()
            .onChanged { value in
                guard !isFlyingOut else { return }
                dragOffset = value.translation
                let crossed = abs(value.translation.width) > threshold
                if crossed != pastThreshold {
                    pastThreshold = crossed
                    if crossed { Haptics.impact(.light, enabled: settings.hapticsEnabled) }
                }
            }
            .onEnded { value in
                guard !isFlyingOut else { return }
                let dx = value.translation.width
                let vx = value.velocity.width
                let flick = settings.swipeSensitivity.velocity
                if dx > threshold || (vx > flick && dx > 30) {
                    commit(.keep, item: item)
                } else if dx < -threshold || (vx < -flick && dx < -30) {
                    commit(.pendingDelete, item: item)
                } else {
                    pastThreshold = false
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                        dragOffset = .zero
                    }
                }
            }
    }

    private func commit(_ decision: MediaDecision, item: MediaItem) {
        guard !isFlyingOut else { return }
        isFlyingOut = true
        Haptics.impact(decision == .keep ? .soft : .rigid, enabled: settings.hapticsEnabled)
        let direction: CGFloat = decision == .keep ? 1 : -1
        withAnimation(.easeIn(duration: 0.18)) {
            dragOffset = CGSize(width: direction * cardWidth * 1.6, height: dragOffset.height + 30)
        } completion: {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                decisions.record(decision, for: item.id)
                dragOffset = .zero
            }
            pastThreshold = false
            isFlyingOut = false
        }
    }

    // MARK: - Buttons

    private func actionButtons(current: MediaItem?) -> some View {
        HStack(spacing: 28) {
            RoundActionButton(systemImage: "xmark", color: .red, size: 64, label: "Mark for deletion") {
                if let current { commit(.pendingDelete, item: current) }
            }
            RoundActionButton(systemImage: "arrow.uturn.backward", color: .secondary, size: 48, label: "Undo") {
                if decisions.undo() != nil { Haptics.impact(.light, enabled: settings.hapticsEnabled) }
            }
            .disabled(!decisions.canUndo)
            RoundActionButton(systemImage: "heart.fill", color: .green, size: 64, label: "Keep") {
                if let current { commit(.keep, item: current) }
            }
        }
        .disabled(current == nil && !decisions.canUndo)
        .opacity(current == nil ? 0.5 : 1)
    }
}

// MARK: - Pieces

struct MediaCardView: View {
    let item: MediaItem
    let showInfo: Bool

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            AssetImageView(id: item.id, contentMode: .fit)

            if item.kind == .video {
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(.white.opacity(0.9))
                    .shadow(radius: 6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            if showInfo {
                VStack(alignment: .leading, spacing: 2) {
                    if !item.fileName.isEmpty {
                        Text(item.fileName)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                    }
                    Text(item.compactInfoLine)
                        .font(.caption)
                        .opacity(0.85)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    LinearGradient(colors: [.clear, .black.opacity(0.65)], startPoint: .top, endPoint: .bottom)
                )
            }
        }
    }
}

struct SwipeIndicatorOverlay: View {
    let offset: CGFloat
    let threshold: CGFloat

    var body: some View {
        let progress = min(1, abs(offset) / max(threshold, 1))
        ZStack(alignment: offset > 0 ? .topLeading : .topTrailing) {
            Color.clear
            if offset != 0 {
                Text(offset > 0 ? "KEEP" : "DELETE")
                    .font(.title.weight(.heavy))
                    .foregroundStyle(offset > 0 ? Color.green : Color.red)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(offset > 0 ? Color.green : Color.red, lineWidth: 4)
                    )
                    .rotationEffect(.degrees(offset > 0 ? -12 : 12))
                    .padding(24)
                    .opacity(progress)
            }
        }
        .allowsHitTesting(false)
    }
}

struct StatPill: View {
    let value: Int
    let label: String
    let color: Color

    var body: some View {
        HStack(spacing: 4) {
            Text("\(value)").fontWeight(.bold).foregroundStyle(color)
            Text(label).foregroundStyle(.secondary)
        }
        .font(.footnote)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color.secondary.opacity(0.12), in: Capsule())
    }
}

struct RoundActionButton: View {
    let systemImage: String
    let color: Color
    let size: CGFloat
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: size * 0.38, weight: .bold))
                .foregroundStyle(color)
                .frame(width: size, height: size)
                .background(Circle().fill(color.opacity(0.14)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

struct FilterBar: View {
    @Environment(AppState.self) private var appState
    @Environment(SettingsStore.self) private var settings
    @Environment(LibraryStore.self) private var library

    var body: some View {
        let active = appState.activeFilter(settings)
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if let album = appState.selectedAlbum(in: library) {
                    chip(title: album.title, systemImage: "xmark.circle.fill", selected: true) {
                        appState.clearAlbum()
                    }
                }
                ForEach(MediaFilter.selectable) { filter in
                    chip(title: filter.label, systemImage: nil, selected: active == filter) {
                        appState.selectFilter(filter)
                    }
                }
            }
        }
    }

    private func chip(title: String, systemImage: String?, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(title).lineLimit(1)
                if let systemImage { Image(systemName: systemImage) }
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .foregroundStyle(selected ? Color.white : Color.primary)
            .background(Capsule().fill(selected ? Color.accentColor : Color.secondary.opacity(0.14)))
        }
        .buttonStyle(.plain)
    }
}

struct EmptyQueueView: View {
    let stats: SessionStats
    @Environment(AppState.self) private var appState
    @Environment(DecisionStore.self) private var decisions
    @Environment(LibraryStore.self) private var library

    var body: some View {
        let pending = decisions.pendingDeleteIds.filter { library.itemsById[$0] != nil }.count
        VStack(spacing: 14) {
            Image(systemName: stats.total == 0 ? "photo.on.rectangle.angled" : "checkmark.seal.fill")
                .font(.system(size: 54))
                .foregroundStyle(Color.accentColor)
            Text(stats.total == 0 ? "Nothing here" : "All caught up")
                .font(.title2.weight(.bold))
            Text(stats.total == 0
                 ? "No photos or videos match this filter."
                 : "You've sorted everything in this view.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            if pending > 0 {
                Button {
                    appState.selectedTab = .review
                } label: {
                    Text("Review \(pending) to delete")
                        .fontWeight(.semibold)
                        .padding(.horizontal, 8)
                }
                .buttonStyle(.borderedProminent)
                .padding(.top, 6)
            }
        }
        .padding()
    }
}
