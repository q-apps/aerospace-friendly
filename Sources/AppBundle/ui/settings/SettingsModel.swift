import AppKit
import Common
import SwiftUI

public let settingsWindowId = "\(aeroSpaceAppName).settingsView"

enum SettingsTab: String, CaseIterable, Identifiable, Hashable {
    case gettingStarted
    case workspaces
    case appRules
    case shortcuts
    case general

    var id: String { rawValue }

    var title: String {
        switch self {
            case .gettingStarted: "Getting Started"
            case .workspaces: "Workspaces"
            case .appRules: "Apps"
            case .shortcuts: "Keyboard Shortcuts"
            case .general: "General"
        }
    }

    var systemImage: String {
        switch self {
            case .gettingStarted: "sparkles"
            case .workspaces: "square.grid.3x3"
            case .appRules: "app.badge.checkmark"
            case .shortcuts: "keyboard"
            case .general: "gearshape"
        }
    }
}

struct LiveWindow: Hashable, Identifiable {
    let id: UInt64
    let appName: String
    let appId: String?
    let bundlePath: String?
    let title: String
    let isFloating: Bool
    let isFocused: Bool
}

struct LiveWorkspace: Hashable, Identifiable {
    let name: String
    let isFocused: Bool
    let isVisible: Bool
    let monitorName: String?
    let windows: [LiveWindow]
    var id: String { name }
}

struct SettingsWorkspaceRow: Hashable, Identifiable {
    let name: String
    let key: String?
    let layout: String?
    var id: String { name }
    var isFloating: Bool { layout == UiWorkspace.floatingLayout }
}

@MainActor
public final class SettingsModel: ObservableObject {
    @MainActor public static let shared = SettingsModel()

    @Published var settings: UiSettings = UiSettings()
    @Published var loadError: String? = nil
    @Published var saveError: String? = nil
    @Published var selectedTab: SettingsTab = .gettingStarted
    @Published var live: [LiveWorkspace] = []
    /// Bumped every time the config is reloaded, so that views that read the global `config` get re-rendered
    @Published var configGeneration: Int = 0
    /// Bumped every time somebody asks to show the Settings window
    @Published public var openRequest: Int = 0
    @Published var hideEmptyWorkspaces: Bool = UserDefaults.standard.bool(forKey: "settings.hideEmptyWorkspaces") {
        didSet { UserDefaults.standard.set(hideEmptyWorkspaces, forKey: "settings.hideEmptyWorkspaces") }
    }

    var isWindowVisible: Bool = false
    private var titleCache: [UInt64: String] = [:]
    private var titleFetchTask: Task<Void, Never>? = nil

    private init() {
        reloadSettingsFromDisk()
    }

    func open(_ tab: SettingsTab? = nil) {
        if let tab { selectedTab = tab }
        openRequest += 1
        NSApp.activate(ignoringOtherApps: true)
    }

    func reloadSettingsFromDisk() {
        switch loadUiSettings() {
            case .success(let s):
                settings = s
                loadError = nil
            case .failure(let msg):
                loadError = msg
        }
    }

    // MARK: - Saving

    /// Mutates the UI settings, saves them to disk and reloads the config so that they take effect immediately
    func update(_ mutate: (inout UiSettings) -> Void) {
        var copy = settings
        mutate(&copy)
        guard copy != settings else { return }
        settings = copy
        do {
            try saveUiSettings(copy)
            saveError = nil
        } catch {
            saveError = "Can't save \(uiSettingsUrl().path.singleQuoted): \(error.localizedDescription)"
            return
        }
        reloadConfig()
    }

    func reloadConfig() {
        Task.startUnstructured { @MainActor in
            if let token: RunSessionGuard = .isServerEnabled {
                _ = try? await runLightSession(.menuBarButton, token) {
                    _ = await reloadConfig_nonCancellable()
                }
            } else {
                _ = await reloadConfig_nonCancellable()
            }
            self.configGeneration += 1
            self.refreshLive()
        }
    }

    func appRules(forWorkspace name: String) -> [UiAppRule] {
        settings.appRules.filter { $0.workspace == name }
    }

    func resetAllUiSettings() {
        update { $0 = UiSettings() }
    }

    // MARK: - Workspaces

    /// The workspace list as the user sees it: either managed by the Settings window, or derived from the TOML config
    var workspaceRows: [SettingsWorkspaceRow] {
        _ = configGeneration
        if let managed = settings.managedWorkspaces {
            return managed.map { SettingsWorkspaceRow(name: $0.name, key: $0.key, layout: $0.layout) }
        }
        let keys = inferWorkspaceKeysFromConfig().keys
        return config.persistentWorkspaces.map { SettingsWorkspaceRow(name: $0, key: keys[$0], layout: nil) }
    }

    var effectiveWorkspaceModifier: String {
        settings.managedWorkspaces != nil ? settings.workspaceModifier : inferWorkspaceKeysFromConfig().modifier
    }

    /// Converts the TOML workspace list into a Settings-managed list, keeping the existing shortcuts
    private func adoptWorkspaces(_ s: inout UiSettings) {
        if !s.useConfigFileWorkspaces { return }
        let (modifier, keys) = inferWorkspaceKeysFromConfig()
        s.workspaceModifier = modifier
        s.workspaces = config.persistentWorkspaces.map { UiWorkspace(name: $0, key: keys[$0]) }
        s.useConfigFileWorkspaces = false
    }

    private func inferWorkspaceKeysFromConfig() -> (modifier: String, keys: [String: String]) {
        var countByModifier: [String: Int] = [:]
        var candidates: [(modifier: String, key: String, workspace: String)] = []
        for binding in (config.modes[mainModeId]?.bindings.values).map(Array.init) ?? [] {
            let command = binding.commands.shellOfCommandsDescription
            let parts = command.split(separator: " ").map(String.init)
            guard parts.count == 2, parts[0] == "workspace" else { continue }
            let notation = binding.descriptionWithKeyNotation.split(separator: "-").map(String.init)
            guard let key = notation.last, notation.count >= 2 else { continue }
            let modifier = notation.dropLast().joined(separator: "-")
            countByModifier[modifier, default: 0] += 1
            candidates.append((modifier, key, parts[1]))
        }
        let modifier = countByModifier.max { $0.value < $1.value }?.key ?? "alt"
        var keys: [String: String] = [:]
        for c in candidates where c.modifier == modifier && uiWorkspaceKeyChoices.contains(c.key) {
            keys[c.workspace] = c.key
        }
        return (modifier, keys)
    }

    func validateNewWorkspaceName(_ name: String) -> String? {
        if case .failure(let msg) = WorkspaceName.parse(name) { return msg }
        if name.contains("'") || name.contains("\"") || name.contains(";") || name.contains("|") || name.contains("&") {
            return "Please use letters, numbers, dashes or dots only"
        }
        if workspaceRows.contains(where: { $0.name == name }) { return "Workspace '\(name)' already exists" }
        return nil
    }

    func addWorkspace(name: String, key: String?, layout: String? = nil) {
        update { s in
            adoptWorkspaces(&s)
            if let key { // A key can only belong to one workspace
                for i in s.workspaces.indices where s.workspaces[i].key == key {
                    s.workspaces[i].key = nil
                }
            }
            s.workspaces.append(UiWorkspace(name: name, key: key, layout: layout))
        }
    }

    func removeWorkspace(_ name: String) {
        update { s in
            adoptWorkspaces(&s)
            s.workspaces.removeAll { $0.name == name }
            s.appRules.removeAll { $0.workspace == name }
        }
    }

    func renameWorkspace(_ name: String, to newName: String) {
        update { s in
            adoptWorkspaces(&s)
            for i in s.workspaces.indices where s.workspaces[i].name == name { s.workspaces[i].name = newName }
            for i in s.appRules.indices where s.appRules[i].workspace == name { s.appRules[i].workspace = newName }
        }
        // Workspaces are identified by name. Bring the open windows along, otherwise they are left in the old workspace
        guard let old = live.first(where: { $0.name == name }) else { return }
        runCommands(
            old.windows.map { "move-node-to-workspace --window-id \($0.id) \(newName)" } +
                (old.isFocused ? ["workspace \(newName)"] : []),
        )
    }

    func setWorkspaceKey(_ name: String, key: String?) {
        update { s in
            adoptWorkspaces(&s)
            for i in s.workspaces.indices {
                if s.workspaces[i].name == name {
                    s.workspaces[i].key = key
                } else if key != nil && s.workspaces[i].key == key {
                    s.workspaces[i].key = nil
                }
            }
        }
    }

    /// nil = default layout, "tiles", "accordion" or "floating"
    func setWorkspaceLayout(_ name: String, layout: String?) {
        update { s in
            adoptWorkspaces(&s)
            for i in s.workspaces.indices where s.workspaces[i].name == name { s.workspaces[i].layout = layout }
        }
    }

    func setWorkspaceModifier(_ modifier: String) {
        update { s in
            adoptWorkspaces(&s)
            s.workspaceModifier = modifier
        }
    }

    func useConfigFileWorkspaces(_ value: Bool) {
        update { s in
            if value {
                s.useConfigFileWorkspaces = true
            } else {
                adoptWorkspaces(&s)
            }
        }
    }

    // MARK: - Always-floating apps

    func addFloatingApp(appId: String, appName: String, applyToOpenWindowsNow: Bool) {
        update { s in
            if !s.floatingApps.contains(where: { $0.appId == appId }) {
                s.floatingApps.append(UiApp(appId: appId, appName: appName))
            }
        }
        if applyToOpenWindowsNow {
            let ids = live.flatMap(\.windows).filter { $0.appId == appId && !$0.isFloating }.map(\.id)
            runCommands(ids.map { "layout --window-id \($0) floating" })
        }
    }

    func removeFloatingApp(_ appId: String) {
        update { s in s.floatingApps.removeAll { $0.appId == appId } }
    }

    func isAlwaysFloating(_ appId: String?) -> Bool {
        guard let appId else { return false }
        return settings.floatingApps.contains { $0.appId == appId }
    }

    /// Which existing (non workspace) shortcut a given key would replace
    func conflictingShortcut(forKey key: String, modifier: String) -> String? {
        _ = configGeneration
        let ownCommands = Set(workspaceRows.map { "workspace \($0.name)" } + workspaceRows.map { "move-node-to-workspace \($0.name)" })
        let targets = [normalizeBinding("\(modifier)-\(key)"), normalizeBinding("\(modifier)-shift-\(key)")]
        for binding in (config.modes[mainModeId]?.bindings.values).map(Array.init) ?? [] {
            let command = binding.commands.shellOfCommandsDescription
            if ownCommands.contains(command) { continue }
            if workspaceTargetOfSimpleCommand(command) != nil { continue }
            if targets.contains(normalizeBinding(binding.descriptionWithKeyNotation)) {
                return "\(prettyShortcut(binding.descriptionWithKeyNotation)) currently does \"\(friendlyCommandDescription(command))\""
            }
        }
        return nil
    }

    // MARK: - App rules

    func setAppRule(appId: String, appName: String, workspace: String, floating: Bool, moveOpenWindowsNow: Bool) {
        update { s in
            if let i = s.appRules.firstIndex(where: { $0.appId == appId }) {
                s.appRules[i] = UiAppRule(appId: appId, appName: appName, workspace: workspace, floating: floating)
            } else {
                s.appRules.append(UiAppRule(appId: appId, appName: appName, workspace: workspace, floating: floating))
            }
            // Make sure the target workspace shows up in the list
            if !s.useConfigFileWorkspaces && !s.workspaces.contains(where: { $0.name == workspace }) {
                s.workspaces.append(UiWorkspace(name: workspace, key: nil))
            }
        }
        if moveOpenWindowsNow {
            let ids = live.flatMap(\.windows).filter { $0.appId == appId }.map(\.id)
            runCommands(ids.map { "move-node-to-workspace --window-id \($0) \(workspace)" })
        }
    }

    func removeAppRule(_ appId: String) {
        update { s in s.appRules.removeAll { $0.appId == appId } }
    }

    func appRule(for appId: String?) -> UiAppRule? {
        guard let appId else { return nil }
        return settings.appRules.first { $0.appId == appId }
    }

    // MARK: - Live state

    func refreshLiveIfVisible() {
        if isWindowVisible { refreshLive() }
    }

    func refreshLive() {
        let focus = globalFocus
        let focusedWindowId = focus.windowOrNil?.windowId.rawId
        var windowsToFetchTitles: [Window] = []
        live = Workspace.all.map { workspace in
            let windows = workspace.allLeafWindowsRecursive.map { window -> LiveWindow in
                let id = window.windowId.rawId
                if titleCache[id] == nil { windowsToFetchTitles.append(window) }
                return LiveWindow(
                    id: id,
                    appName: window.app.name ?? "Unknown app",
                    appId: window.app.rawAppBundleId,
                    bundlePath: window.app.bundlePath,
                    title: titleCache[id] ?? "",
                    isFloating: window.isFloating,
                    isFocused: id == focusedWindowId,
                )
            }
            return LiveWorkspace(
                name: workspace.name,
                isFocused: workspace == focus.workspace,
                isVisible: workspace.isVisible,
                monitorName: workspace.isVisible ? workspace.workspaceMonitorInfo.name : nil,
                windows: windows,
            )
        }
        // Window titles require asking the app, so they are fetched lazily
        titleFetchTask?.cancel()
        let allIds = Set(live.flatMap(\.windows).map(\.id))
        titleCache = titleCache.filter { allIds.contains($0.key) }
        if !windowsToFetchTitles.isEmpty {
            let pending = windowsToFetchTitles
            titleFetchTask = Task.startUnstructured { @MainActor in
                var changed = false
                for window in pending {
                    if Task.isCancelled { return }
                    if let title = try? await window.getTitle(.cancellable) {
                        self.titleCache[window.windowId.rawId] = title
                        changed = true
                    }
                }
                if changed && !Task.isCancelled { self.refreshLive() }
            }
        }
    }

    // MARK: - Commands

    func focusWorkspace(_ name: String) {
        runCommands(["workspace \(name)"])
    }

    func focusWindow(_ id: UInt64) {
        runCommands(["focus --window-id \(id)"])
    }

    func moveWindow(_ id: UInt64, toWorkspace name: String) {
        runCommands(["move-node-to-workspace --window-id \(id) \(name)"])
    }

    func toggleFloating(_ id: UInt64) {
        runCommands(["layout --window-id \(id) floating tiling"])
    }

    private func runCommands(_ raw: [String]) {
        guard let token: RunSessionGuard = .isServerEnabled else { return }
        let commands: [Shell<any Command>] = raw.compactMap { str in
            switch parseCommand(str, allowExecAndForget: false, allowEval: false) {
                case .cmd(let cmd): cmd
                case .help, .failure: nil
            }
        }
        if commands.isEmpty { return }
        Task.startUnstructured { @MainActor in
            _ = try? await runLightSession(.menuBarButton, token) {
                for command in commands {
                    _ = await command.run(.defaultEnv, .emptyStdin)
                }
            }
            self.refreshLive()
        }
    }
}

// MARK: - Shortcut helpers

@MainActor
func shortcutFor(command: String) -> String? {
    let bindings = (config.modes[mainModeId]?.bindings.values).map(Array.init) ?? []
    return bindings
        .filter { $0.commands.shellOfCommandsDescription == command }
        .map(\.descriptionWithKeyNotation)
        .sorted()
        .first
        .map(prettyShortcut)
}

private let prettyKeyNames: [String: String] = [
    "left": "←", "right": "→", "up": "↑", "down": "↓",
    "slash": "/", "backslash": "\\", "comma": ",", "period": ".", "minus": "-", "equal": "=",
    "semicolon": ";", "quote": "'", "backtick": "`", "leftSquareBracket": "[", "rightSquareBracket": "]",
    "tab": "⇥", "enter": "↩", "esc": "⎋", "backspace": "⌫", "space": "Space", "forwardDelete": "⌦",
    "pageUp": "⇞", "pageDown": "⇟", "home": "↖", "end": "↘", "sectionSign": "§",
]

private let prettyModifierNames: [String: String] = ["ctrl": "⌃", "alt": "⌥", "shift": "⇧", "cmd": "⌘"]
private let modifierOrder = ["ctrl", "alt", "shift", "cmd"]

/// "alt-shift-h" -> "⌥⇧H"
func prettyShortcut(_ notation: String) -> String {
    let parts = notation.split(separator: "-").map(String.init)
    guard let key = parts.last else { return notation }
    let modifiers = parts.dropLast().sorted { (modifierOrder.firstIndex(of: $0) ?? 9) < (modifierOrder.firstIndex(of: $1) ?? 9) }
    let mods = modifiers.map { prettyModifierNames[$0] ?? $0 }.joined()
    let prettyKey = prettyKeyNames[key] ?? (key.count == 1 ? key.uppercased() : key.prefix(1).uppercased() + key.dropFirst())
    return mods + prettyKey
}

/// Turns AeroSpace commands into plain English
func friendlyCommandDescription(_ command: String) -> String {
    if command.contains(";") || command.contains("&&") || command.contains("||") {
        return command.split(separator: ";")
            .map { friendlyCommandDescription($0.trimmingCharacters(in: .whitespaces)) }
            .joined(separator: ", then ")
    }
    let parts = command.split(separator: " ").map(String.init)
    guard let head = parts.first else { return command }
    let rest = Array(parts.dropFirst())
    let restStr = rest.joined(separator: " ")
    let last = rest.last ?? ""
    func relative(_ d: String) -> String {
        switch d {
            case "left": "to the left"
            case "right": "to the right"
            case "up": "above"
            case "down": "below"
            default: d
        }
    }
    let isDirection = ["left", "right", "up", "down"].contains(last)
    switch head {
        case "workspace":
            switch last {
                case "next": return "Go to next workspace"
                case "prev": return "Go to previous workspace"
                case "": break
                default: return "Go to workspace \(last)"
            }
        case "move-node-to-workspace" where !last.isEmpty: return "Move window to workspace \(last)"
        case "focus" where isDirection: return "Focus the window \(relative(last))"
        case "move" where isDirection: return "Move window \(last)"
        case "join-with" where isDirection: return "Group window with the one \(relative(last))"
        case "resize" where !last.isEmpty:
            return last.starts(with: "-") ? "Make window smaller" : last.starts(with: "+") ? "Make window bigger" : "Resize window"
        case "layout":
            if rest.contains("floating") { return "Toggle floating / tiled window" }
            if rest.contains("accordion") { return "Accordion layout (windows stacked on top of each other)" }
            if rest.contains("tiles") { return "Tiles layout (windows side by side)" }
            return "Change layout"
        case "fullscreen": return "Toggle fullscreen"
        case "macos-native-fullscreen": return "Toggle macOS native fullscreen"
        case "workspace-back-and-forth": return "Jump back to the previous workspace"
        case "move-workspace-to-monitor": return "Move workspace to \(rest.contains("prev") ? "previous" : "next") monitor"
        case "move-node-to-monitor": return "Move window to \(last) monitor"
        case "focus-monitor": return "Focus \(last) monitor"
        case "mode" where !last.isEmpty: return last == mainModeId ? "Back to normal mode" : "Enter '\(last)' mode"
        case "reload-config": return "Reload settings"
        case "flatten-workspace-tree": return "Reset the layout of the current workspace"
        case "close-all-windows-but-current": return "Close all other windows"
        case "close": return "Close window"
        case "balance-sizes": return "Make all windows the same size"
        case "enable": return "Turn AeroSpace on / off"
        case "exec-and-forget": return "Run: \(restStr)"
        case "summon-workspace": return "Bring workspace \(last) to this monitor"
        case "macos-native-minimize": return "Minimize window"
        default: break
    }
    return command
}

enum ShortcutCategory: String, CaseIterable {
    case workspaces = "Workspaces"
    case focus = "Moving focus"
    case moving = "Moving windows"
    case layout = "Layout & sizing"
    case modes = "Modes"
    case other = "Other"

    static func of(_ command: String) -> ShortcutCategory {
        let head = command.split(separator: " ").first.map(String.init) ?? ""
        switch head {
            case "workspace", "workspace-back-and-forth", "summon-workspace", "move-workspace-to-monitor": return .workspaces
            case "focus", "focus-monitor", "focus-back-and-forth": return .focus
            case "move", "move-node-to-workspace", "move-node-to-monitor", "join-with", "swap": return .moving
            case "layout", "resize", "fullscreen", "macos-native-fullscreen", "flatten-workspace-tree", "balance-sizes", "split": return .layout
            case "mode": return .modes
            default: return command.contains("mode ") ? .modes : .other
        }
    }
}
