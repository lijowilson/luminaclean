import SwiftUI

struct ResultsView: View {
    @Environment(ScanViewModel.self) private var vm
    @State private var showSettings = false
    @State private var confirmDelete = false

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
        .navigationDestination(for: UUID.self) { id in
            GroupDetailView(groupID: id)
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Rescan") { vm.startScan() }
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
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if vm.markedCount > 0 {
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
        .confirmationDialog(
            "Delete \(vm.markedCount) photos?",
            isPresented: $confirmDelete,
            titleVisibility: .visible
        ) {
            Button("Delete \(vm.markedCount) Photos", role: .destructive) {
                Task { await vm.deleteMarked() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("They move to Recently Deleted and can be recovered for 30 days.")
        }
    }

    private var emptyResults: some View {
        ScrollView {
            VStack(spacing: 20) {
                Image(systemName: vm.analyzedCount == 0 && vm.skippedCount > 0 ? "exclamationmark.circle" : "checkmark.circle.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(AppTheme.accent)
                    .accessibilityHidden(true)
                Text("No similar photos found")
                    .font(.title.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(emptyDescription)
                    .foregroundStyle(.secondary)
                scanSummary
                Button("Adjust scan settings") { showSettings = true }
                    .buttonStyle(.borderedProminent)
                Button("Scan again") { vm.startScan() }
                    .buttonStyle(.bordered)
            }
            .multilineTextAlignment(.center)
            .padding(AppTheme.padding)
            .frame(maxWidth: .infinity)
        }
    }

    private var scanSummary: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Scan complete", systemImage: "checkmark.circle")
                .font(.headline)
                .foregroundStyle(AppTheme.accent)
            Text("\(vm.analyzedCount) analyzed · \(vm.skippedCount) skipped")
                .font(.subheadline)
                .monospacedDigit()
            Text("\(vm.groups.count) groups · \(vm.markedCount) marked")
                .font(.subheadline)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AppTheme.padding)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: AppTheme.cardRadius))
    }

    private var emptyDescription: String {
        if vm.analyzedCount == 0 && vm.skippedCount > 0 {
            return "All \(vm.skippedCount) photos were skipped (likely stored only in iCloud or unreadable on this device)."
        } else if vm.aiFilteredCount > 0 {
            return "Analyzed \(vm.analyzedCount) photos. Apple Intelligence filtered out \(vm.aiFilteredCount) false-positive group(s)."
        } else if vm.skippedCount > 0 {
            return "Analyzed \(vm.analyzedCount) photos (\(vm.skippedCount) skipped). Try a higher strictness value or a longer time window in the settings."
        } else {
            return "Analyzed \(vm.analyzedCount) photos. Try a higher strictness value or a longer time window in the settings."
        }
    }

    private var groupList: some View {
        List {
            Section { scanSummary.listRowInsets(EdgeInsets()).listRowBackground(Color.clear) }
            if vm.isRunningMultimodalAI {
                Section {
                    HStack(spacing: 10) {
                        ProgressView()
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Apple Intelligence verifying \(vm.aiReviewedCount) of \(vm.aiTotalGroups)")
                                .font(.subheadline.weight(.medium))
                                .monospacedDigit()
                            Text("Checking duplicates & picking sharpest shots…")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Pause") {
                            vm.cancelMultimodalReview()
                        }
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.bordered)
                    }
                }
            }

            Section {
                ForEach(vm.groups) { group in
                    NavigationLink(value: group.id) {
                        GroupRow(group: group)
                    }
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
            } footer: {
                if vm.skippedCount > 0 {
                    Text("\(vm.skippedCount) photos were skipped because they couldn't be read locally on this device.")
                }
            }
        }
        .scrollContentBackground(.hidden)
    }

    private var deleteBar: some View {
        Button(role: .destructive) {
            confirmDelete = true
        } label: {
            Label("Delete \(vm.markedCount) marked photos", systemImage: "trash")
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
        }
        .disabled(vm.isDeleting)
        .buttonStyle(.borderedProminent)
        .tint(AppTheme.destructive)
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
            HStack(spacing: 6) {
                ForEach(group.items.prefix(4)) { item in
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
                            }
                        }
                }
                if group.items.count > 4 {
                    Text("+\(group.items.count - 4)")
                        .font(.callout.bold())
                        .foregroundStyle(.secondary)
                        .padding(.leading, 4)
                }
            }

            HStack(spacing: 6) {
                Text("\(group.items.count) photos · \(vm.markedCount(in: group)) to delete")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Spacer()
                Label(
                    group.scoringMethod == .multimodalAI ? "AI Verified" : "Aesthetics AI",
                    systemImage: "sparkles"
                )
                .font(.caption2.weight(.medium))
                .foregroundStyle(group.scoringMethod == .multimodalAI ? AppTheme.ai : Color.secondary)
            }

            if let reason = group.aiReason, !reason.isEmpty {
                Text(reason)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 4)
    }
}
