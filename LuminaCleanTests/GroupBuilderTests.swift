import Foundation
import Testing
@testable import LuminaClean

@Suite("Models & GroupBuilder")
struct GroupBuilderTests {
    @Test("TimeWindow maps to expected seconds", arguments: [
        (TimeWindow.twoMinutes, 120.0),
        (TimeWindow.thirtyMinutes, 1_800.0),
        (TimeWindow.oneDay, 86_400.0),
        (TimeWindow.anyTime, TimeInterval.infinity)
    ])
    func timeWindowSeconds(window: TimeWindow, expected: TimeInterval) {
        #expect(window.seconds == expected)
    }

    @Test("MultimodalAISupport reports availability accurately")
    func multimodalSupportAvailability() {
        #expect(MultimodalAISupport.available.isAvailable)
        #expect(!MultimodalAISupport.unavailable(reason: "Not supported").isAvailable)
    }

    @Test("GroupBuilder returns empty array for empty input")
    func emptyPhotosReturnsNoGroups() {
        let groups = GroupBuilder.build(photos: [], threshold: 0.45, window: 1_800)
        #expect(groups.isEmpty)
    }
}
