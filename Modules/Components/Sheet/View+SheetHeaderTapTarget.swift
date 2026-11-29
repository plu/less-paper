import SwiftUI

public extension View {

    // Apply this inside a button's or menu's label, never around it: the tap target is the label,
    // so the 60pt slot SheetHeader provides does nothing on its own — an icon alone is barely 15pt.
    // The minimum width is what SheetHeader sizes a side by, so two of these side by side get 60pt
    // each rather than splitting one slot.
    func sheetHeaderTapTarget() -> some View {
        frame(minWidth: SheetHeaderConstants.size.width, maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
    }
}
