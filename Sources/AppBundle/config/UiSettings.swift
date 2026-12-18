import AppKit
import Common
import OrderedCollections

// Settings that are edited through the Settings window (no TOML editing required).
//
// They are stored in a separate JSON file next to the TOML config, and are layered on top of the TOML config
// (or on top of the default config, if the user doesn't have one) every time the config is loaded.
// The TOML config is never rewritten, so hand-written configs and their comments are left untouched.
//
// Layering happens on the raw TOML table before the config is parsed, so everything goes through the same
// validation as the hand-written config.

struct UiWorkspace: Codable, Equatable, Hashable, Identifiable, Sendable {
    var name: String
    /// Key (e.g. "1" or "b") used together with `UiSettings.workspaceModifier`.
    /// `<modifier>-<key>` switches to the workspace, `<modifier>-shift-<key>` moves the focused window there.
    var key: String?
    /// tiles | accordion | floating
    var layout: String = UiWorkspace.tilesLayout
    /// 1 - main, 2 - second, 3 - third, 4 - fourth. nil means any monitor. See: ``resolveMonitorRank``
    var monitor: Int? = nil
    var id: String { name }

    var isFloating: Bool { layout == UiWorkspace.floatingLayout }
    static let tilesLayout = "tiles"
    static let floatingLayout = "floating"
}

extension UiWorkspace {
    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            name: try c.decode(String.self, forKey: .name),
            key: try c.decodeIfPresent(String.self, forKey: .key),
            // Older versions didn't save the layout if it was "Default"
            layout: try c.decodeIfPresent(String.self, forKey: .layout) ?? UiWorkspace.tilesLayout,
            monitor: try c.decodeIfPresent(Int.self, forKey: .monitor),
        )
    }
}

struct UiApp: Codable, Equatable, Hashable, Identifiable, Sendable {
    var appId: String
    var appName: String
    var id: String { appId }
}

struct UiAppRule: Codable, Equatable, Hashable, Identifiable, Sendable {
    var appId: String
    var appName: String
    var workspace: String
    var floating: Bool = false
    var id: String { appId }
}

/// A keyboard shortcut changed or added in the Settings window. Workspace shortcuts are configured on the workspaces instead
struct UiShortcut: Codable, Equatable, Hashable, Identifiable, Sendable {
    var id: String = UUID().uuidString
    /// The shortcut (e.g. "alt-h") from the config file that this one changes. nil for shortcuts added in the Settings window
    var replaces: String? = nil
    /// nil means that the shortcut is turned off
    var binding: String?
    var command: String
}

struct UiSettings: Codable, Equatable, Sendable {
    static let defaultWorkspaces = [UiWorkspace(name: "1", key: "1")]

    /// By default AeroSpace starts with a single workspace; the user adds more as they go
    var workspaces: [UiWorkspace] = UiSettings.defaultWorkspaces
    /// Escape hatch for people who manage workspaces in the TOML config
    var useConfigFileWorkspaces: Bool = false
    /// Drop the TOML shortcuts that point at workspaces that are not in the list
    var pruneUnmanagedWorkspaceShortcuts: Bool = true
    var workspaceModifier: String = "alt"
    var appRules: [UiAppRule] = []
    /// Apps that always float, in every workspace
    var floatingApps: [UiApp] = []
    var bar: UiBar = UiBar()
    /// Changes to the shortcuts of the main mode, on top of the config file. Applied in order
    var shortcuts: [UiShortcut] = []

    // General. nil means "use the value from the TOML config"
    var startAtLogin: Bool? = nil
    var focusFollowsMouse: Bool? = nil
    var automaticallyUnhideMacosHiddenApps: Bool? = nil
    var innerGap: Int? = nil
    var outerGap: Int? = nil

    init() {}

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = UiSettings()
        workspaces = try c.decodeIfPresent([UiWorkspace].self, forKey: .workspaces) ?? d.workspaces
        useConfigFileWorkspaces = try c.decodeIfPresent(Bool.self, forKey: .useConfigFileWorkspaces) ?? d.useConfigFileWorkspaces
        pruneUnmanagedWorkspaceShortcuts = try c.decodeIfPresent(Bool.self, forKey: .pruneUnmanagedWorkspaceShortcuts) ?? d.pruneUnmanagedWorkspaceShortcuts
        workspaceModifier = try c.decodeIfPresent(String.self, forKey: .workspaceModifier) ?? d.workspaceModifier
        appRules = try c.decodeIfPresent([UiAppRule].self, forKey: .appRules) ?? []
        floatingApps = try c.decodeIfPresent([UiApp].self, forKey: .floatingApps) ?? []
        bar = try c.decodeIfPresent(UiBar.self, forKey: .bar) ?? d.bar
        shortcuts = try c.decodeIfPresent([UiShortcut].self, forKey: .shortcuts) ?? []
        startAtLogin = try c.decodeIfPresent(Bool.self, forKey: .startAtLogin)
        focusFollowsMouse = try c.decodeIfPresent(Bool.self, forKey: .focusFollowsMouse)
        automaticallyUnhideMacosHiddenApps = try c.decodeIfPresent(Bool.self, forKey: .automaticallyUnhideMacosHiddenApps)
        innerGap = try c.decodeIfPresent(Int.self, forKey: .innerGap)
        outerGap = try c.decodeIfPresent(Int.self, forKey: .outerGap)
    }

    /// Workspaces managed by the Settings window, or nil if the TOML config manages them
    var managedWorkspaces: [UiWorkspace]? { useConfigFileWorkspaces ? nil : workspaces }
}

// MARK: - Names

/// Commands and the config don't support spaces in names of workspaces. Underscores are used instead, and are shown as spaces
func workspaceDisplayName(_ name: String) -> String { name.replacing("_", with: " ") }

/// Turns what the user has typed into the name of a workspace
func workspaceName(fromUserInput input: String) -> String {
    input.split(whereSeparator: \.isWhitespace).joined(separator: "_")
}

// MARK: - Storage

let uiSettingsFileName = "settings-ui.json"

func uiSettingsUrl() -> URL {
    let xdgConfigHome = ProcessInfo.processInfo.environment["XDG_CONFIG_HOME"].map { URL(filePath: $0) }
        ?? FileManager.default.homeDirectoryForCurrentUser.appending(path: ".config/")
    return xdgConfigHome.appending(path: "aerospace").appending(path: uiSettingsFileName)
}

enum UiSettingsLoadResult {
    case success(UiSettings)
    case failure(String)
}

func loadUiSettings() -> UiSettingsLoadResult {
    let url = uiSettingsUrl()
    guard FileManager.default.fileExists(atPath: url.path) else { return .success(UiSettings()) }
    do {
        let data = try Data(contentsOf: url)
        return .success(try JSONDecoder().decode(UiSettings.self, from: data))
    } catch {
        return .failure("Can't read \(url.path.singleQuoted): \(error.localizedDescription)")
    }
}

func saveUiSettings(_ settings: UiSettings) throws {
    let url = uiSettingsUrl()
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    try encoder.encode(settings).write(to: url, options: .atomic)
}

// MARK: - Layering on top of the raw TOML table

let uiWorkspaceModifierChoices: [String] = ["alt", "ctrl", "cmd-alt", "ctrl-alt", "ctrl-shift"]
let uiWorkspaceKeyChoices: [String] = (0 ... 9).map(String.init) + ("a" ... "z").characters

extension ClosedRange<String> {
    fileprivate var characters: [String] {
        let lo = lowerBound.unicodeScalars.first.orDie().value
        let hi = upperBound.unicodeScalars.first.orDie().value
        return (lo ... hi).compactMap(Unicode.Scalar.init).map { String(Character($0)) }
    }
}

extension UiSettings {
    func workspaceBindings() -> [(binding: String, command: String)] {
        (managedWorkspaces ?? []).flatMap { ws -> [(binding: String, command: String)] in
            guard let key = ws.key?.takeIf({ !$0.isEmpty }) else { return [] }
            return [
                ("\(workspaceModifier)-\(key)", "workspace \(ws.name)"),
                ("\(workspaceModifier)-shift-\(key)", moveToWorkspaceAndFollowCommand(ws.name)),
            ]
        }
    }

    func appRuleCallbacks() -> [OrderedJson] {
        appRules.map { rule in
            let run: [OrderedJson] = (rule.floating ? [.string("layout floating")] : []) +
                [.string("move-node-to-workspace \(rule.workspace)")]
            return .dict([
                "if": .string("test %{app-bundle-id} = \(rule.appId)"),
                "run": .array(run),
            ])
        }
    }

    /// Applies the UI settings on top of the raw (already decoded) TOML table
    func apply(to raw: inout OrderedJson.JsonDict) {
        if let startAtLogin { raw["start-at-login"] = .bool(startAtLogin) }
        if let automaticallyUnhideMacosHiddenApps { raw["automatically-unhide-macos-hidden-apps"] = .bool(automaticallyUnhideMacosHiddenApps) }
        if let focusFollowsMouse {
            var ffm = raw["focus-follows-mouse"]?.asDictOrNil ?? [:]
            ffm["enabled"] = .bool(focusFollowsMouse)
            raw["focus-follows-mouse"] = .dict(ffm)
        }
        if innerGap != nil || outerGap != nil {
            var gaps = raw["gaps"]?.asDictOrNil ?? [:]
            if let innerGap {
                gaps["inner"] = .dict(["horizontal": .int(Int64(innerGap)), "vertical": .int(Int64(innerGap))])
            }
            if let outerGap {
                let v: OrderedJson = .int(Int64(outerGap))
                gaps["outer"] = .dict(["left": v, "bottom": v, "top": v, "right": v])
            }
            raw["gaps"] = .dict(gaps)
        }

        // Per-workspace layouts. Floating workspaces don't tile at all
        let managed = managedWorkspaces ?? []
        let floating = managed.filter(\.isFloating).map { OrderedJson.string($0.name) }
        if !floating.isEmpty {
            raw["floating-workspaces"] = .array((raw["floating-workspaces"]?.asArrayOrNil ?? []) + floating)
        }
        let layouts = managed.filter { $0.layout == "tiles" || $0.layout == "accordion" }
        if !layouts.isEmpty {
            var table = raw["workspace-layout"]?.asDictOrNil ?? [:]
            for ws in layouts { table[ws.name] = .string(ws.layout) }
            raw["workspace-layout"] = .dict(table)
        }
        if !floatingApps.isEmpty {
            raw["floating-app-ids"] = .array((raw["floating-app-ids"]?.asArrayOrNil ?? []) + floatingApps.map { .string($0.appId) })
        }

        // Workspace shortcuts
        let generated = workspaceBindings()
        let managedNames = Set(managed.map(\.name))
        if managedWorkspaces != nil || !generated.isEmpty || !shortcuts.isEmpty {
            var modes = raw["mode"]?.asDictOrNil ?? [:]
            var main = modes[mainModeId]?.asDictOrNil ?? [:]
            var bindings = main["binding"]?.asDictOrNil ?? [:]
            if managedWorkspaces != nil && pruneUnmanagedWorkspaceShortcuts {
                bindings = bindings.filter { _, value in
                    guard let target = value.asStringOrNil.flatMap(workspaceTargetOfSimpleCommand) else { return true }
                    return managedNames.contains(target)
                }
            }
            for (binding, command) in generated {
                let normalized = normalizeBinding(binding)
                bindings = bindings.filter { key, _ in normalizeBinding(key) != normalized }
                bindings[binding] = .string(command)
            }
            // Shortcuts changed in the Settings window. First take away the old keys, so that keys can be swapped
            for shortcut in shortcuts {
                guard let replaces = shortcut.replaces.map(normalizeBinding) else { continue }
                bindings = bindings.filter { key, _ in normalizeBinding(key) != replaces }
            }
            for shortcut in shortcuts {
                guard let binding = shortcut.binding else { continue }
                let normalized = normalizeBinding(binding)
                bindings = bindings.filter { key, _ in normalizeBinding(key) != normalized }
                bindings[binding] = .string(shortcut.command)
            }
            main["binding"] = .dict(bindings)
            modes[mainModeId] = .dict(main)
            raw["mode"] = .dict(modes)
        }

        // App -> workspace rules go first, so that they win over the hand-written callbacks
        let callbacks = appRuleCallbacks()
        if !callbacks.isEmpty {
            let existing = raw["on-window-detected"]?.asArrayOrNil ?? []
            raw["on-window-detected"] = .array(callbacks + existing)
        }
    }
}

/// A shortcut as it's currently in effect
struct ShortcutRef: Equatable {
    let binding: String
    let command: String
}

extension UiSettings {
    /// The change made in the Settings window that produced this shortcut, if any
    func customShortcut(for shortcut: ShortcutRef) -> UiShortcut? {
        shortcuts.last { $0.binding.map(normalizeBinding) == normalizeBinding(shortcut.binding) && $0.command == shortcut.command }
    }

    /// - Parameters:
    ///   - original: the shortcut to change. nil to add a new shortcut
    ///   - binding: the new keys. nil to turn the shortcut off
    ///   - conflicting: a shortcut that already uses `binding`. It's turned off, so that it can be turned on again later
    mutating func changeShortcut(_ original: ShortcutRef?, to binding: String?, command: String, conflicting: ShortcutRef? = nil) {
        if let conflicting, conflicting != original {
            changeShortcut(conflicting, to: nil, command: conflicting.command)
        }
        guard let original else {
            if let binding { shortcuts.append(UiShortcut(binding: binding, command: command)) }
            return
        }
        let customId = customShortcut(for: original)?.id
        guard let index = shortcuts.lastIndex(where: { $0.id == customId }) else {
            shortcuts.append(UiShortcut(replaces: original.binding, binding: binding, command: command))
            return
        }
        shortcuts[index].binding = binding
        shortcuts[index].command = command
        let s = shortcuts[index]
        let isBackToDefault = s.replaces != nil && s.replaces.map(normalizeBinding) == binding.map(normalizeBinding)
        let isRemovedNewShortcut = s.replaces == nil && binding == nil
        if isBackToDefault || isRemovedNewShortcut { shortcuts.remove(at: index) }
    }

    /// Shortcuts that are turned off in the Settings window
    var turnedOffShortcuts: [UiShortcut] { shortcuts.filter { $0.binding == nil } }
}

/// `<modifier>-shift-<key>` moves the focused window to the workspace, and switches to that workspace as well
func moveToWorkspaceAndFollowCommand(_ workspace: String) -> String {
    "move-node-to-workspace --focus-follows-window \(workspace)"
}

/// "workspace X" -> X, "move-node-to-workspace [--focus-follows-window] X" -> X, anything else -> nil
func workspaceTargetOfSimpleCommand(_ command: String) -> String? {
    var parts = command.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
    if parts.first == "move-node-to-workspace" { parts.removeAll { $0 == "--focus-follows-window" } }
    guard parts.count == 2 else { return nil }
    return parts[0] == "workspace" || parts[0] == "move-node-to-workspace" ? parts[1] : nil
}

/// "shift-alt-1" and "alt-shift-1" are the same binding
func normalizeBinding(_ binding: String) -> String {
    let parts = binding.split(separator: "-").map(String.init)
    guard let key = parts.last else { return binding }
    return (parts.dropLast().sorted() + [key]).joined(separator: "-")
}
