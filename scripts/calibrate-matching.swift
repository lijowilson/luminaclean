import CoreGraphics
import Foundation
import ImageIO
import Vision

// Fixture filenames share the expected group label before the first "__".
// All fixtures are treated as falling within the same capture-time window.
guard CommandLine.arguments.count >= 2 else {
    fatalError("Usage: swift calibrate-matching.swift <fixture-directory> [cutoff ...]")
}
let directory = URL(fileURLWithPath: CommandLine.arguments[1])
let files = try FileManager.default.contentsOfDirectory(
    at: directory, includingPropertiesForKeys: nil
).filter { ["jpg", "jpeg", "png", "dng"].contains($0.pathExtension.lowercased()) }
    .sorted { $0.lastPathComponent < $1.lastPathComponent }

func label(_ file: URL) -> String {
    file.lastPathComponent.components(separatedBy: "__")[0]
}

guard files.count >= 2,
      files.allSatisfy({ $0.lastPathComponent.contains("__") }),
      Set(files.map(label)).count > 1,
      Set(files.map(label)).count < files.count else {
    fatalError("Supply labeled fixtures containing matching and unrelated photos")
}

func featurePrint(_ file: URL) throws -> VNFeaturePrintObservation {
    let request = VNGenerateImageFeaturePrintRequest()
    request.imageCropAndScaleOption = .scaleFill
    // Approximate the scan's 256-pixel PhotoKit input on the Mac runner.
    guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
          let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
              kCGImageSourceCreateThumbnailFromImageAlways: true,
              kCGImageSourceCreateThumbnailWithTransform: true,
              kCGImageSourceThumbnailMaxPixelSize: 256
          ] as CFDictionary) else {
        throw CocoaError(.fileReadCorruptFile)
    }
    try VNImageRequestHandler(cgImage: image).perform([request])
    guard let result = request.results?.first else {
        throw CocoaError(.fileReadCorruptFile)
    }
    return result
}

let clock = ContinuousClock()
let start = clock.now
let prints = try files.map(featurePrint)
let featureTime = start.duration(to: clock.now)
var pairs: [(Int, Int, Float)] = []
for i in files.indices {
    for j in files.indices.dropFirst(i + 1) {
        var distance: Float = 0
        try prints[i].computeDistance(&distance, to: prints[j])
        pairs.append((i, j, distance))
    }
}

let distanceTime = start.duration(to: clock.now) - featureTime
let groupingStart = clock.now

func csv(_ text: String) -> String {
    "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
}

var details = ["photo_a,photo_b,expected_match,vision_distance"]
for (i, j, distance) in pairs {
    details.append("\(csv(files[i].lastPathComponent)),\(csv(files[j].lastPathComponent)),\(label(files[i]) == label(files[j])),\(distance)")
}
try (details.joined(separator: "\n") + "\n").write(
    toFile: "vision-distances.csv", atomically: true, encoding: .utf8
)

let cutoffArguments = CommandLine.arguments.dropFirst(2)
let customCutoffs = cutoffArguments.compactMap(Float.init)
guard customCutoffs.count == cutoffArguments.count,
      customCutoffs.allSatisfy({ $0.isFinite && $0 >= 0 }) else {
    fatalError("Cutoffs must be finite, nonnegative numbers")
}
let configured: [Float] = customCutoffs.isEmpty ? [0.25, 0.50, 0.75] : customCutoffs
print("cutoff,preset,correct_pairs,missed_pairs,wrong_pairs,candidate_groups,mixed_groups")
let orderedPairs = pairs.sorted { $0.2 < $1.2 }
var parent = Array(files.indices)
func root(_ index: Int) -> Int {
    var current = index
    while current != parent[current] { current = parent[current] }
    return current
}

var nextPair = 0
for cutoff in Set(configured + pairs.map { $0.2 }).sorted() {
    var changed = false
    while nextPair < orderedPairs.count && orderedPairs[nextPair].2 <= cutoff {
        let (i, j, _) = orderedPairs[nextPair]
        nextPair += 1
        let first = root(i)
        let second = root(j)
        if first != second {
            parent[first] = second
            changed = true
        }
    }
    guard changed || configured.contains(cutoff) else { continue }

    let groups = Dictionary(grouping: files.indices, by: root).values.filter { $0.count > 1 }
    let mixed = groups.filter { Set($0.map { label(files[$0]) }).count > 1 }.count
    var correct = 0
    var missed = 0
    var wrong = 0
    for (i, j, _) in pairs {
        let expected = label(files[i]) == label(files[j])
        let grouped = root(i) == root(j)
        if expected && grouped { correct += 1 }
        if expected && !grouped { missed += 1 }
        if !expected && grouped { wrong += 1 }
    }
    print("\(cutoff),\(configured.contains(cutoff)),\(correct),\(missed),\(wrong),\(groups.count),\(mixed)")
}

func seconds(_ duration: Duration) -> Double {
    Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
}
let timing = """
photos,comparisons,feature_print_seconds,distance_seconds,report_and_grouping_seconds
\(files.count),\(pairs.count),\(seconds(featureTime)),\(seconds(distanceTime)),\(seconds(groupingStart.duration(to: clock.now)))
"""
try (timing + "\n").write(
    toFile: "timing.csv", atomically: true, encoding: .utf8
)
