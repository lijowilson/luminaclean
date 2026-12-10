# LuminaClean – find and delete similar photos (iPhone, SwiftUI)

Scans your photo library, groups look-alike shots, suggests a high-quality photo to keep
(favorites are always kept), and lets you review before anything is deleted.
Deleted photos go to **Recently Deleted** for 30 days.

## What you need

- A **Mac with Xcode 27 (current project and CI toolchain)** (iPhone apps can only be built on a Mac)
- An iPhone on **iOS 17+** and a USB cable
- A free Apple ID (add it in Xcode → Settings → Accounts)

## Install on your iPhone

1. Clone this repo and open `LuminaClean.xcodeproj` in Xcode.
2. Go to "Run it" below.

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
3. Use **Delete N marked photos** for quick bulk cleanup, or **Review selected photos** for optional inspection. Select all recommended or clear all as needed. The app asks for confirmation, followed by iOS's own confirmation.

## Tuning

- **Match style** offers Near-identical, Balanced (default), and More matches. Tap a stop or drag and release to regroup without rescanning. Broader matching may include unrelated photos and take longer to review.
- **Photos taken within** limits comparisons to photos shot close together in time. This is what keeps
  big libraries fast; "Any time" compares every pair and gets slow past a few thousand photos.

## How it works

| Step | Code |
|---|---|
| Fetch photos, request permission, delete | `PhotoLibraryService.swift` (PhotoKit), orchestrated by `ScanViewModel.swift` |
| Thumbnail loading | `ImageLoader.swift` |
| Similarity (`VNGenerateImageFeaturePrintRequest`) and quality score (Vision aesthetics where supported, face capture quality, sharpness and resolution; optional on-device multimodal review) | `PhotoAnalyzer.swift` |
| Clustering photos into groups | `GroupBuilder.swift` |
| UI | `ContentView`, `ResultsView`, `GroupDetailView`, `Components` |

## Safety behaviour

- Nothing is deleted without you tapping the delete button, then confirming in iOS's own dialog.
- **Skip favorites** (on by default): photos you've hearted in the Photos app are left out of the
  scan completely, so they're never compared, grouped, or deleted. Turn it off to compare them too;
  even then, favorites are not eligible for manual or automatic deletion in the current feature branch.
- You can't mark every photo in a group; at least one keeper always remains.
- If iOS access is set to "Selected Photos" (limited), only those photos are scanned.

## Known limits

- Photos stored only in iCloud (not on the phone) are skipped rather than downloaded.
- Grouping is transitive: if A≈B and B≈C, all three land in one group even if A and C differ more.
  Lower the strictness if groups look too broad.
- Videos aren't scanned.

## Current development status

Version **1.9.0**, build **17** (unreleased). The scan screen has a green aura that expands and draws inward. Results list **Apple Intelligence verified** groups first, with an **AI verified** badge on each of those groups and **AI suggested keep** on the photo it recommended. When Apple Intelligence is verifying groups, **Continue in background** asks iOS to keep this pass running after you leave the app. The app can be signed with a Personal Team, and iOS may queue the continued task when resources are busy. This test build sends groups with a Vision joining distance of 0.50 or less to Apple Intelligence. Wider matches keep their Vision recommendations. The verification counter shows only the queued Apple Intelligence groups, with at least 2 seconds between groups while the app is in the background. Apple Intelligence can still throttle background model requests; the app retains the unfinished group and resumes it when the app returns to the foreground. iOS 27 requires a separate entitlement for background Neural Engine access. Background Apple Intelligence remains best effort. **Resume verification** is available for an interrupted pass within the current scan session. Open **Compare photos** in a result group to inspect alternate photos with pinch or button zoom and keep any photo. Open **Privacy Policy** in the app toolbar before granting Photos access. Deletion shows a result after Apple Photos responds. The public App Store policy URL is pending. [CI run #44](https://github.com/lijowilson/luminaclean/actions/runs/48395442227) passed the Xcode build, all 24 Swift Testing cases and light/dark visual previews. That simulator result does not verify Personal Team signing or background inference behavior on a physical iPhone. See [project status](docs/PROJECT_STATUS.md) for details.

## Project documentation

Start with [AGENTS.md](AGENTS.md) and [project status](docs/PROJECT_STATUS.md) when resuming development in a new chat or coding agent. Read the [requirements](docs/REQUIREMENTS.md), [architecture](docs/ARCHITECTURE.md), [roadmap](docs/ROADMAP.md), [version history and policy](docs/VERSION_HISTORY.md), [wireframes](docs/design/wireframes.md) and [app icon design](docs/design/app-icon.md) for the relevant task. The repository, not chat history, is the source of truth. Status notes are dated snapshots; verify the live branch and CI before editing.
