import SwiftUI

struct ContentView: View {
    @Environment(ScanViewModel.self) private var vm
    @Environment(\.scenePhase) private var scenePhase

    @State private var showPrivacyPolicy = false

    var body: some View {
        @Bindable var vm = vm

        NavigationStack {
            Group {
                switch vm.phase {
                case .idle: IdleView()
                case .needsPermission: PermissionView()
                case .scanning: ScanningView()
                case .results: ResultsTransitionView()
                }
            }
            .navigationTitle("LuminaClean")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Privacy Policy") { showPrivacyPolicy = true }
                }
            }
        }
        .sheet(isPresented: $showPrivacyPolicy) {
            PrivacyPolicyView()
        }
        .tint(AppTheme.accent)
        .onChange(of: scenePhase) { _, newPhase in
            vm.logVerificationSceneChange(newPhase)
            if newPhase == .active {
                vm.refreshCapabilitiesOnForeground()
                vm.resumeVerificationAfterForegrounding()
            }
        }
        .alert(
            vm.errorMessage != nil ? "Something went wrong" : "Photo deletion",
            isPresented: Binding(
                get: { vm.errorMessage != nil || vm.deletionOutcome != nil },
                set: { shown in
                    if !shown {
                        vm.errorMessage = nil
                        vm.deletionOutcome = nil
                    }
                }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            if let error = vm.errorMessage {
                Text(error)
            } else if let outcome = vm.deletionOutcome {
                switch outcome {
                case .movedToRecentlyDeleted(let count):
                    Text("\(count) photos moved to Recently Deleted.")
                case .cancelled:
                    Text("Deletion cancelled. Your selection was kept.")
                }
            }
        }
    }
}

private struct PrivacyPolicyView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Photos access") {
                    Text("LuminaClean uses your selected or full Photos library access to find similar photos and show them for review. You can change or revoke access at any time in Settings under Privacy & Security → Photos.")
                }
                Section("Processing and storage") {
                    Text("Photo analysis and intelligent review run on your device. LuminaClean does not transmit your photos to its developer or to a third-party analysis service. Scan results and selections are kept in memory for your session.")
                    Text("Scanning uses photos available on your device. When you view a photo preview, Apple Photos may retrieve it from iCloud if it is not stored locally.")
                }
                Section("Deleting photos") {
                    Text("LuminaClean requests deletion only after you confirm your selection. iOS asks for approval before Photos moves the selected photos to Recently Deleted. If you use iCloud Photos, Apple may sync the deletion to your other devices.")
                }
            }
            .navigationTitle("Privacy Policy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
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
                        .background(AppTheme.accent, in: RoundedRectangle(cornerRadius: AppTheme.buttonRadius))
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
                return "On-device Apple Intelligence reviews similar photos to filter false matches and suggest a photo to keep."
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

        MatchStyleSelector(selection: $vm.matchStyle)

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
                .foregroundStyle(vm.needsRescanForFavorites ? AppTheme.warning : Color.secondary)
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

private struct MatchStyleSelector: View {
    @Binding var selection: MatchStyle
    @GestureState private var preview: MatchStyle?
    @Environment(\.layoutDirection) private var layoutDirection

    private var displayed: MatchStyle { preview ?? selection }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Match style").font(.headline)
            Text(displayed.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AppTheme.accent)

            GeometryReader { geometry in
                let inset: CGFloat = 24
                let span = max(1, geometry.size.width - inset * 2)
                let styles = MatchStyle.allCases
                let reversed = layoutDirection == .rightToLeft

                ZStack {
                    Capsule().fill(Color.primary.opacity(0.06))
                    ForEach(styles, id: \.self) { style in
                        let index = reversed ? styles.count - 1 - style.rawValue : style.rawValue
                        Circle()
                            .fill(style == displayed ? AppTheme.accent : Color.secondary.opacity(0.4))
                            .frame(width: style == displayed ? 24 : 8, height: style == displayed ? 24 : 8)
                            .overlay {
                                if style == displayed {
                                    Circle().strokeBorder(.background, lineWidth: 3)
                                        .padding(3)
                                }
                            }
                            .position(x: inset + span * CGFloat(index) / CGFloat(styles.count - 1),
                                      y: geometry.size.height / 2)
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .updating($preview) { value, state, _ in
                            state = style(at: value.location.x, inset: inset, span: span)
                        }
                        .onEnded { value in
                            selection = style(at: value.location.x, inset: inset, span: span)
                        }
                )
            }
            .frame(height: 48)

            Text(displayed.detail)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Match style")
        .accessibilityValue(selection.title)
        .accessibilityHint(selection.detail)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: selection = MatchStyle(rawValue: selection.rawValue + 1) ?? selection
            case .decrement: selection = MatchStyle(rawValue: selection.rawValue - 1) ?? selection
            @unknown default: break
            }
        }
    }

    private func style(at x: CGFloat, inset: CGFloat, span: CGFloat) -> MatchStyle {
        let progress = min(1, max(0, (x - inset) / span))
        let logicalProgress = layoutDirection == .rightToLeft ? 1 - progress : progress
        let index = Int((logicalProgress * CGFloat(MatchStyle.allCases.count - 1)).rounded())
        return MatchStyle(rawValue: index) ?? .balanced
    }
}

// MARK: - Scanning

struct ScanningView: View {
    @Environment(ScanViewModel.self) private var vm
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var scanStarted = Date()
    let completed: Bool
    let onViewResults: (() -> Void)?

    init(completed: Bool = false, onViewResults: (() -> Void)? = nil) {
        self.completed = completed
        self.onViewResults = onViewResults
    }

    private var preparing: Bool { !completed && vm.totalCount == 0 }
    private var finishing: Bool { !preparing && vm.scannedCount >= vm.totalCount }
    private var stageTitle: String {
        if completed { return vm.analyzedCount == 0 && vm.skippedCount > 0 ? "Scan finished with skipped photos" : "Scan complete" }
        if vm.isGrouping { return vm.groupingStatus }
        return preparing ? "Preparing your photo library" : finishing ? "Finishing photo analysis" : "Analyzing your photos"
    }
    private var messages: [String] {
        if completed { return ["Your initial results are ready to review."] }
        if vm.isGrouping { return ["Preparing recommendations on your device…"] }
        if preparing { return ["Getting your library ready…", "Preparing private, on-device processing…"] }
        if finishing { return ["Wrapping up the scan…"] }
        return ["Examining visual details…", "Checking photos for similarity…", "Processing photos privately…"]
    }

    private var animateAura: Bool { !reduceMotion && !completed && scenePhase == .active }

    var body: some View {
        VStack(spacing: 28) {
            Spacer()

            ZStack {
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !animateAura)) { context in
                    ScanAura(
                        elapsed: animateAura ? max(0, context.date.timeIntervalSince(scanStarted)) : 0,
                        progress: completed ? 1 : preparing ? 0 : min(1, max(vm.progress, 0))
                    )
                }
                .accessibilityHidden(true)

                VStack(spacing: 6) {
                    if completed {
                        Image(systemName: vm.analyzedCount == 0 && vm.skippedCount > 0 ? "exclamationmark" : "checkmark")
                            .font(.system(size: 48, weight: .semibold))
                            .foregroundStyle(AppTheme.accent)
                    } else if preparing {
                        Image(systemName: "photo.stack")
                            .font(.system(size: 32, weight: .medium))
                            .foregroundStyle(AppTheme.accent)
                    } else {
                        Text("\(Int((vm.progress * 100).rounded()))%")
                            .font(.system(size: 38, weight: .bold, design: .rounded))
                            .monospacedDigit()
                    }
                    Text(completed ? "READY" : preparing ? "Preparing" : "ON-DEVICE AI")
                        .font(.caption2.weight(.semibold))
                        .tracking(0.8)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 252, height: 244)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(stageTitle)
            .accessibilityValue(completed ? "Initial results ready" : preparing ? "Preparing" : "\(Int((vm.progress * 100).rounded())) percent")

            VStack(spacing: 8) {
                Text(stageTitle)
                    .font(.title3.weight(.semibold))
                    .multilineTextAlignment(.center)
                if reduceMotion || completed {
                    Text(messages[0])
                } else {
                    TimelineView(.periodic(from: scanStarted, by: 3)) { context in
                        let elapsed = max(0, context.date.timeIntervalSince(scanStarted))
                        Text(messages[Int(elapsed / 3) % messages.count])
                            .contentTransition(.identity)
                    }
                }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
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
                            if !vm.isGrouping && !completed, let etaText = formattedETA(vm.estimatedSecondsRemaining) {
                                Text(etaText)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                        }
                    }
                }
                .padding(16)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: AppTheme.buttonRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppTheme.buttonRadius, style: .continuous)
                        .stroke(Color.primary.opacity(0.06), lineWidth: 1)
                )
                .padding(.horizontal, 24)
            }

            Spacer()

            if completed {
                Button("View results") { onViewResults?() }
                    .buttonStyle(.borderedProminent)
                    .padding(.bottom, 16)
            } else {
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

/// The outline and every layer of the aura share the same softly irregular contour.
private struct ScanAura: View {
    let elapsed: TimeInterval
    let progress: Double

    private static let beats: [(start: Double, duration: Double, strength: Double)] = [
        (0.2, 1.5, 0.85), (1.8, 1.2, 0.55), (3.1, 1.5, 1),
        (5, 1.35, 0.72), (6.4, 1.7, 0.95)
    ]

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = min(size.width, size.height) * 0.30
            let pulse = pulseStrength
            let outline = contour(center: center, radius: radius)
            let halo = contour(center: center, radius: radius + 7 + 10 * pulse)
            let ripple = contour(center: center, radius: radius + 9 + 22 * pulse)

            context.drawLayer { layer in
                layer.addFilter(.blur(radius: 8 + 3 * pulse))
                layer.stroke(halo, with: .color(AppTheme.orbGlow.opacity(0.25 + 0.5 * pulse)),
                             lineWidth: 10 + 8 * pulse)
            }
            context.drawLayer { layer in
                layer.addFilter(.blur(radius: 4))
                layer.stroke(ripple, with: .color(AppTheme.orbGlow.opacity(0.48 * pulse)),
                             lineWidth: 5)
            }

            context.fill(outline, with: .radialGradient(
                Gradient(colors: [AppTheme.surface, AppTheme.orbGlow.opacity(0.16)]),
                center: center, startRadius: 0, endRadius: radius
            ))
            context.stroke(outline, with: .color(AppTheme.accent.opacity(0.42)), lineWidth: 1.4)

            if progress > 0 {
                let progressTrack = contour(center: center, radius: radius - 6)
                context.stroke(progressTrack.trimmedPath(from: 0, to: progress),
                               with: .color(AppTheme.accent),
                               style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            }
        }
    }

    private var pulseStrength: Double {
        let cycleTime = elapsed.truncatingRemainder(dividingBy: 8.6)
        return Self.beats.reduce(0.0) { peak, beat in
            let phase = min(1, max(0, (cycleTime - beat.start) / beat.duration))
            let envelope = 0.5 - 0.5 * cos(2 * .pi * phase)
            return max(peak, envelope * beat.strength)
        }
    }

    private func contour(center: CGPoint, radius: CGFloat) -> Path {
        let drift = 0.28 * sin(elapsed * 1.1)
        return Path { path in
            let segments = 96
            for index in 0..<segments {
                let angle = 2 * Double.pi * Double(index) / Double(segments) - Double.pi / 2
                let shape = 4 * cos(2 * angle + 0.5)
                    + 6 * sin(3 * angle + 0.7 + drift)
                    + 4 * cos(5 * angle - 0.6 - drift)
                let distance = radius + shape
                let point = CGPoint(x: center.x + distance * cos(angle),
                                    y: center.y + distance * sin(angle))
                if index == 0 {
                    path.move(to: point)
                } else {
                    path.addLine(to: point)
                }
            }
            path.closeSubpath()
        }
    }
}

// MARK: - Completion presentation

/// Initial grouping is complete before this view appears. The short presentation
/// is UI-only; Reduce Motion users see results immediately.
private struct ResultsTransitionView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showResults = false

    var body: some View {
        Group {
            if reduceMotion || showResults {
                ResultsView()
                    .transition(.opacity)
            } else {
                ScanningView(completed: true, onViewResults: reveal)
                    .transition(.opacity)
            }
        }
        .task(id: reduceMotion) {
            if reduceMotion {
                showResults = true
                return
            }
            guard !showResults else { return }
            do {
                try await Task.sleep(for: AppTheme.completionDuration)
                guard !Task.isCancelled else { return }
                reveal()
            } catch { /* View disappeared; no delayed navigation. */ }
        }
    }

    private func reveal() {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
            showResults = true
        }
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
