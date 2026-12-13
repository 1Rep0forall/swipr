import SwiftUI
import UIKit

struct SettingsView: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(DecisionStore.self) private var decisions
    @Environment(LibraryStore.self) private var library
    @Environment(\.colorScheme) private var colorScheme

    @State private var confirmReset = false

    var body: some View {
        @Bindable var settings = settings
        let stats = MediaLogic.stats(library.items, decisions: decisions.decisions)

        NavigationStack {
            Form {
                Section("Appearance") {
                    Picker("Theme", selection: $settings.themeMode) {
                        ForEach(ThemeMode.allCases) { Text($0.label).tag($0) }
                    }
                    Toggle("Pure black in dark mode", isOn: $settings.pitchBlack)
                    accentPicker
                    Picker("Font style", selection: $settings.displayFont) {
                        ForEach(DisplayFont.allCases) { font in
                            Text(font.label).fontDesign(font.design).tag(font)
                        }
                    }
                }

                Section("Swiping") {
                    Toggle("Haptics", isOn: $settings.hapticsEnabled)
                    Picker("Swipe sensitivity", selection: $settings.swipeSensitivity) {
                        ForEach(SwipeSensitivity.allCases) { Text($0.label).tag($0) }
                    }
                    Toggle("Show KEEP / DELETE labels", isOn: $settings.swipeIndicatorEnabled)
                    Toggle("Show photo details on cards", isOn: $settings.showMediaInfo)
                }

                Section("Library") {
                    Picker("Start with", selection: $settings.defaultFilter) {
                        ForEach(MediaFilter.selectable) { Text($0.label).tag($0) }
                    }
                    Picker("Default sort", selection: $settings.defaultSort) {
                        ForEach(MediaSort.allCases) { Text($0.label).tag($0) }
                    }
                    Toggle("Include videos", isOn: $settings.includeVideos)
                    Toggle("Include screenshots", isOn: $settings.includeScreenshots)
                    LabeledContent("Photo access", value: library.isLimited ? "Selected photos" : "Full library")
                    if library.isLimited {
                        Button("Choose more photos") { library.presentLimitedLibraryPicker() }
                    }
                    Button("Change access in iPhone Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                }

                Section("Progress") {
                    LabeledContent("Photos & videos", value: "\(stats.total)")
                    LabeledContent("Sorted", value: "\(stats.reviewed)")
                    LabeledContent("Kept", value: "\(stats.kept)")
                    LabeledContent("Waiting to delete", value: "\(stats.pendingDelete)")
                    Button("Reset all progress", role: .destructive) { confirmReset = true }
                    Button("Show the intro again") { settings.onboardingCompleted = false }
                }

                Section("About") {
                    LabeledContent("Version", value: appVersion)
                    NavigationLink("Privacy") { PrivacyView() }
                    NavigationLink("Credits & license") { CreditsView() }
                }
            }
            .scrollContentBackground(.hidden)
            .background(settings.background(for: colorScheme).ignoresSafeArea())
            .navigationTitle("Settings")
            .confirmationDialog(
                "Reset all progress?",
                isPresented: $confirmReset,
                titleVisibility: .visible
            ) {
                Button("Reset", role: .destructive) { decisions.resetAll() }
            } message: {
                Text("Every photo goes back to unsorted, including ones waiting in Review. No photos are deleted.")
            }
        }
    }

    private var accentPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Accent color")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(AccentPreset.allCases.filter { $0 != .custom }) { preset in
                        let color = presetColor(preset)
                        Button {
                            settings.accentPreset = preset
                        } label: {
                            Circle()
                                .fill(color)
                                .frame(width: 30, height: 30)
                                .overlay(
                                    Circle()
                                        .stroke(Color.primary, lineWidth: settings.accentPreset == preset ? 3 : 0)
                                        .padding(-4)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(preset.label)
                    }
                    ColorPicker(
                        "Custom",
                        selection: Binding(
                            get: { Color(hex: settings.customAccentHex) ?? .red },
                            set: { newColor in
                                settings.customAccentHex = newColor.hexString
                                settings.accentPreset = .custom
                            }
                        ),
                        supportsOpacity: false
                    )
                    .labelsHidden()
                    .overlay(
                        Circle()
                            .stroke(Color.primary, lineWidth: settings.accentPreset == .custom ? 3 : 0)
                            .padding(-4)
                            .allowsHitTesting(false)
                    )
                }
                .padding(6)
            }
        }
        .padding(.vertical, 4)
    }

    private func presetColor(_ preset: AccentPreset) -> Color {
        if preset == .monochrome { return colorScheme == .dark ? .white : Color(white: 0.07) }
        return Color(hex: preset.hex ?? "") ?? .red
    }

    private var appVersion: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(version) (\(build))"
    }
}

struct PrivacyView: View {
    var body: some View {
        List {
            Section {
                Label("No accounts, ads, analytics or trackers.", systemImage: "person.crop.circle.badge.xmark")
                Label("Swipr contains no code that connects to the internet.", systemImage: "wifi.slash")
                Label("Your keep / delete choices are stored only on this iPhone.", systemImage: "iphone")
                Label("Nothing is deleted until you confirm in Review, and iOS asks you again before it deletes.",
                      systemImage: "checkmark.shield")
                Label("Deleted items go to Recently Deleted in Photos for 30 days.", systemImage: "arrow.uturn.backward")
            }
            Section {
                Text("If you use iCloud Photos, iOS's own Photos service may download full-size originals "
                     + "from iCloud when you view them. That's Apple's system doing it, not Swipr.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Privacy")
    }
}

struct CreditsView: View {
    var body: some View {
        List {
            Section {
                Text("Swipr for iPhone is a port of SWIPR for Android by Waseem Shahi, "
                     + "rewritten in Swift for iOS. The original is licensed under the Apache License 2.0, "
                     + "and this port is distributed under the same license.")
                Link("Original project on GitHub", destination: URL(string: "https://github.com/waseemshahi/swipr")!)
            }
            Section("Changes from the original") {
                Text("Rewritten for iOS with SwiftUI and PhotoKit; Android-only features "
                     + "(folders, Android storage permissions, bundled fonts, donation links) "
                     + "replaced with iPhone equivalents or removed.")
                    .font(.footnote)
            }
        }
        .navigationTitle("Credits")
    }
}
