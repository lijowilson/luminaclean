import os
import Photos
import Vision

/// Centralized loggers sharing one subsystem so you can filter all app logs
/// in Xcode's console by typing "luminaclean" or a category like "AI" / "Scan".
enum AppLog {
    private static let subsystem = Bundle.main.bundleIdentifier ?? "com.au.luminaclean"

    static let lifecycle = Logger(subsystem: subsystem, category: "Lifecycle")
    static let scan = Logger(subsystem: subsystem, category: "Scan")
    static let imageLoader = Logger(subsystem: subsystem, category: "ImageLoader")
    static let analyzer = Logger(subsystem: subsystem, category: "Analyzer")
    static let grouping = Logger(subsystem: subsystem, category: "Grouping")
    static let ai = Logger(subsystem: subsystem, category: "AI")
    static let deletion = Logger(subsystem: subsystem, category: "Deletion")
}

/// Runtime capability state for on-device Apple Intelligence multimodal review.
enum MultimodalAISupport: Equatable, Sendable {
    case available
    case unavailable(reason: String)

    var isAvailable: Bool {
        if case .available = self { return true }
        return false
    }
}

/// Which on-device engine chose the suggested keeper for a group.
enum ScoringMethod: String, Sendable {
    case multimodalAI = "Apple Intelligence"
    case visionAesthetics = "Vision Aesthetics + Face AI"
    case classicVision = "Vision Face + Sharpness"
}

/// A photo after Vision analysis. Held in memory only while the app is open.
struct AnalyzedPhoto: @unchecked Sendable {
    let asset: PHAsset
    let featurePrint: VNFeaturePrintObservation
    /// Higher = better quality. Computed on demand for grouped photos.
    var score: Double

    var id: String { asset.localIdentifier }
    var date: Date { asset.creationDate ?? .distantPast }
}

/// One photo inside a group of similar photos.
struct GroupItem: Identifiable {
    let asset: PHAsset
    let score: Double

    var id: String { asset.localIdentifier }
    var isFavorite: Bool { asset.isFavorite }
}

/// A set of photos that look alike. `bestID` is the suggested keeper.
struct SimilarGroup: Identifiable {
    let id = UUID()
    var items: [GroupItem]
    var bestID: String
    var scoringMethod: ScoringMethod = .visionAesthetics
    var aiRecommendedKeeperID: String?
    /// Largest distance among the links that joined the group. Lower is a closer match.
    var joiningDistance: Float?

    // Provisional cutoff for device testing. The scan Match style thresholds are separate.
    static let aiReviewDistanceCutoff: Float = 0.50

    var qualifiesForAIReview: Bool {
        joiningDistance.map { $0 <= Self.aiReviewDistanceCutoff } ?? false
    }

    var isAIVerified: Bool { scoringMethod == .multimodalAI }

    func isAISuggestedKeeper(_ item: GroupItem) -> Bool {
        isAIVerified && item.id == bestID && item.id == aiRecommendedKeeperID
    }
}

/// Only photos taken within this window of each other are compared.
/// Smaller windows are much faster on big libraries.
enum TimeWindow: String, CaseIterable, Identifiable {
    case twoMinutes = "2 minutes"
    case thirtyMinutes = "30 minutes"
    case oneDay = "1 day"
    case anyTime = "Any time (slow)"

    var id: String { rawValue }

    var seconds: TimeInterval {
        switch self {
        case .twoMinutes: return 120
        case .thirtyMinutes: return 1_800
        case .oneDay: return 86_400
        case .anyTime: return .infinity
        }
    }
}

enum MatchStyle: Int, CaseIterable {
    case nearIdentical, balanced, moreMatches

    var threshold: Float {
        switch self {
        case .nearIdentical: return 0.25
        case .balanced: return 0.50
        case .moreMatches: return 0.61
        }
    }

    var title: String {
        switch self {
        case .nearIdentical: return "Near-identical"
        case .balanced: return "Balanced"
        case .moreMatches: return "More matches"
        }
    }

    var detail: String {
        switch self {
        case .nearIdentical: return "Focuses on photos that look almost the same."
        case .balanced: return "Includes close repeats and some variations."
        case .moreMatches: return "Includes wider variations. Review may take longer and some matches may be unrelated."
        }
    }
}
