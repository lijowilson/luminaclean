import Photos
import SwiftUI

struct GroupDetailView: View {
    @Environment(ScanViewModel.self) private var vm
    @Environment(\.dismiss) private var dismiss

    let groupID: UUID
    @State private var showComparison = false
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

                Button {
                    showComparison = true
                } label: {
                    Label("Compare photos", systemImage: "rectangle.on.rectangle")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)

                ForEach(group.items) { item in
                    PhotoCard(
                        item: item,
                        isBest: item.id == group.bestID,
                        isAISuggestedKeeper: group.isAISuggestedKeeper(item),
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
        .sheet(isPresented: $showComparison) {
            NavigationStack {
                PhotoComparisonView(groupID: groupID, initialPhotoID: group.bestID)
            }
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
            "\(confirmedIDs.count) photos marked",
            isPresented: $confirmDelete,
            titleVisibility: .visible
        ) {
            Button("Continue to Photos") {
                let ids = confirmedIDs
                Task { await vm.deleteMarked(in: group, expectedIDs: ids) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Apple Photos will ask you to confirm deletion of \(confirmedIDs.count) photos.")
        }
    }

    @ViewBuilder
    private func aiBanner(for group: SimilarGroup) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Label(group.isAIVerified ? "AI verified" : "Suggested keeper",
                      systemImage: group.isAIVerified ? "sparkles" : "star")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(group.isAIVerified ? AppTheme.ai : .primary)
                Spacer()
                if vm.multimodalSupport.isAvailable && group.qualifiesForAIReview && !group.isAIVerified {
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
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: AppTheme.detailRadius))
    }
}

private struct PhotoComparisonView: View {
    @Environment(ScanViewModel.self) private var vm
    @Environment(\.dismiss) private var dismiss
    @State private var selectedID: String
    @State private var keepFeedbackID: String?
    let groupID: UUID

    init(groupID: UUID, initialPhotoID: String) {
        self.groupID = groupID
        _selectedID = State(initialValue: initialPhotoID)
    }

    private var group: SimilarGroup? {
        vm.groups.first { $0.id == groupID }
    }

    var body: some View {
        ScrollView {
            if let group, let index = group.items.indices.first(where: { group.items[$0].id == selectedID }) {
                comparison(group, index: index)
            } else {
                ContentUnavailableView("Photos unavailable", systemImage: "photo.stack",
                                       description: Text("This photo group changed during review."))
            }
        }
        .background(AppTheme.background.ignoresSafeArea())
        .navigationTitle("Compare photos")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
            }
        }
    }

    private func comparison(_ group: SimilarGroup, index: Int) -> some View {
        let item = group.items[index]
        let isMarked = vm.markedForDeletion.contains(item.id)
        return VStack(spacing: 12) {
            Text("Photo \(index + 1) of \(group.items.count)")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            ComparisonPreview(asset: item.asset)
                .id(item.id)

            VStack(spacing: 4) {
                if group.isAISuggestedKeeper(item) {
                    Label("AI suggested keeper", systemImage: "sparkles")
                        .foregroundStyle(AppTheme.ai)
                } else if item.id == group.bestID {
                    Label("Suggested keeper", systemImage: "star")
                }
                if item.isFavorite {
                    Label("Favorite", systemImage: "heart.fill")
                }
                if let date = item.asset.creationDate {
                    Text(date.formatted(date: .abbreviated, time: .shortened))
                }
                Text(isMarked ? "Marked for deletion" : "Kept")
                    .fontWeight(.semibold)
            }
            .font(.subheadline)
            .multilineTextAlignment(.center)

            ViewThatFits(in: .horizontal) {
                HStack { navigationButtons(group, index: index) }
                VStack { navigationButtons(group, index: index) }
            }
            .buttonStyle(.bordered)

            Button {
                vm.keepPhoto(item, in: group)
                keepFeedbackID = item.id
            } label: {
                Label(keepFeedbackID == item.id && !isMarked ? "Photo kept" : "Keep this photo",
                      systemImage: "checkmark")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .disabled(vm.isDeleting || vm.isGrouping || (keepFeedbackID == item.id && !isMarked))
        }
        .padding(AppTheme.padding)
    }

    @ViewBuilder
    private func navigationButtons(_ group: SimilarGroup, index: Int) -> some View {
        Button {
            selectedID = group.items[index - 1].id
        } label: {
            Label("Previous photo", systemImage: "chevron.backward")
                .frame(minHeight: 44)
        }
        .disabled(index == group.items.startIndex)

        Button {
            selectedID = group.items[index + 1].id
        } label: {
            Label("Next photo", systemImage: "chevron.forward")
                .frame(minHeight: 44)
        }
        .disabled(index == group.items.count - 1)
    }
}

private struct ComparisonPreview: View {
    let asset: PHAsset

    @State private var image: UIImage?
    @State private var loadFinished = false
    @State private var zoom: CGFloat = 1
    @GestureState private var magnification: CGFloat = 1

    private func clampedZoom(_ value: CGFloat) -> CGFloat {
        min(max(value, 1), 3)
    }

    var body: some View {
        VStack(spacing: 8) {
            GeometryReader { geometry in
                if let image {
                    let scale = clampedZoom(zoom * magnification)
                    ScrollView([.horizontal, .vertical]) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(width: geometry.size.width * scale, height: geometry.size.height * scale)
                            .accessibilityLabel("Photo preview")
                    }
                    .defaultScrollAnchor(.center)
                    .scrollDisabled(scale == 1)
                    .simultaneousGesture(
                        MagnifyGesture()
                            .updating($magnification) { value, state, _ in state = value.magnification }
                            .onEnded { zoom = clampedZoom(zoom * $0.magnification) }
                    )
                } else if loadFinished {
                    ContentUnavailableView("Preview unavailable", systemImage: "photo")
                } else {
                    ProgressView("Loading photo")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(height: 280)
            .background(AppTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.cardRadius))

            if image != nil {
                HStack {
                    zoomButton("Zoom out", symbol: "minus.magnifyingglass", change: -0.5)
                        .disabled(zoom == 1)
                    Text(Double(zoom), format: .percent.precision(.fractionLength(0)))
                        .monospacedDigit()
                        .accessibilityLabel("Zoom level")
                        .accessibilityValue(Double(zoom).formatted(.percent.precision(.fractionLength(0))))
                    zoomButton("Zoom in", symbol: "plus.magnifyingglass", change: 0.5)
                        .disabled(zoom == 3)
                }
                .buttonStyle(.bordered)
            }
        }
        .task {
            let preview = await ImageLoader.load(
                asset,
                targetSize: CGSize(width: 1600, height: 1600),
                contentMode: .aspectFit,
                allowNetwork: false
            )
            guard !Task.isCancelled else { return }
            image = preview
            loadFinished = true
        }
    }

    private func zoomButton(_ title: String, symbol: String, change: CGFloat) -> some View {
        Button {
            zoom = clampedZoom(zoom + change)
        } label: {
            Image(systemName: symbol)
                .frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityLabel(title)
    }
}
