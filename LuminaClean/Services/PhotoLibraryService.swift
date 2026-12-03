import Photos

/// Result of fetching image assets from the user's photo library.
struct PhotoFetchSummary: @unchecked Sendable {
    let assets: [PHAsset]
    let totalFetched: Int
    let screenshotsExcluded: Int
    let favoritesExcluded: Int
}

/// Abstraction over PhotoKit authorization, fetching, and deletion for testability.
protocol PhotoLibraryServicing: Sendable {
    func authorizationStatus() -> PHAuthorizationStatus
    func requestAuthorization() async -> PHAuthorizationStatus
    func fetchImageAssets(skipScreenshots: Bool, skipFavorites: Bool) async -> PhotoFetchSummary
    func deleteAssets(_ assets: [PHAsset]) async throws
}

/// Live PhotoKit implementation used by the app.
struct PhotoLibraryService: PhotoLibraryServicing {
    func authorizationStatus() -> PHAuthorizationStatus {
        PHPhotoLibrary.authorizationStatus(for: .readWrite)
    }

    func requestAuthorization() async -> PHAuthorizationStatus {
        await PHPhotoLibrary.requestAuthorization(for: .readWrite)
    }

    func fetchImageAssets(skipScreenshots: Bool, skipFavorites: Bool) async -> PhotoFetchSummary {
        let worker = Task.detached(priority: .userInitiated) {
            let fetchOptions = PHFetchOptions()
            fetchOptions.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
            let fetched = PHAsset.fetchAssets(with: .image, options: fetchOptions)

            var list: [PHAsset] = []
            list.reserveCapacity(fetched.count)
            var screenshots = 0
            var favorites = 0
            for index in 0..<fetched.count {
                if Task.isCancelled { break }
                let asset = fetched.object(at: index)
                if skipFavorites && asset.isFavorite {
                    favorites += 1
                    continue
                }
                if skipScreenshots && asset.mediaSubtypes.contains(.photoScreenshot) {
                    screenshots += 1
                    continue
                }
                list.append(asset)
            }
            return PhotoFetchSummary(
                assets: list,
                totalFetched: fetched.count,
                screenshotsExcluded: screenshots,
                favoritesExcluded: favorites
            )
        }
        return await withTaskCancellationHandler {
            await worker.value
        } onCancel: {
            worker.cancel()
        }
    }

    func deleteAssets(_ assets: [PHAsset]) async throws {
        let selectedIDs = Set(assets.map(\.localIdentifier))
        let current = PHAsset.fetchAssets(withLocalIdentifiers: Array(selectedIDs), options: nil)
        var verified: [PHAsset] = []
        verified.reserveCapacity(current.count)
        current.enumerateObjects { asset, _, _ in
            if !asset.isFavorite { verified.append(asset) }
        }
        guard Set(verified.map(\.localIdentifier)) == selectedIDs else {
            throw DeletionError.selectionUnavailable
        }
        let verifiedAssets = verified
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.deleteAssets(verifiedAssets as NSArray)
        }
    }

    private enum DeletionError: LocalizedError {
        case selectionUnavailable

        var errorDescription: String? {
            "Some selected photos are now favorites or unavailable. Review your selection or scan again."
        }
    }

    static func describe(_ status: PHAuthorizationStatus) -> String {
        switch status {
        case .notDetermined: return "notDetermined"
        case .restricted: return "restricted"
        case .denied: return "denied"
        case .authorized: return "authorized"
        case .limited: return "limited"
        @unknown default: return "unknown(\(status.rawValue))"
        }
    }
}
