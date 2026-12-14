import SwiftUI

extension View {
    /// Status capsules sit over camera video; the dark tint keeps coloured text legible on bright frames.
    func glassCapsule(interactive: Bool = false) -> some View {
        font(.footnote.weight(.semibold))
            .padding(.horizontal, 12)
            .frame(minHeight: 32)
            .glassEffect(.regular.tint(.black.opacity(0.35)).interactive(interactive), in: .capsule)
    }

    func glassIconButton() -> some View {
        labelStyle(.iconOnly)
            .frame(width: 44, height: 44)
            .contentShape(.circle)
            .glassEffect(.regular.interactive(), in: .circle)
    }
}
