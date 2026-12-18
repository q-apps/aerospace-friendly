import AppKit
import Common
import SwiftUI
import UniformTypeIdentifiers

struct AppRulesView: View {
    @EnvironmentObject var model: SettingsModel
    @State private var showAddSheet = false
    @State private var showAddFloatingSheet = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PageHeader(title: "Apps in Workspaces")
                HStack {
                    Button {
                        showAddSheet = true
                    } label: {
                        Label("Assign an App", systemImage: "plus")
                    }
                    .buttonStyle(.borderedProminent)
                    Spacer()
                }
                if model.settings.appRules.isEmpty {
                    emptyState
                } else {
                    VStack(spacing: 0) {
                        ForEach(model.settings.appRules) { rule in
                            AppRuleRow(rule: rule)
                            if rule != model.settings.appRules.last { Divider() }
                        }
                    }
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
                }
                if handWrittenRulesCount > 0 {
                    Text("+ \(handWrittenRulesCount) rule(s) from your config file")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }

                Divider().padding(.vertical, 8)

                PageHeader(title: "Always Floating Apps")
                HStack {
                    Button {
                        showAddFloatingSheet = true
                    } label: {
                        Label("Add Floating Apps", systemImage: "plus")
                    }
                    Spacer()
                }
                if model.settings.floatingApps.isEmpty {
                    Text("No floating apps yet.")
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(20)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
                } else {
                    VStack(spacing: 0) {
                        ForEach(model.settings.floatingApps) { app in
                            HStack(spacing: 12) {
                                AppIconView(bundlePath: nil, appId: app.appId, size: 28)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(app.appName).font(.headline)
                                    Text(app.appId).font(.caption).foregroundColor(.secondary)
                                }
                                Spacer()
                                Button {
                                    model.removeFloatingApp(app.appId)
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .buttonStyle(.borderless)
                                .help("Let \(app.appName) be tiled again")
                            }
                            .padding(12)
                            if app != model.settings.floatingApps.last { Divider() }
                        }
                    }
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
                }
            }
            .padding(24)
        }
        .sheet(isPresented: $showAddSheet) {
            AppPickerSheet(mode: .assign(presetWorkspace: nil), isPresented: $showAddSheet)
        }
        .sheet(isPresented: $showAddFloatingSheet) {
            AppPickerSheet(mode: .floating, isPresented: $showAddFloatingSheet)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "app.badge.checkmark").font(.system(size: 36)).foregroundColor(.secondary)
            Text("No apps assigned yet").font(.headline)
        }
        .frame(maxWidth: .infinity)
        .padding(32)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
    }

    private var handWrittenRulesCount: Int {
        _ = model.configGeneration
        return max(0, config.onWindowDetected.count - model.settings.appRules.count)
    }
}

struct AppRuleRow: View {
    @EnvironmentObject var model: SettingsModel
    let rule: UiAppRule

    var body: some View {
        HStack(spacing: 12) {
            AppIconView(bundlePath: nil, appId: rule.appId, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(rule.appName).font(.headline)
                Text(rule.appId).font(.caption).foregroundColor(.secondary)
            }
            Spacer()
            Picker("Workspace", selection: Binding(
                get: { rule.workspace },
                set: { model.setAppRule(appId: rule.appId, appName: rule.appName, workspace: $0, floating: rule.floating, moveOpenWindowsNow: false) },
            )) {
                ForEach(workspaceChoices, id: \.self) { Text(workspaceDisplayName($0)).tag($0) }
            }
            .frame(width: 180)
            Toggle("Floating", isOn: Binding(
                get: { rule.floating },
                set: { model.setAppRule(appId: rule.appId, appName: rule.appName, workspace: rule.workspace, floating: $0, moveOpenWindowsNow: false) },
            ))
            .help("Not tiled")
            Button {
                model.removeAppRule(rule.appId)
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .help("Remove this assignment")
        }
        .padding(12)
    }

    private var workspaceChoices: [String] {
        let names = model.workspaceRows.map(\.name)
        return names.contains(rule.workspace) ? names : names + [rule.workspace]
    }
}

struct PickableApp: Hashable, Identifiable {
    let appId: String
    let name: String
    let bundlePath: String?
    var id: String { appId }
}

enum AppPickerMode {
    case assign(presetWorkspace: String?)
    case floating
    /// Apps that show the window title in the bar
    case barTitles
}

struct AppPickerSheet: View {
    @EnvironmentObject var model: SettingsModel
    let mode: AppPickerMode
    @Binding var isPresented: Bool
    @State private var search = ""
    @State private var selectedIds: Set<String> = []
    @State private var workspace = ""
    @State private var floating = false
    @State private var moveNow = true
    @State private var extraApps: [PickableApp] = []

    private var isAssignMode: Bool {
        if case .assign = mode { return true } else { return false }
    }

    /// Several apps can be picked at once, except when assigning an app to a workspace
    private var allowsMultipleSelection: Bool { !isAssignMode }

    private var selectedApps: [PickableApp] { allApps.filter { selectedIds.contains($0.id) } }

    private var title: String {
        switch mode {
            case .assign: "Assign an App to a Workspace"
            case .floating: "Always Float Apps"
            case .barTitles: "Show Window Titles in the Bar"
        }
    }

    private var confirmTitle: String {
        if isAssignMode { return "Assign" }
        let count = selectedIds.count
        return count > 1 ? "Add \(count) Apps" : "Add"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.title2.weight(.semibold))
            HStack {
                TextField("Search running apps", text: $search).textFieldStyle(.roundedBorder)
                Button("Choose from Applications…") { chooseFromDisk() }
            }
            List(filteredApps, selection: selection) { app in
                HStack {
                    if allowsMultipleSelection {
                        Toggle(app.name, isOn: isSelected(app)).toggleStyle(.checkbox).labelsHidden()
                    }
                    AppIconView(bundlePath: app.bundlePath, appId: app.appId, size: 20)
                    Text(app.name)
                    Spacer()
                    if let note = note(for: app) {
                        Text(note).font(.caption).foregroundColor(.secondary)
                    }
                }
                .tag(app.id)
            }
            .frame(minHeight: 240)
            if isAssignMode {
                HStack {
                    Picker("Open in workspace", selection: $workspace) {
                        ForEach(model.workspaceRows.map(\.name), id: \.self) { Text(workspaceDisplayName($0)).tag($0) }
                    }
                    .frame(width: 260)
                    Toggle("Floating", isOn: $floating)
                }
            }
            switch mode {
                case .assign: Toggle("Also move its windows that are already open", isOn: $moveNow)
                case .floating: Toggle("Also float their windows that are already open", isOn: $moveNow)
                case .barTitles: EmptyView()
            }
            HStack {
                if allowsMultipleSelection && !selectedIds.isEmpty {
                    Text("\(selectedIds.count) selected").foregroundColor(.secondary)
                    Button("Clear") { selectedIds = [] }.buttonStyle(.link)
                }
                Spacer()
                Button("Cancel") { isPresented = false }.keyboardShortcut(.cancelAction)
                Button(confirmTitle) {
                    confirm()
                    isPresented = false
                }
                .keyboardShortcut(.defaultAction)
                .disabled(selectedIds.isEmpty || (isAssignMode && workspace.isEmpty))
            }
        }
        .padding(20)
        .frame(width: 520, height: 540)
        .onAppear {
            if case .assign(let preset?) = mode {
                workspace = preset
            } else {
                let names = model.workspaceRows.map(\.name)
                workspace = model.live.first { $0.isFocused && names.contains($0.name) }?.name ?? names.first ?? ""
            }
        }
    }

    private func confirm() {
        let apps = selectedApps.map { UiApp(appId: $0.appId, appName: $0.name) }
        switch mode {
            case .assign:
                if let app = apps.first, !workspace.isEmpty {
                    model.setAppRule(appId: app.appId, appName: app.appName, workspace: workspace, floating: floating, moveOpenWindowsNow: moveNow)
                }
            case .floating: model.addFloatingApps(apps, applyToOpenWindowsNow: moveNow)
            case .barTitles: model.addBarTitleApps(apps)
        }
    }

    /// Multiple selection: click (or Cmd-click) rows or tick their checkboxes. Single selection: the last clicked row
    private var selection: Binding<Set<String>> {
        Binding(
            get: { selectedIds },
            set: { new in
                if allowsMultipleSelection {
                    selectedIds = new
                } else {
                    let added = new.subtracting(selectedIds)
                    selectedIds = Set((added.isEmpty ? new : added).prefix(1))
                }
            },
        )
    }

    private func isSelected(_ app: PickableApp) -> Binding<Bool> {
        Binding(
            get: { selectedIds.contains(app.id) },
            set: { if $0 { selectedIds.insert(app.id) } else { selectedIds.remove(app.id) } },
        )
    }

    private func note(for app: PickableApp) -> String? {
        switch mode {
            case .assign, .floating:
                var notes: [String] = []
                if model.isAlwaysFloating(app.appId) { notes.append("floating") }
                if let rule = model.appRule(for: app.appId) { notes.append("on \(workspaceDisplayName(rule.workspace))") }
                return notes.isEmpty ? nil : notes.joined(separator: ", ")
            case .barTitles:
                return model.settings.bar.titleApps.contains { $0.appId == app.appId } ? "shows title" : nil
        }
    }

    private var runningApps: [PickableApp] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { app in
                guard let id = app.bundleIdentifier, id != Bundle.main.bundleIdentifier else { return nil }
                return PickableApp(appId: id, name: app.localizedName ?? id, bundlePath: app.bundleURL?.path)
            }
    }

    private var allApps: [PickableApp] {
        var seen = Set<String>()
        return (extraApps + runningApps)
            .filter { seen.insert($0.appId).inserted }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private var filteredApps: [PickableApp] {
        let q = search.trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? allApps : allApps.filter { $0.name.localizedCaseInsensitiveContains(q) || $0.appId.localizedCaseInsensitiveContains(q) }
    }

    private func chooseFromDisk() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(filePath: "/Applications")
        panel.allowsMultipleSelection = allowsMultipleSelection
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK else { return }
        let picked = panel.urls.compactMap { url -> PickableApp? in
            guard let bundle = Bundle(url: url), let id = bundle.bundleIdentifier else { return nil }
            let name = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
                ?? url.deletingPathExtension().lastPathComponent
            return PickableApp(appId: id, name: name, bundlePath: url.path)
        }
        if picked.isEmpty { return }
        extraApps.append(contentsOf: picked)
        if allowsMultipleSelection {
            selectedIds.formUnion(picked.map(\.id))
        } else {
            selectedIds = [picked.last.orDie().id]
        }
        search = ""
    }
}
