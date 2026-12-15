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
    var id: String { name }
}

struct UiAppRule: Codable, Equatable, Hashable, Identifiable, Sendable {
    var appId: String
    var appName: String
    var workspace: String
    var floating: Bool = false
    var id: String { appId }
}

struct UiSettings: Codable, Equatable, Sendable {
    /// nil means "use workspaces from the TOML config"
    var workspaces: [UiWorkspace]? = nil
    /// When the workspace list is managed here, drop the TOML shortcuts that point at workspaces that are not in the list
    var pruneUnmanagedWorkspaceShortcuts: Bool = true
    var workspaceModifier: String = "alt"
    var appRules: [UiAppRule] = []

    // General. nil means "use the value from the TOML config"
    var startAtLogin: Bool? = nil
    var focusFollowsMouse: Bool? = nil
    var automaticallyUnhideMacosHiddenApps: Bool? = nil
    var innerGap: Int? = nil
    var outerGap: Int? = nil
    var defaultLayout: String? = nil // tiles|accordion

    init() {}

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = UiSettings()
        workspaces = try c.decodeIfPresent([UiWorkspace].self, forKey: .workspaces)
        pruneUnmanagedWorkspaceShortcuts = try c.decodeIfPresent(Bool.self, forKey: .pruneUnmanagedWorkspaceShortcuts) ?? d.pruneUnmanagedWorkspaceShortcuts
        workspaceModifier = try c.decodeIfPresent(String.self, forKey: .workspaceModifier) ?? d.workspaceModifier
        appRules = try c.decodeIfPresent([UiAppRule].self, forKey: .appRules) ?? []
        startAtLogin = try c.decodeIfPresent(Bool.self, forKey: .startAtLogin)
        focusFollowsMouse = try c.decodeIfPresent(Bool.self, forKey: .focusFollowsMouse)
        automaticallyUnhideMacosHiddenApps = try c.decodeIfPresent(Bool.self, forKey: .automaticallyUnhideMacosHiddenApps)
        innerGap = try c.decodeIfPresent(Int.self, forKey: .innerGap)
        outerGap = try c.decodeIfPresent(Int.self, forKey: .outerGap)
        defaultLayout = try c.decodeIfPresent(String.self, forKey: .defaultLayout)
    }

    var isEmpty: Bool { self == UiSettings() }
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

private extension ClosedRange where Bound == String {
    var characters: [String] {
        let lo = lowerBound.unicodeScalars.first.orDie().value
        let hi = upperBound.unicodeScalars.first.orDie().value
        return (lo ... hi).compactMap(Unicode.Scalar.init).map { String(Character($0)) }
    }
}

extension UiSettings {
    func workspaceBindings() -> [(binding: String, command: String)] {
        (workspaces ?? []).flatMap { ws -> [(binding: String, command: String)] in
            guard let key = ws.key?.takeIf({ !$0.isEmpty }) else { return [] }
            return [
                ("\(workspaceModifier)-\(key)", "workspace \(ws.name)"),
                ("\(workspaceModifier)-shift-\(key)", "move-node-to-workspace \(ws.name)"),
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
    func apply(to raw: inout OrderedJson.JsonDict, configVersion: ConfigVersion) {
        if let startAtLogin { raw["start-at-login"] = .bool(startAtLogin) }
        if let automaticallyUnhideMacosHiddenApps { raw["automatically-unhide-macos-hidden-apps"] = .bool(automaticallyUnhideMacosHiddenApps) }
        if let defaultLayout { raw["default-root-container-layout"] = .string(defaultLayout) }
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

        if let workspaces, configVersion >= ._2 {
            raw["persistent-workspaces"] = .array(workspaces.map { .string($0.name) })
        }

        // Workspace shortcuts
        let generated = workspaceBindings()
        let managedNames = Set((workspaces ?? []).map(\.name))
        if workspaces != nil || !generated.isEmpty {
            var modes = raw["mode"]?.asDictOrNil ?? [:]
            var main = modes[mainModeId]?.asDictOrNil ?? [:]
            var bindings = main["binding"]?.asDictOrNil ?? [:]
            if workspaces != nil && pruneUnmanagedWorkspaceShortcuts {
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

/// "workspace X" -> X, "move-node-to-workspace X" -> X, anything else -> nil
func workspaceTargetOfSimpleCommand(_ command: String) -> String? {
    let parts = command.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
    guard parts.count == 2 else { return nil }
    return parts[0] == "workspace" || parts[0] == "move-node-to-workspace" ? parts[1] : nil
}

/// "shift-alt-1" and "alt-shift-1" are the same binding
func normalizeBinding(_ binding: String) -> String {
    let parts = binding.split(separator: "-").map(String.init)
    guard let key = parts.last else { return binding }
    return (parts.dropLast().sorted() + [key]).joined(separator: "-")
}
