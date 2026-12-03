import SwiftUI

struct GroupDetailView: View {
    @Environment(ScanViewModel.self) private var vm
    @Environment(\.dismiss) private var dismiss

    let groupID: UUID
    @State private var confirmDelete = false
    @State private var confirmedIDs: Set<String> = []
    @State private var isVerifyingThisGroup = false

    private var group: SimilarGroup? {
        vm.groups.first { $0.id == groupID }
    }

    var body: some View {
        if let group {
            detail(group)
        } else {
            // Group no longer exists (everything was deleted or AI filtered false positive) – go back.
            Color.clear.onAppear { dismiss() }
        }
    }

    @ViewBuilder
    private func detail(_ group: SimilarGroup) -> some View {
        let markedHere = vm.markedCount(in: group)

        ScrollView {
            LazyVStack(spacing: 20) {
                aiBanner(for: group)

                ForEach(group.items) { item in
                    PhotoCard(
                        item: item,
                        isBest: item.id == group.bestID,
                        isMarked: vm.markedForDeletion.contains(item.id),
                        canToggle: !vm.isDeleting && !vm.isGrouping &&
                            (vm.markedForDeletion.contains(item.id) ||
                             (!item.isFavorite && group.items.count - markedHere > 1))
                    ) {
                        vm.toggleMark(item, in: group)
                    }
                }
            }
            .padding()
        }
        .navigationTitle("\(group.items.count) similar photos")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if markedHere > 0 {
                Button(role: .destructive) {
                    confirmedIDs = Set(group.items.map(\.id)).intersection(vm.markedForDeletion)
                    confirmDelete = true
                } label: {
                    Label("Delete \(markedHere) in this group", systemImage: "trash")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .disabled(vm.isDeleting || vm.isGrouping || vm.isRunningMultimodalAI || isVerifyingThisGroup)
                .buttonStyle(.borderedProminent)
                .tint(AppTheme.destructive)
                .padding(.horizontal)
                .padding(.vertical, 8)
                .background(.bar)
            }
        }
        .confirmationDialog(
            "Delete \(confirmedIDs.count) photos?",
            isPresented: $confirmDelete,
            titleVisibility: .visible
        ) {
            Button("Delete \(confirmedIDs.count) Photos", role: .destructive) {
                let ids = confirmedIDs
                Task { await vm.deleteMarked(in: group, expectedIDs: ids) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("They move to Recently Deleted and can be recovered for 30 days.")
        }
    }

    @ViewBuilder
    private func aiBanner(for group: SimilarGroup) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .foregroundStyle(group.scoringMethod == .multimodalAI ? AppTheme.ai : AppTheme.information)
                Text("Best shot picked by \(group.scoringMethod.rawValue)")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if vm.multimodalSupport.isAvailable && group.scoringMethod != .multimodalAI {
                    Button {
                        isVerifyingThisGroup = true
                        Task {
                            await vm.verifySingleGroupWithAI(group.id)
                            isVerifyingThisGroup = false
                        }
                    } label: {
                        if isVerifyingThisGroup {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Text("AI Verify")
                                .font(.caption.weight(.semibold))
                        }
                    }
                    .buttonStyle(.bordered)
                    .disabled(isVerifyingThisGroup || vm.isDeleting || vm.isGrouping)
                }
            }

            if let reason = group.aiReason, !reason.isEmpty {
                Text(reason)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                Text("Ranked on-device by composition, lighting, face capture quality, sharpness, and resolution.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: AppTheme.detailRadius))
    }
}
