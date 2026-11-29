import SwiftUI

public struct SheetHeader<Left: View, Title: View, Right: View>: View {

    public var body: some View {
        // Each slot in a stack of its own, so the layout always sees exactly three subviews, however
        // many views a slot's builder returns.
        SheetHeaderLayout {
            HStack(spacing: .x0) {
                if let left, !(left is EmptyView) {
                    left
                }
            }
            HStack(spacing: .x0) {
                title
                    .accessibilityAddTraits(.isHeader)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            HStack(spacing: .x0) {
                if let right, !(right is EmptyView) {
                    right
                }
            }
        }
    }

    public init(
        @ViewBuilder title: () -> Title,
        @ViewBuilder left: () -> Left? = { EmptyView?.none },
        @ViewBuilder right: () -> Right? = { EmptyView?.none }
    ) {
        self.left = left()
        self.right = right()
        self.title = title()
    }

    private let left: Left?

    private let right: Right?

    private let title: Title
}

public extension SheetHeader where Title == Text {

    init(
        title: LocalizedStringResource,
        @ViewBuilder left: () -> Left? = { EmptyView?.none },
        @ViewBuilder right: () -> Right? = { EmptyView?.none }
    ) {
        self.init(
            title: { Text(title) },
            left: left,
            right: right
        )
    }
}

public enum SheetHeaderConstants {

    public static let size = CGSize(width: 60, height: 60)
}

// Each side is as wide as its content wants, but never narrower than one tap target: a side holding
// two buttons gives each its full 60pt, so the outermost sits as far from the edge as a lone one
// does. The title is centred on the header, not on the gap between the sides, so it gets the width
// left between two columns as wide as the wider side.
private struct SheetHeaderLayout: Layout {

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sideWidth = sideWidth(subviews)
        let width = proposal.width ?? 2 * sideWidth + subviews[1].sizeThatFits(.unspecified).width
        return CGSize(width: width, height: SheetHeaderConstants.size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let height = SheetHeaderConstants.size.height
        subviews[0].place(
            at: CGPoint(x: bounds.minX, y: bounds.midY),
            anchor: .leading,
            proposal: ProposedViewSize(width: width(of: subviews[0]), height: height)
        )
        subviews[2].place(
            at: CGPoint(x: bounds.maxX, y: bounds.midY),
            anchor: .trailing,
            proposal: ProposedViewSize(width: width(of: subviews[2]), height: height)
        )
        subviews[1].place(
            at: CGPoint(x: bounds.midX, y: bounds.midY),
            anchor: .center,
            proposal: ProposedViewSize(width: max(0, bounds.width - 2 * sideWidth(subviews)), height: height)
        )
    }

    private func sideWidth(_ subviews: Subviews) -> CGFloat {
        max(width(of: subviews[0]), width(of: subviews[2]))
    }

    // The ideal width: a tap target fills whatever it is offered, so offering it room says nothing.
    private func width(of side: LayoutSubview) -> CGFloat {
        max(
            SheetHeaderConstants.size.width,
            side.sizeThatFits(ProposedViewSize(width: nil, height: SheetHeaderConstants.size.height)).width
        )
    }
}
