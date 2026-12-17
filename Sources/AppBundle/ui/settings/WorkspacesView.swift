import Common
import SwiftUI

/// Only configuration. Workspaces that the user didn't create and open windows are intentionally not shown here
struct WorkspacesView: View {
    @EnvironmentObject var model: SettingsModel
    @State private var showNewWorkspaceSheet = false

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView { page }
                .onAppear { scrollToRenamed(proxy, model.renamingWorkspace) }
                .onChangeCompat(of: model.renamingWorkspace) { scrollToRenamed(proxy, $0) }
        }
        .sheet(isPresented: $showNewWorkspaceSheet) {
            NewWorkspaceSheet(isPresented: $showNewWorkspaceSheet)
        }
        .onDisappear { model.renamingWorkspace = nil }
    }

    private var page: some View {
        VStack(alignment: .leading, spacing: 16) {
            PageHeader(
                title: "Workspaces",
                subtitle: "Create the workspaces you need and set up each one: its name, shortcut, layout, monitor and the apps that open in it.",
            )
            toolbar
            ForEach(model.workspaceRows) { row in
                WorkspaceCard(row: row)
            }
        }
        .padding(24)
    }

    private func scrollToRenamed(_ proxy: ScrollViewProxy, _ workspace: String?) {
        if let workspace { proxy.scrollTo(workspace) }
    }

    private var toolbar: some View {
        HStack(spacing: 16) {
            Button {
                showNewWorkspaceSheet = true
            } label: {
                Label("New Workspace", systemImage: "plus")
            }
            .buttonStyle(.borderedProminent)
            Spacer()
            Picker("Shortcut modifier", selection: Binding(get: { model.effectiveWorkspaceModifier }, set: { model.setWorkspaceModifier($0) })) {
                ForEach(modifierChoices, id: \.self) { mod in
                    Text("\(prettyModifiers(mod))  (\(mod))").tag(mod)
                }
            }
            .frame(maxWidth: 260)
            .help("Shortcut to switch workspace is <modifier>-<key>. Add shift to move the focused window there.")
        }
    }

    private var modifierChoices: [String] {
        let current = model.effectiveWorkspaceModifier
        return uiWorkspaceModifierChoices.contains(current) ? uiWorkspaceModifierChoices : [current] + uiWorkspaceModifierChoices
    }
}

func prettyModifiers(_ modifiers: String) -> String {
    prettyShortcut(modifiers + "-x").dropLast().description
}

struct WorkspaceCard: View {
    @EnvironmentObject var model: SettingsModel
    let row: SettingsWorkspaceRow
    @State private var showAddApp = false
    @State private var confirmDelete = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            Divider()
            setting("Shortcut") {
                KeyPicker(workspace: row.name, key: Binding(
                    get: { row.key ?? "" },
                    set: { model.setWorkspaceKey(row.name, key: $0.isEmpty ? nil : $0) },
                ))
                .labelsHidden()
            }
            setting("Layout") {
                LayoutPicker(layout: Binding(
                    get: { row.layout },
                    set: { model.setWorkspaceLayout(row.name, layout: $0) },
                ))
                .labelsHidden()
            }
            setting("Monitor") {
                MonitorPicker(monitor: Binding(
                    get: { row.monitor },
                    set: { model.setWorkspaceMonitor(row.name, monitor: $0) },
                ))
                .labelsHidden()
            }
            setting("Apps that open here") { apps }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.secondary.opacity(0.25), lineWidth: 1))
        .sheet(isPresented: $showAddApp) {
            AppPickerSheet(mode: .assign(presetWorkspace: row.name), isPresented: $showAddApp)
        }
        .confirmationDialog("Delete workspace \(workspaceDisplayName(row.name))?", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive) { model.removeWorkspace(row.name) }
        } message: {
            Text("Its settings are removed. Windows in it stay open and move to workspace \(workspaceDisplayName(model.workspaceAfterRemoving(row.name) ?? "")).")
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            if model.renamingWorkspace == row.name {
                WorkspaceNameEditor(name: row.name)
            } else {
                Button { model.renamingWorkspace = row.name } label: {
                    HStack(spacing: 6) {
                        Text(workspaceDisplayName(row.name)).font(.title2.weight(.semibold))
                        Image(systemName: "pencil").foregroundColor(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Rename")
                .accessibilityLabel("Rename \(workspaceDisplayName(row.name))")
            }
            Spacer()
            Button("Go to Workspace") { model.focusWorkspace(row.name) }.fixedSize()
            Button("Delete…", role: .destructive) { confirmDelete = true }
                .disabled(model.workspaceAfterRemoving(row.name) == nil)
                .help(model.workspaceAfterRemoving(row.name) == nil ? "You need at least one workspace" : "Delete workspace \(workspaceDisplayName(row.name))")
        }
    }

    private func setting(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text(title).foregroundColor(.secondary).frame(width: 130, alignment: .trailing)
            VStack(alignment: .leading, spacing: 6, content: content)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder private var apps: some View {
        let rules = model.appRules(forWorkspace: row.name)
        if rules.isEmpty {
            Text("No apps yet. Apps you add here always open in this workspace.").foregroundColor(.secondary)
        }
        ForEach(rules) { rule in
            HStack(spacing: 8) {
                AppIconView(bundlePath: nil, appId: rule.appId, size: 22)
                Text(rule.appName)
                Spacer()
                // Everything floats in floating workspaces. The per-app toggle would have no effect
                if !row.isFloating {
                    Toggle("Floating", isOn: Binding(
                        get: { rule.floating },
                        set: { model.setAppRule(appId: rule.appId, appName: rule.appName, workspace: row.name, floating: $0, moveOpenWindowsNow: false) },
                    ))
                    .help("Don't tile this app. Applies to windows opened from now on")
                }
                Button {
                    model.removeAppRule(rule.appId)
                } label: {
                    Image(systemName: "minus.circle")
                }
                .buttonStyle(.borderless)
                .help("Stop opening \(rule.appName) here")
            }
        }
        Button("Add an App…") { showAddApp = true }
    }
}

/// Return or a click elsewhere saves the name, Esc cancels
private struct WorkspaceNameEditor: View {
    @EnvironmentObject var model: SettingsModel
    let name: String
    @State private var text: String
    @FocusState private var isFocused: Bool

    init(name: String) {
        self.name = name
        _text = State(initialValue: workspaceDisplayName(name))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                TextField("Name", text: $text)
                    .textFieldStyle(.roundedBorder)
                    .labelsHidden()
                    .font(.title3)
                    .frame(width: 220)
                    .focused($isFocused)
                    .onSubmit { if error == nil { finish(save: true) } }
                    .onExitCommand { finish(save: false) }
                Button("Save") { finish(save: true) }.disabled(error != nil).fixedSize()
            }
            if let error { Text(error).font(.callout).foregroundColor(.red) }
        }
        .onAppear { DispatchQueue.main.async { isFocused = true } } // Doesn't work until the field is in the window
        .onChangeCompat(of: isFocused) { if !$0 { finish(save: error == nil) } }
    }

    private func finish(save: Bool) {
        if model.renamingWorkspace != name { return } // Already finished
        model.renamingWorkspace = nil
        if save && newName != name { model.renameWorkspace(name, to: newName) }
    }

    private var newName: String { workspaceName(fromUserInput: text) }
    private var error: String? {
        if newName == name { return nil }
        return newName.isEmpty ? "Name can't be empty" : model.validateNewWorkspaceName(newName)
    }
}

struct NewWorkspaceSheet: View {
    @EnvironmentObject var model: SettingsModel
    @Binding var isPresented: Bool
    @State private var name: String = ""
    @State private var key: String = ""
    @State private var layout: String = UiWorkspace.tilesLayout
    @State private var monitor: Int? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("New Workspace").font(.title2.weight(.semibold))
            Text("Give it a short name, like a number, a letter or a few words such as \"Web\" or \"3D printing\".")
                .foregroundColor(.secondary)
            TextField("Name", text: $name)
                .textFieldStyle(.roundedBorder)
            KeyPicker(workspace: name, key: $key)
            LayoutPicker(layout: $layout)
            MonitorPicker(monitor: $monitor)
            if let error = trimmedName.isEmpty ? nil : model.validateNewWorkspaceName(trimmedName) {
                Text(error).foregroundColor(.red).font(.callout)
            }
            HStack {
                Spacer()
                Button("Cancel") { isPresented = false }.keyboardShortcut(.cancelAction)
                Button("Create") {
                    model.addWorkspace(name: trimmedName, key: key.isEmpty ? nil : key, layout: layout, monitor: monitor)
                    isPresented = false
                }
                .keyboardShortcut(.defaultAction)
                .disabled(trimmedName.isEmpty || model.validateNewWorkspaceName(trimmedName) != nil)
            }
        }
        .padding(20)
        .frame(width: 440)
        .onAppear {
            // Suggest the first free key
            let used = Set(model.workspaceRows.compactMap(\.key))
            key = uiWorkspaceKeyChoices.first { !used.contains($0) } ?? ""
        }
    }

    private var trimmedName: String { workspaceName(fromUserInput: name) }
}

struct KeyPicker: View {
    @EnvironmentObject var model: SettingsModel
    let workspace: String
    @Binding var key: String

    var body: some View {
        let modifier = model.effectiveWorkspaceModifier
        VStack(alignment: .leading, spacing: 6) {
            Picker("Shortcut key", selection: $key) {
                Text("None").tag("")
                ForEach(uiWorkspaceKeyChoices, id: \.self) { k in
                    Text(label(for: k)).tag(k)
                }
            }
            if !key.isEmpty {
                Text("\(prettyShortcut("\(modifier)-\(key)")) will switch to this workspace. \(prettyShortcut("\(modifier)-shift-\(key)")) will move the focused window to it.")
                    .font(.callout)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let owner = model.workspaceRows.first(where: { $0.key == key && $0.name != workspace }) {
                    Text("This key is used by workspace \(workspaceDisplayName(owner.name)). It will be moved to this one.")
                        .font(.callout).foregroundColor(.orange)
                }
                if let conflict = model.conflictingShortcut(forKey: key, modifier: modifier) {
                    Text("Heads up: \(conflict). That shortcut will be replaced.")
                        .font(.callout).foregroundColor(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func label(for k: String) -> String {
        let owner = model.workspaceRows.first { $0.key == k && $0.name != workspace }
        return prettyShortcut("\(model.effectiveWorkspaceModifier)-\(k)") + (owner.map { "   (used by \(workspaceDisplayName($0.name)))" } ?? "")
    }
}

struct LayoutPicker: View {
    @Binding var layout: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Picker("Layout", selection: $layout) {
                Text("Tiles").tag(UiWorkspace.tilesLayout)
                Text("Accordion").tag("accordion")
                Text("Floating").tag(UiWorkspace.floatingLayout)
            }
            .pickerStyle(.segmented)
            Text(explanation)
                .font(.callout)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var explanation: String {
        switch layout {
            case "accordion": "Windows are stacked on top of each other, with a little peek of each."
            case UiWorkspace.floatingLayout: "Nothing is tiled. Every window here floats and you move and resize it yourself, like normal macOS."
            default: "Windows are placed side by side and fill the screen."
        }
    }
}

let monitorRankNames = ["Main", "Second", "Third", "Fourth"]

struct MonitorPicker: View {
    @Binding var monitor: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Picker("Monitor", selection: $monitor) {
                Text("Any").tag(Int?.none)
                ForEach(monitorRankNames.indices, id: \.self) { Text(monitorRankNames[$0]).tag(Int?.some($0 + 1)) }
            }
            .pickerStyle(.segmented)
            Text(monitorExplanation(monitor, monitorNames: sortedByRank(globalUnsortedMonitorInfos).map(\.name)))
                .font(.callout)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

func monitorExplanation(_ rank: Int?, monitorNames: [String]) -> String {
    guard let rank else { return "Opens on whichever monitor you're using." }
    let index = min(rank, monitorNames.count) - 1
    guard let name = monitorNames.getOrNil(atIndex: index) else { return "" }
    return rank <= monitorNames.count
        ? "Always on \(name)."
        : "That monitor isn't connected, so it's on \(name) (\(monitorRankNames[index].lowercased())) for now."
}
