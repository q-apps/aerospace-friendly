import AppKit
import Common
import SwiftUI
import UniformTypeIdentifiers

struct WorkspacesView: View {
    @EnvironmentObject var model: SettingsModel
    @State private var showNewWorkspaceSheet = false
    @State private var editKeyFor: String? = nil
    @State private var configureWorkspace: String? = nil

    private let columns = [GridItem(.adaptive(minimum: 250, maximum: 400), spacing: 14, alignment: .top)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PageHeader(
                    title: "Workspaces",
                    subtitle: "Every workspace and the windows that are in it right now. Drag a window onto another workspace to move it, " +
                        "click it to jump to it, or right-click it for more options.",
                )
                toolbar
                LazyVGrid(columns: columns, alignment: .leading, spacing: 14) {
                    ForEach(cards, id: \.name) { card in
                        WorkspaceCard(card: card, modifier: model.effectiveWorkspaceModifier, editKeyFor: $editKeyFor, configureWorkspace: $configureWorkspace)
                    }
                }
            }
            .padding(24)
        }
        .sheet(isPresented: $showNewWorkspaceSheet) {
            NewWorkspaceSheet(isPresented: $showNewWorkspaceSheet)
        }
        .sheet(item: Binding(get: { editKeyFor.map(IdentifiableString.init) }, set: { editKeyFor = $0?.value })) { item in
            WorkspaceKeySheet(workspace: item.value, isPresented: Binding(get: { editKeyFor != nil }, set: { if !$0 { editKeyFor = nil } }))
        }
        .sheet(item: Binding(get: { configureWorkspace.map(IdentifiableString.init) }, set: { configureWorkspace = $0?.value })) { item in
            WorkspaceSettingsSheet(workspace: item.value, isPresented: Binding(get: { configureWorkspace != nil }, set: { if !$0 { configureWorkspace = nil } }))
        }
    }

    private var toolbar: some View {
        HStack(spacing: 16) {
            Button {
                showNewWorkspaceSheet = true
            } label: {
                Label("New Workspace", systemImage: "plus")
            }
            .buttonStyle(.borderedProminent)
            Toggle("Hide empty workspaces", isOn: $model.hideEmptyWorkspaces)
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

    struct Card: Hashable {
        let name: String
        let key: String?
        let layout: String?
        let live: LiveWorkspace?
        let isPersistent: Bool
    }

    private var cards: [Card] {
        let rows = model.workspaceRows
        let liveByName = Dictionary(model.live.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })
        var result = rows.map { Card(name: $0.name, key: $0.key, layout: $0.layout, live: liveByName[$0.name], isPersistent: true) }
        let known = Set(rows.map(\.name))
        // Workspaces that exist right now but are not in the list (e.g. created by a shortcut from the config file)
        result += model.live.filter { !known.contains($0.name) }.map { Card(name: $0.name, key: nil, layout: nil, live: $0, isPersistent: false) }
        if model.hideEmptyWorkspaces {
            result = result.filter { !($0.live?.windows.isEmpty ?? true) || $0.live?.isVisible == true }
        }
        return result
    }
}

private struct IdentifiableString: Identifiable {
    let value: String
    var id: String { value }
}

func prettyModifiers(_ modifiers: String) -> String {
    prettyShortcut(modifiers + "-x").dropLast().description
}

struct WorkspaceCard: View {
    @EnvironmentObject var model: SettingsModel
    let card: WorkspacesView.Card
    let modifier: String
    @Binding var editKeyFor: String?
    @Binding var configureWorkspace: String?
    @State private var isDropTargeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            Divider()
            if let windows = card.live?.windows, !windows.isEmpty {
                ForEach(windows) { window in
                    WindowRow(window: window, workspace: card.name)
                }
            } else {
                Text("No windows. Drop one here.")
                    .font(.callout)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 34, alignment: .center)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(isDropTargeted ? Color.accentColor.opacity(0.18) : Color(nsColor: .controlBackgroundColor)),
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(card.live?.isFocused == true ? Color.accentColor : Color.secondary.opacity(0.25), lineWidth: card.live?.isFocused == true ? 2 : 1),
        )
        .onDrop(of: [UTType.plainText], isTargeted: $isDropTargeted) { providers in
            guard let provider = providers.first else { return false }
            let target = card.name
            _ = provider.loadObject(ofClass: NSString.self) { object, _ in
                guard let str = object as? NSString, let id = UInt64(str as String) else { return }
                Task.startUnstructured { @MainActor in
                    SettingsModel.shared.moveWindow(id, toWorkspace: target)
                }
            }
            return true
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            Text(card.name)
                .font(.title2.weight(.bold))
            if let key = card.key {
                KeyBadge(text: prettyShortcut("\(modifier)-\(key)"))
                    .help("Press \(prettyShortcut("\(modifier)-\(key)")) to go here, \(prettyShortcut("\(modifier)-shift-\(key)")) to send the focused window here")
            }
            if let layout = card.layout {
                Label(layoutTitle(layout), systemImage: layoutIcon(layout))
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .labelStyle(.iconOnly)
                    .help(layoutTitle(layout))
            }
            if card.live?.isVisible == true {
                Text(card.live?.isFocused == true ? "Focused" : "Visible")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Capsule().fill(Color.accentColor.opacity(0.2)))
            }
            Spacer()
            Button {
                model.focusWorkspace(card.name)
            } label: {
                Image(systemName: "arrow.right.circle")
            }
            .buttonStyle(.borderless)
            .help("Go to workspace \(card.name)")
            Button {
                configureWorkspace = card.name
            } label: {
                Image(systemName: "slider.horizontal.3")
            }
            .buttonStyle(.borderless)
            .help("Configure workspace \(card.name)")
            .disabled(!card.isPersistent)
            Menu {
                Button("Go to workspace") { model.focusWorkspace(card.name) }
                if card.isPersistent {
                    Button("Configure workspace…") { configureWorkspace = card.name }
                }
                Button(card.key == nil ? "Add keyboard shortcut…" : "Change keyboard shortcut…") { editKeyFor = card.name }
                if card.key != nil {
                    Button("Remove keyboard shortcut") { model.setWorkspaceKey(card.name, key: nil) }
                }
                Divider()
                if card.isPersistent {
                    Button("Delete workspace") { model.removeWorkspace(card.name) }
                } else {
                    Button("Keep this workspace in the list") { model.addWorkspace(name: card.name, key: nil) }
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
    }
}

struct WindowRow: View {
    @EnvironmentObject var model: SettingsModel
    let window: LiveWindow
    let workspace: String

    var body: some View {
        HStack(spacing: 8) {
            AppIconView(bundlePath: window.bundlePath, appId: window.appId, size: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(window.appName).font(.callout.weight(.medium)).lineLimit(1)
                if !window.title.isEmpty && window.title != window.appName {
                    Text(window.title).font(.caption).foregroundColor(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            if window.isFloating {
                Image(systemName: "rectangle.on.rectangle").foregroundColor(.secondary).help("Floating window")
            }
            if let rule = model.appRule(for: window.appId) {
                Image(systemName: "pin.fill")
                    .foregroundColor(.secondary)
                    .help("\(window.appName) always opens in workspace \(rule.workspace)")
            }
        }
        .padding(.vertical, 3)
        .padding(.horizontal, 6)
        .background(RoundedRectangle(cornerRadius: 6).fill(window.isFocused ? Color.accentColor.opacity(0.15) : Color.clear))
        .contentShape(Rectangle())
        .onTapGesture { model.focusWindow(window.id) }
        .onDrag { NSItemProvider(object: String(window.id) as NSString) }
        .contextMenu {
            Button("Focus this window") { model.focusWindow(window.id) }
            Menu("Move to workspace") {
                ForEach(model.workspaceRows.map(\.name).filter { $0 != workspace }, id: \.self) { name in
                    Button(name) { model.moveWindow(window.id, toWorkspace: name) }
                }
            }
            Divider()
            if let appId = window.appId {
                if model.appRule(for: appId)?.workspace == workspace {
                    Button("Stop always opening \(window.appName) here") { model.removeAppRule(appId) }
                } else {
                    Button("Always open \(window.appName) in workspace \(workspace)") {
                        model.setAppRule(appId: appId, appName: window.appName, workspace: workspace, floating: false, moveOpenWindowsNow: false)
                    }
                }
            }
            Button(window.isFloating ? "Tile this window" : "Make this window float") { model.toggleFloating(window.id) }
            if let appId = window.appId {
                if model.isAlwaysFloating(appId) {
                    Button("Stop always floating \(window.appName)") { model.removeFloatingApp(appId) }
                } else {
                    Button("Always float \(window.appName), in every workspace") {
                        model.addFloatingApp(appId: appId, appName: window.appName, applyToOpenWindowsNow: true)
                    }
                }
            }
        }
    }
}

struct NewWorkspaceSheet: View {
    @EnvironmentObject var model: SettingsModel
    @Binding var isPresented: Bool
    @State private var name: String = ""
    @State private var key: String = ""
    @State private var layout: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("New Workspace").font(.title2.weight(.semibold))
            Text("Give it a short name, like a number, a letter or a word such as \"Web\" or \"Code\".")
                .foregroundColor(.secondary)
            TextField("Name", text: $name)
                .textFieldStyle(.roundedBorder)
            KeyPicker(workspace: name, key: $key)
            LayoutPicker(layout: $layout)
            if let error = trimmedName.isEmpty ? nil : model.validateNewWorkspaceName(trimmedName) {
                Text(error).foregroundColor(.red).font(.callout)
            }
            HStack {
                Spacer()
                Button("Cancel") { isPresented = false }.keyboardShortcut(.cancelAction)
                Button("Create") {
                    model.addWorkspace(name: trimmedName, key: key.isEmpty ? nil : key, layout: layout.isEmpty ? nil : layout)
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

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
}

struct WorkspaceKeySheet: View {
    @EnvironmentObject var model: SettingsModel
    let workspace: String
    @Binding var isPresented: Bool
    @State private var key: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Keyboard shortcut for \(workspace)").font(.title2.weight(.semibold))
            KeyPicker(workspace: workspace, key: $key)
            HStack {
                Spacer()
                Button("Cancel") { isPresented = false }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    model.setWorkspaceKey(workspace, key: key.isEmpty ? nil : key)
                    isPresented = false
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 440)
        .onAppear {
            key = model.workspaceRows.first { $0.name == workspace }?.key ?? ""
        }
    }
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
                    Text("This key is used by workspace \(owner.name). It will be moved to this one.")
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
        return prettyShortcut("\(model.effectiveWorkspaceModifier)-\(k)") + (owner.map { "   (used by \($0.name))" } ?? "")
    }
}

func layoutTitle(_ layout: String?) -> String {
    switch layout {
        case "tiles": "Tiles"
        case "accordion": "Accordion"
        case UiWorkspace.floatingLayout: "Floating (no tiling)"
        default: "Default"
    }
}

func layoutIcon(_ layout: String?) -> String {
    switch layout {
        case "tiles": "rectangle.split.3x1"
        case "accordion": "rectangle.stack"
        case UiWorkspace.floatingLayout: "macwindow.on.rectangle"
        default: "rectangle.split.3x1"
    }
}

struct LayoutPicker: View {
    @Binding var layout: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Picker("Layout", selection: $layout) {
                Text("Default").tag("")
                Text("Tiles").tag("tiles")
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
            case "tiles": "Windows are placed side by side and fill the screen."
            case "accordion": "Windows are stacked on top of each other, with a little peek of each."
            case UiWorkspace.floatingLayout: "Nothing is tiled. Every window here floats and you move and resize it yourself, like normal macOS."
            default: "Uses the layout from General settings."
        }
    }
}

struct WorkspaceSettingsSheet: View {
    @EnvironmentObject var model: SettingsModel
    let workspace: String
    @Binding var isPresented: Bool
    @State private var name: String = ""
    @State private var showAddApp = false
    @State private var confirmDelete = false

    private var row: SettingsWorkspaceRow? { model.workspaceRows.first { $0.name == workspace } }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Workspace \(workspace)").font(.title2.weight(.semibold))

            GroupBox("Name") {
                HStack {
                    TextField("Name", text: $name).textFieldStyle(.roundedBorder)
                    Button("Rename") {
                        model.renameWorkspace(workspace, to: trimmedName)
                        isPresented = false
                    }
                    .disabled(trimmedName == workspace || renameError != nil)
                }
                if let renameError, trimmedName != workspace {
                    Text(renameError).font(.callout).foregroundColor(.red).frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            GroupBox("Keyboard shortcut") {
                KeyPicker(workspace: workspace, key: Binding(
                    get: { row?.key ?? "" },
                    set: { model.setWorkspaceKey(workspace, key: $0.isEmpty ? nil : $0) },
                ))
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            GroupBox("Layout") {
                LayoutPicker(layout: Binding(
                    get: { row?.layout ?? "" },
                    set: { model.setWorkspaceLayout(workspace, layout: $0.isEmpty ? nil : $0) },
                ))
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            GroupBox("Apps that always open here") {
                VStack(alignment: .leading, spacing: 6) {
                    let rules = model.appRules(forWorkspace: workspace)
                    if rules.isEmpty {
                        Text("None yet.").foregroundColor(.secondary)
                    }
                    ForEach(rules) { rule in
                        HStack {
                            AppIconView(bundlePath: nil, appId: rule.appId, size: 20)
                            Text(rule.appName)
                            if rule.floating {
                                Text("floating").font(.caption).foregroundColor(.secondary)
                            }
                            Spacer()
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
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack {
                Button("Delete Workspace…", role: .destructive) { confirmDelete = true }
                Spacer()
                Button("Done") { isPresented = false }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 520)
        .onAppear { name = workspace }
        .sheet(isPresented: $showAddApp) {
            AppPickerSheet(mode: .assign(presetWorkspace: workspace), isPresented: $showAddApp)
        }
        .confirmationDialog("Delete workspace \(workspace)?", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive) {
                model.removeWorkspace(workspace)
                isPresented = false
            }
        } message: {
            Text("Its shortcut and app assignments are removed too. Windows in it stay open.")
        }
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var renameError: String? { trimmedName.isEmpty ? "Name can't be empty" : model.validateNewWorkspaceName(trimmedName) }
}
