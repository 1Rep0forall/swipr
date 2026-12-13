import SwiftUI
import UIKit

struct OnboardingView: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(LibraryStore.self) private var library
    @Environment(\.colorScheme) private var colorScheme

    @State private var page = 0

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $page) {
                OnboardingPage(
                    systemImage: "rectangle.stack.fill",
                    title: "Keep what matters.\nSwipe away what doesn't.",
                    text: "Go through your photos and videos one at a time and decide in a second."
                )
                .tag(0)

                OnboardingPage(
                    systemImage: "hand.draw.fill",
                    title: "Right to keep.\nLeft to mark for deletion.",
                    text: "Changed your mind? Tap undo. Tap a card to see it full screen."
                )
                .tag(1)

                OnboardingPage(
                    systemImage: "checkmark.shield.fill",
                    title: "Nothing is deleted\nuntil you say so.",
                    text: "Marked photos wait in Review. When you delete, iOS asks you to confirm, and "
                        + "the photos stay in Recently Deleted for 30 days. Swipr has no accounts, "
                        + "no tracking, and never goes online."
                )
                .tag(2)
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))

            Button {
                if page < 2 {
                    withAnimation { page += 1 }
                } else {
                    settings.onboardingCompleted = true
                    Task { await library.requestAccess() }
                }
            } label: {
                Text(page < 2 ? "Next" : "Get started")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .background(settings.background(for: colorScheme).ignoresSafeArea())
    }
}

private struct OnboardingPage: View {
    let systemImage: String
    let title: String
    let text: String

    var body: some View {
        VStack(spacing: 22) {
            Spacer()
            Image(systemName: systemImage)
                .font(.system(size: 80))
                .foregroundStyle(Color.accentColor)
            Text(title)
                .font(.title.weight(.bold))
                .multilineTextAlignment(.center)
            Text(text)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)
            Spacer()
            Spacer()
        }
        .padding()
    }
}

struct PermissionView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(SettingsStore.self) private var settings
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let undecided = library.authorization == .notDetermined
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 72))
                .foregroundStyle(Color.accentColor)
            Text("Swipr needs your photos")
                .font(.title.weight(.bold))
            Text(undecided
                 ? "Allow access so you can sort your library. Everything stays on your iPhone."
                 : "Photo access is turned off. Turn it on in iPhone Settings › Swipr › Photos.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 32)
            Button {
                if undecided {
                    Task { await library.requestAccess() }
                } else if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            } label: {
                Text(undecided ? "Allow access" : "Open Settings")
                    .font(.headline)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .background(settings.background(for: colorScheme).ignoresSafeArea())
    }
}
