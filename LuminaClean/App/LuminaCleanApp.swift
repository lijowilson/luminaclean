import SwiftUI
import UIKit

@main
struct LuminaCleanApp: App {
    @State private var viewModel = ScanViewModel()

    init() {
        let device = UIDevice.current
        let bundleID = Bundle.main.bundleIdentifier ?? "unknown"
        AppLog.lifecycle.notice("App launched bundle=\(bundleID, privacy: .public) iOS=\(device.systemVersion, privacy: .public) model=\(device.model, privacy: .public)")
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(viewModel)
                #if DEBUG && targetEnvironment(simulator)
                .task {
                    let args = ProcessInfo.processInfo.arguments
                    if let index = args.firstIndex(of: "--visual-fixture"), args.indices.contains(index + 1) {
                        viewModel.configureVisualFixture(args[index + 1])
                    }
                }
                #endif
        }
    }
}
