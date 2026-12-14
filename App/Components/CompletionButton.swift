import SwiftUI

/// The round completion control in front of each reminder.
/// Incomplete: a gray ring. Completed: a ring and dot in the list color.
struct CompletionButton: View {
    let isCompleted: Bool
    let color: Color
    var isEnabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .strokeBorder(isCompleted ? color : Color.secondary.opacity(0.5), lineWidth: 1.5)
                if isCompleted {
                    Circle()
                        .fill(color)
                        .padding(4)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .frame(width: 18, height: 18)
            .contentShape(Circle().inset(by: -4))
            .animation(.snappy(duration: 0.2), value: isCompleted)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel(isCompleted ? Text("Mark as Incomplete") : Text("Mark as Completed"))
    }
}
