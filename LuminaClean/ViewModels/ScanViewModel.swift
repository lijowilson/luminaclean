import BackgroundTasks
import Observation
import os
import Photos
import SwiftUI
import UIKit

@MainActor
@Observable
final class ScanViewModel {
    enum Phase { case idle, needsPermission, scanning, results }
    enum DeletionOutcome: Equatable {
        case movedToRecentlyDeleted(Int)
        case cancelled
    }

    // MARK: - State

    private(set) var phase: Phase = .idle
    private(set) var progress: Double = 0
    private(set) var scannedCount = 0
    private(set) var totalCount = 0
    private(set) var analyzedCount = 0
    private(set) var skippedCount = 0
    private(set) var photosPerSecond: Double = 0
    private(set) var estimatedSecondsRemaining: TimeInterval?
    private(set) var isGrouping = false
    private(set) var isDeleting = false
    private(set) var groupingStatus = "Finding similar photos…"
    private(set) var groups: [SimilarGroup] = []
    private(set) var deletedTotal = 0
    var deletionOutcome: DeletionOutcome?
    private(set) var markedForDeletion: Set<String> = []
    var errorMessage: String?
    @ObservationIgnored private var manuallyEditedGroups: Set<UUID> = []

    // MARK: - AI State & Settings

    private(set) var multimodalSupport: MultimodalAISupport
    private(set) var isRunningMultimodalAI = false
    private(set) var aiReviewedCount = 0
    private(set) var aiTotalGroups = 0
    private(set) var aiFilteredCount = 0
    private(set) var backgroundReviewStatus: String?
    private(set) var isBackgroundReviewRequested = false
    @ObservationIgnored private var resumeInterruptedReviewOnForeground = false

    var canResumeMultimodalReview: Bool {
        isMultimodalActive && !isRunningMultimodalAI && !isGrouping && !isDeleting
            && aiReviewedCount < aiTotalGroups
    }

    var preferMultimodalAI = true {
        didSet {
            guard oldValue != preferMultimodalAI else { return }
            AppLog.ai.notice("User toggled preferMultimodalAI=\(self.preferMultimodalAI) (supported=\(self.multimodalSupport.isAvailable))")
            if phase == .results {
                if isMultimodalActive {
                    startMultimodalReviewPass()
                } else {
                    regroup(debounce: false)
                }
            }
        }
    }

    var isMultimodalActive: Bool {
        preferMultimodalAI && multimodalSupport.isAvailable
    }

    // MARK: - Matching Settings

    var includeScreenshots = false

    /// When on, photos marked as Favorite in the Photos app are excluded from
    /// comparison entirely, so they can never be grouped or marked for deletion.
    var skipFavorites = true {
        didSet {
            guard oldValue != skipFavorites else { return }
            AppLog.scan.notice("User toggled skipFavorites=\(self.skipFavorites) (lastScanIncludedFavorites=\(self.lastScanIncludedFavorites))")
            if phase == .results { regroup(debounce: false) }
        }
    }

    private(set) var favoritesExcludedCount = 0
    private(set) var lastScanIncludedFavorites = false

    /// True when the user turned "Skip favorites" off after a scan that excluded them.
    var needsRescanForFavorites: Bool {
        phase == .results && !skipFavorites && !lastScanIncludedFavorites
    }

    var timeWindow: TimeWindow = .thirtyMinutes {
        didSet { if phase == .results, oldValue != timeWindow { regroup() } }
    }

    /// Max feature-print distance. Lower = stricter (near-identical only).
    var matchStyle: MatchStyle = .balanced {
        didSet { if phase == .results, oldValue != matchStyle { regroup() } }
    }

    private var threshold: Float { matchStyle.threshold }

    // MARK: - Private

    @ObservationIgnored private let photoLibrary: any PhotoLibraryServicing
    @ObservationIgnored private let analyzer: any PhotoAnalyzing
    @ObservationIgnored private let isAppInBackground: @MainActor () -> Bool
    @ObservationIgnored private var analyzed: [AnalyzedPhoto] = []
    @ObservationIgnored private var qualityCache: [String: PhotoAnalyzer.QualityEvaluation] = [:]
    @ObservationIgnored private var scanTask: Task<Void, Never>?
    @ObservationIgnored private var scanGeneration = UUID()
    @ObservationIgnored private var regroupTask: Task<Void, Never>?
    @ObservationIgnored private var aiReviewTask: Task<Void, Never>?
    @ObservationIgnored private var aiReviewGroupIDs: [UUID] = []
    @ObservationIgnored private var backgroundReviewIdentifier: String?
    @ObservationIgnored private var backgroundReviewTask: BGTask?

    init(
        photoLibrary: any PhotoLibraryServicing = PhotoLibraryService(),
        analyzer: any PhotoAnalyzing = PhotoAnalyzer(),
        multimodalSupport: MultimodalAISupport? = nil,
        isAppInBackground: @escaping @MainActor () -> Bool = { UIApplication.shared.applicationState == .background }
    ) {
        self.photoLibrary = photoLibrary
        self.analyzer = analyzer
        self.isAppInBackground = isAppInBackground
        let support = multimodalSupport ?? PhotoAnalyzer.checkMultimodalSupport()
        self.multimodalSupport = support
        switch support {
        case .available:
            AppLog.ai.notice("On-device Apple Intelligence multimodal AI is AVAILABLE")
        case .unavailable(let reason):
            AppLog.ai.notice("Multimodal AI unavailable (\(reason, privacy: .public))")
        }
    }

    #if DEBUG && targetEnvironment(simulator)
    private final class PreviewAsset: PHAsset, @unchecked Sendable {
        let previewID: String
        init(_ id: String) { previewID = id; super.init() }
        override var localIdentifier: String { previewID }
        override var isFavorite: Bool { false }
    }

    // Explicit simulator-only fixture; never used by production scans.
    func configureVisualFixture(_ fixture: String) {
        switch fixture {
        case "scan":
            phase = .scanning
            totalCount = 5172
            scannedCount = 2172
            analyzedCount = 2100
            skippedCount = 72
            progress = Double(scannedCount) / Double(totalCount)
            photosPerSecond = 267
            estimatedSecondsRemaining = 12
        case "populated", "unverified-results", "mixed-distance-results", "large-selection":
            phase = .results
            totalCount = 120
            scannedCount = 120
            analyzedCount = 116
            skippedCount = 4
            progress = 1
            groups = (0..<(fixture == "large-selection" ? 1500 : 3)).map { index in
                let items = (0..<3).map { item in
                    GroupItem(asset: PreviewAsset("preview-\(index)-\(item)"), score: Double(3 - item) / 3)
                }
                let distance: Float = fixture == "mixed-distance-results" ? (index == 1 ? 0.50 : 0.60) : 0.15
                return SimilarGroup(items: items, bestID: items[0].id, joiningDistance: distance)
            }
            if fixture == "populated", let group = groups.first {
                applyMultimodalVerdict(.init(areTrulySimilar: true, bestAssetID: group.bestID), toGroupID: group.id)
            }
            markedForDeletion = Self.defaultMarks(for: groups)
        case "all-skipped":
            phase = .results
            totalCount = 12
            scannedCount = 12
            skippedCount = 12
            progress = 1
        case "empty":
            phase = .results
            totalCount = 120
            scannedCount = 120
            analyzedCount = 120
            progress = 1
        default:
            break
        }
    }
    #endif

    var markedCount: Int { markedForDeletion.count }

    func markedCount(in group: SimilarGroup) -> Int {
        group.items.filter { markedForDeletion.contains($0.id) }.count
    }

    func refreshCapabilitiesOnForeground() {
        let updated = PhotoAnalyzer.checkMultimodalSupport()
        if updated != multimodalSupport {
            multimodalSupport = updated
            AppLog.ai.notice("Updated multimodal AI availability on foreground: available=\(updated.isAvailable)")
        }
        recheckPermissionIfNeeded()
    }

    // MARK: - Scanning

    @discardableResult
    func startScan() -> Task<Void, Never> {
        multimodalSupport = PhotoAnalyzer.checkMultimodalSupport()
        AppLog.scan.notice("startScan tapped (includeScreenshots=\(self.includeScreenshots), threshold=\(self.threshold, format: .fixed(precision: 2)), window=\(self.timeWindow.rawValue, privacy: .public), multimodalActive=\(self.isMultimodalActive))")
        scanTask?.cancel()
        regroupTask?.cancel()
        scanGeneration = UUID()
        let generation = scanGeneration
        resetScanState()
        let task = Task { await self.requestAccessAndScan(generation: generation) }
        scanTask = task
        return task
    }

    func cancelScan() {
        AppLog.scan.notice("User cancelled scan at \(self.scannedCount)/\(self.totalCount)")
        guard phase == .scanning || scanTask != nil else { return }
        scanGeneration = UUID()
        scanTask?.cancel()
        scanTask = nil
        regroupTask?.cancel()
        resetScanState()
        phase = .idle
    }

    private func resetScanState() {
        stopMultimodalReview()
        aiReviewGroupIDs = []
        backgroundReviewStatus = nil
        progress = 0
        scannedCount = 0
        totalCount = 0
        analyzedCount = 0
        skippedCount = 0
        photosPerSecond = 0
        estimatedSecondsRemaining = nil
        isGrouping = false
        groupingStatus = "Finding similar photos…"
        isRunningMultimodalAI = false
        aiReviewedCount = 0
        aiTotalGroups = 0
        aiFilteredCount = 0
        favoritesExcludedCount = 0
        lastScanIncludedFavorites = false
        analyzed = []
        qualityCache = [:]
        groups = []
        markedForDeletion = []
        manuallyEditedGroups = []
        errorMessage = nil
        deletionOutcome = nil
    }

    func cancelMultimodalReview() {
        AppLog.ai.notice("User paused multimodal AI review at \(self.aiReviewedCount)/\(self.aiTotalGroups)")
        stopMultimodalReview()
        backgroundReviewStatus = nil
    }

    func recheckPermissionIfNeeded() {
        guard phase == .needsPermission else { return }
        let status = photoLibrary.authorizationStatus()
        AppLog.scan.notice("Rechecked photo authorization on foreground: \(PhotoLibraryService.describe(status), privacy: .public)")
        if status == .authorized || status == .limited {
            phase = .idle
        }
    }

    private func requestAccessAndScan(generation: UUID) async {
        defer { if scanGeneration == generation { scanTask = nil } }
        guard !Task.isCancelled, scanGeneration == generation else { return }
        let status = await photoLibrary.requestAuthorization()
        guard !Task.isCancelled, scanGeneration == generation else { return }
        AppLog.scan.notice("Photo library authorization status: \(PhotoLibraryService.describe(status), privacy: .public)")
        guard status == .authorized || status == .limited else {
            phase = .needsPermission
            return
        }
        await runScan(generation: generation)
    }

    private func runScan(generation: UUID) async {
        let scanStart = ContinuousClock.now
        phase = .scanning
        progress = 0
        scannedCount = 0
        totalCount = 0
        analyzedCount = 0
        skippedCount = 0
        photosPerSecond = 0
        estimatedSecondsRemaining = nil
        aiFilteredCount = 0
        analyzed = []
        qualityCache = [:]
        groups = []
        markedForDeletion = []

        let skipScreenshots = !includeScreenshots
        let skipFavs = skipFavorites
        favoritesExcludedCount = 0
        lastScanIncludedFavorites = !skipFavs
        let fetchStart = ContinuousClock.now
        AppLog.scan.notice("Fetching PHAssets from library (skipScreenshots=\(skipScreenshots), skipFavorites=\(skipFavs))")

        let fetchSummary = await photoLibrary.fetchImageAssets(
            skipScreenshots: skipScreenshots,
            skipFavorites: skipFavs
        )

        guard !Task.isCancelled, scanGeneration == generation else { return }
        favoritesExcludedCount = fetchSummary.favoritesExcluded

        let assets = fetchSummary.assets
        totalCount = assets.count
        AppLog.scan.notice("Fetched \(fetchSummary.totalFetched) images in \(fetchStart.duration(to: .now), privacy: .public) (excludedScreenshots=\(fetchSummary.screenshotsExcluded), excludedFavorites=\(fetchSummary.favoritesExcluded), toScan=\(assets.count))")

        guard !assets.isEmpty else {
            AppLog.scan.notice("No assets to scan")
            phase = .results
            isGrouping = false
            return
        }

        let analyzer = self.analyzer
        let maxConcurrency = 3

        AppLog.scan.notice("Starting sliding-window analysis (maxConcurrency=\(maxConcurrency))")

        // Run the TaskGroup off MainActor so thousands of completions never starve SwiftUI updates.
        let worker = Task.detached(priority: .userInitiated) {
            var nextIndex = 0
            var completed = 0
            var skipped = 0
            var analyzedList: [AnalyzedPhoto] = []
            analyzedList.reserveCapacity(assets.count)
            var skipBreakdown: [PhotoAnalyzer.SkipReason: Int] = [:]
            var loggedSkips = 0
            var lastUIUpdate = ContinuousClock.now

            await withTaskGroup(of: PhotoAnalyzer.AnalysisOutcome.self) { group in
                let initialCount = min(maxConcurrency, assets.count)
                for _ in 0..<initialCount {
                    guard !Task.isCancelled else { break }
                    let asset = assets[nextIndex]
                    nextIndex += 1
                    group.addTask { await analyzer.analyze(asset) }
                }

                while let outcome = await group.next() {
                    guard !Task.isCancelled else { group.cancelAll(); break }
                    completed += 1

                    switch outcome {
                    case .analyzed(let photo, let imageLoadMs, let visionMs):
                        analyzedList.append(photo)
                        if completed <= 3 {
                            AppLog.scan.notice("Sample photo #\(completed) analyzed: load=\(imageLoadMs)ms, vision=\(visionMs)ms")
                        }
                    case .skipped(let assetID, let reason, let detail, let imageLoadMs):
                        skipped += 1
                        skipBreakdown[reason, default: 0] += 1
                        if loggedSkips < 20 {
                            loggedSkips += 1
                            let detailText = detail ?? "none"
                            AppLog.scan.warning("Skipped photo #\(completed) asset=\(assetID, privacy: .public) reason=\(reason.rawValue, privacy: .public) load=\(imageLoadMs)ms detail=\(detailText, privacy: .public)")
                        }
                    }

                    let now = ContinuousClock.now
                    let elapsed = scanStart.duration(to: now)
                    let elapsedSec = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18

                    if completed % 250 == 0 {
                        let rate = Double(completed) / max(elapsedSec, 1)
                        AppLog.scan.notice("Progress: \(completed)/\(assets.count) (analyzed=\(analyzedList.count), skipped=\(skipped), ~\(rate, format: .fixed(precision: 1)) photos/s)")
                    }

                    // Update UI immediately for the first 5 photos, then throttle to ~15 Hz.
                    if completed <= 5 || completed == assets.count || lastUIUpdate.duration(to: now) >= .milliseconds(65) {
                        let snapCompleted = completed
                        let snapAnalyzed = analyzedList.count
                        let snapSkipped = skipped
                        let snapProgress = Double(completed) / Double(assets.count)
                        let rate = elapsedSec >= 0.5 ? Double(completed) / elapsedSec : 0
                        let remaining: TimeInterval? = rate > 0.5
                            ? Double(assets.count - completed) / rate
                            : nil
                        lastUIUpdate = now

                        await MainActor.run {
                            guard self.scanGeneration == generation, self.phase == .scanning else { return }
                            self.scannedCount = snapCompleted
                            self.analyzedCount = snapAnalyzed
                            self.skippedCount = snapSkipped
                            self.progress = snapProgress
                            self.photosPerSecond = rate
                            self.estimatedSecondsRemaining = remaining
                        }
                    }

                    if Task.isCancelled {
                        group.cancelAll()
                        break
                    }

                    if nextIndex < assets.count {
                        let asset = assets[nextIndex]
                        nextIndex += 1
                        group.addTask { await analyzer.analyze(asset) }
                    }
                }
            }

            return (
                analyzed: analyzedList,
                completed: completed,
                skipped: skipped,
                skipBreakdown: skipBreakdown
            )
        }
        let scanOutcome = await withTaskCancellationHandler {
            await worker.value
        } onCancel: {
            worker.cancel()
        }
        guard !Task.isCancelled, scanGeneration == generation else { return }

        self.analyzed = scanOutcome.analyzed
        let completed = scanOutcome.completed
        let skipped = scanOutcome.skipped
        let skipBreakdown = scanOutcome.skipBreakdown

        scannedCount = completed
        analyzedCount = analyzed.count
        skippedCount = skipped
        progress = Double(completed) / Double(max(assets.count, 1))
        estimatedSecondsRemaining = 0

        let summary = skipBreakdown
            .map { "\($0.key.rawValue)=\($0.value)" }
            .sorted()
            .joined(separator: ", ")
        let totalElapsed = scanStart.duration(to: .now)
        AppLog.scan.notice("Scan finished in \(totalElapsed, privacy: .public): analyzed=\(self.analyzed.count), skipped=\(skipped) [\(summary.isEmpty ? "none" : summary, privacy: .public)]")

        regroup(debounce: false)
        if let initialGrouping = regroupTask {
            await withTaskCancellationHandler {
                await initialGrouping.value
            } onCancel: {
                initialGrouping.cancel()
            }
        }
        guard !Task.isCancelled, scanGeneration == generation else { return }
        phase = .results
    }

    // MARK: - Grouping & AI Quality Scoring

    /// Rebuilds groups from the analyzed photos (no re-scanning of feature prints).
    func regroup(debounce: Bool = true) {
        guard !isDeleting else { return }
        regroupTask?.cancel()
        stopMultimodalReview()
        aiReviewGroupIDs = []
        aiReviewedCount = 0
        aiTotalGroups = 0
        aiFilteredCount = 0
        backgroundReviewStatus = nil

        // Favorites never take part in comparison when "Skip favorites" is on
        // (also catches photos favorited after they were scanned).
        let photos: [AnalyzedPhoto]
        if skipFavorites {
            photos = analyzed.filter { !$0.asset.isFavorite }
            let dropped = analyzed.count - photos.count
            if dropped > 0 {
                AppLog.grouping.notice("Excluded \(dropped) favorite photo(s) from comparison")
            }
        } else {
            photos = analyzed
        }
        let threshold = self.threshold
        let window = timeWindow.seconds
        let existingCache = qualityCache
        let analyzer = self.analyzer

        isGrouping = true
        groupingStatus = "Finding similar photos…"

        regroupTask = Task {
            if debounce {
                try? await Task.sleep(nanoseconds: 300_000_000)
                if Task.isCancelled { return }
            }

            let groupStart = ContinuousClock.now
            AppLog.grouping.notice("Starting clustering on \(photos.count) photos (threshold=\(threshold, format: .fixed(precision: 2)), window=\(window))")

            let clustering = Task.detached(priority: .userInitiated) {
                GroupBuilder.build(photos: photos, threshold: threshold, window: window)
            }
            var newGroups = await withTaskCancellationHandler {
                await clustering.value
            } onCancel: {
                clustering.cancel()
            }

            if Task.isCancelled { return }

            AppLog.grouping.notice("Clustering finished in \(groupStart.duration(to: .now), privacy: .public): \(newGroups.count) groups")

            // Stage 2A: Score grouped photos using Vision Aesthetics + Face + Sharpness.
            let assetsToScore = newGroups
                .flatMap(\.items)
                .map(\.asset)
                .filter { existingCache[$0.localIdentifier] == nil }

            var mergedCache = existingCache
            if !assetsToScore.isEmpty {
                groupingStatus = "Scoring aesthetics & faces (\(assetsToScore.count) photos)…"
                let scoreStart = ContinuousClock.now
                AppLog.grouping.notice("Running Vision quality scoring on \(assetsToScore.count) grouped photos")

                let computed: [(String, PhotoAnalyzer.QualityEvaluation)] = await withTaskGroup(
                    of: (String, PhotoAnalyzer.QualityEvaluation).self
                ) { group in
                    let maxConcurrency = 3
                    var nextIndex = 0
                    let initial = min(maxConcurrency, assetsToScore.count)
                    for _ in 0..<initial {
                        let asset = assetsToScore[nextIndex]
                        nextIndex += 1
                        group.addTask { (asset.localIdentifier, await analyzer.evaluateQuality(for: asset)) }
                    }

                    var results: [(String, PhotoAnalyzer.QualityEvaluation)] = []
                    results.reserveCapacity(assetsToScore.count)
                    while let pair = await group.next() {
                        results.append(pair)
                        if Task.isCancelled {
                            group.cancelAll()
                            break
                        }
                        if nextIndex < assetsToScore.count {
                            let asset = assetsToScore[nextIndex]
                            nextIndex += 1
                            group.addTask { (asset.localIdentifier, await analyzer.evaluateQuality(for: asset)) }
                        }
                    }
                    return results
                }

                if Task.isCancelled { return }
                for (id, eval) in computed {
                    mergedCache[id] = eval
                }
                AppLog.grouping.notice("Vision quality scoring finished in \(scoreStart.duration(to: .now), privacy: .public)")
            }

            self.qualityCache = mergedCache

            for idx in newGroups.indices {
                var groupMethod: ScoringMethod = .classicVision
                for itemIdx in newGroups[idx].items.indices {
                    let id = newGroups[idx].items[itemIdx].id
                    let eval = mergedCache[id]
                    if eval?.method == .visionAesthetics {
                        groupMethod = .visionAesthetics
                    }
                    newGroups[idx].items[itemIdx] = GroupItem(
                        asset: newGroups[idx].items[itemIdx].asset,
                        score: eval?.score ?? 0
                    )
                }
                newGroups[idx].scoringMethod = groupMethod
                if let best = newGroups[idx].items.max(by: { $0.score < $1.score }) {
                    newGroups[idx].bestID = best.id
                }
            }

            self.groups = newGroups
            self.manuallyEditedGroups = []
            self.markedForDeletion = Self.defaultMarks(for: newGroups)
            self.isGrouping = false
            AppLog.grouping.notice("Results ready: \(newGroups.count) groups, \(self.markedForDeletion.count) marked for deletion")

            // Stage 2B: Optionally refine groups in the background with on-device Apple Intelligence.
            if self.isMultimodalActive && !newGroups.isEmpty {
                self.startMultimodalReviewPass()
            }
        }
    }

    // MARK: - Multimodal Apple Intelligence Review

    private static let initialBackgroundReviewDelaySeconds = 2
    private static let maximumBackgroundReviewDelaySeconds = 128

    func startMultimodalReviewPass() {
        stopMultimodalReview()
        guard isMultimodalActive, !isDeleting, !isGrouping else { return }

        aiReviewGroupIDs = groups
            .filter { $0.scoringMethod != .multimodalAI && $0.qualifiesForAIReview }
            .map(\.id)
        aiReviewedCount = 0
        aiTotalGroups = aiReviewGroupIDs.count
        let visionOnly = groups.count(where: { !$0.qualifiesForAIReview })
        AppLog.ai.notice("AI verification queue prepared: eligible=\(self.aiTotalGroups), visionOnly=\(visionOnly), groups=\(self.groups.count), cutoff=\(SimilarGroup.aiReviewDistanceCutoff)")
        resumeMultimodalReview()
    }

    func resumeMultimodalReview() {
        guard canResumeMultimodalReview else { return }
        backgroundReviewStatus = nil
        resumeInterruptedReviewOnForeground = false
        isRunningMultimodalAI = true

        aiReviewTask = Task {
            var backgroundDelaySeconds = Self.initialBackgroundReviewDelaySeconds
            var nextBackgroundRequest: ContinuousClock.Instant?
            while !self.aiReviewGroupIDs.isEmpty {
                guard !Task.isCancelled else { return }
                let startedInBackground = self.isAppInBackground()
                if startedInBackground, let nextBackgroundRequest, nextBackgroundRequest > .now {
                    let remainingSeconds = ContinuousClock.now.duration(to: nextBackgroundRequest).components.seconds
                    AppLog.ai.notice("AI background throttle: waiting about \(remainingSeconds + 1)s, processed=\(self.aiReviewedCount)/\(self.aiTotalGroups)")
                    try? await ContinuousClock().sleep(until: nextBackgroundRequest)
                    guard !Task.isCancelled else { return }
                    AppLog.ai.notice("AI background throttle ended at \(self.aiReviewedCount)/\(self.aiTotalGroups)")
                    continue
                }

                let groupID = self.aiReviewGroupIDs[0]
                let mode = startedInBackground ? "background" : "foreground"
                var outcome = "alreadyHandled"
                if let group = self.groups.first(where: { $0.id == groupID }),
                   group.scoringMethod != .multimodalAI {
                    AppLog.ai.info("AI reviewing group \(self.aiReviewedCount + 1)/\(self.aiTotalGroups), mode=\(mode, privacy: .public), continuedTaskActive=\(self.backgroundReviewTask != nil)")
                    outcome = "visionFallback"
                    do throws(PhotoAnalyzer.MultimodalReviewError) {
                        let verdict = try await self.reviewGroupWithRateLimitRetry(group, backgroundDelaySeconds: &backgroundDelaySeconds)
                        guard !Task.isCancelled else { return }
                        if let verdict,
                           self.groups.first(where: { $0.id == groupID })?.scoringMethod != .multimodalAI {
                            self.applyMultimodalVerdict(verdict, toGroupID: groupID)
                            outcome = verdict.areTrulySimilar ? "verified" : "falsePositiveRemoved"
                        }
                    } catch {
                        guard !Task.isCancelled else { return }
                        switch error {
                        case .rateLimited:
                            self.interruptBackgroundReview(reason: .rateLimited)
                            return
                        case .inferenceFailed:
                            if startedInBackground || self.isAppInBackground() {
                                self.interruptBackgroundReview(reason: .modelUnavailable)
                                return
                            }
                            // Keep the Vision suggestion when a foreground review fails.
                        }
                    }
                    nextBackgroundRequest = .now.advanced(by: .seconds(backgroundDelaySeconds))
                }

                self.aiReviewGroupIDs.removeFirst()
                self.aiReviewedCount += 1
                self.reportBackgroundReviewProgress()
                AppLog.ai.notice("AI verification progress: \(self.aiReviewedCount)/\(self.aiTotalGroups), startedIn=\(mode, privacy: .public), endedInBackground=\(self.isAppInBackground()), outcome=\(outcome, privacy: .public)")
            }

            self.isRunningMultimodalAI = false
            self.aiReviewTask = nil
            self.backgroundReviewStatus = nil
            self.finishBackgroundReview(success: true)
            AppLog.ai.notice("Multimodal AI pass finished (processed=\(self.aiReviewedCount)/\(self.aiTotalGroups), falsePositivesRemoved=\(self.aiFilteredCount))")
        }
    }

    private func reviewGroupWithRateLimitRetry(
        _ group: SimilarGroup,
        backgroundDelaySeconds: inout Int
    ) async throws(PhotoAnalyzer.MultimodalReviewError) -> PhotoAnalyzer.MultimodalGroupVerdict? {
        var hasRetriedInForeground = false
        while !Task.isCancelled {
            let startedInBackground = isAppInBackground()
            do {
                return try await analyzer.reviewGroupWithMultimodalAI(items: group.items)
            } catch .rateLimited(let resetDate) {
                guard !Task.isCancelled else { return nil }
                let usesBackgroundPolicy = startedInBackground || isAppInBackground()
                let resetDelay = resetDate?.timeIntervalSinceNow ?? 0
                let delay: TimeInterval

                if usesBackgroundPolicy {
                    let maximum = Self.maximumBackgroundReviewDelaySeconds
                    let currentSpacing = backgroundDelaySeconds
                    guard currentSpacing < maximum, resetDelay <= Double(maximum) else {
                        AppLog.ai.notice("AI background retry deferred at \(self.aiReviewedCount)/\(self.aiTotalGroups): spacing=\(currentSpacing)s, modelResetDelay=\(resetDelay)s, cap=\(maximum)s")
                        throw .rateLimited(resetDate: resetDate)
                    }
                    let nextSpacing = min(currentSpacing * 2, maximum)
                    backgroundDelaySeconds = nextSpacing
                    delay = max(Double(nextSpacing), resetDelay)
                    AppLog.ai.notice("AI background backoff increased to \(nextSpacing)s between groups")
                } else {
                    guard !hasRetriedInForeground, resetDelay <= 5 else {
                        AppLog.ai.notice("AI foreground retry deferred at \(self.aiReviewedCount)/\(self.aiTotalGroups), modelResetDelay=\(resetDelay)s")
                        throw .rateLimited(resetDate: resetDate)
                    }
                    hasRetriedInForeground = true
                    delay = max(2, resetDelay)
                }

                AppLog.ai.notice("AI retry cooldown: waiting \(delay)s at \(self.aiReviewedCount)/\(self.aiTotalGroups), backgroundPolicy=\(usesBackgroundPolicy)")
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled else { return nil }
                guard usesBackgroundPolicy || !isAppInBackground() else {
                    AppLog.ai.notice("AI retry deferred: app moved to background during foreground cooldown")
                    throw .rateLimited(resetDate: resetDate)
                }
                AppLog.ai.notice("AI retry starting at \(self.aiReviewedCount)/\(self.aiTotalGroups), background=\(self.isAppInBackground())")
            }
        }
        return nil
    }

    func logVerificationSceneChange(_ phase: ScenePhase) {
        guard aiReviewedCount < aiTotalGroups else { return }
        AppLog.ai.notice("AI verification scene=\(String(describing: phase), privacy: .public), processed=\(self.aiReviewedCount)/\(self.aiTotalGroups), running=\(self.isRunningMultimodalAI), continuedTaskRequested=\(self.isBackgroundReviewRequested), continuedTaskActive=\(self.backgroundReviewTask != nil)")
    }

    func resumeVerificationAfterForegrounding() {
        if resumeInterruptedReviewOnForeground {
            AppLog.ai.notice("Resuming AI verification in foreground at \(self.aiReviewedCount)/\(self.aiTotalGroups)")
            resumeMultimodalReview()
        }
    }

    private func stopMultimodalReview() {
        resumeInterruptedReviewOnForeground = false
        aiReviewTask?.cancel()
        aiReviewTask = nil
        isRunningMultimodalAI = false
        finishBackgroundReview(success: false)
    }

    @available(iOS 26.0, *)
    func requestBackgroundMultimodalReview() {
        guard isRunningMultimodalAI, !isBackgroundReviewRequested,
              UIApplication.shared.applicationState == .active,
              let bundleID = Bundle.main.bundleIdentifier else { return }

        let identifier = "\(bundleID).ai-review.\(UUID().uuidString)"
        let scheduler = BGTaskScheduler.shared
        let registered = scheduler.register(forTaskWithIdentifier: identifier, using: .main) { [weak self] task in
            Task { @MainActor in
                guard let self, let continuedTask = task as? BGContinuedProcessingTask,
                      self.backgroundReviewIdentifier == identifier,
                      self.isRunningMultimodalAI else {
                    task.setTaskCompleted(success: false)
                    return
                }
                self.attachBackgroundReview(continuedTask, identifier: identifier)
            }
        }
        guard registered else {
            backgroundReviewStatus = "Background verification is unavailable. Keep LuminaClean open to continue."
            AppLog.ai.error("Failed to register continued AI verification")
            return
        }

        let request = BGContinuedProcessingTaskRequest(
            identifier: identifier,
            title: "Verifying similar photos",
            subtitle: "Checking on your iPhone"
        )
        // Let iOS queue this user-initiated pass when a continued-task slot is busy.
        request.strategy = .queue

        do {
            try scheduler.submit(request)
            backgroundReviewIdentifier = identifier
            isBackgroundReviewRequested = true
            backgroundReviewStatus = "Waiting for iOS to allow background verification…"
            AppLog.ai.notice("Requested continued AI verification at \(self.aiReviewedCount)/\(self.aiTotalGroups), initialBackgroundDelay=\(Self.initialBackgroundReviewDelaySeconds)s")
        } catch {
            backgroundReviewStatus = "iOS couldn’t start background verification. Keep LuminaClean open to continue."
            AppLog.ai.error("Continued AI verification submission failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    @available(iOS 26.0, *)
    private func attachBackgroundReview(_ task: BGContinuedProcessingTask, identifier: String) {
        backgroundReviewTask = task
        task.expirationHandler = { [weak self] in
            Task { @MainActor in
                guard let self, self.backgroundReviewIdentifier == identifier else { return }
                self.interruptBackgroundReview(reason: .systemEnded)
            }
        }
        reportBackgroundReviewProgress()
        backgroundReviewStatus = "iOS is allowing this verification to continue in the background."
        AppLog.ai.notice("iOS started continued AI verification at \(self.aiReviewedCount)/\(self.aiTotalGroups)")
    }

    private func reportBackgroundReviewProgress() {
        if #available(iOS 26.0, *), let task = backgroundReviewTask as? BGContinuedProcessingTask {
            task.progress.totalUnitCount = Int64(aiTotalGroups)
            task.progress.completedUnitCount = Int64(aiReviewedCount)
        }
    }

    private enum BackgroundReviewPause: String {
        case rateLimited
        case modelUnavailable
        case systemEnded
    }

    private func interruptBackgroundReview(reason: BackgroundReviewPause) {
        AppLog.ai.notice("Continued AI verification interrupted at \(self.aiReviewedCount)/\(self.aiTotalGroups), reason=\(reason.rawValue, privacy: .public)")
        stopMultimodalReview()
        switch reason {
        case .rateLimited, .modelUnavailable:
            resumeInterruptedReviewOnForeground = true
            backgroundReviewStatus = "Apple Intelligence paused verification. Your progress was kept."
        case .systemEnded:
            backgroundReviewStatus = "Background verification paused. Resume to continue from here."
        }
    }

    private func finishBackgroundReview(success: Bool) {
        let task = backgroundReviewTask
        let identifier = backgroundReviewIdentifier
        backgroundReviewTask = nil
        backgroundReviewIdentifier = nil
        isBackgroundReviewRequested = false
        if let task {
            task.expirationHandler = nil
            task.setTaskCompleted(success: success)
        } else if let identifier {
            BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: identifier)
        }
    }

    /// Prioritizes on-demand Apple Intelligence verification for a single group in `GroupDetailView`.
    func verifySingleGroupWithAI(_ groupID: UUID) async {
        guard multimodalSupport.isAvailable, !isDeleting, !isGrouping else { return }
        guard let currentGroup = groups.first(where: { $0.id == groupID }),
              currentGroup.qualifiesForAIReview else { return }
        AppLog.ai.notice("On-demand multimodal AI review requested")
        let verdict = try? await analyzer.reviewGroupWithMultimodalAI(items: currentGroup.items)
        guard !Task.isCancelled, !isDeleting, !isGrouping,
              let verdict,
              let latestGroup = groups.first(where: { $0.id == groupID }),
              latestGroup.items.map(\.id) == currentGroup.items.map(\.id),
              latestGroup.scoringMethod != .multimodalAI else { return }
        applyMultimodalVerdict(verdict, toGroupID: groupID)
    }

    func applyMultimodalVerdict(_ verdict: PhotoAnalyzer.MultimodalGroupVerdict, toGroupID groupID: UUID) {
        guard !isDeleting, let idx = groups.firstIndex(where: { $0.id == groupID }) else { return }
        let group = groups[idx]

        if !verdict.areTrulySimilar {
            // False-positive group: unmark all photos in it and remove the group.
            for item in group.items {
                markedForDeletion.remove(item.id)
            }
            groups.remove(at: idx)
            aiFilteredCount += 1
            return
        }

        var updatedGroup = group
        updatedGroup.scoringMethod = .multimodalAI
        updatedGroup.aiRecommendedKeeperID = nil

        if let bestAssetID = verdict.bestAssetID,
           updatedGroup.items.contains(where: { $0.id == bestAssetID }) {
            let oldBestID = updatedGroup.bestID
            updatedGroup.bestID = bestAssetID
            updatedGroup.aiRecommendedKeeperID = bestAssetID

            // Update marks in this group if the best keeper changed:
            // never mark the new best keeper or favorites; mark the old keeper if not a favorite.
            if oldBestID != bestAssetID && !manuallyEditedGroups.contains(groupID) {
                markedForDeletion.remove(bestAssetID)
                if let oldItem = updatedGroup.items.first(where: { $0.id == oldBestID }), !oldItem.isFavorite {
                    markedForDeletion.insert(oldBestID)
                }
            }
        }

        groups[idx] = updatedGroup
    }

    /// Default: in every group keep the suggested best photo and any favorites,
    /// and mark everything else for deletion.
    private static func defaultMarks(for groups: [SimilarGroup]) -> Set<String> {
        var marks = Set<String>()
        for group in groups {
            for item in group.items where item.id != group.bestID && !item.isFavorite {
                marks.insert(item.id)
            }
        }
        return marks
    }

    // MARK: - Marking

    func selectAllRecommended() {
        guard !isDeleting, !isGrouping, !isRunningMultimodalAI else { return }
        manuallyEditedGroups = []
        markedForDeletion = Self.defaultMarks(for: groups)
    }

    func clearAllMarks() {
        guard !isDeleting, !isGrouping, !isRunningMultimodalAI else { return }
        manuallyEditedGroups = Set(groups.map(\.id))
        markedForDeletion = []
    }

    /// Toggles a photo between keep and delete. Refuses to mark the last
    /// remaining keeper in a group, so a group can never be wiped out entirely.
    func toggleMark(_ item: GroupItem, in group: SimilarGroup) {
        updateMark(item, in: group, keep: false)
    }

    /// Record a manual decision even when the current recommendation already keeps this photo.
    func keepPhoto(_ item: GroupItem, in group: SimilarGroup) {
        updateMark(item, in: group, keep: true)
    }

    private func updateMark(_ item: GroupItem, in group: SimilarGroup, keep: Bool) {
        guard !isDeleting, !isGrouping else { return }
        guard let group = groups.first(where: { $0.id == group.id }),
              let item = group.items.first(where: { $0.id == item.id }) else { return }
        if keep || markedForDeletion.contains(item.id) {
            markedForDeletion.remove(item.id)
            manuallyEditedGroups.insert(group.id)
        } else {
            guard !item.isFavorite else { return }
            let otherKeepers = group.items.filter {
                $0.id != item.id && !markedForDeletion.contains($0.id)
            }
            guard !otherKeepers.isEmpty else { return }
            markedForDeletion.insert(item.id)
            manuallyEditedGroups.insert(group.id)
        }
    }

    // MARK: - Deleting

    func canConfirmSelection(_ expected: Set<String>, current: Set<String>) -> Bool {
        guard !expected.isEmpty, !isDeleting else { return false }
        guard !isGrouping, !isRunningMultimodalAI else {
            errorMessage = "Photo groups are being updated. Review your selection when the update finishes."
            return false
        }
        guard expected == current else {
            errorMessage = "Selection changed. Review your selection again."
            return false
        }
        return true
    }

    /// Deletes marked photos (all groups, or just one group).
    /// iOS shows its own confirmation, and deleted photos go to Recently Deleted.
    func deleteMarked(in group: SimilarGroup? = nil, expectedIDs: Set<String>) async {
        #if DEBUG && targetEnvironment(simulator)
        guard !groups.flatMap(\.items).contains(where: { $0.asset is PreviewAsset }) else { return }
        #endif

        let ids: Set<String>
        if let group {
            guard let currentGroup = groups.first(where: { $0.id == group.id }) else {
                errorMessage = "This group has changed. Review your selection again."
                return
            }
            ids = Set(currentGroup.items.map(\.id)).intersection(markedForDeletion)
        } else {
            ids = markedForDeletion
        }
        guard canConfirmSelection(expectedIDs, current: ids) else { return }
        // Revalidate current groups before submitting the exact confirmed selection.
        guard groups.allSatisfy({ group in
            group.items.contains { !ids.contains($0.id) } &&
            !group.items.contains { ids.contains($0.id) && $0.isFavorite }
        }) else {
            errorMessage = "Selection changed or contains protected photos. Review your selection again."
            return
        }

        let assetsToDelete = groups
            .flatMap(\.items)
            .filter { ids.contains($0.id) }
            .map(\.asset)

        guard Set(assetsToDelete.map(\.localIdentifier)) == ids else {
            errorMessage = "Selection changed. Review your selection again."
            return
        }
        isDeleting = true
        defer { isDeleting = false }

        AppLog.deletion.notice("Requesting PhotoKit deletion of \(assetsToDelete.count) photo(s)")
        do {
            try await photoLibrary.deleteAssets(assetsToDelete)
            AppLog.deletion.notice("Successfully deleted \(ids.count) photo(s)")
            deletedTotal += ids.count
            removeFromState(ids: ids)
            deletionOutcome = .movedToRecentlyDeleted(ids.count)
        } catch {
            let nsError = error as NSError
            let cancelled = nsError.domain == PHPhotosErrorDomain
                && nsError.code == PHPhotosError.Code.userCancelled.rawValue
            if cancelled {
                deletionOutcome = .cancelled
                AppLog.deletion.notice("User cancelled PhotoKit delete dialog")
            } else {
                AppLog.deletion.error("Failed to delete \(ids.count) photo(s): \(error.localizedDescription, privacy: .public)")
                errorMessage = error.localizedDescription
            }
        }
    }

    private func removeFromState(ids: Set<String>) {
        analyzed.removeAll { ids.contains($0.id) }
        for id in ids { qualityCache.removeValue(forKey: id) }

        var updated: [SimilarGroup] = []
        for var group in groups {
            group.items.removeAll { ids.contains($0.id) }
            guard group.items.count >= 2 else { continue }
            if !group.items.contains(where: { $0.id == group.bestID }) {
                group.aiRecommendedKeeperID = nil
                group.bestID = (group.items.max { $0.score < $1.score } ?? group.items[0]).id
            }
            updated.append(group)
        }
        groups = updated

        let remaining = Set(updated.flatMap(\.items).map(\.id))
        markedForDeletion = markedForDeletion.intersection(remaining)
    }
}
