import AppKit
import SwiftUI

struct CapabilitiesHelpView: View {
    let dismiss: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    private struct Section {
        let title: LocalizedStringKey
        let symbol: String
        let tint: Color
        let items: [LocalizedStringKey]
    }

    private var issuesURL: URL? {
        (Bundle.main.object(forInfoDictionaryKey: "RemindowIssuesURL") as? String)
            .flatMap(URL.init(string:))
    }

    private var appVersion: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        return short.map { "v\($0)" } ?? ""
    }

    private var sections: [Section] {
        [
            Section(
                title: "Supported now",
                symbol: "checkmark.circle.fill",
                tint: .green,
                items: [
                    "help.supported.views",
                    "help.supported.details",
                    "help.supported.complete",
                    "help.supported.layout"
                ]
            ),
            Section(
                title: "Not yet supported (available in Apple EventKit)",
                symbol: "circle.dashed",
                tint: .secondary,
                items: [
                    "help.eventkit.reminders",
                    "help.eventkit.lists"
                ]
            ),
            Section(
                title: "Unavailable via Apple EventKit (use Apple Reminders)",
                symbol: "minus.circle",
                tint: .secondary,
                items: [
                    "help.unavailable.pinning",
                    "help.unavailable.lists",
                    "help.unavailable.metadata",
                    "help.unavailable.extras"
                ]
            )
        ]
    }

    var body: some View {
        ZStack {
            Color.black.opacity(colorScheme == .dark ? 0.42 : 0.20)
                .contentShape(Rectangle())
                .onTapGesture(perform: dismiss)
                .accessibilityHidden(true)

            VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("Features & Compatibility")
                        .font(.headline)
                    if !appVersion.isEmpty {
                        Text(appVersion)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(action: dismiss) {
                        Image(systemName: "xmark")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 22, height: 22)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Close")
                    .accessibilityLabel("Close")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

                Divider()

                ScrollView {
                    VStack(alignment: .leading, spacing: 11) {
                        ForEach(sections.indices, id: \.self) { index in
                            let section = sections[index]
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    Image(systemName: section.symbol)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(section.tint)
                                        .accessibilityHidden(true)
                                    Text(section.title)
                                        .font(.subheadline.weight(.semibold))
                                }
                                .accessibilityAddTraits(.isHeader)

                                VStack(alignment: .leading, spacing: 5) {
                                    ForEach(section.items.indices, id: \.self) { itemIndex in
                                        HStack(alignment: .firstTextBaseline, spacing: 7) {
                                            Text("•")
                                                .foregroundStyle(.tertiary)
                                                .accessibilityHidden(true)
                                            Text(section.items[itemIndex])
                                                .font(.callout)
                                                .foregroundStyle(.secondary)
                                                .fixedSize(horizontal: false, vertical: true)
                                        }
                                        .padding(.leading, 4)
                                    }
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 13)
                }

                Divider()

                HStack {
                    if let issuesURL {
                        Link(destination: issuesURL) {
                            HStack(spacing: 3) {
                                Text("Feedback on GitHub")
                                Image(systemName: "arrow.up.right")
                                    .font(.caption2.weight(.semibold))
                                    .accessibilityHidden(true)
                            }
                            .font(.callout)
                        }
                    }
                    Spacer()
                    Button("Done", action: dismiss)
                        .keyboardShortcut(.cancelAction)
                        .controlSize(.small)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
            .frame(maxWidth: 504, maxHeight: 452)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(nsColor: .windowBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(.primary.opacity(colorScheme == .dark ? 0.16 : 0.10), lineWidth: 1)
            )
            .shadow(color: .black.opacity(colorScheme == .dark ? 0.45 : 0.18), radius: 18, y: 6)
            .padding(16)
        }
        .fontDesign(.rounded)
    }
}
