import Foundation
import Photos
import Testing
import UIKit
import Vision
@testable import LuminaClean

private final class StubAsset: PHAsset, @unchecked Sendable {
    private let stubID: String
    private let stubFavorite: Bool

    init(id: String, isFavorite: Bool = false) {
        self.stubID = id
        self.stubFavorite = isFavorite
        super.init()
    }

    override var localIdentifier: String { stubID }
    override var isFavorite: Bool { stubFavorite }
}

private final class MockPhotoLibraryService: PhotoLibraryServicing, @unchecked Sendable {
    var status: PHAuthorizationStatus
    var fetchSummary: PhotoFetchSummary
    var deletedAssetIDs: [[String]] = []
    var deleteError: Error?
    var fetchHook: (@Sendable () async -> PhotoFetchSummary)?

    init(
        status: PHAuthorizationStatus = .authorized,
        fetchSummary: PhotoFetchSummary = PhotoFetchSummary(
            assets: [],
            totalFetched: 0,
            screenshotsExcluded: 0,
            favoritesExcluded: 0
        )
    ) {
        self.status = status
        self.fetchSummary = fetchSummary
    }

    func authorizationStatus() -> PHAuthorizationStatus { status }
    func requestAuthorization() async -> PHAuthorizationStatus { status }

    func fetchImageAssets(skipScreenshots: Bool, skipFavorites: Bool) async -> PhotoFetchSummary {
        if let fetchHook { return await fetchHook() }
        return fetchSummary
    }

    func deleteAssets(_ assets: [PHAsset]) async throws {
        if let deleteError { throw deleteError }
        deletedAssetIDs.append(assets.map(\.localIdentifier))
    }
}

private struct MockPhotoAnalyzer: PhotoAnalyzing {
    func analyze(_ asset: PHAsset) async -> PhotoAnalyzer.AnalysisOutcome {
        .skipped(assetID: asset.localIdentifier, reason: .emptyImage, detail: nil, imageLoadMs: 0)
    }

    func evaluateQuality(for asset: PHAsset) async -> PhotoAnalyzer.QualityEvaluation {
        PhotoAnalyzer.QualityEvaluation(score: 0.5, method: .visionAesthetics)
    }

    func reviewGroupWithMultimodalAI(items: [GroupItem]) async -> PhotoAnalyzer.MultimodalGroupVerdict? {
        nil
    }
}

// A gate that deliberately ignores cancellation, to reproduce a late PhotoKit response.
private actor FetchGate {
    private var continuation: CheckedContinuation<PhotoFetchSummary, Never>?
    private var started = false

    func fetch() async -> PhotoFetchSummary {
        await withCheckedContinuation {
            continuation = $0
            started = true
        }
    }

    func hasStarted() -> Bool { started }

    func finish() {
        continuation?.resume(returning: PhotoFetchSummary(
            assets: [StubAsset(id: "stale")], totalFetched: 1,
            screenshotsExcluded: 0, favoritesExcluded: 7
        ))
        continuation = nil
    }
}

private actor CancellationProbe {
    private(set) var started = 0
    private(set) var cancelled = 0

    func analyze(_ asset: PHAsset) async -> PhotoAnalyzer.AnalysisOutcome {
        started += 1
        do {
            try await Task.sleep(for: .seconds(30))
        } catch {
            cancelled += 1
        }
        return .skipped(assetID: asset.localIdentifier, reason: .cancelled, detail: nil, imageLoadMs: 0)
    }
}

private struct BlockingAnalyzer: PhotoAnalyzing {
    let probe: CancellationProbe

    func analyze(_ asset: PHAsset) async -> PhotoAnalyzer.AnalysisOutcome {
        await probe.analyze(asset)
    }

    func evaluateQuality(for asset: PHAsset) async -> PhotoAnalyzer.QualityEvaluation {
        .init(score: 0.5, method: .visionAesthetics)
    }

    func reviewGroupWithMultimodalAI(items: [GroupItem]) async -> PhotoAnalyzer.MultimodalGroupVerdict? { nil }
}

@MainActor
@Suite("ScanViewModel")
struct ScanViewModelTests {
    @Test("Cancel during fetch resets immediately and late fetch cannot overwrite a restarted scan")
    func cancelDuringFetchAndRestart() async throws {
        let gate = FetchGate()
        let library = MockPhotoLibraryService()
        library.fetchHook = { await gate.fetch() }
        let vm = ScanViewModel(photoLibrary: library, analyzer: MockPhotoAnalyzer())
        let first = vm.startScan()
        for _ in 0..<200 {
            if await gate.hasStarted() { break }
            try await Task.sleep(for: .milliseconds(5))
        }
        let started = await gate.hasStarted()
        #expect(started)
        guard started else { first.cancel(); return }
        vm.cancelScan()
        #expect(vm.phase == .idle)
        #expect(vm.progress == 0)
        #expect(vm.totalCount == 0)
        #expect(vm.groups.isEmpty)
        #expect(vm.markedForDeletion.isEmpty)

        library.fetchHook = nil
        await vm.startScan().value
        #expect(vm.phase == .results)
        await gate.finish()
        await first.value
        #expect(vm.phase == .results)
        #expect(vm.totalCount == 0)
        #expect(vm.favoritesExcludedCount == 0)
        #expect(library.deletedAssetIDs.isEmpty)
    }

    @Test("Cancel propagates to in-flight analysis and prevents more photos being scheduled")
    func cancelDuringAnalysis() async throws {
        let assets = (0..<10).map { StubAsset(id: String($0)) }
        let library = MockPhotoLibraryService(fetchSummary: .init(
            assets: assets, totalFetched: assets.count,
            screenshotsExcluded: 0, favoritesExcluded: 0
        ))
        let probe = CancellationProbe()
        let vm = ScanViewModel(photoLibrary: library, analyzer: BlockingAnalyzer(probe: probe))
        let scan = vm.startScan()
        for _ in 0..<200 {
            if await probe.started == 3 { break }
            try await Task.sleep(for: .milliseconds(5))
        }
        let initial = await probe.started
        #expect(initial == 3)
        vm.cancelScan()
        #expect(vm.phase == .idle)
        #expect(vm.scannedCount == 0)
        #expect(vm.totalCount == 0)
        #expect(vm.estimatedSecondsRemaining == nil)
        await scan.value
        let cancelled = await probe.cancelled
        let started = await probe.started
        #expect(cancelled == initial)
        #expect(started == initial)
        #expect(vm.phase == .idle)
        #expect(vm.progress == 0)
        #expect(vm.groups.isEmpty)
        #expect(library.deletedAssetIDs.isEmpty)
        library.fetchSummary = .init(assets: [], totalFetched: 0, screenshotsExcluded: 0, favoritesExcluded: 0)
        await vm.startScan().value
        #expect(vm.phase == .results)
    }

    @Test("Cancel before scan starts is safe and repeatable")
    func cancelBeforeStart() async {
        let library = MockPhotoLibraryService()
        let vm = ScanViewModel(photoLibrary: library, analyzer: MockPhotoAnalyzer())
        let scan = vm.startScan()
        vm.cancelScan()
        vm.cancelScan()
        await scan.value
        #expect(vm.phase == .idle)
        #expect(vm.totalCount == 0)
        #expect(library.deletedAssetIDs.isEmpty)
    }

    @Test("Denied authorization transitions to needsPermission")
    func deniedPermissionTransitionsToNeedsPermission() async {
        let library = MockPhotoLibraryService(status: .denied)
        let vm = ScanViewModel(
            photoLibrary: library,
            analyzer: MockPhotoAnalyzer(),
            multimodalSupport: .unavailable(reason: "Test")
        )

        await vm.startScan().value

        #expect(vm.phase == .needsPermission)
    }

    @Test("Rechecking permission on foreground resets needsPermission to idle when authorized")
    func recheckPermissionResetsToIdle() async {
        let library = MockPhotoLibraryService(status: .denied)
        let vm = ScanViewModel(
            photoLibrary: library,
            analyzer: MockPhotoAnalyzer(),
            multimodalSupport: .unavailable(reason: "Test")
        )

        await vm.startScan().value
        #expect(vm.phase == .needsPermission)

        library.status = .authorized
        vm.recheckPermissionIfNeeded()

        #expect(vm.phase == .idle)
    }

    @Test("Empty library scan completes directly to results with zero groups")
    func emptyLibraryScanCompletesToResults() async {
        let library = MockPhotoLibraryService(status: .authorized)
        let vm = ScanViewModel(
            photoLibrary: library,
            analyzer: MockPhotoAnalyzer(),
            multimodalSupport: .unavailable(reason: "Test")
        )

        await vm.startScan().value

        #expect(vm.phase == .results)
        #expect(vm.groups.isEmpty)
        #expect(!vm.isGrouping)
    }

    @Test("Initial results wait for grouping and preserve skipped counts")
    func initialResultsFinishGrouping() async {
        let assets = [StubAsset(id: "skipped-a"), StubAsset(id: "skipped-b")]
        let library = MockPhotoLibraryService(fetchSummary: .init(
            assets: assets, totalFetched: assets.count,
            screenshotsExcluded: 0, favoritesExcluded: 0
        ))
        let vm = ScanViewModel(photoLibrary: library, analyzer: MockPhotoAnalyzer())
        await vm.startScan().value
        #expect(vm.phase == .results)
        #expect(!vm.isGrouping)
        #expect(vm.scannedCount == 2)
        #expect(vm.totalCount == 2)
        #expect(vm.skippedCount == 2)
        #expect(vm.analyzedCount == 0)
        #expect(vm.progress == 1)
        #expect(vm.groups.isEmpty)
        #expect(library.deletedAssetIDs.isEmpty)
    }

    @Test("Empty results distinguish missing analysis from no matches")
    func emptyResultTitles() {
        #expect(ResultsView.emptyTitle(analyzed: 0, skipped: 12, total: 12) == "Photos could not be analyzed")
        #expect(ResultsView.emptyTitle(analyzed: 0, skipped: 0, total: 0) == "No eligible photos to scan")
        #expect(ResultsView.emptyTitle(analyzed: 5, skipped: 2, total: 7) == "No matches in analyzed photos")
        #expect(ResultsView.emptyTitle(analyzed: 5, skipped: 0, total: 5) == "No similar photos found")
    }

    @Test("isMultimodalActive requires both preference and device support")
    func multimodalActiveLogic() {
        let unavailableVM = ScanViewModel(
            photoLibrary: MockPhotoLibraryService(),
            analyzer: MockPhotoAnalyzer(),
            multimodalSupport: .unavailable(reason: "Test")
        )
        #expect(!unavailableVM.isMultimodalActive)

        let availableVM = ScanViewModel(
            photoLibrary: MockPhotoLibraryService(),
            analyzer: MockPhotoAnalyzer(),
            multimodalSupport: .available
        )
        #expect(availableVM.isMultimodalActive)
        availableVM.preferMultimodalAI = false
        #expect(!availableVM.isMultimodalActive)
    }

    #if DEBUG && targetEnvironment(simulator)
    @Test("Paused AI verification resumes with the unfinished group and preserves progress")
    func pausedVerificationResumesFromCheckpoint() async throws {
        let probe = ReviewPauseProbe()
        let vm = ScanViewModel(
            photoLibrary: MockPhotoLibraryService(),
            analyzer: PausingReviewAnalyzer(probe: probe),
            multimodalSupport: .available
        )
        vm.configureVisualFixture("unverified-results")
        vm.startMultimodalReviewPass()

        for _ in 0..<200 {
            if await probe.attemptedIDs.count >= 2 { break }
            try await Task.sleep(for: .milliseconds(5))
        }
        vm.cancelMultimodalReview()
        let beforeResume = await probe.attemptedIDs
        try #require(beforeResume.count == 2)
        #expect(vm.aiReviewedCount == 1)
        #expect(vm.aiTotalGroups == 3)
        #expect(vm.canResumeMultimodalReview)

        vm.resumeVerificationAfterForegrounding()
        #expect(!vm.isRunningMultimodalAI)

        vm.resumeMultimodalReview()
        for _ in 0..<200 {
            if !vm.isRunningMultimodalAI { break }
            try await Task.sleep(for: .milliseconds(5))
        }

        let attempts = await probe.attemptedIDs
        #expect(attempts == [
            "preview-0-0", "preview-1-0", "preview-1-0", "preview-2-0"
        ])
        #expect(vm.aiReviewedCount == 3)
        #expect(vm.aiTotalGroups == 3)
        #expect(!vm.canResumeMultimodalReview)
        #expect(!vm.isRunningMultimodalAI)
    }

    @Test("Large selection can be cleared and restored without deleting photos")
    func largeSelectionReset() {
        let library = MockPhotoLibraryService()
        let vm = ScanViewModel(photoLibrary: library, analyzer: MockPhotoAnalyzer(), multimodalSupport: .unavailable(reason: "Test"))
        vm.configureVisualFixture("large-selection")
        #expect(vm.groups.count == 1500)
        #expect(vm.markedCount == 3000)
        vm.clearAllMarks()
        #expect(vm.markedCount == 0)
        vm.selectAllRecommended()
        #expect(vm.markedCount == 3000)
        #expect(vm.groups.allSatisfy { !vm.markedForDeletion.contains($0.bestID) })
        #expect(library.deletedAssetIDs.isEmpty)
    }
    @Test("Rate-limited AI verification picks up the unfinished group on foregrounding")
    func rateLimitedVerificationResumesOnForeground() async throws {
        let probe = ReviewPauseProbe(rateLimitSecondAttempt: true)
        let vm = ScanViewModel(
            photoLibrary: MockPhotoLibraryService(),
            analyzer: PausingReviewAnalyzer(probe: probe),
            multimodalSupport: .available
        )
        vm.configureVisualFixture("unverified-results")
        vm.startMultimodalReviewPass()

        for _ in 0..<200 {
            if !vm.isRunningMultimodalAI { break }
            try await Task.sleep(for: .milliseconds(5))
        }
        let attemptsBeforeResume = await probe.attemptedIDs
        #expect(attemptsBeforeResume == ["preview-0-0", "preview-1-0"])
        #expect(vm.aiReviewedCount == 1)
        try #require(vm.canResumeMultimodalReview)

        vm.resumeVerificationAfterForegrounding()
        for _ in 0..<200 {
            if !vm.isRunningMultimodalAI { break }
            try await Task.sleep(for: .milliseconds(5))
        }
        let attemptsAfterResume = await probe.attemptedIDs
        #expect(attemptsAfterResume == [
            "preview-0-0", "preview-1-0", "preview-1-0", "preview-2-0"
        ])
        #expect(vm.aiReviewedCount == 3)
        #expect(!vm.canResumeMultimodalReview)
    }

    @Test("A generic background model failure preserves the group for foreground review")
    func backgroundInferenceFailureResumesOnForeground() async throws {
        let probe = ReviewPauseProbe(failFirstAttempt: true)
        var isBackground = true
        let vm = ScanViewModel(
            photoLibrary: MockPhotoLibraryService(),
            analyzer: PausingReviewAnalyzer(probe: probe),
            multimodalSupport: .available,
            isAppInBackground: { isBackground }
        )
        vm.configureVisualFixture("unverified-results")
        vm.startMultimodalReviewPass()

        for _ in 0..<200 {
            if !vm.isRunningMultimodalAI { break }
            try await Task.sleep(for: .milliseconds(5))
        }
        let attemptsBeforeResume = await probe.attemptedIDs
        #expect(attemptsBeforeResume == ["preview-0-0"])
        #expect(vm.aiReviewedCount == 0)
        #expect(vm.groups.first?.scoringMethod != .multimodalAI)
        try #require(vm.canResumeMultimodalReview)

        isBackground = false
        vm.resumeVerificationAfterForegrounding()
        for _ in 0..<200 {
            if !vm.isRunningMultimodalAI { break }
            try await Task.sleep(for: .milliseconds(5))
        }

        let attemptsAfterResume = await probe.attemptedIDs
        #expect(attemptsAfterResume == [
            "preview-0-0", "preview-0-0", "preview-1-0", "preview-2-0"
        ])
        #expect(vm.aiReviewedCount == 3)
        #expect(vm.groups.allSatisfy { $0.scoringMethod == .multimodalAI })
        #expect(!vm.canResumeMultimodalReview)
    }

    @Test("Automatic verification sends only close matches in either app state", arguments: [false, true])
    func reviewKeepsWiderMatchesOnVision(startsInBackground: Bool) async throws {
        let probe = ReviewPauseProbe(pauseSecondAttempt: false)
        var isBackground = startsInBackground
        let vm = ScanViewModel(
            photoLibrary: MockPhotoLibraryService(),
            analyzer: PausingReviewAnalyzer(probe: probe),
            multimodalSupport: .available,
            isAppInBackground: { isBackground }
        )
        vm.configureVisualFixture("mixed-distance-results")
        vm.startMultimodalReviewPass()
        for _ in 0..<200 {
            if !vm.isRunningMultimodalAI { break }
            try await Task.sleep(for: .milliseconds(5))
        }

        let completedAttempts = await probe.attemptedIDs
        #expect(completedAttempts == ["preview-1-0"])
        #expect(vm.aiReviewedCount == 1)
        #expect(vm.aiTotalGroups == 1)
        #expect(vm.groups.map(\.isAIVerified) == [false, true, false])
        #expect(!vm.canResumeMultimodalReview)
        #expect(!vm.isRunningMultimodalAI)

        isBackground = false
        vm.resumeVerificationAfterForegrounding()
        let widerGroup = try #require(vm.groups.first)
        await vm.verifySingleGroupWithAI(widerGroup.id)
        let allAttempts = await probe.attemptedIDs
        #expect(allAttempts == ["preview-1-0"])
        #expect(vm.aiReviewedCount == 1)
        #expect(vm.groups.map(\.isAIVerified) == [false, true, false])
    }

    #endif

    @Test("Favorites cannot be manually marked")
    func favoriteProtection() async throws {
        let (vm, _, group) = try await scanDeletionGroup(favoriteID: "third")
        vm.clearAllMarks()
        let favorite = try #require(group.items.first { $0.isFavorite })
        vm.toggleMark(favorite, in: group)
        #expect(vm.markedForDeletion.isEmpty)
    }

    @Test("toggleMark refuses to mark the last remaining keeper in a group")
    func toggleMarkProtectsLastKeeper() async throws {
        let (vm, _, group) = try await scanDeletionGroup()
        let keeper = try #require(group.items.first { $0.id == group.bestID })
        let marks = vm.markedForDeletion
        #expect(marks.count == group.items.count - 1)
        vm.toggleMark(keeper, in: group)
        #expect(vm.markedForDeletion == marks)
        let other = try #require(group.items.first { marks.contains($0.id) })
        vm.toggleMark(other, in: group)
        #expect(vm.markedForDeletion == marks.subtracting([other.id]))
    }

    @Test("Comparison keep is idempotent and protects an existing keeper from late AI changes")
    func comparisonKeepIsManualAndIdempotent() async throws {
        let (vm, library, group) = try await scanDeletionGroup()
        let keeper = try #require(group.items.first { $0.id == group.bestID })
        let alternative = try #require(group.items.first { vm.markedForDeletion.contains($0.id) })
        let initialMarks = vm.markedForDeletion

        vm.keepPhoto(keeper, in: group)
        vm.applyMultimodalVerdict(.init(areTrulySimilar: true, bestAssetID: alternative.id), toGroupID: group.id)
        #expect(vm.groups.first?.bestID == alternative.id)
        #expect(vm.markedForDeletion == initialMarks)

        vm.keepPhoto(alternative, in: group)
        vm.keepPhoto(alternative, in: group)
        #expect(vm.markedForDeletion == initialMarks.subtracting([alternative.id]))
        #expect(library.deletedAssetIDs.isEmpty)
    }

    @Test("A delayed tap cannot restore marks after AI removes a group")
    func ignoreTapForRemovedGroup() async throws {
        let (vm, _, group) = try await scanDeletionGroup()
        let item = try #require(group.items.first)
        vm.applyMultimodalVerdict(.init(areTrulySimilar: false, bestAssetID: nil), toGroupID: group.id)
        vm.toggleMark(item, in: group)
        #expect(vm.groups.isEmpty)
        #expect(vm.markedForDeletion.isEmpty)
    }

    private func scanDeletionGroup(favoriteID: String? = nil) async throws -> (ScanViewModel, MockPhotoLibraryService, SimilarGroup) {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64)).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
            UIColor.black.setFill()
            context.fill(CGRect(x: 4, y: 8, width: 32, height: 40))
        }
        let request = VNGenerateImageFeaturePrintRequest()
        let cgImage = try #require(image.cgImage)
        try VNImageRequestHandler(cgImage: cgImage, options: [:]).perform([request])
        let featurePrint = try #require(request.results?.first)
        let assets = ["first", "second", "third"].map { StubAsset(id: $0, isFavorite: $0 == favoriteID) }
        let library = MockPhotoLibraryService(fetchSummary: .init(
            assets: assets, totalFetched: assets.count, screenshotsExcluded: 0, favoritesExcluded: 0
        ))
        let vm = ScanViewModel(
            photoLibrary: library, analyzer: MatchingAnalyzer(featurePrint: featurePrint),
            multimodalSupport: .unavailable(reason: "Test")
        )
        vm.skipFavorites = favoriteID == nil
        await vm.startScan().value
        return (vm, library, try #require(vm.groups.first))
    }

    @Test("AI keeper badge follows the selected photo and never transfers to a fallback keeper")
    func aiKeeperBadgeTracksActualRecommendation() async throws {
        let (vm, _, group) = try await scanDeletionGroup()
        let selected = try #require(group.items.last)

        #expect(!group.isAIVerified)
        #expect(!group.isAISuggestedKeeper(selected))

        vm.applyMultimodalVerdict(.init(areTrulySimilar: true, bestAssetID: nil), toGroupID: group.id)
        let groupWithoutPick = try #require(vm.groups.first)
        #expect(groupWithoutPick.isAIVerified)
        #expect(!groupWithoutPick.items.contains(where: groupWithoutPick.isAISuggestedKeeper))

        vm.applyMultimodalVerdict(.init(areTrulySimilar: true, bestAssetID: selected.id), toGroupID: group.id)
        let verified = try #require(vm.groups.first)
        #expect(verified.items.filter(verified.isAISuggestedKeeper).map(\.id) == [selected.id])

        vm.clearAllMarks()
        vm.toggleMark(selected, in: verified)
        await vm.deleteMarked(in: verified, expectedIDs: [selected.id])
        let updated = try #require(vm.groups.first)
        #expect(updated.items.count == 2)
        #expect(updated.aiRecommendedKeeperID == nil)
        #expect(!updated.items.contains(where: updated.isAISuggestedKeeper))
    }

    @Test("Confirmation rejects changed selections and submits only reconfirmed IDs")
    func deletionRequiresCurrentSelection() async throws {
        let (vm, library, group) = try await scanDeletionGroup()
        let snapshot = vm.markedForDeletion
        #expect(snapshot.count == 2)
        let item = try #require(group.items.first { snapshot.contains($0.id) })
        vm.toggleMark(item, in: group)
        #expect(!vm.canConfirmSelection(snapshot, current: vm.markedForDeletion))
        #expect(vm.errorMessage != nil)
        vm.errorMessage = nil
        await vm.deleteMarked(in: group, expectedIDs: snapshot)
        #expect(library.deletedAssetIDs.isEmpty)
        #expect(vm.deletedTotal == 0)
        #expect(vm.errorMessage != nil)

        let confirmed = vm.markedForDeletion
        await vm.deleteMarked(in: group, expectedIDs: confirmed)
        #expect(library.deletedAssetIDs.map { Set($0) } == [confirmed])
        #expect(vm.deletedTotal == 1)
        #expect(vm.deletionOutcome == .movedToRecentlyDeleted(1))
        #expect(vm.markedForDeletion.isEmpty)
    }

    @Test("Native cancellation and deletion errors preserve marks and counts", arguments: [true, false])
    func unsuccessfulDeletionPreservesSelection(cancelled: Bool) async throws {
        let (vm, library, _) = try await scanDeletionGroup()
        library.deleteError = cancelled
            ? NSError(domain: PHPhotosErrorDomain, code: PHPhotosError.Code.userCancelled.rawValue)
            : NSError(domain: "MockDeletion", code: 1)
        let confirmed = vm.markedForDeletion
        await vm.deleteMarked(expectedIDs: confirmed)
        #expect(vm.markedForDeletion == confirmed)
        #expect(vm.deletedTotal == 0)
        #expect(vm.groups.count == 1)
        #expect(!vm.isDeleting)
        #expect((vm.errorMessage == nil) == cancelled)
        #expect(vm.deletionOutcome == (cancelled ? .cancelled : nil))
    }

    @Test("AI keeper changes respect manual marks and false positives clear them")
    func manualMarksSurviveAIKeeperChange() async throws {
        let (vm, _, group) = try await scanDeletionGroup()
        let item = try #require(group.items.first { vm.markedForDeletion.contains($0.id) })
        vm.toggleMark(item, in: group)
        let remaining = try #require(group.items.first { vm.markedForDeletion.contains($0.id) })
        vm.applyMultimodalVerdict(.init(
            areTrulySimilar: true, bestAssetID: remaining.id
        ), toGroupID: group.id)
        #expect(vm.groups.first?.bestID == remaining.id)
        #expect(vm.markedForDeletion == [remaining.id])

        vm.applyMultimodalVerdict(.init(
            areTrulySimilar: false, bestAssetID: nil
        ), toGroupID: group.id)
        #expect(vm.groups.isEmpty)
        #expect(vm.markedForDeletion.isEmpty)
    }

}

private struct MatchingAnalyzer: PhotoAnalyzing, @unchecked Sendable {
    let featurePrint: VNFeaturePrintObservation

    func analyze(_ asset: PHAsset) async -> PhotoAnalyzer.AnalysisOutcome {
        .analyzed(.init(asset: asset, featurePrint: featurePrint, score: 0.5), imageLoadMs: 0, visionMs: 0)
    }

    func evaluateQuality(for asset: PHAsset) async -> PhotoAnalyzer.QualityEvaluation {
        .init(score: 0.5, method: .visionAesthetics)
    }

    func reviewGroupWithMultimodalAI(items: [GroupItem]) async -> PhotoAnalyzer.MultimodalGroupVerdict? { nil }
}


#if DEBUG && targetEnvironment(simulator)
private actor ReviewPauseProbe {
    private let rateLimitSecondAttempt: Bool
    private let failFirstAttempt: Bool
    private let pauseSecondAttempt: Bool
    private(set) var attemptedIDs: [String] = []

    init(rateLimitSecondAttempt: Bool = false, failFirstAttempt: Bool = false, pauseSecondAttempt: Bool = true) {
        self.rateLimitSecondAttempt = rateLimitSecondAttempt
        self.failFirstAttempt = failFirstAttempt
        self.pauseSecondAttempt = pauseSecondAttempt
    }

    func review(_ id: String) async throws(PhotoAnalyzer.MultimodalReviewError) -> PhotoAnalyzer.MultimodalGroupVerdict? {
        attemptedIDs.append(id)
        if failFirstAttempt {
            if attemptedIDs.count == 1 { throw .inferenceFailed }
            return .init(areTrulySimilar: true, bestAssetID: id)
        }
        if attemptedIDs.count == 2 {
            if rateLimitSecondAttempt {
                throw .rateLimited(resetDate: Date().addingTimeInterval(60))
            }
            guard pauseSecondAttempt else { return .init(areTrulySimilar: true, bestAssetID: id) }
            do {
                try await Task.sleep(for: .seconds(30))
            } catch {
                return nil
            }
        }
        return .init(areTrulySimilar: true, bestAssetID: id)
    }
}

private struct PausingReviewAnalyzer: PhotoAnalyzing {
    let probe: ReviewPauseProbe

    func analyze(_ asset: PHAsset) async -> PhotoAnalyzer.AnalysisOutcome {
        await MockPhotoAnalyzer().analyze(asset)
    }

    func evaluateQuality(for asset: PHAsset) async -> PhotoAnalyzer.QualityEvaluation {
        await MockPhotoAnalyzer().evaluateQuality(for: asset)
    }

    func reviewGroupWithMultimodalAI(items: [GroupItem]) async throws(PhotoAnalyzer.MultimodalReviewError) -> PhotoAnalyzer.MultimodalGroupVerdict? {
        guard let id = items.first?.id else { return nil }
        return try await probe.review(id)
    }
}
#endif
