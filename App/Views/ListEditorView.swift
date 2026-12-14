import SwiftUI

/// Sheet for creating a list or editing its name and color, matching system Reminders'
/// `New List` / `List Info` dialog layout (`484 pt` wide, aligned `Name:` / `Color:` form,
/// single-row circular swatches with a centered white dot on the selection).
struct ListEditorView: View {
    let target: ListEditorTarget

    @EnvironmentObject private var store: ReminderStore
    @EnvironmentObject private var model: WindowModel
    @Environment(\.dismiss) private var dismiss

    @ViewState private var name = ""
    @ViewState private var colorIndex: Int? = 5
    @ViewState private var originalColorIndex: Int?
    @FocusState private var nameFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(target == .new ? "New List" : "List Info")
                .font(.system(size: 13, weight: .bold))
                .padding(.bottom, 16)

            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 10, verticalSpacing: 14) {
                GridRow {
                    Text("Name:")
                        .font(.system(size: 13, weight: .regular))
                        .gridColumnAlignment(.trailing)
                    TextField("", text: $name)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 13, weight: .regular))
                        .labelsHidden()
                        .focused($nameFocused)
                        .onSubmit(save)
                }

                GridRow(alignment: .center) {
                    Text("Color:")
                        .font(.system(size: 13, weight: .regular))
                        .gridColumnAlignment(.trailing)
                    HStack(spacing: 8) {
                        ForEach(ListPalette.swatches.indices, id: \.self) { index in
                            colorSwatch(index)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
            .padding(.bottom, 18)

            Divider()
                .padding(.bottom, 16)

            HStack(spacing: 10) {
                Spacer()
                Button(role: .cancel) {
                    dismiss()
                } label: {
                    Text("Cancel")
                        .frame(minWidth: 52)
                }
                .keyboardShortcut(.cancelAction)

                Button(action: save) {
                    Text("OK")
                        .frame(minWidth: 52)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(trimmedName.isEmpty)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 16)
        .frame(width: 484)
        .onAppear(perform: load)
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func colorSwatch(_ index: Int) -> some View {
        let color = Color(nsColor: ListPalette.swatches[index].color)
        let isSelected = colorIndex == index
        return Button {
            colorIndex = index
        } label: {
            ZStack {
                Circle()
                    .fill(color)
                    .overlay {
                        Circle()
                            .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5)
                    }
                if isSelected {
                    Circle()
                        .fill(Color.white)
                        .frame(width: 6, height: 6)
                }
            }
            .frame(width: 16, height: 16)
            .contentShape(Circle().inset(by: -3))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(ListPalette.swatches[index].name))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func load() {
        if case let .edit(id) = target, let list = store.list(id) {
            name = list.title
            originalColorIndex = ListPalette.swatches.firstIndex { $0.color == list.color }
            colorIndex = originalColorIndex
        }
        DispatchQueue.main.async {
            nameFocused = true
        }
    }

    private func save() {
        guard !trimmedName.isEmpty else { return }
        let color = colorIndex.map { ListPalette.cgColor(ListPalette.swatches[$0].color) }
        switch target {
        case .new:
            if let color, let id = store.createList(title: trimmedName, color: color) {
                model.selection = .list(id)
            }
        case let .edit(id):
            store.updateList(id, title: trimmedName, color: colorIndex == originalColorIndex ? nil : color)
        }
        dismiss()
    }
}
