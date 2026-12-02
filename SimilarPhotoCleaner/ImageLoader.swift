import os
import Photos
import UIKit

/// Small async wrapper around PHImageManager with thread-safe continuation handling,
/// cancellation support, and a timeout so a stalled PhotoKit request can never hang a scan.
enum ImageLoader {
    enum LoadFailure: String, Sendable {
        case inCloud
        case cancelled
        case timedOut
        case error
        case emptyResult
    }

    struct LoadResult: @unchecked Sendable {
        let image: UIImage?
        let failure: LoadFailure?
        let errorDescription: String?
        let durationMs: Int
    }

    /// Convenience wrapper returning just the image (used by thumbnails and detail views).
    static func load(
        _ asset: PHAsset,
        targetSize: CGSize,
        contentMode: PHImageContentMode,
        allowNetwork: Bool,
        deliveryMode: PHImageRequestOptionsDeliveryMode = .highQualityFormat,
        timeoutSeconds: TimeInterval? = 15
    ) async -> UIImage? {
        await loadDetailed(
            asset,
            targetSize: targetSize,
            contentMode: contentMode,
            allowNetwork: allowNetwork,
            deliveryMode: deliveryMode,
            timeoutSeconds: timeoutSeconds
        ).image
    }

    /// Loads an image at roughly `targetSize`, reporting why a load failed if `image` is nil.
    static func loadDetailed(
        _ asset: PHAsset,
        targetSize: CGSize,
        contentMode: PHImageContentMode,
        allowNetwork: Bool,
        deliveryMode: PHImageRequestOptionsDeliveryMode = .highQualityFormat,
        timeoutSeconds: TimeInterval? = nil
    ) async -> LoadResult {
        let start = ContinuousClock.now
        func elapsedMs() -> Int {
            let d = start.duration(to: .now)
            return Int(d.components.seconds * 1_000 + d.components.attoseconds / 1_000_000_000_000_000)
        }

        if Task.isCancelled {
            return LoadResult(image: nil, failure: .cancelled, errorDescription: nil, durationMs: 0)
        }

        final class RequestState: @unchecked Sendable {
            let lock = NSLock()
            var finished = false
            var cancelled = false
            var requestID: PHImageRequestID = PHInvalidImageRequestID
            var continuation: CheckedContinuation<LoadResult, Never>?
            var timeoutWorkItem: DispatchWorkItem?

            func finish(_ result: LoadResult) {
                let cont: CheckedContinuation<LoadResult, Never>?
                let workItem: DispatchWorkItem?

                lock.lock()
                if finished {
                    lock.unlock()
                    return
                }
                finished = true
                cont = continuation
                continuation = nil
                workItem = timeoutWorkItem
                timeoutWorkItem = nil
                lock.unlock()

                workItem?.cancel()
                cont?.resume(returning: result)
            }

            func cancelAndFinish(failure: LoadFailure, durationMs: Int) {
                let idToCancel: PHImageRequestID
                let cont: CheckedContinuation<LoadResult, Never>?
                let workItem: DispatchWorkItem?

                lock.lock()
                cancelled = true
                idToCancel = requestID
                if finished {
                    lock.unlock()
                    if idToCancel != PHInvalidImageRequestID {
                        PHImageManager.default().cancelImageRequest(idToCancel)
                    }
                    return
                }
                finished = true
                cont = continuation
                continuation = nil
                workItem = timeoutWorkItem
                timeoutWorkItem = nil
                lock.unlock()

                workItem?.cancel()
                if idToCancel != PHInvalidImageRequestID {
                    PHImageManager.default().cancelImageRequest(idToCancel)
                }
                cont?.resume(returning: LoadResult(image: nil, failure: failure, errorDescription: nil, durationMs: durationMs))
            }

            func setRequestID(_ id: PHImageRequestID) {
                let shouldCancel: Bool
                lock.lock()
                requestID = id
                shouldCancel = cancelled
                lock.unlock()

                if shouldCancel && id != PHInvalidImageRequestID {
                    PHImageManager.default().cancelImageRequest(id)
                }
            }
        }

        let state = RequestState()
        let assetID = asset.localIdentifier

        return await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<LoadResult, Never>) in
                state.lock.lock()
                if state.finished {
                    state.lock.unlock()
                    continuation.resume(returning: LoadResult(image: nil, failure: .cancelled, errorDescription: nil, durationMs: elapsedMs()))
                    return
                }
                state.continuation = continuation

                if let timeoutSeconds {
                    let workItem = DispatchWorkItem {
                        let ms = elapsedMs()
                        AppLog.imageLoader.warning("Image request timed out after \(ms)ms for asset \(assetID, privacy: .public)")
                        state.cancelAndFinish(failure: .timedOut, durationMs: ms)
                    }
                    state.timeoutWorkItem = workItem
                    DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeoutSeconds, execute: workItem)
                }
                state.lock.unlock()

                let options = PHImageRequestOptions()
                options.deliveryMode = deliveryMode
                options.resizeMode = .fast
                options.isSynchronous = false
                options.isNetworkAccessAllowed = allowNetwork

                let requestID = PHImageManager.default().requestImage(
                    for: asset,
                    targetSize: targetSize,
                    contentMode: contentMode,
                    options: options
                ) { image, info in
                    let isDegraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
                    // For .highQualityFormat, skip any intermediate degraded callback.
                    if deliveryMode == .highQualityFormat && isDegraded && image != nil {
                        return
                    }

                    let ms = elapsedMs()
                    if let image {
                        state.finish(LoadResult(image: image, failure: nil, errorDescription: nil, durationMs: ms))
                        return
                    }

                    let isCancelled = (info?[PHImageCancelledKey] as? Bool) ?? false
                    let isInCloud = (info?[PHImageResultIsInCloudKey] as? Bool) ?? false
                    let error = info?[PHImageErrorKey] as? Error

                    let failure: LoadFailure
                    if isCancelled {
                        failure = .cancelled
                    } else if isInCloud {
                        failure = .inCloud
                    } else if error != nil {
                        failure = .error
                    } else {
                        failure = .emptyResult
                    }

                    state.finish(
                        LoadResult(
                            image: nil,
                            failure: failure,
                            errorDescription: error?.localizedDescription,
                            durationMs: ms
                        )
                    )
                }

                state.setRequestID(requestID)
            }
        } onCancel: {
            state.cancelAndFinish(failure: .cancelled, durationMs: elapsedMs())
        }
    }
}
