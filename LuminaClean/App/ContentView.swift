import SwiftUI

// Shared adaptive palette for the redesign.
enum AppTheme {
    static let accent = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(red: 168/255, green: 230/255, blue: 181/255, alpha: 1) : UIColor(red: 36/255, green: 79/255, blue: 53/255, alpha: 1)
    })
    static let background = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(red: 16/255, green: 21/255, blue: 18/255, alpha: 1) : UIColor(red: 245/255, green: 247/255, blue: 244/255, alpha: 1)
    })
    static let surface = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(red: 28/255, green: 38/255, blue: 32/255, alpha: 1) : .white
    })
    static let buttonText = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(red: 21/255, green: 60/255, blue: 36/255, alpha: 1) : .white
    })
    static let cardRadius: CGFloat = 20
    static let padding: CGFloat = 20
}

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
            .navigationTitle("LuminaClean")
        }
        .tint(AppTheme.accent)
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

    @State private var showSettings = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("Keep the memories.\nLose the clutter.")
                    .font(.largeTitle.bold())
                    .foregroundStyle(AppTheme.accent)
                Text("Find similar photos and keep your best moments.")
                    .foregroundStyle(.secondary)
                Image(systemName: "photo.stack")
                    .font(.system(size: 88, weight: .light))
                    .foregroundStyle(AppTheme.accent)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 28)
                    .accessibilityHidden(true)
                Button {
                    vm.startScan()
                } label: {
                    Label("Scan Photo Library", systemImage: "viewfinder")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(18)
                        .foregroundStyle(AppTheme.buttonText)
                        .background(AppTheme.accent, in: RoundedRectangle(cornerRadius: 16))
                }
                Label("Private, on-device processing", systemImage: "lock.shield")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                Text("Scan preferences").font(.headline)
                VStack(alignment: .leading, spacing: 16) {
                    AIModeControls()
                    Divider()
                    Button {
                        showSettings = true
                    } label: {
                        HStack {
                            Label("Advanced scan settings", systemImage: "slider.horizontal.3")
                            Spacer()
                            Image(systemName: "chevron.right")
                        }
                    }
                }
                .padding(AppTheme.padding)
                .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: AppTheme.cardRadius))
            }
            .padding(AppTheme.padding)
        }
        .background(AppTheme.background.ignoresSafeArea())
        .sheet(isPresented: $showSettings) {
            NavigationStack {
                Form { SettingsControls(showScreenshotToggle: true) }
                    .navigationTitle("Scan preferences")
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showSettings = false }
                        }
                    }
            }
            .tint(AppTheme.accent)
        }
    }
}

struct AIModeControls: View {
    @Environment(ScanViewModel.self) private var vm

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(
                "Intelligent photo review",
                isOn: Binding(
                    get: { vm.isMultimodalActive },
                    set: { vm.preferMultimodalAI = $0 }
                )
            )
            .disabled(!vm.multimodalSupport.isAvailable)

            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.caption)
                    .foregroundStyle(vm.isMultimodalActive ? AppTheme.accent : Color.secondary)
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
                Text("Match tolerance")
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
                Label("Protect favorites", systemImage: "heart.fill")
            }
            .tint(AppTheme.accent)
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scanStarted = Date()

    private var preparing: Bool { vm.totalCount == 0 }
    private var finishing: Bool { !preparing && vm.scannedCount >= vm.totalCount }
    private var stageTitle: String {
        preparing ? "Preparing your photo library" : finishing ? "Finishing photo analysis" : "Analyzing your photos"
    }
    private var messages: [String] {
        if preparing { return ["Getting your library ready…", "Preparing private, on-device processing…"] }
        if finishing { return ["Wrapping up the scan…"] }
        return ["Examining visual details…", "Checking photos for similarity…", "Processing photos privately…"]
    }

    @Environment(\.colorScheme) private var colorScheme

    private var glow: Color {
        colorScheme == .dark ? Color(red: 0.40, green: 0.95, blue: 0.64) : Color(red: 0.24, green: 0.69, blue: 0.43)
    }

    private var ringGradient: AngularGradient {
        AngularGradient(colors: [glow, AppTheme.accent, glow, AppTheme.accent], center: .center)
    }

    var body: some View {
        VStack(spacing: 28) {
            Spacer()

            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { context in
                let elapsed = max(0, context.date.timeIntervalSince(scanStarted))
                let angle = reduceMotion ? 0 : elapsed * 90
                let breath = reduceMotion ? 0.0 : (1 + cos(elapsed * .pi)) / 2
                ZStack {
                    Circle()
                        .fill(RadialGradient(colors: [glow.opacity(0.48 + breath * 0.16), glow.opacity(0.24), .clear], center: .center, startRadius: 65, endRadius: 126))
                        .frame(width: 252, height: 252)
                    Circle()
                        .fill(RadialGradient(colors: [AppTheme.surface, glow.opacity(0.28), glow.opacity(0.62)], center: .init(x: 0.36, y: 0.30), startRadius: 8, endRadius: 118))
                        .frame(width: 176, height: 176)
                    Circle()
                        .stroke(glow.opacity(0.45), lineWidth: 2)
                        .frame(width: 190, height: 190)
                        .blur(radius: 3)
                    Circle()
                        .stroke(glow.opacity(0.23), lineWidth: 8)
                        .frame(width: 176, height: 176)
                    Circle()
                        .trim(from: 0, to: preparing ? 0.25 : min(1, max(vm.progress, 0)))
                        .stroke(ringGradient, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                        .frame(width: 176, height: 176)
                        .rotationEffect(.degrees(preparing ? angle - 90 : -90))
                        .shadow(color: glow.opacity(0.85), radius: 7)
                    if !reduceMotion {
                        ForEach(0..<3) { index in
                            let trailAngle = angle - Double(index) * 9
                            Circle()
                                .fill(glow.opacity(1 - Double(index) * 0.28))
                                .frame(width: CGFloat(8 - index * 2), height: CGFloat(8 - index * 2))
                                .shadow(color: glow, radius: 5)
                                .offset(y: -105)
                                .rotationEffect(.degrees(trailAngle))
                        }
                        Circle()
                            .fill(AppTheme.accent)
                            .frame(width: 4, height: 4)
                            .shadow(color: glow, radius: 5)
                            .offset(y: -113)
                            .rotationEffect(.degrees(-angle * 0.65 + 140))
                    }
                    VStack(spacing: 6) {
                        if preparing {
                            Image(systemName: "photo.stack")
                                .font(.system(size: 32, weight: .medium))
                                .foregroundStyle(AppTheme.accent)
                        } else {
                            Text("\(Int((vm.progress * 100).rounded()))%")
                                .font(.system(size: 38, weight: .bold, design: .rounded))
                                .monospacedDigit()
                        }
                        Text(preparing ? "Preparing" : "ON-DEVICE AI")
                            .font(.caption2.weight(.semibold))
                            .tracking(0.8)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 220, height: 220)

            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(stageTitle)
            .accessibilityValue(preparing ? "Preparing" : "\(Int((vm.progress * 100).rounded())) percent")

            VStack(spacing: 8) {
                Text(stageTitle)
                    .font(.title3.weight(.semibold))
                    .multilineTextAlignment(.center)
                TimelineView(.periodic(from: scanStarted, by: 3)) { context in
                    let elapsed = max(0, context.date.timeIntervalSince(scanStarted))
                    let index = reduceMotion ? 0 : Int(elapsed / 3) % messages.count
                    let message = messages[index]
                    ZStack {
                        ForEach(messages, id: \.self) { candidate in
                            Text(candidate)
                                .opacity(candidate == message ? 1 : 0)
                                .accessibilityHidden(candidate != message)
                        }
                    }
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: message)
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 24)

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
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppTheme.background.ignoresSafeArea())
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
