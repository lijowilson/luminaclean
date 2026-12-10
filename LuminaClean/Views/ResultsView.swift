import SwiftUI

struct ResultsView: View {
    @Environment(ScanViewModel.self) private var vm
    @State private var showSettings = false
    @State private var confirmDelete = false
    @State private var markedOnly = false
    @State private var showReview = false
    @State private var reviewedIDs: Set<String> = []

    var body: some View {
        Group {
            if vm.isGrouping && vm.groups.isEmpty {
                ProgressView(vm.groupingStatus)
            } else if vm.groups.isEmpty {
                emptyResults
            } else {
                groupList
            }
        }
        .background(AppTheme.background.ignoresSafeArea())
        .navigationTitle("Scan results")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: UUID.self) { id in
            GroupDetailView(groupID: id)
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Rescan") { vm.startScan() }.disabled(vm.isDeleting)
            }
            ToolbarItem(placement: .topBarTrailing) {
                HStack(spacing: 12) {
                    if vm.isGrouping && !vm.groups.isEmpty {
                        ProgressView()
                    }
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                    .accessibilityLabel("Matching settings")
                    .disabled(vm.isDeleting)
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if !vm.groups.isEmpty {
                deleteBar
            }
        }
        .sheet(isPresented: $showSettings) {
            NavigationStack {
                Form {
                    Section("On-Device AI") {
                        AIModeControls()
                    }
                    Section {
                        SettingsControls(showScreenshotToggle: false)
                    } header: {
                        Text("Matching")
                    } footer: {
                        Text("Changes regroup instantly. Your manual keep/delete choices reset when matching changes.")
                    }
                }
                .navigationTitle("Settings")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { showSettings = false }
                    }
                }
            }
            .environment(vm)
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showReview, onDismiss: handleReviewDismissal) {
            NavigationStack {
                List {
                    Section {
                        Text("Review the photos marked for deletion. Nothing is deleted until you confirm.")
                            .foregroundStyle(.secondary)
                        ForEach(vm.groups.filter { vm.markedCount(in: $0) > 0 }) { group in
                            ForEach(group.items.filter { vm.markedForDeletion.contains($0.id) }) { item in
                                HStack {
                                    AssetThumbnail(asset: item.asset, side: 64)
                                        .accessibilityHidden(true)
                                    Text(item.asset.creationDate?.formatted(date: .abbreviated, time: .shortened) ?? "Photo")
                                        .font(.subheadline)
                                    Spacer()
                                    Button("Keep") { vm.toggleMark(item, in: group) }
                                        .buttonStyle(.bordered)
                                        .accessibilityHint("Remove this photo from deletion review")
                                }
                            }
                        }
                    }
                    Section {
                        Button("Confirm selection (\(vm.markedCount))", role: .destructive) {
                            reviewedIDs = vm.markedForDeletion
                            showReview = false
                        }
                        .disabled(vm.markedCount == 0 || vm.isDeleting || vm.isGrouping || vm.isRunningMultimodalAI)
                    }
                }
                .navigationTitle("Review marked photos")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { reviewedIDs = []; showReview = false }
                    }
                }
            }
        }
        .confirmationDialog(
            "\(reviewedIDs.count) photos marked",
            isPresented: $confirmDelete,
            titleVisibility: .visible
        ) {
            Button("Continue to Photos") {
                let ids = reviewedIDs
                reviewedIDs = []
                Task { await vm.deleteMarked(expectedIDs: ids) }
            }
            Button("Cancel", role: .cancel) { reviewedIDs = [] }
        } message: {
            Text("Apple Photos will ask you to confirm deletion of \(reviewedIDs.count) photos.")
        }
    }

    private func handleReviewDismissal() {
        guard !reviewedIDs.isEmpty else { return }
        if vm.canConfirmSelection(reviewedIDs, current: vm.markedForDeletion) {
            confirmDelete = true
        } else {
            reviewedIDs = []
        }
    }

    private var emptyResults: some View {
        ScrollView {
            VStack(spacing: 16) {
                Image(systemName: vm.analyzedCount == 0 && vm.skippedCount > 0 ? "exclamationmark.circle" : vm.totalCount == 0 ? "photo.stack" : "checkmark.circle.fill")
                    .font(.system(size: 58))
                    .foregroundStyle(vm.analyzedCount == 0 && vm.skippedCount > 0 ? AppTheme.warning : AppTheme.accent)
                    .accessibilityHidden(true)
                Text(Self.emptyTitle(analyzed: vm.analyzedCount, skipped: vm.skippedCount, total: vm.totalCount))
                    .font(.title.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(emptyDescription)
                    .foregroundStyle(.secondary)
                scanSummary
                Label("No photos are currently marked for deletion", systemImage: "lock.shield")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button {
                    showSettings = true
                } label: {
                    Text("Adjust scan settings")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(14)
                        .foregroundStyle(AppTheme.buttonText)
                        .background(AppTheme.accent, in: RoundedRectangle(cornerRadius: AppTheme.buttonRadius))
                }
                Button("Scan again") { vm.startScan() }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
            }
            .multilineTextAlignment(.center)
            .padding(AppTheme.padding)
            .frame(maxWidth: .infinity)
        }
    }

    static func emptyTitle(analyzed: Int, skipped: Int, total: Int) -> String {
        if analyzed == 0 && skipped > 0 { return "Photos could not be analyzed" }
        if total == 0 { return "No eligible photos to scan" }
        if skipped > 0 { return "No matches in analyzed photos" }
        return "No similar photos found"
    }

    private var scanSummary: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(vm.isGrouping ? "Updating results" : "Scan summary", systemImage: vm.isGrouping ? "arrow.trianglehead.clockwise" : "checkmark.circle")
                .font(.headline)
                .foregroundStyle(AppTheme.accent)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 12) {
                metric("Similar groups", vm.groups.count)
                metric("Marked for review", vm.markedCount)
                metric("Analyzed", vm.analyzedCount)
                metric("Skipped", vm.skippedCount)
            }
            if vm.favoritesExcludedCount > 0 {
                Label("\(vm.favoritesExcludedCount) favorites protected", systemImage: "heart.fill")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AppTheme.padding)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: AppTheme.cardRadius))
    }

    private func metric(_ title: String, _ count: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(count.formatted())
                .font(.title2.bold())
                .monospacedDigit()
                .foregroundStyle(AppTheme.accent)
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(count.formatted())
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var emptyDescription: String {
        if vm.analyzedCount == 0 && vm.skippedCount > 0 {
            return "All \(vm.skippedCount) eligible photos were skipped. They may be in iCloud or unreadable locally. Try again when they are available."
        } else if vm.totalCount == 0 {
            return "No photos matched your current scan preferences or available library access. Adjust settings or check Photos permissions."
        } else if vm.aiFilteredCount > 0 {
            return "Apple Intelligence removed \(vm.aiFilteredCount) false-positive groups from the analyzed photos."
        } else if vm.skippedCount > 0 {
            return "No similar photos were found among the \(vm.analyzedCount) analyzed. \(vm.skippedCount) skipped photos were not checked."
        } else {
            return "No similar photos were found with your current scan preferences."
        }
    }

    private var groupList: some View {
        let visibleGroups = vm.groups.filter { !markedOnly || vm.markedCount(in: $0) > 0 }
        let verifiedGroups = visibleGroups.filter(\.isAIVerified)
        let otherGroups = visibleGroups.filter { !$0.isAIVerified }

        return List {
            Section { scanSummary.listRowInsets(EdgeInsets()).listRowBackground(Color.clear) }
            if vm.isRunningMultimodalAI || vm.canResumeMultimodalReview {
                Section { aiVerificationStatus }
            }

            Section {
                HStack {
                    Button("Select all recommended") { vm.selectAllRecommended() }
                    Spacer()
                    Button("Clear all") { vm.clearAllMarks() }
                        .disabled(vm.markedCount == 0)
                }
                .font(.subheadline)
                .buttonStyle(.borderless)
                .disabled(vm.isDeleting || vm.isGrouping || vm.isRunningMultimodalAI)
                Picker("Show groups", selection: $markedOnly) {
                    Text("All groups").tag(false)
                    Text("Marked groups").tag(true)
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                if markedOnly && vm.markedCount == 0 {
                    Text("No groups with marked photos")
                        .foregroundStyle(.secondary)
                }
            } header: {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(vm.groups.count) groups · \(vm.markedCount) marked for deletion")
                    if vm.aiFilteredCount > 0 {
                        Text("Apple Intelligence removed \(vm.aiFilteredCount) false-positive group(s)")
                            .font(.caption2)
                            .foregroundStyle(AppTheme.ai)
                    }
                }
                .textCase(nil)
            }

            if !verifiedGroups.isEmpty {
                Section {
                    groupRows(verifiedGroups)
                } header: {
                    Label("Apple Intelligence verified (\(verifiedGroups.count))", systemImage: "sparkles")
                        .foregroundStyle(AppTheme.ai)
                        .textCase(nil)
                        .accessibilityAddTraits(.isHeader)
                }
            }
            if !otherGroups.isEmpty {
                Section {
                    groupRows(otherGroups)
                } header: {
                    Text(verifiedGroups.isEmpty ? "Similar groups" : "Other similar groups")
                        .textCase(nil)
                        .accessibilityAddTraits(.isHeader)
                }
            }
            if vm.skippedCount > 0 {
                Text("\(vm.skippedCount) photos were skipped because they couldn't be read locally on this device.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .listRowBackground(Color.clear)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
    }

    private func groupRows(_ groups: [SimilarGroup]) -> some View {
        ForEach(groups) { group in
            NavigationLink(value: group.id) {
                GroupRow(group: group)
            }
            .listRowBackground(AppTheme.surface)
        }
    }

    private var aiVerificationStatus: some View {
        VStack(alignment: .leading, spacing: 8) {
            if vm.isRunningMultimodalAI {
                ProgressView(value: Double(vm.aiReviewedCount), total: Double(max(vm.aiTotalGroups, 1))) {
                    Text("Apple Intelligence verifying \(vm.aiReviewedCount) of \(vm.aiTotalGroups)")
                }
            } else {
                Text("Verification paused at \(vm.aiReviewedCount) of \(vm.aiTotalGroups)")
            }
            if let status = vm.backgroundReviewStatus {
                Text(status)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if vm.isRunningMultimodalAI {
                if #available(iOS 26.0, *), !vm.isBackgroundReviewRequested {
                    Button("Continue in background") { vm.requestBackgroundMultimodalReview() }
                        .buttonStyle(.bordered)
                }
                Button("Pause") { vm.cancelMultimodalReview() }
                    .buttonStyle(.bordered)
            } else {
                Button("Resume verification") { vm.resumeMultimodalReview() }
                    .buttonStyle(.bordered)
            }
        }
        .font(.subheadline)
        .monospacedDigit()
    }

    private var deleteBar: some View {
        VStack(spacing: 8) {
            if vm.isDeleting {
                ProgressView("Deleting photos…")
                    .accessibilityLabel("Deletion in progress")
            }
            Button(role: .destructive) {
                reviewedIDs = vm.markedForDeletion
                confirmDelete = true
            } label: {
                Label("Delete \(vm.markedCount) marked photos", systemImage: "trash")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(14)
                    .foregroundStyle(AppTheme.buttonText)
                    .background(AppTheme.destructive, in: RoundedRectangle(cornerRadius: AppTheme.buttonRadius))
            }
            .buttonStyle(.plain)
            Button("Review selected photos") {
                reviewedIDs = []
                showReview = true
            }
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity)
        }
        .disabled(vm.markedCount == 0 || vm.isDeleting || vm.isGrouping || vm.isRunningMultimodalAI)
        .opacity(vm.markedCount == 0 || vm.isGrouping || vm.isRunningMultimodalAI ? 0.5 : 1)
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
    }
}

struct GroupRow: View {
    @Environment(ScanViewModel.self) private var vm
    let group: SimilarGroup

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(group.items.count) similar photos")
                .font(.headline)
                .foregroundStyle(.primary)
            HStack(spacing: 6) {
                ForEach(group.items.sorted { a, b in
                    if a.id == group.bestID { return b.id != group.bestID }
                    if b.id == group.bestID { return false }
                    return a.id < b.id
                }.prefix(3)) { item in
                    AssetThumbnail(asset: item.asset, side: 64)
                        .overlay {
                            RoundedRectangle(cornerRadius: AppTheme.thumbnailRadius)
                                .stroke(item.id == group.bestID ? AppTheme.accent : Color.clear, lineWidth: 2.5)
                        }
                        .overlay(alignment: .topTrailing) {
                            if vm.markedForDeletion.contains(item.id) {
                                Image(systemName: "trash.circle.fill")
                                    .foregroundStyle(AppTheme.badgeText, AppTheme.destructive)
                                    .padding(2)
                            } else if item.id == group.bestID {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(AppTheme.buttonText, AppTheme.accent)
                                    .padding(2)
                            }
                        }
                }
                if group.items.count > 3 {
                    Text("+\(group.items.count - 3)")
                        .font(.callout.bold())
                        .foregroundStyle(.secondary)
                        .padding(.leading, 4)
                }
            }

            HStack {
                let aiSuggestedKeeper = group.aiRecommendedKeeperID == group.bestID && group.isAIVerified
                Label(aiSuggestedKeeper ? "AI suggested keep" : "Suggested keep",
                      systemImage: aiSuggestedKeeper ? "sparkles" : "checkmark.circle")
                    .foregroundStyle(aiSuggestedKeeper ? AppTheme.ai : AppTheme.accent)
                Spacer()
                Text("\(vm.markedCount(in: group)) marked")
                    .foregroundStyle(.secondary)
            }
            .font(.footnote)
            if group.isAIVerified {
                Label("AI verified", systemImage: "sparkles")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.ai)
            }
        }
        .padding(.vertical, 4)
    }
}
