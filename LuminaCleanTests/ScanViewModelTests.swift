import Photos
import Testing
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
        fetchSummary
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

@MainActor
@Suite("ScanViewModel")
struct ScanViewModelTests {
    @Test("Denied authorization transitions to needsPermission")
    func deniedPermissionTransitionsToNeedsPermission() async {
        let library = MockPhotoLibraryService(status: .denied)
        let vm = ScanViewModel(
            photoLibrary: library,
            analyzer: MockPhotoAnalyzer(),
            multimodalSupport: .unavailable(reason: "Test")
        )

        vm.startScan()
        try? await Task.sleep(for: .milliseconds(50))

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

        vm.startScan()
        try? await Task.sleep(for: .milliseconds(50))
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

        vm.startScan()
        try? await Task.sleep(for: .milliseconds(50))

        #expect(vm.phase == .results)
        #expect(vm.groups.isEmpty)
        #expect(!vm.isGrouping)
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

    @Test("toggleMark refuses to mark the last remaining keeper in a group")
    func toggleMarkProtectsLastKeeper() {
        let vm = ScanViewModel(
            photoLibrary: MockPhotoLibraryService(),
            analyzer: MockPhotoAnalyzer(),
            multimodalSupport: .unavailable(reason: "Test")
        )

        let itemA = GroupItem(asset: StubAsset(id: "A"), score: 0.9)
        let itemB = GroupItem(asset: StubAsset(id: "B"), score: 0.4)
        let group = SimilarGroup(items: [itemA, itemB], bestID: "A")

        // Mark B -> allowed because A is still kept.
        vm.toggleMark(itemB, in: group)
        #expect(vm.markedForDeletion == ["B"])

        // Attempt to mark A -> refused because A is the last keeper.
        vm.toggleMark(itemA, in: group)
        #expect(vm.markedForDeletion == ["B"])

        // Unmark B -> allowed.
        vm.toggleMark(itemB, in: group)
        #expect(vm.markedForDeletion.isEmpty)
    }
}
