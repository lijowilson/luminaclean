# LuminaClean architecture

Snapshot: 2026-12-03, source revision [265b7e5](https://github.com/lijowilson/luminaclean/commit/265b7e58be5cbd155c266ae2302e0d50d7ebd7c0). Describes the current feature branch, not a promise of future features.

## Platform and source map
Native iPhone app, SwiftUI, Swift 5 language mode, iOS deployment target 17.0, Xcode 27 toolchain in CI. Runtime availability gates enable newer capabilities. No server component is present in this source tree.

| Area | Implementation |
|---|---|
| App entry / navigation | `LuminaClean/App/LuminaCleanApp.swift`, `ContentView.swift`: inject observable view model; idle, permission, scanning, results |
| State and orchestration | `ViewModels/ScanViewModel.swift`: MainActor observable state, scan generations, cancellation, grouping, AI review, selection, deletion |
| PhotoKit boundary | `Services/PhotoLibraryService.swift`, `PhotoLibraryServicing`: read/write authorization, local image asset fetch, filters, performChanges deletion |
| Image retrieval | `Services/ImageLoader.swift`: sized PhotoKit requests, timeout, cancellation and detailed failure reasons |
| Analysis | `Services/PhotoAnalyzer.swift`, `PhotoAnalyzing`: Vision feature prints, grouped-photo quality scoring, optional Foundation Models review |
| Similarity | `Services/GroupBuilder.swift`: time-sorted pair comparisons, threshold and time-window pruning, union-find connected components |
| Models | `Models/Models.swift`: AnalyzedPhoto, GroupItem, SimilarGroup, TimeWindow, scoring method, capability state, log categories |
| UI | `Views/ResultsView.swift`, `GroupDetailView.swift`, `Components.swift`; home, scan and transition in ContentView |
| Design | `DesignSystem/AppTheme.swift`: adaptive semantic palette, orb glow, reusable radii and spacing, 650 ms completion duration |
| App icon | `Assets.xcassets/AppIcon.appiconset`: default/dark/tinted 1024 px PNGs; generator in `scripts/generate-app-icons.mjs`; Xcode resources phase |
| Tests | `LuminaCleanTests/ScanViewModelTests.swift`, `GroupBuilderTests.swift`: Swift Testing, stub assets and mock services |

## Scan and analysis lifecycle
1. Ask PhotoKit for read/write access. Authorized and limited access can scan; denied/restricted states prompt for permission. Only accessible image assets are fetched; screenshots and favorites may be excluded.
2. Load sized images locally, generate Vision feature prints, track attempted/analyzed/skipped counts and reasons. Work is asynchronous and bounded; do not load the entire full-resolution library. Cancellation propagates to child tasks, and generation checks prevent an old scan from overwriting a newer one.
3. Group by feature-print distance and creation-time window. The Match style selector maps Near-identical, Balanced (default) and More matches to provisional thresholds of 0.25, 0.50 and 0.75. Tapping or releasing the drag commits once and regroups cached results. VoiceOver can adjust by one stop. Default window 30 minutes; available windows 2 minutes, 30 minutes, 1 day, any time. Lower threshold is stricter. Union-find is transitive; unrestricted windows can approach quadratic comparisons. Group quality evaluation is cached in memory for regrouping; initial grouping and quality scoring finish before results.
4. Rank grouped images using on-device quality metrics. Vision aesthetics is gated at iOS 18+; classic face/sharpness fallback remains. Optional multimodal Apple Intelligence is gated at iOS 27+ and actual model/device availability, default preference on, manually disableable. It evaluates up to four ranked candidates per group and may reject false positives or revise the recommended keeper. The model returns similarity and a suggested keeper only. Facial cues apply to visible faces; the UI presents the suggestion without generated explanations.
5. Transition from scanning to results with a brief completion state; skip animation for Reduce Motion. Results show actual counts and distinguish empty, skipped and partial-analysis cases. AI verification can continue separately; user can pause it.

## Selection and deletion
`SimilarGroup.bestID` is the recommendation, not a compulsory keeper. The view model maintains a set of PhotoKit local identifiers marked for deletion and tracks manually edited groups. Default marks exclude recommended keepers and favorites. Regroup cancellation propagates to clustering. Bulk review explains changed selections and active group updates. Manual toggles resolve both IDs against current groups and ignore stale taps. They enforce last-keeper and favorite protection. Select all recommended intentionally resets choices; clear all protects the current groups against automatic re-marking. Background keeper changes respect manually edited groups; AI false-positive removal unmarks and removes that group. Settings regroup intentionally resets choices (disclosed in UI).

The results screen offers direct bulk deletion and optional selected-photo review. Confirmation snapshots exact IDs. Group detail also snapshots its selection. View model checks current marks, group keepers and favorites, then passes only matching assets to `PhotoLibraryService.deleteAssets`. The PhotoKit service re-fetches exactly those identifiers and rejects the entire request if an asset is missing or now a favorite. Native PhotoKit approval is required. Update counts and in-memory state on successful return, preserve selection on cancellation/failure, show honest indeterminate progress. The root view presents a count on success or reports native cancellation, even if a group detail view closes. Current implementation blocks deletion while background grouping/AI is active; on-demand AI also checks current group membership and grouping/deletion state after returning from the model. Recently Deleted is controlled by iOS, not this app. No guaranteed instant storage reclamation.

Group detail distinguishes marking from deletion and stacks its labels and controls at accessibility text sizes. The view disables marking for favorites and the final keeper.

## Data and privacy
The app toolbar opens a built-in privacy policy without Photos permission or a network connection. The policy explains that user-facing previews can request iCloud assets through PhotoKit.

AnalyzedPhoto and feature prints, quality cache, groups and selection are in-memory during app use; no persistent photo database is implemented. Image loading uses PhotoKit, and scanning skips assets unavailable locally rather than downloading them. Do not log private image content or introduce network analysis. OS logging categories are Lifecycle, Scan, ImageLoader, Analyzer, Grouping, AI and Deletion.

## CI and development
Use `xcodebuild test -project LuminaClean.xcodeproj -scheme LuminaClean -destination "platform=iOS Simulator,id=<available-iPhone-UDID>" -derivedDataPath VisualBuild -resultBundlePath TestResults.xcresult CODE_SIGNING_ALLOWED=NO` on a Mac with Xcode 27. CI selects an available iPhone excluding Duo, uses a 30-minute timeout, checks icon dimensions/alpha, builds/tests, then clones a dedicated visual simulator. Debug-only `--visual-fixture` supports home, scan, empty, populated and all-skipped previews in light/dark; the large-selection fixture is for mock selection tests. Visual capture uses the existing built app, screenshot PNGs and icon source PNGs. To include both scan videos, add `[scan videos]` to the head commit message of a feature-branch push that changes a CI-triggering path. Preview logs time simulator setup, fixture launches, capture and cleanup; test and preview artifacts retained seven days. Fixture deletion is blocked. Main is not an authorized development target. See AGENTS.md.

## Limits and future work
No videos, advanced comparisons/zoom, persistent scan history, guaranteed background scans or measured reclaimed storage in Phase 2. Feature print grouping is transitive; iCloud-only/failed assets are skipped; AI false positives remain possible. Device support and real deletion behavior must be verified on a physical iPhone. See roadmap for future phases and status for open validation gaps.

## Matching benchmark

On `feature/match-calibration`, a push with `[match calibration]` in the commit
message runs only the macOS Vision benchmark and uploads the `match-calibration`
artifact. Use the marker only for benchmark work. Regular pushes still run the
app suite. Benchmark and full runs use separate concurrency groups. It reports
pair distances and connected-component grouping errors at the three presets
and every observed cutoff. See [fixture notes](../scripts/calibration-fixtures/README.md)
for dataset and platform limitations.

The public benchmark runs separately on a pinned set of Google HDR+ burst
frames and Commons landmark lookalikes. CI verifies download checksums and
includes the source and license manifest with the public CSVs.

The expanded public set reports feature print, distance calculation and
grouping/report times in `timing.csv`. The sweep reuses connected components
as the cutoff rises and emits rows when membership changes or a preset is
reached. All image pairs are eligible in this benchmark. Timings cover Mac
Vision and the benchmark sweep, not iPhone scanning or AI review.

The hard fixture set uses 13 synthetic photos with known groups, including
lookalikes. A benchmark push also marked `[hard fixtures]` runs only that set
at 0.50, 0.525, 0.55 and 0.75.
