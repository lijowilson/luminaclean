import SwiftUI

struct ContentView: View {
    @Environment(ScanViewModel.self) private var vm
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var vm = vm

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
    @Environment(ScanViewModel.self) private var vm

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
    @Environment(ScanViewModel.self) private var vm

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
    @Environment(ScanViewModel.self) private var vm
    let showScreenshotToggle: Bool

    var body: some View {
        @Bindable var vm = vm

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
    @Environment(ScanViewModel.self) private var vm

    private var ringGradient: AngularGradient {
        AngularGradient(
            gradient: Gradient(colors: [.blue, .cyan, .purple, .blue]),
            center: .center
        )
    }

    var body: some View {
        VStack(spacing: 28) {
            Spacer()

            ZStack {
                Circle()
                    .stroke(Color.secondary.opacity(0.14), lineWidth: 12)

                if vm.totalCount == 0 {
                    Circle()
                        .trim(from: 0, to: 0.25)
                        .stroke(ringGradient, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .phaseAnimator([false, true]) { content, phase in
                            content.rotationEffect(.degrees(phase ? 360 : 0))
                        } animation: { _ in
                            .linear(duration: 1.1).repeatForever(autoreverses: false)
                        }

                    VStack(spacing: 6) {
                        Image(systemName: "photo.stack")
                            .font(.system(size: 32, weight: .medium))
                            .foregroundStyle(.tint)
                            .symbolEffect(.pulse)
                        Text("Preparing")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Circle()
                        .trim(from: 0, to: max(vm.progress, 0.01))
                        .stroke(ringGradient, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.easeOut(duration: 0.2), value: vm.progress)

                    VStack(spacing: 4) {
                        Text("\(Int((vm.progress * 100).rounded()))%")
                            .font(.system(size: 38, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                        Text("ON-DEVICE AI")
                            .font(.caption2.weight(.semibold))
                            .tracking(0.8)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(width: 176, height: 176)

            VStack(spacing: 6) {
                Text(vm.totalCount == 0 ? "Preparing your photo library" : "Analyzing your photos")
                    .font(.title3.weight(.semibold))
                Text("Comparing visual similarity privately on your iPhone.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }

            if vm.totalCount > 0 {
                VStack(spacing: 12) {
                    HStack {
                        statColumn(
                            title: "Scanned",
                            value: "\(vm.scannedCount.formatted()) / \(vm.totalCount.formatted())"
                        )
                        Spacer()
                        statColumn(
                            title: "Analyzed",
                            value: vm.analyzedCount.formatted(),
                            alignment: .trailing
                        )
                    }

                    if vm.skippedCount > 0 || vm.photosPerSecond >= 1 || vm.estimatedSecondsRemaining != nil {
                        Divider()
                        HStack {
                            if vm.skippedCount > 0 {
                                Label("\(vm.skippedCount.formatted()) skipped", systemImage: "icloud.slash")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            } else if vm.photosPerSecond >= 1 {
                                Label("~\(Int(vm.photosPerSecond.rounded())) photos/s", systemImage: "bolt.fill")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                            Spacer()
                            if let etaText = formattedETA(vm.estimatedSecondsRemaining) {
                                Text(etaText)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                        }
                    }
                }
                .padding(16)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Color.primary.opacity(0.06), lineWidth: 1)
                )
                .padding(.horizontal, 24)
            }

            Spacer()

            Button(role: .cancel) {
                vm.cancelScan()
            } label: {
                Text("Cancel Scan")
                    .font(.subheadline.weight(.semibold))
                    .frame(minWidth: 140)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .padding(.bottom, 16)
        }
    }

    private func statColumn(title: String, value: String, alignment: HorizontalAlignment = .leading) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
        }
    }

    private func formattedETA(_ seconds: TimeInterval?) -> String? {
        guard let seconds, seconds > 0 else { return nil }
        let rounded = Int(seconds.rounded())
        if rounded < 60 {
            return "~\(max(rounded, 1))s left"
        }
        let mins = rounded / 60
        let secs = rounded % 60
        if mins < 60 {
            return secs > 0 ? "~\(mins)m \(secs)s left" : "~\(mins)m left"
        }
        let hours = mins / 60
        let remMins = mins % 60
        return "~\(hours)h \(remMins)m left"
    }
}

// MARK: - Permission

struct PermissionView: View {
    @Environment(ScanViewModel.self) private var vm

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
