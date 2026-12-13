# Swipr for iPhone

An iPhone port of SWIPR: swipe through your photos and videos, right to keep, left to mark for deletion, then delete them all at once from the Review tab.

- Works fully offline: no accounts, analytics, trackers, or networking code.
- Nothing is deleted until you confirm in Review, and iOS asks again before deleting.
- Deleted items go to **Photos › Albums › Recently Deleted** for 30 days.

Requires iOS 17 or later and Xcode 16 or later.

## Install it on your iPhone

1. On your Mac, install **Xcode** from the Mac App Store and open it once so it finishes setting up.
2. Get this code onto your Mac (GitHub › Code › Download ZIP, or `git clone`), on the branch that contains the `ios` folder.
3. Double-click `ios/Swipr.xcodeproj` to open it in Xcode.
4. Sign in: **Xcode › Settings › Accounts › +** › Apple ID. A free Apple ID works.
5. In the left sidebar click **Swipr** (blue icon) › target **Swipr** › **Signing & Capabilities** › set **Team** to your name (Personal Team). The bundle identifier fills in automatically from your team.
6. Plug in your iPhone with a cable, unlock it, and tap **Trust** if asked. Pick your iPhone in the device menu at the top of Xcode.
7. On the iPhone, turn on **Settings › Privacy & Security › Developer Mode** (the iPhone restarts). This option appears after step 6.
8. Press **▶ Run** (⌘R) in Xcode.
9. The first time, iOS blocks the app until you trust yourself as a developer: **Settings › General › VPN & Device Management** › your Apple ID › **Trust**. Then open Swipr.

With a free Apple ID the app stops opening after 7 days. Plug the phone in and press Run again to renew it; your progress is kept. A paid Apple Developer account ($99/year) extends that to a year.

## Code layout

| Folder | What's in it |
| --- | --- |
| `Swipr/Models` | Media types, filtering, sorting, "similar photos" detection |
| `Swipr/Stores` | Photo library access (PhotoKit), saved decisions + undo, settings |
| `Swipr/Views` | Swipe, Albums, Review, Settings, onboarding, full-screen preview |

## Credits

Ported from [SWIPR for Android](https://github.com/waseemshahi/swipr) by Waseem Shahi, licensed under the Apache License 2.0 (see `../LICENSE`). Rewritten in Swift/SwiftUI for iOS.
