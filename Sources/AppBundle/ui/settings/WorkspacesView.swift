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
        let rows = model.workspaceRows.sorted { barWorkspaceOrder($0.name, $1.name) }
        return VStack(alignment: .leading, spacing: 12) {
            PageHeader(title: "Workspaces")
            toolbar(rows)
            ForEach(rows) { row in
                WorkspaceCard(row: row)
            }
        }
        .padding(24)
    }

    private func scrollToRenamed(_ proxy: ScrollViewProxy, _ workspace: String?) {
        if let workspace { proxy.scrollTo(workspace) }
    }

    private func toolbar(_ rows: [SettingsWorkspaceRow]) -> some View {
        let allExpanded = rows.allSatisfy { model.expandedWorkspaces.contains($0.name) }
        return HStack(spacing: 16) {
            Button {
                showNewWorkspaceSheet = true
            } label: {
                Label("New Workspace", systemImage: "plus")
            }
            .buttonStyle(.borderedProminent)
            Button(allExpanded ? "Collapse All" : "Expand All") {
                withAnimation(.easeInOut(duration: 0.2)) {
                    model.expandedWorkspaces = allExpanded ? [] : Set(rows.map(\.name))
                }
            }
            Spacer()
            Picker("Shortcut modifier", selection: Binding(get: { model.effectiveWorkspaceModifier }, set: { model.setWorkspaceModifier($0) })) {
                ForEach(modifierChoices, id: \.self) { mod in
                    Text("\(prettyModifiers(mod))  (\(mod))").tag(mod)
                }
            }
            .frame(maxWidth: 260)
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

    private var isExpanded: Bool { model.expandedWorkspaces.contains(row.name) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            if isExpanded {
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
                setting("Apps") { apps }
            }
        }
        .padding(isExpanded ? 16 : 12)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.secondary.opacity(0.25), lineWidth: 1))
        .sheet(isPresented: $showAddApp) {
            AppPickerSheet(mode: .assign(presetWorkspace: row.name), isPresented: $showAddApp)
        }
        .confirmationDialog("Delete workspace \(workspaceDisplayName(row.name))?", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive) { model.removeWorkspace(row.name) }
        } message: {
            Text("Its windows move to \(workspaceDisplayName(model.workspaceAfterRemoving(row.name) ?? "")).")
        }
    }

    private func toggleExpanded() {
        withAnimation(.easeInOut(duration: 0.2)) {
            if isExpanded {
                model.expandedWorkspaces.remove(row.name)
            } else {
                model.expandedWorkspaces.insert(row.name)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button(action: toggleExpanded) {
                Image(systemName: "chevron.right")
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .foregroundColor(.secondary)
                    .frame(width: 16, height: 16)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isExpanded ? "Collapse \(workspaceDisplayName(row.name))" : "Expand \(workspaceDisplayName(row.name))")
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
            if !isExpanded { summary }
            // Clicking the empty part of the header also expands or collapses it
            Color.clear.frame(maxWidth: .infinity, minHeight: 20).contentShape(Rectangle()).onTapGesture(perform: toggleExpanded)
            Button("Go to Workspace") { model.focusWorkspace(row.name) }.fixedSize()
            Button("Delete…", role: .destructive) { confirmDelete = true }
                .disabled(model.workspaceAfterRemoving(row.name) == nil)
        }
    }

    private var summary: some View {
        HStack(spacing: 8) {
            if let key = row.key {
                KeyBadge(text: prettyShortcut("\(model.effectiveWorkspaceModifier)-\(key)"))
            }
            Text(layoutTitle(row.layout)).foregroundColor(.secondary)
            let rules = model.appRules(forWorkspace: row.name)
            HStack(spacing: 2) {
                ForEach(rules.prefix(8)) { rule in
                    AppIconView(bundlePath: nil, appId: rule.appId, size: 18).help(rule.appName)
                }
                if rules.count > 8 { Text("+\(rules.count - 8)").font(.caption).foregroundColor(.secondary) }
            }
        }
    }

    private func setting(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text(title).foregroundColor(.secondary).frame(width: 80, alignment: .trailing)
            VStack(alignment: .leading, spacing: 6, content: content)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder private var apps: some View {
        let rules = model.appRules(forWorkspace: row.name)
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
                    .help("Applies to new windows")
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
            TextField("Name, like 3 or Web", text: $name)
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
                if let owner = model.workspaceRows.first(where: { $0.key == key && $0.name != workspace }) {
                    Text("Moves from \(workspaceDisplayName(owner.name)).")
                        .font(.callout).foregroundColor(.orange)
                }
                if let conflict = model.conflictingShortcut(forKey: key, modifier: modifier) {
                    Text("Replaces: \(conflict).")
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
        Picker("Layout", selection: $layout) {
            Text(layoutTitle(UiWorkspace.tilesLayout)).tag(UiWorkspace.tilesLayout)
            Text(layoutTitle("accordion")).tag("accordion")
            Text(layoutTitle(UiWorkspace.floatingLayout)).tag(UiWorkspace.floatingLayout)
        }
        .pickerStyle(.segmented)
    }
}

func layoutTitle(_ layout: String) -> String {
    switch layout {
        case "accordion": "Accordion"
        case UiWorkspace.floatingLayout: "Floating"
        default: "Tiles"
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
            if monitor != nil {
                Text(monitorExplanation(monitor, monitorNames: sortedByRank(globalUnsortedMonitorInfos).map(\.name)))
                    .font(.callout)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

func monitorExplanation(_ rank: Int?, monitorNames: [String]) -> String {
    guard let rank else { return "" }
    let index = min(rank, monitorNames.count) - 1
    guard let name = monitorNames.getOrNil(atIndex: index) else { return "" }
    return rank <= monitorNames.count
        ? "Always on \(name)."
        : "That monitor isn't connected, so it's on \(name) (\(monitorRankNames[index].lowercased())) for now."
}
