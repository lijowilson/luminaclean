# Photo Cleaner – find and delete similar photos (iPhone, SwiftUI)

Scans your photo library, groups look-alike shots, suggests the sharpest one to keep
(favorites are always kept), and lets you review before anything is deleted.
Deleted photos go to **Recently Deleted** for 30 days.

## What you need

- A **Mac with Xcode 15 or newer** (iPhone apps can only be built on a Mac)
- An iPhone on **iOS 17+** and a USB cable
- A free Apple ID (add it in Xcode → Settings → Accounts)

## Install on your iPhone

### Option A – XcodeGen (fastest)

1. In Terminal: `brew install xcodegen`
2. `cd` into this folder, then run `xcodegen`
3. Open `SimilarPhotoCleaner.xcodeproj`
4. Go to step "Run it" below

### Option B – Manual Xcode project

1. Xcode → **File → New → Project → iOS → App**. Name it `SimilarPhotoCleaner`,
   Interface **SwiftUI**, Language **Swift**.
2. Delete the template's `ContentView.swift` and `SimilarPhotoCleanerApp.swift`.
3. Drag all `.swift` files from the `SimilarPhotoCleaner/` folder into the project
   (tick "Copy items if needed").
4. Select the project → target → **Info** tab → add the key
   **Privacy - Photo Library Usage Description** with any text, e.g.
   "Finds similar photos so you can delete them."
5. Target → **Build Settings**: set **Swift Language Version** to **Swift 5**, and if you see
   **Default Actor Isolation**, set it to **nonisolated**.
6. Target → **General** → set **Minimum Deployments** to iOS 17.0.

### Run it

1. Plug in your iPhone and tap **Trust** on the phone.
2. iPhone: **Settings → Privacy & Security → Developer Mode → On** (it restarts the phone).
3. In Xcode: target → **Signing & Capabilities** → tick *Automatically manage signing* and choose your
   Personal Team. If the bundle ID is taken, change it to something unique.
4. Pick your iPhone at the top of Xcode and press **Run (▶)**.
5. First launch only: iPhone **Settings → General → VPN & Device Management** → trust your developer
   profile.

A free Apple ID build expires after **7 days**; just press Run again to reinstall.

## Using the app

1. Choose the matching settings and tap **Scan Library**.
2. Each group shows the suggested keeper with a green border. Tap a group to review it,
   and flip any photo between **Keep** and **Delete**.
3. Tap **Delete N marked photos**. iOS shows its own confirmation before deleting.

## Tuning

- **Match strictness** is the maximum Vision feature-print distance for two photos to count as
  similar. Start at 0.45; if unrelated photos get grouped, lower it, and if obvious duplicates are
  missed, raise it. Changing it regroups instantly without re-scanning.
- **Photos taken within** limits comparisons to photos shot close together in time. This is what keeps
  big libraries fast; "Any time" compares every pair and gets slow past a few thousand photos.

## How it works

| Step | Code |
|---|---|
| Fetch photos, request permission, delete | `ScanViewModel.swift` (PhotoKit) |
| Thumbnail loading | `ImageLoader.swift` |
| Similarity (`VNGenerateImageFeaturePrintRequest`) and quality score (Laplacian sharpness + face capture quality) | `PhotoAnalyzer.swift` |
| Clustering photos into groups | `GroupBuilder.swift` |
| UI | `ContentView`, `ResultsView`, `GroupDetailView`, `Components` |

## Safety behaviour

- Nothing is deleted without you tapping the delete button, then confirming in iOS's own dialog.
- **Skip favorites** (on by default): photos you've hearted in the Photos app are left out of the
  scan completely, so they're never compared, grouped, or deleted. Turn it off to compare them too;
  even then, favorites are never pre-marked for deletion.
- You can't mark every photo in a group; at least one keeper always remains.
- If iOS access is set to "Selected Photos" (limited), only those photos are scanned.

## Known limits

- Photos stored only in iCloud (not on the phone) are skipped rather than downloaded.
- Grouping is transitive: if A≈B and B≈C, all three land in one group even if A and C differ more.
  Lower the strictness if groups look too broad.
- Videos aren't scanned.
