import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var vm: ScanViewModel
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            Group {
                switch vm.phase {
                case .idle: IdleView()
                case .needsPermission: PermissionView()
                case .scanning: ScanningView()
                case .results: ResultsView()
                }
            }
            .navigationTitle("Similar Photos")
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                vm.refreshCapabilitiesOnForeground()
            }
        }
        .alert(
            "Something went wrong",
            isPresented: Binding(
                get: { vm.errorMessage != nil },
                set: { if !$0 { vm.errorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(vm.errorMessage ?? "")
        }
    }
}

// MARK: - Idle

struct IdleView: View {
    @EnvironmentObject private var vm: ScanViewModel

    var body: some View {
        Form {
            Section {
                VStack(spacing: 12) {
                    Image(systemName: "photo.stack")
                        .font(.system(size: 56))
                        .foregroundStyle(.tint)
                    Text("Finds near-duplicate photos, suggests the best one to keep using on-device Apple AI, and lets you review before anything is deleted.")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }

            Section("On-Device AI") {
                AIModeControls()
            }

            Section("Matching") {
                SettingsControls(showScreenshotToggle: true)
            }

            Section {
                Button {
                    vm.startScan()
                } label: {
                    Text("Scan Library")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }
}

struct AIModeControls: View {
    @EnvironmentObject private var vm: ScanViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(
                "Multimodal AI (Apple Intelligence)",
                isOn: Binding(
                    get: { vm.isMultimodalActive },
                    set: { vm.preferMultimodalAI = $0 }
                )
            )
            .disabled(!vm.multimodalSupport.isAvailable)

            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.caption)
                    .foregroundStyle(vm.isMultimodalActive ? .purple : .secondary)
                Text(statusDescription)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var statusDescription: String {
        switch vm.multimodalSupport {
        case .available:
            if vm.preferMultimodalAI {
                return "On-device Apple Intelligence inspects grouped photos to filter false matches, check eyes/expressions, and explain why the best shot won."
            } else {
                return "Multimodal review turned off — using fast on-device Vision Aesthetics + Face AI."
            }
        case .unavailable(let reason):
            return reason
        }
    }
}

struct SettingsControls: View {
    @EnvironmentObject private var vm: ScanViewModel
    let showScreenshotToggle: Bool

    var body: some View {
        Picker("Photos taken within", selection: $vm.timeWindow) {
            ForEach(TimeWindow.allCases) { window in
                Text(window.rawValue).tag(window)
            }
        }

        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Match strictness")
                Spacer()
                Text(String(format: "%.2f", vm.threshold))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            Slider(value: $vm.threshold, in: 0.1...1.0, step: 0.05)
            Text("Lower = only near-identical shots. Higher = looser matches. Tune this on your own library.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }

        if showScreenshotToggle {
            Toggle("Include screenshots", isOn: $vm.includeScreenshots)
        }

        VStack(alignment: .leading, spacing: 4) {
            Toggle(isOn: $vm.skipFavorites) {
                Label("Skip favorites", systemImage: "heart.fill")
            }
            .tint(.pink)
            Text(favoritesCaption)
                .font(.caption)
                .foregroundStyle(vm.needsRescanForFavorites ? .orange : .secondary)
        }
    }

    private var favoritesCaption: String {
        if vm.needsRescanForFavorites {
            return "Favorites were skipped in the last scan. Tap Rescan to include them."
        } else if vm.skipFavorites {
            if vm.favoritesExcludedCount > 0 {
                return "\(vm.favoritesExcludedCount) favorite photos are protected and won't be compared or deleted."
            }
            return "Photos you've hearted in the Photos app are never compared or deleted."
        } else {
            return "Favorites are compared too, but are never pre-marked for deletion."
        }
    }
}

// MARK: - Scanning

struct ScanningView: View {
    @EnvironmentObject private var vm: ScanViewModel

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            if vm.totalCount == 0 {
                ProgressView()
                Text("Preparing photo library…")
                    .foregroundStyle(.secondary)
            } else {
                ProgressView(value: vm.progress)
                    .progressViewStyle(.linear)
                    .padding(.horizontal, 40)
                VStack(spacing: 6) {
                    Text("Analyzing \(vm.scannedCount) of \(vm.totalCount)")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                    if vm.skippedCount > 0 {
                        Text("\(vm.skippedCount) skipped")
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(.tertiary)
                    }
                }
            }
            Button("Cancel", role: .cancel) {
                vm.cancelScan()
            }
            Spacer()
        }
    }
}

// MARK: - Permission

struct PermissionView: View {
    @EnvironmentObject private var vm: ScanViewModel

    var body: some View {
        ContentUnavailableView {
            Label("Photos Access Needed", systemImage: "lock.shield")
        } description: {
            Text("Allow access to your photo library in Settings so the app can find and delete similar photos.")
        } actions: {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .buttonStyle(.borderedProminent)
            Button("Try Again") {
                vm.startScan()
            }
            .buttonStyle(.bordered)
        }
    }
}
