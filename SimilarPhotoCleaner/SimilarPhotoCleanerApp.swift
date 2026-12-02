import SwiftUI
import UIKit

@main
struct SimilarPhotoCleanerApp: App {
    @StateObject private var viewModel = ScanViewModel()

    init() {
        let device = UIDevice.current
        let bundleID = Bundle.main.bundleIdentifier ?? "unknown"
        AppLog.lifecycle.notice("App launched bundle=\(bundleID, privacy: .public) iOS=\(device.systemVersion, privacy: .public) model=\(device.model, privacy: .public)")
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(viewModel)
        }
    }
}
