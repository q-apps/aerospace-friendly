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
                PageHeader(
                    title: "Apps in Workspaces",
                    subtitle: "Choose which workspace an app's windows open in. New windows of these apps go straight to their workspace.",
                )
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
                    Text("Your config file also has \(handWrittenRulesCount) hand-written window rule(s). The assignments above take priority over them.")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
                Text("Tip: you can also add apps to a workspace on the Workspaces page.")
                    .font(.footnote)
                    .foregroundColor(.secondary)

                Divider().padding(.vertical, 8)

                PageHeader(
                    title: "Always Floating Apps",
                    subtitle: "These apps are never tiled, in any workspace. Good for small tools like calculators, music players or chat pop-ups.",
                )
                HStack {
                    Button {
                        showAddFloatingSheet = true
                    } label: {
                        Label("Add a Floating App", systemImage: "plus")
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
            Text("For example, put your browser on workspace 1 and your chat apps on workspace 2.")
                .foregroundColor(.secondary)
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
            .help("Floating windows aren't tiled. Good for small utility apps.")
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
}

struct AppPickerSheet: View {
    @EnvironmentObject var model: SettingsModel
    let mode: AppPickerMode
    @Binding var isPresented: Bool
    @State private var search = ""
    @State private var selected: PickableApp? = nil
    @State private var workspace = ""
    @State private var floating = false
    @State private var moveNow = true
    @State private var extraApps: [PickableApp] = []

    private var isFloatingMode: Bool {
        if case .floating = mode { return true } else { return false }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(isFloatingMode ? "Always Float an App" : "Assign an App to a Workspace").font(.title2.weight(.semibold))
            HStack {
                TextField("Search running apps", text: $search).textFieldStyle(.roundedBorder)
                Button("Choose from Applications…") { chooseFromDisk() }
            }
            List(filteredApps, selection: Binding(get: { selected?.id }, set: { id in selected = allApps.first { $0.id == id } })) { app in
                HStack {
                    AppIconView(bundlePath: app.bundlePath, appId: app.appId, size: 20)
                    Text(app.name)
                    Spacer()
                    if model.isAlwaysFloating(app.appId) {
                        Text("floating").font(.caption).foregroundColor(.secondary)
                    }
                    if let rule = model.appRule(for: app.appId) {
                        Text("on \(workspaceDisplayName(rule.workspace))").font(.caption).foregroundColor(.secondary)
                    }
                }
                .tag(app.id)
            }
            .frame(minHeight: 240)
            if !isFloatingMode {
                HStack {
                    Picker("Open in workspace", selection: $workspace) {
                        ForEach(model.workspaceRows.map(\.name), id: \.self) { Text(workspaceDisplayName($0)).tag($0) }
                    }
                    .frame(width: 260)
                    Toggle("Floating", isOn: $floating)
                }
            }
            Toggle(isFloatingMode ? "Also float its windows that are already open" : "Also move its windows that are already open", isOn: $moveNow)
            HStack {
                Spacer()
                Button("Cancel") { isPresented = false }.keyboardShortcut(.cancelAction)
                Button(isFloatingMode ? "Add" : "Assign") {
                    if let selected {
                        if isFloatingMode {
                            model.addFloatingApp(appId: selected.appId, appName: selected.name, applyToOpenWindowsNow: moveNow)
                        } else if !workspace.isEmpty {
                            model.setAppRule(appId: selected.appId, appName: selected.name, workspace: workspace, floating: floating, moveOpenWindowsNow: moveNow)
                        }
                    }
                    isPresented = false
                }
                .keyboardShortcut(.defaultAction)
                .disabled(selected == nil || (!isFloatingMode && workspace.isEmpty))
            }
        }
        .padding(20)
        .frame(width: 520, height: 520)
        .onAppear {
            if case .assign(let preset?) = mode {
                workspace = preset
            } else {
                let names = model.workspaceRows.map(\.name)
                workspace = model.live.first { $0.isFocused && names.contains($0.name) }?.name ?? names.first ?? ""
            }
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
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url, let bundle = Bundle(url: url), let id = bundle.bundleIdentifier else { return }
        let name = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
            ?? url.deletingPathExtension().lastPathComponent
        let app = PickableApp(appId: id, name: name, bundlePath: url.path)
        extraApps.append(app)
        selected = app
        search = ""
    }
}
