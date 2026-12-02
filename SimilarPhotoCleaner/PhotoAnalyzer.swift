import CoreImage
import os
import Photos
import UIKit
import Vision
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Turns a PHAsset into a feature print (for similarity), scores photo quality using
/// Apple's on-device Vision Aesthetics + Face AI, and optionally verifies groups with
/// on-device Apple Intelligence multimodal FoundationModels when supported.
final class PhotoAnalyzer: @unchecked Sendable {
    private let analysisSize = CGSize(width: 256, height: 256)
    private let multimodalSize = CGSize(width: 384, height: 384)
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    /// Dedicated queue for synchronous blocking Vision/CoreGraphics calls so we never
    /// starve Swift's cooperative thread pool during large scans.
    private let visionQueue = DispatchQueue(
        label: "com.lijo.photocleaner.vision",
        qos: .userInitiated,
        attributes: .concurrent
    )

    enum SkipReason: String, Sendable {
        case inCloud
        case timedOut
        case cancelled
        case imageError
        case emptyImage
        case missingImageData
        case visionError
    }

    enum AnalysisOutcome: @unchecked Sendable {
        case analyzed(AnalyzedPhoto, imageLoadMs: Int, visionMs: Int)
        case skipped(assetID: String, reason: SkipReason, detail: String?, imageLoadMs: Int)
    }

    struct QualityEvaluation: Sendable {
        let score: Double
        let method: ScoringMethod
    }

    struct MultimodalGroupVerdict: Sendable {
        let areTrulySimilar: Bool
        let bestAssetID: String?
        let reason: String
    }

    // MARK: - Capability Detection

    static func checkMultimodalSupport() -> MultimodalAISupport {
        #if canImport(FoundationModels)
        if #available(iOS 27.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available:
                return .available
            case .unavailable(let reason):
                switch reason {
                case .appleIntelligenceNotEnabled:
                    return .unavailable(reason: "Turn on Apple Intelligence in iOS Settings to enable multimodal review. Using Vision Aesthetics AI fallback.")
                case .modelNotReady:
                    return .unavailable(reason: "Apple Intelligence on-device model is still preparing. Using Vision Aesthetics AI fallback.")
                case .deviceNotEligible:
                    return .unavailable(reason: "This iPhone doesn't support Apple Intelligence. Using Vision Aesthetics AI fallback.")
                @unknown default:
                    return .unavailable(reason: "Apple Intelligence is currently unavailable. Using Vision Aesthetics AI fallback.")
                }
            }
        }
        #endif

        if #available(iOS 18.0, *) {
            return .unavailable(reason: "Multimodal LLM requires iOS 27+ with Apple Intelligence. Automatically using Vision Aesthetics + Face AI.")
        } else {
            return .unavailable(reason: "Multimodal LLM requires iOS 27+. Automatically using Vision Face + Sharpness.")
        }
    }

    // MARK: - Stage 1: Fast Feature Print Scan

    /// Extracts only the Vision feature print during the full-library scan.
    func analyze(_ asset: PHAsset) async -> AnalysisOutcome {
        let assetID = asset.localIdentifier

        let loadResult = await ImageLoader.loadDetailed(
            asset,
            targetSize: analysisSize,
            contentMode: .aspectFill,
            allowNetwork: false,
            deliveryMode: .fastFormat,
            timeoutSeconds: 8
        )

        guard let image = loadResult.image else {
            let reason: SkipReason
            switch loadResult.failure {
            case .inCloud: reason = .inCloud
            case .timedOut: reason = .timedOut
            case .cancelled: reason = .cancelled
            case .error: reason = .imageError
            case .emptyResult, .none: reason = .emptyImage
            }
            return .skipped(assetID: assetID, reason: reason, detail: loadResult.errorDescription, imageLoadMs: loadResult.durationMs)
        }

        if Task.isCancelled {
            return .skipped(assetID: assetID, reason: .cancelled, detail: nil, imageLoadMs: loadResult.durationMs)
        }

        let cgImage = image.cgImage
        let ciImage = image.ciImage
        guard cgImage != nil || ciImage != nil else {
            return .skipped(assetID: assetID, reason: .missingImageData, detail: "UIImage had neither CGImage nor CIImage", imageLoadMs: loadResult.durationMs)
        }

        let orientation = CGImagePropertyOrientation(image.imageOrientation)
        let visionStart = ContinuousClock.now

        let featureResult: Result<VNFeaturePrintObservation, Error> = await withCheckedContinuation { continuation in
            visionQueue.async {
                autoreleasepool {
                    let result: Result<VNFeaturePrintObservation, Error>
                    if let cgImage {
                        result = Self.makeFeaturePrint(cgImage: cgImage, orientation: orientation)
                    } else if let ciImage {
                        result = Self.makeFeaturePrint(ciImage: ciImage, orientation: orientation)
                    } else {
                        result = .failure(NSError(domain: "PhotoAnalyzer", code: -2, userInfo: [NSLocalizedDescriptionKey: "Missing image data"]))
                    }
                    continuation.resume(returning: result)
                }
            }
        }

        let d = visionStart.duration(to: .now)
        let visionMs = Int(d.components.seconds * 1_000 + d.components.attoseconds / 1_000_000_000_000_000)

        switch featureResult {
        case .success(let featurePrint):
            return .analyzed(
                AnalyzedPhoto(asset: asset, featurePrint: featurePrint, score: 0),
                imageLoadMs: loadResult.durationMs,
                visionMs: visionMs
            )
        case .failure(let error):
            return .skipped(assetID: assetID, reason: .visionError, detail: error.localizedDescription, imageLoadMs: loadResult.durationMs)
        }
    }

    // MARK: - Stage 2A: Vision Aesthetics + Face + Sharpness Scoring (Fallback & Initial Ranker)

    /// Computes a quality score for a photo inside a similar group.
    /// Uses Apple's on-device `VNCalculateImageAestheticsScoresRequest` on iOS 18+,
    /// combined with face capture quality, Laplacian sharpness, and pixel resolution.
    func evaluateQuality(for asset: PHAsset) async -> QualityEvaluation {
        let image = await ImageLoader.load(
            asset,
            targetSize: analysisSize,
            contentMode: .aspectFill,
            allowNetwork: false,
            deliveryMode: .fastFormat,
            timeoutSeconds: 8
        )
        guard let image else {
            return QualityEvaluation(score: 0, method: Self.defaultVisionMethod)
        }

        let orientation = CGImagePropertyOrientation(image.imageOrientation)
        let existingCG = image.cgImage
        let existingCI = image.ciImage
        let context = self.ciContext
        let megapixels = Double(asset.pixelWidth * asset.pixelHeight) / 1_000_000.0

        return await withCheckedContinuation { continuation in
            visionQueue.async {
                let eval: QualityEvaluation = autoreleasepool {
                    let cgImage: CGImage?
                    if let existingCG {
                        cgImage = existingCG
                    } else if let existingCI {
                        cgImage = context.createCGImage(existingCI, from: existingCI.extent)
                    } else {
                        cgImage = nil
                    }
                    guard let cgImage else {
                        return QualityEvaluation(score: 0, method: Self.defaultVisionMethod)
                    }

                    let sharp = Self.sharpness(of: cgImage)
                    let visionScores = Self.visionQualityMetrics(of: cgImage, orientation: orientation)
                    let resolutionBonus = 0.15 * log(1 + max(megapixels, 0))

                    if let aesthetics = visionScores.aesthetics {
                        let utilityPenalty = aesthetics.isUtility ? -2.5 : 0.0
                        let combined = 4.0 * Double(aesthetics.overallScore)
                            + utilityPenalty
                            + 3.0 * visionScores.faceQuality
                            + 0.5 * log(1 + sharp)
                            + resolutionBonus
                        return QualityEvaluation(score: combined, method: .visionAesthetics)
                    } else {
                        let combined = log(1 + sharp) + 3.0 * visionScores.faceQuality + resolutionBonus
                        return QualityEvaluation(score: combined, method: .classicVision)
                    }
                }
                continuation.resume(returning: eval)
            }
        }
    }

    private static var defaultVisionMethod: ScoringMethod {
        if #available(iOS 18.0, *) {
            return .visionAesthetics
        } else {
            return .classicVision
        }
    }

    // MARK: - Stage 2B: Apple Intelligence Multimodal Group Verification (iOS 27+)

    /// Uses Apple's on-device multimodal `FoundationModels` LLM to inspect candidate photos
    /// side-by-side, verify whether they're genuinely near-duplicates, pick the best shot,
    /// and explain why in one short sentence. Returns `nil` if unavailable or if inference fails.
    func reviewGroupWithMultimodalAI(items: [GroupItem]) async -> MultimodalGroupVerdict? {
        #if canImport(FoundationModels)
        if #available(iOS 27.0, *) {
            guard SystemLanguageModel.default.isAvailable else { return nil }
            guard items.count >= 2 else { return nil }

            // Cap at top 4 candidates (already ranked by Vision Aesthetics) so we stay
            // comfortably inside the on-device multimodal context window.
            let rankedCandidates = Array(items.sorted { $0.score > $1.score }.prefix(4))

            struct LoadedCandidate: @unchecked Sendable {
                let number: Int
                let assetID: String
                let cgImage: CGImage
                let orientation: CGImagePropertyOrientation
            }

            var loaded: [LoadedCandidate] = []
            loaded.reserveCapacity(rankedCandidates.count)

            for (idx, item) in rankedCandidates.enumerated() {
                if Task.isCancelled { return nil }
                guard let image = await ImageLoader.load(
                    item.asset,
                    targetSize: multimodalSize,
                    contentMode: .aspectFit,
                    allowNetwork: false,
                    deliveryMode: .fastFormat,
                    timeoutSeconds: 8
                ) else { continue }

                let cg: CGImage?
                if let existing = image.cgImage {
                    cg = existing
                } else if let ci = image.ciImage {
                    cg = ciContext.createCGImage(ci, from: ci.extent)
                } else {
                    cg = nil
                }

                if let cg {
                    loaded.append(
                        LoadedCandidate(
                            number: loaded.count + 1,
                            assetID: item.id,
                            cgImage: cg,
                            orientation: CGImagePropertyOrientation(image.imageOrientation)
                        )
                    )
                }
                _ = idx
            }

            guard loaded.count >= 2 else { return nil }

            do {
                let start = ContinuousClock.now
                let rootSchema = DynamicGenerationSchema(
                    name: "PhotoGroupReview",
                    description: "Checks if candidate photos are near-duplicates of the same subject/scene and selects the best keeper.",
                    properties: [
                        .init(
                            name: "areTrulySimilar",
                            description: "True if these photos depict the same moment, pose, or subject as burst/duplicate shots; false if they are distinct unrelated scenes.",
                            schema: DynamicGenerationSchema(type: Bool.self)
                        ),
                        .init(
                            name: "bestPhotoNumber",
                            description: "1-based photo number (1...\(loaded.count)) of the single best shot with sharpest focus, open eyes, natural expression, and best framing.",
                            schema: DynamicGenerationSchema(type: Int.self)
                        ),
                        .init(
                            name: "reason",
                            description: "Short friendly explanation (max 16 words) of why the winning photo is best, or why they are not duplicates.",
                            schema: DynamicGenerationSchema(type: String.self)
                        )
                    ]
                )
                let schema = try GenerationSchema(root: rootSchema, dependencies: [])

                let session = LanguageModelSession(
                    instructions: "You are an expert photo editor helping a user clean up near-duplicate photos on their iPhone. Compare the attached photos carefully for focus, open eyes, facial expression, lighting, and framing."
                )

                let count = loaded.count
                let prompt = Prompt {
                    "Review these \(count) candidate photos (\(1)...\(count)). Decide if they are near-duplicates of the same shot, pick the best photo number to keep, and give a concise reason."
                    for candidate in loaded {
                        "Photo \(candidate.number):"
                        Attachment(candidate.cgImage, orientation: candidate.orientation)
                            .label("Photo \(candidate.number)")
                    }
                }

                let response = try await session.respond(to: prompt, schema: schema)
                let areSimilar = try response.content.value(Bool.self, forProperty: "areTrulySimilar")
                let bestNumber = try response.content.value(Int.self, forProperty: "bestPhotoNumber")
                let reason = try response.content.value(String.self, forProperty: "reason")

                let clampedIndex = min(max(bestNumber - 1, 0), loaded.count - 1)
                let chosenID = loaded[clampedIndex].assetID

                AppLog.ai.notice("Multimodal AI reviewed \(loaded.count) photos in \(start.duration(to: .now), privacy: .public): similar=\(areSimilar), pick=#\(clampedIndex + 1), reason=\(reason, privacy: .public)")

                return MultimodalGroupVerdict(
                    areTrulySimilar: areSimilar,
                    bestAssetID: areSimilar ? chosenID : nil,
                    reason: reason
                )
            } catch {
                AppLog.ai.warning("Multimodal AI review failed (keeping Vision Aesthetics fallback): \(error.localizedDescription, privacy: .public)")
                return nil
            }
        }
        #endif
        return nil
    }

    // MARK: - Vision Helpers

    private static func makeFeaturePrint(
        cgImage: CGImage,
        orientation: CGImagePropertyOrientation
    ) -> Result<VNFeaturePrintObservation, Error> {
        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: orientation, options: [:])
        return performFeaturePrint(with: handler)
    }

    private static func makeFeaturePrint(
        ciImage: CIImage,
        orientation: CGImagePropertyOrientation
    ) -> Result<VNFeaturePrintObservation, Error> {
        let handler = VNImageRequestHandler(ciImage: ciImage, orientation: orientation, options: [:])
        return performFeaturePrint(with: handler)
    }

    private static func performFeaturePrint(
        with handler: VNImageRequestHandler
    ) -> Result<VNFeaturePrintObservation, Error> {
        let request = VNGenerateImageFeaturePrintRequest()
        request.imageCropAndScaleOption = .scaleFill
        do {
            try handler.perform([request])
            if let observation = request.results?.first {
                return .success(observation)
            }
            return .failure(NSError(
                domain: "PhotoAnalyzer",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: "Vision returned no feature print observation"]
            ))
        } catch {
            return .failure(error)
        }
    }

    private struct VisionQualityMetrics {
        let faceQuality: Double
        let aesthetics: (overallScore: Float, isUtility: Bool)?
    }

    /// Runs face capture quality and (on iOS 18+) image aesthetics in a single Vision pass.
    private static func visionQualityMetrics(
        of cgImage: CGImage,
        orientation: CGImagePropertyOrientation
    ) -> VisionQualityMetrics {
        let faceRequest = VNDetectFaceCaptureQualityRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: orientation, options: [:])

        if #available(iOS 18.0, *) {
            let aestheticsRequest = VNCalculateImageAestheticsScoresRequest()
            do {
                try handler.perform([faceRequest, aestheticsRequest])
            } catch {
                AppLog.analyzer.warning("Combined Vision quality pass failed, retrying face-only: \(error.localizedDescription, privacy: .public)")
                try? handler.perform([faceRequest])
            }

            let qualities = (faceRequest.results ?? []).compactMap(\.faceCaptureQuality)
            let faceAvg = qualities.isEmpty ? 0.0 : Double(qualities.reduce(0, +)) / Double(qualities.count)

            let aestheticsObs = aestheticsRequest.results?.first
            let aestheticsTuple = aestheticsObs.map { (overallScore: $0.overallScore, isUtility: $0.isUtility) }
            return VisionQualityMetrics(faceQuality: faceAvg, aesthetics: aestheticsTuple)
        } else {
            do {
                try handler.perform([faceRequest])
            } catch {
                AppLog.analyzer.warning("Face quality request failed: \(error.localizedDescription, privacy: .public)")
            }
            let qualities = (faceRequest.results ?? []).compactMap(\.faceCaptureQuality)
            let faceAvg = qualities.isEmpty ? 0.0 : Double(qualities.reduce(0, +)) / Double(qualities.count)
            return VisionQualityMetrics(faceQuality: faceAvg, aesthetics: nil)
        }
    }

    // MARK: - Sharpness (variance of the Laplacian)

    private static func sharpness(of cgImage: CGImage) -> Double {
        let width = 192
        let height = 192
        var pixels = [UInt8](repeating: 0, count: width * height)
        var result = 0.0

        pixels.withUnsafeMutableBytes { raw in
            guard let context = CGContext(
                data: raw.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return }

            context.interpolationQuality = .medium
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

            let buffer = raw.bindMemory(to: UInt8.self)
            var sum: Int = 0
            var sumSquares: Int = 0
            let count = Double((height - 2) * (width - 2))

            for y in 1..<(height - 1) {
                let row = y * width
                let upRow = row - width
                let downRow = row + width
                for x in 1..<(width - 1) {
                    let center = Int(buffer[row + x])
                    let up = Int(buffer[upRow + x])
                    let down = Int(buffer[downRow + x])
                    let left = Int(buffer[row + x - 1])
                    let right = Int(buffer[row + x + 1])
                    let laplacian = up + down + left + right - 4 * center
                    sum += laplacian
                    sumSquares += laplacian * laplacian
                }
            }

            let mean = Double(sum) / count
            result = Double(sumSquares) / count - mean * mean
        }

        return max(result, 0)
    }
}

extension CGImagePropertyOrientation {
    init(_ orientation: UIImage.Orientation) {
        switch orientation {
        case .up: self = .up
        case .upMirrored: self = .upMirrored
        case .down: self = .down
        case .downMirrored: self = .downMirrored
        case .left: self = .left
        case .leftMirrored: self = .leftMirrored
        case .right: self = .right
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}
