import SwiftUI

/// A control with its label in one line. With the largest text the control gets a line of its own.
struct ControlRow<Control: View>: View {
    let title: String
    var minHeight: CGFloat = 54
    /// Brings its own label, which VoiceOver reads in both layouts.
    @ViewBuilder let control: Control
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).fixedSize(horizontal: false, vertical: true).accessibilityHidden(true)
                control.labelsHidden()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 12)
        } else {
            control.frame(minHeight: minHeight)
        }
    }
}

extension View {
    /// Small sheets open at full height as soon as the text needs the room.
    func roomyDetents(_ detents: Set<PresentationDetent>) -> some View { modifier(RoomyDetents(detents: detents)) }
}

private struct RoomyDetents: ViewModifier {
    let detents: Set<PresentationDetent>
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    func body(content: Content) -> some View {
        content.presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : detents)
    }
}
