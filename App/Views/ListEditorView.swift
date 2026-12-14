import SwiftUI

/// The sheet for creating a list or changing its name and color.
struct ListEditorView: View {
    let target: ListEditorTarget

    @EnvironmentObject private var store: ReminderStore
    @EnvironmentObject private var model: WindowModel
    @Environment(\.dismiss) private var dismiss

    @ViewState private var name = ""
    @ViewState private var colorIndex: Int? = 5
    @ViewState private var originalColor: CGColor?
    @FocusState private var nameFocused: Bool

    var body: some View {
        VStack(spacing: 18) {
            Text(target == .new ? "New List" : "List Info")
                .font(.headline)

            ListIcon(color: previewColor, size: 64)

            TextField("List Name", text: $name, prompt: Text("List Name"))
                .textFieldStyle(.roundedBorder)
                .multilineTextAlignment(.center)
                .focused($nameFocused)
                .onSubmit(save)

            LazyVGrid(columns: Array(repeating: GridItem(.fixed(28), spacing: 10), count: 6), spacing: 10) {
                ForEach(ListPalette.colors.indices, id: \.self) { index in
                    colorSwatch(index)
                }
            }

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("OK", action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(trimmedName.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 340)
        .onAppear(perform: load)
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var previewColor: Color {
        if let colorIndex { return Color(nsColor: ListPalette.colors[colorIndex]) }
        if let originalColor { return Color(cgColor: originalColor) }
        return .accentColor
    }

    private func colorSwatch(_ index: Int) -> some View {
        let color = Color(nsColor: ListPalette.colors[index])
        return Button {
            colorIndex = index
        } label: {
            Circle()
                .fill(color)
                .frame(width: 24, height: 24)
                .overlay {
                    if colorIndex == index {
                        Circle()
                            .strokeBorder(Color.secondary.opacity(0.6), lineWidth: 2)
                            .padding(-4)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(ListPalette.names[index]))
        .accessibilityAddTraits(colorIndex == index ? .isSelected : [])
    }

    private func load() {
        if case let .edit(id) = target, let list = store.list(id) {
            name = list.title
            originalColor = list.color
            colorIndex = ListPalette.index(matching: list.color)
        }
        nameFocused = true
    }

    private func save() {
        guard !trimmedName.isEmpty else { return }
        let color = colorIndex.map { ListPalette.cgColor(ListPalette.colors[$0]) } ?? originalColor
            ?? ListPalette.cgColor(.systemBlue)
        switch target {
        case .new:
            if let id = store.createList(title: trimmedName, color: color) {
                model.selection = .list(id)
            }
        case let .edit(id):
            store.updateList(id, title: trimmedName, color: color)
        }
        dismiss()
    }
}
