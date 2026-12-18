import AppKit
import Common
import HotKey
import SwiftUI

struct ShortcutEntry: Hashable, Identifiable {
    let notation: String
    let command: String
    var id: String { notation }
    var pretty: String { prettyShortcut(notation) }
    var friendly: String { friendlyCommandDescription(command) }
    var ref: ShortcutRef { ShortcutRef(binding: notation, command: command) }
}

struct ShortcutsView: View {
    @EnvironmentObject var model: SettingsModel
    @State private var search = ""
    @State private var editing: ShortcutEditorTarget? = nil

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PageHeader(title: "Keyboard Shortcuts")
                HStack {
                    TextField("Search shortcuts", text: $search)
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 320)
                    Spacer()
                    Button {
                        editing = .new
                    } label: {
                        Label("Add Shortcut", systemImage: "plus")
                    }
                    .buttonStyle(.borderedProminent)
                }
                ForEach(sections, id: \.title) { section in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(section.title).font(.title3.weight(.semibold))
                        if let note = section.note {
                            Text(note).font(.callout).foregroundColor(.secondary)
                        }
                        VStack(spacing: 0) {
                            ForEach(section.entries) { entry in
                                ShortcutRow(entry: entry, isEditable: section.isEditable) { editing = .existing(entry) }
                                if entry != section.entries.last { Divider() }
                            }
                        }
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
                    }
                }
                if !model.settings.turnedOffShortcuts.isEmpty {
                    turnedOffSection
                }
            }
            .padding(24)
        }
        .sheet(item: $editing) { target in
            ShortcutEditorSheet(target: target)
        }
    }

    private var turnedOffSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Turned off").font(.title3.weight(.semibold))
            VStack(spacing: 0) {
                ForEach(model.settings.turnedOffShortcuts) { shortcut in
                    HStack(spacing: 12) {
                        KeyBadge(text: shortcut.replaces.map(prettyShortcut) ?? "—")
                            .frame(width: 90, alignment: .leading)
                            .opacity(0.5)
                        Text(friendlyCommandDescription(shortcut.command)).foregroundColor(.secondary)
                        Spacer()
                        Button("Turn On") { model.removeCustomShortcut(shortcut.id) }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    if shortcut != model.settings.turnedOffShortcuts.last { Divider() }
                }
            }
            .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
        }
    }

    struct Section {
        let title: String
        let note: String?
        let entries: [ShortcutEntry]
        /// Only the main mode can be edited here
        var isEditable: Bool = true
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
                let enter = shortcutFor(command: "mode \(mode)").map { "Enter with \($0). " } ?? ""
                result.append(Section(
                    title: "\(mode.prefix(1).uppercased() + mode.dropFirst()) mode",
                    note: enter + "Edit in the config file.",
                    entries: items,
                    isEditable: false,
                ))
            }
        }
        return result
    }
}

struct ShortcutRow: View {
    @EnvironmentObject var model: SettingsModel
    let entry: ShortcutEntry
    var isEditable: Bool = false
    var onEdit: () -> Void = {}

    var body: some View {
        HStack(spacing: 12) {
            KeyBadge(text: entry.pretty)
                .frame(width: 90, alignment: .leading)
            Text(entry.friendly)
            if let custom = isEditable ? model.settings.customShortcut(for: entry.ref) : nil {
                Text(custom.replaces == nil ? "added" : "changed")
                    .font(.caption)
                    .foregroundColor(.accentColor)
            }
            Spacer()
            if entry.friendly != entry.command {
                Text(entry.command)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: 260, alignment: .trailing)
            }
            if isEditable { menu }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .contentShape(Rectangle())
        .onTapGesture { if isEditable && !isWorkspaceShortcut { onEdit() } }
    }

    private var isWorkspaceShortcut: Bool { model.isWorkspaceShortcut(entry.ref) }

    @ViewBuilder private var menu: some View {
        Menu {
            if isWorkspaceShortcut {
                Button("Change on the Workspaces Page") { model.selectedTab = .workspaces }
            } else {
                Button("Change Shortcut…") { onEdit() }
                Button("Turn Off") { model.changeShortcut(entry.ref, to: nil, command: entry.command, conflicting: nil) }
                if let custom = model.settings.customShortcut(for: entry.ref) {
                    Divider()
                    Button(custom.replaces == nil ? "Delete Shortcut" : "Reset to Default") { model.removeCustomShortcut(custom.id) }
                }
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Change this shortcut")
    }
}

enum ShortcutEditorTarget: Identifiable {
    case new
    case existing(ShortcutEntry)
    var id: String {
        switch self {
            case .new: "new"
            case .existing(let entry): entry.id
        }
    }
}

/// Common actions that new shortcuts can do. Anything else can be typed as a command
let commonShortcutActions: [(title: String, command: String)] = [
    ("Focus the window to the left", "focus left"),
    ("Focus the window to the right", "focus right"),
    ("Focus the window above", "focus up"),
    ("Focus the window below", "focus down"),
    ("Move window left", "move left"),
    ("Move window right", "move right"),
    ("Move window up", "move up"),
    ("Move window down", "move down"),
    ("Go to next workspace", "workspace next"),
    ("Go to previous workspace", "workspace prev"),
    ("Go back to the last workspace", "workspace-back-and-forth"),
    ("Move window to next monitor", "move-node-to-monitor --focus-follows-window next"),
    ("Toggle fullscreen", "fullscreen"),
    ("Toggle floating and tiling", "layout floating tiling"),
    ("Tiles layout", "layout tiles horizontal vertical"),
    ("Accordion layout", "layout accordion horizontal vertical"),
    ("Make window bigger", "resize smart +50"),
    ("Make window smaller", "resize smart -50"),
    ("Make all windows the same size", "balance-sizes"),
    ("Close window", "close"),
    ("Reload config", "reload-config"),
]

private let customCommandTag = "__custom__"

struct ShortcutEditorSheet: View {
    @EnvironmentObject var model: SettingsModel
    @Environment(\.dismiss) private var dismiss
    let target: ShortcutEditorTarget
    @State private var binding: String? = nil
    @State private var action = commonShortcutActions[0].command
    @State private var customCommand = ""

    private var original: ShortcutEntry? {
        if case .existing(let entry) = target { return entry } else { return nil }
    }

    private var command: String {
        if let original { return original.command }
        return action == customCommandTag ? customCommand.trimmingCharacters(in: .whitespaces) : action
    }

    private var conflict: ShortcutRef? {
        guard let binding, let other = model.shortcutUsing(binding), other != original?.ref else { return nil }
        return other
    }

    private var problem: String? {
        if let conflict, model.isWorkspaceShortcut(conflict) {
            return "\(prettyShortcut(conflict.binding)) is a workspace shortcut. Change it on the Workspaces page first."
        }
        if original == nil && action == customCommandTag {
            if command.isEmpty { return "Type a command" }
            if case .failure(let failure) = parseCommand(command, allowExecAndForget: true, allowEval: false) { return failure.msg }
        }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(original == nil ? "Add Shortcut" : "Change Shortcut").font(.title2.weight(.semibold))
            if let original {
                LabeledContent("Action") { Text(original.friendly) }
            } else {
                Picker("Action", selection: $action) {
                    ForEach(commonShortcutActions, id: \.command) { Text($0.title).tag($0.command) }
                    Divider()
                    Text("Custom command…").tag(customCommandTag)
                }
                if action == customCommandTag {
                    TextField("e.g. exec-and-forget open -a Terminal", text: $customCommand)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.body, design: .monospaced))
                }
            }
            LabeledContent("Shortcut") { ShortcutRecorder(binding: $binding) }
            if let problem {
                Label(problem, systemImage: "exclamationmark.triangle").foregroundColor(.orange)
            } else if let conflict {
                Label("\(prettyShortcut(conflict.binding)) currently does \"\(friendlyCommandDescription(conflict.command))\". That shortcut will be turned off.",
                      systemImage: "info.circle")
                    .foregroundColor(.secondary)
            }
            HStack {
                if let original {
                    Button("Turn Off") {
                        model.changeShortcut(original.ref, to: nil, command: original.command, conflicting: nil)
                        dismiss()
                    }
                }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    model.changeShortcut(original?.ref, to: binding, command: command, conflicting: conflict)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(binding == nil || problem != nil || binding.map(normalizeBinding) == original.map { normalizeBinding($0.notation) })
            }
        }
        .padding(20)
        .frame(width: 480)
        .onAppear { binding = original?.notation }
    }
}

/// Click, then press the keys. Esc cancels
struct ShortcutRecorder: View {
    @Binding var binding: String?
    @State private var isRecording = false
    @State private var monitor: Any? = nil
    @State private var hint: String? = nil

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            Button {
                isRecording ? stop() : start()
            } label: {
                Text(isRecording ? "Press the new shortcut…" : binding.map(prettyShortcut) ?? "Click to record")
                    .frame(minWidth: 160)
            }
            .buttonStyle(.bordered)
            .tint(isRecording ? .accentColor : nil)
            if let hint {
                Text(hint).font(.caption).foregroundColor(.secondary)
            }
        }
        .onDisappear { stop() }
    }

    private func start() {
        isRecording = true
        hint = "Esc to cancel"
        setHotKeysPaused(true) // Otherwise the existing shortcuts would fire instead of being recorded
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == UInt16(Key.escape.carbonKeyCode) && event.modifierFlags.isDisjoint(with: shortcutModifierFlags) {
                stop()
                return nil
            }
            switch shortcutNotation(keyCode: event.keyCode, modifiers: event.modifierFlags) {
                case .success(let notation):
                    binding = notation
                    stop()
                case .failure(let message):
                    hint = message.message
            }
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if isRecording { setHotKeysPaused(false) }
        isRecording = false
        hint = nil
    }
}

let shortcutModifierFlags: NSEvent.ModifierFlags = [.control, .option, .shift, .command]

/// Turns a key press into the config notation, e.g. "alt-shift-h"
@MainActor func shortcutNotation(keyCode: UInt16, modifiers: NSEvent.ModifierFlags) -> Result<String, ShortcutNotationError> {
    guard let key = Key(carbonKeyCode: UInt32(keyCode)) else { return .failure(.init("This key can't be used")) }
    let names = config.keyMapping.resolve().filter { $0.value == key }.map(\.key)
    guard let name = names.min(by: { ($0.count, $0) < ($1.count, $1) }) else { return .failure(.init("This key can't be used")) }
    let mods = modifiers.intersection(shortcutModifierFlags)
    let isFunctionKey = name.count > 1 && name.hasPrefix("f") && Int(name.dropFirst()) != nil
    if mods.isEmpty && !isFunctionKey { return .failure(.init("Add ⌃, ⌥, ⇧ or ⌘, so that typing isn't affected")) }
    return .success(mods.isEmpty ? name : "\(mods.toString())-\(name)")
}

struct ShortcutNotationError: Error, Equatable {
    let message: String
    init(_ message: String) { self.message = message }
}

extension Optional<[HotkeyBinding]> {
    fileprivate func orEmpty() -> [HotkeyBinding] { self ?? [] }
}
