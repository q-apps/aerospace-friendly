@testable import AppBundle
import Common
import Foundation
import Testing

@MainActor
@Suite(.serializedGlobally)
struct UiSettingsTest {
    private var defaultToml: String {
        try! String(contentsOf: projectRoot.appending(component: "docs/config-examples/default-config.toml"), encoding: .utf8)
    }

    @Test func testDefaultIsSingleWorkspace() {
        let result = parseConfig(defaultToml, uiSettings: .success(UiSettings()))
        assertEquals(result.errors, [])
        assertEquals(Array(result.config.persistentWorkspaces), ["1"])
        let bindings = result.config.modes[mainModeId]!.bindings.values
        assertEquals(bindings.first { $0.descriptionWithKeyNotation == "alt-1" }?.commands.shellOfCommandsDescription, "workspace 1")
        assertTrue(!bindings.contains(where: { $0.descriptionWithKeyNotation == "alt-2" }))
    }

    @Test func testDefaultIsSingleWorkspaceForConfigVersion1() {
        let result = parseConfig("", uiSettings: .success(UiSettings()))
        assertEquals(result.errors, [])
        assertEquals(Array(result.config.persistentWorkspaces), ["1"])
    }

    @Test func testConfigFileWorkspaces() {
        var s = UiSettings()
        s.useConfigFileWorkspaces = true
        let plain = parseConfig(defaultToml)
        let layered = parseConfig(defaultToml, uiSettings: .success(s))
        assertEquals(layered.errors, [])
        assertEquals(layered.config.persistentWorkspaces, plain.config.persistentWorkspaces)
        assertEquals(layered.config.modes, plain.config.modes)
    }

    @Test func testFloatingWorkspacesLayoutsAndFloatingApps() {
        var s = UiSettings()
        s.workspaces = [
            UiWorkspace(name: "1", key: "1", layout: "floating"),
            UiWorkspace(name: "2", key: "2", layout: "accordion"),
            UiWorkspace(name: "3", key: "3"),
        ]
        s.floatingApps = [UiApp(appId: "com.apple.calculator", appName: "Calculator")]
        let result = parseConfig(defaultToml, uiSettings: .success(s))
        assertEquals(result.errors, [])
        assertEquals(Array(result.config.floatingWorkspaces), ["1"])
        assertEquals(result.config.workspaceLayouts, ["2": .accordion, "3": .tiles])
        assertEquals(Array(result.config.floatingAppIds), ["com.apple.calculator"])
    }

    @Test func testWorkspacesAndShortcuts() {
        var s = UiSettings()
        s.workspaces = [UiWorkspace(name: "Web", key: "1"), UiWorkspace(name: "Code", key: "c"), UiWorkspace(name: "Notes", key: nil)]
        let result = parseConfig(defaultToml, uiSettings: .success(s))
        assertEquals(result.errors, [])
        assertEquals(Array(result.config.persistentWorkspaces), ["Web", "Code", "Notes"])
        let bindings = result.config.modes[mainModeId]!.bindings
        func command(_ key: String) -> String? {
            bindings.values.first { $0.descriptionWithKeyNotation == key }?.commands.shellOfCommandsDescription
        }
        assertEquals(command("alt-1"), "workspace Web")
        assertEquals(command("alt-shift-1"), "move-node-to-workspace --focus-follows-window Web")
        assertEquals(command("alt-c"), "workspace Code")
        // Shortcuts for workspaces that are not in the list anymore are dropped
        assertEquals(command("alt-b"), nil)
        assertEquals(command("alt-shift-b"), nil)
        // Unrelated shortcuts are kept
        assertEquals(command("alt-h"), "focus left")
    }

    @Test func testShortcutReplacesExistingBinding() {
        var s = UiSettings()
        s.workspaces = [UiWorkspace(name: "Web", key: "h")]
        let result = parseConfig(defaultToml, uiSettings: .success(s))
        assertEquals(result.errors, [])
        let h = result.config.modes[mainModeId]!.bindings.values.first { $0.descriptionWithKeyNotation == "alt-h" }
        assertEquals(h?.commands.shellOfCommandsDescription, "workspace Web")
    }

    @Test func testAppRules() {
        var s = UiSettings()
        s.appRules = [UiAppRule(appId: "com.apple.Safari", appName: "Safari", workspace: "1", floating: true)]
        let toml = defaultToml + """

            [[on-window-detected]]
            if = 'test %{app-bundle-id} = org.alacritty'
            run = 'move-node-to-workspace T'
            """
        let result = parseConfig(toml, uiSettings: .success(s))
        assertEquals(result.errors, [])
        assertEquals(result.config.onWindowDetected.count, 2)
        assertEquals(result.config.onWindowDetected.first?.run.shellOfCommandsDescription, "layout floating; move-node-to-workspace 1")
    }

    @Test func testGeneral() {
        var s = UiSettings()
        s.startAtLogin = true
        s.focusFollowsMouse = true
        s.innerGap = 8
        s.outerGap = 4
        let result = parseConfig(defaultToml, uiSettings: .success(s))
        assertEquals(result.errors, [])
        assertEquals(result.config.startAtLogin, true)
        assertEquals(result.config.focusFollowsMouse.enabled, true)
        assertEquals(result.config.gaps.inner.horizontal, .constant(8))
        assertEquals(result.config.gaps.outer.left, .constant(4))
    }

    @Test func testJsonRoundTripAndMissingKeys() throws {
        let decoded = try JSONDecoder().decode(UiSettings.self, from: Data("{\"appRules\": []}".utf8))
        assertEquals(decoded, UiSettings())
        var s = UiSettings()
        s.workspaces = [UiWorkspace(name: "A", key: "a")]
        let data = try JSONEncoder().encode(s)
        assertEquals(try JSONDecoder().decode(UiSettings.self, from: data), s)
    }

    @Test func testWorkspacesStartWithTiles() throws {
        assertEquals(UiSettings().workspaces.map(\.layout), ["tiles"])
        // Files of older versions: no layout and the removed "defaultLayout"
        let json = #"{"defaultLayout": "accordion", "workspaces": [{"name": "a", "key": "a"}, {"name": "b", "layout": "floating"}]}"#
        let decoded = try JSONDecoder().decode(UiSettings.self, from: Data(json.utf8))
        assertEquals(decoded.workspaces.map(\.layout), ["tiles", "floating"])
        // The config file can't change it either
        let result = parseConfig("default-root-container-layout = 'accordion'", uiSettings: .success(decoded))
        assertEquals(result.errors, [])
        assertEquals(result.config.workspaceLayouts, ["a": .tiles])
    }

    @Test func testNamesWithSpaces() {
        let name = workspaceName(fromUserInput: "  3D   Printing ")
        assertEquals(name, "3D_Printing")
        assertEquals(workspaceDisplayName(name), "3D Printing")
        assertEquals(workspaceName(fromUserInput: "   "), "")
        var s = UiSettings()
        s.workspaces = [UiWorkspace(name: name, key: "2")]
        let result = parseConfig("", uiSettings: .success(s))
        assertEquals(result.errors, [])
        assertEquals(result.config.persistentWorkspaces, ["3D_Printing"])
        assertEquals(friendlyCommandDescription("workspace \(name)"), "Go to workspace 3D Printing")
    }

    @Test func testFriendlyDescriptions() {
        assertEquals(friendlyCommandDescription("focus left"), "Focus the window to the left")
        assertEquals(friendlyCommandDescription("workspace 3"), "Go to workspace 3")
        assertEquals(friendlyCommandDescription("move-node-to-workspace B"), "Move window to workspace B")
        assertEquals(friendlyCommandDescription("move-node-to-workspace --focus-follows-window B"), "Move window to workspace B and go there")
        assertEquals(workspaceTargetOfSimpleCommand("move-node-to-workspace --focus-follows-window B"), "B")
        assertEquals(prettyShortcut("alt-shift-h"), "⌥⇧H")
        assertEquals(prettyShortcut("ctrl-alt-left"), "⌃⌥←")
    }
}
