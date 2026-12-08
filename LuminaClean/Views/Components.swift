import Photos
import SwiftUI

/// Square thumbnail loaded from a PHAsset.
struct AssetThumbnail: View {
    let asset: PHAsset
    let side: CGFloat
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Color.secondary.opacity(0.2)
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "photo")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.thumbnailRadius))
        .task(id: asset.localIdentifier) {
            #if DEBUG && targetEnvironment(simulator)
            if asset.localIdentifier.hasPrefix("preview-") { return }
            #endif
            image = await ImageLoader.load(
                asset,
                targetSize: CGSize(width: side * 3, height: side * 3),
                contentMode: .aspectFill,
                allowNetwork: true
            )
        }
    }
}

/// Large photo with keep/delete toggle, used in the group detail screen.
struct PhotoCard: View {
    let item: GroupItem
    let isBest: Bool
    let isAISuggestedKeeper: Bool
    let isMarked: Bool
    let canToggle: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let onToggle: () -> Void

    @State private var image: UIImage?

    var body: some View {
        VStack(spacing: 10) {
            ZStack(alignment: .topLeading) {
                photo
                    .opacity(isMarked ? 0.45 : 1)
                    .clipShape(RoundedRectangle(cornerRadius: AppTheme.detailRadius))

                let badgeLayout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                    : AnyLayout(HStackLayout(spacing: 6))
                badgeLayout {
                    if isAISuggestedKeeper {
                        badge("AI suggested keep", "sparkles", AppTheme.ai)
                    } else if isBest {
                        badge("Suggested keep", "star.fill", AppTheme.success)
                    }
                    if item.isFavorite { badge("Favorite", "heart.fill", AppTheme.favorite) }
                    if isMarked { badge("Will delete", "trash.fill", AppTheme.destructive) }
                }
                .padding(8)
            }

            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout())
            layout {
                VStack(alignment: .leading, spacing: 2) {
                    Text(dateText)
                        .font(.subheadline)
                    Text("\(item.asset.pixelWidth) × \(item.asset.pixelHeight)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Button(action: onToggle) {
                    Label(isMarked ? "Keep" : "Mark for deletion",
                          systemImage: isMarked ? "arrow.uturn.backward" : "trash")
                        .frame(minHeight: 44)
                }
                .buttonStyle(.bordered)
                .tint(isMarked ? AppTheme.information : AppTheme.destructive)
                .disabled(!canToggle)
                .accessibilityValue(isMarked ? "Marked for deletion" : "Kept")
            }
        }
        .accessibilityElement(children: .contain)
        .task(id: item.id) {
            image = await ImageLoader.load(
                item.asset,
                targetSize: CGSize(width: 900, height: 900),
                contentMode: .aspectFit,
                allowNetwork: true
            )
        }
    }

    @ViewBuilder
    private var photo: some View {
        if let image {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxHeight: 460)
        } else {
            Rectangle()
                .fill(Color.secondary.opacity(0.2))
                .aspectRatio(
                    CGFloat(max(item.asset.pixelWidth, 1)) / CGFloat(max(item.asset.pixelHeight, 1)),
                    contentMode: .fit
                )
                .frame(maxHeight: 460)
        }
    }

    private var dateText: String {
        item.asset.creationDate?.formatted(date: .abbreviated, time: .shortened) ?? "Unknown date"
    }

    private func badge(_ text: String, _ symbol: String, _ color: Color) -> some View {
        Label(text, systemImage: symbol)
            .font(.caption.bold())
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(color, in: Capsule())
            .foregroundStyle(AppTheme.badgeText)
    }
}
