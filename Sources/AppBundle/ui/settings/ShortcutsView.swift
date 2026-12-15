import AppKit
import Common
import SwiftUI

struct ShortcutEntry: Hashable, Identifiable {
    let notation: String
    let command: String
    var id: String { notation }
    var pretty: String { prettyShortcut(notation) }
    var friendly: String { friendlyCommandDescription(command) }
}

struct ShortcutsView: View {
    @EnvironmentObject var model: SettingsModel
    @State private var search = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PageHeader(
                    title: "Keyboard Shortcuts",
                    subtitle: "Everything you can do from the keyboard, straight from your current settings. " +
                        "Workspace shortcuts can be changed on the Workspaces page.",
                )
                TextField("Search shortcuts", text: $search)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 320)
                ForEach(sections, id: \.title) { section in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(section.title).font(.title3.weight(.semibold))
                        if let note = section.note {
                            Text(note).font(.callout).foregroundColor(.secondary)
                        }
                        VStack(spacing: 0) {
                            ForEach(section.entries) { entry in
                                ShortcutRow(entry: entry)
                                if entry != section.entries.last { Divider() }
                            }
                        }
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
                    }
                }
            }
            .padding(24)
        }
    }

    struct Section {
        let title: String
        let note: String?
        let entries: [ShortcutEntry]
    }

    private var sections: [Section] {
        _ = model.configGeneration
        let q = search.trimmingCharacters(in: .whitespaces)
        func matches(_ e: ShortcutEntry) -> Bool {
            q.isEmpty || e.friendly.localizedCaseInsensitiveContains(q) || e.command.localizedCaseInsensitiveContains(q) ||
                e.pretty.localizedCaseInsensitiveContains(q) || e.notation.localizedCaseInsensitiveContains(q)
        }
        func entries(_ mode: String) -> [ShortcutEntry] {
            (config.modes[mode]?.bindings.values).map(Array.init).orEmpty()
                .map { ShortcutEntry(notation: $0.descriptionWithKeyNotation, command: $0.commands.shellOfCommandsDescription) }
                .filter(matches)
                .sorted { $0.notation.localizedStandardCompare($1.notation) == .orderedAscending }
        }
        var result: [Section] = []
        let main = entries(mainModeId)
        for category in ShortcutCategory.allCases {
            let items = main.filter { ShortcutCategory.of($0.command) == category }
            if !items.isEmpty {
                result.append(Section(title: category.rawValue, note: nil, entries: items))
            }
        }
        for mode in config.modes.keys.sorted() where mode != mainModeId {
            let items = entries(mode)
            if !items.isEmpty {
                let enter = shortcutFor(command: "mode \(mode)").map { "Press \($0) to enter this mode. " } ?? ""
                result.append(Section(
                    title: "\(mode.prefix(1).uppercased() + mode.dropFirst()) mode",
                    note: enter + "While in this mode, these keys do something different. The menu bar shows the mode name.",
                    entries: items,
                ))
            }
        }
        return result
    }
}

struct ShortcutRow: View {
    let entry: ShortcutEntry
    var body: some View {
        HStack(spacing: 12) {
            KeyBadge(text: entry.pretty)
                .frame(width: 90, alignment: .leading)
            Text(entry.friendly)
            Spacer()
            if entry.friendly != entry.command {
                Text(entry.command)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: 260, alignment: .trailing)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
    }
}

private extension Optional where Wrapped == [HotkeyBinding] {
    func orEmpty() -> [HotkeyBinding] { self ?? [] }
}
