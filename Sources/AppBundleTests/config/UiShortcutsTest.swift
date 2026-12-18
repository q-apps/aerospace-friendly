@testable import AppBundle
import AppKit
import Common
import Foundation
import HotKey
import Testing

@MainActor
@Suite(.serializedGlobally)
struct UiShortcutsTest {
    private var defaultToml: String {
        try! String(contentsOf: projectRoot.appending(component: "docs/config-examples/default-config.toml"), encoding: .utf8)
    }

    private func commands(_ s: UiSettings) -> [String: String] {
        let result = parseConfig(defaultToml, uiSettings: .success(s))
        assertEquals(result.errors, [])
        return Dictionary(uniqueKeysWithValues: result.config.modes[mainModeId]!.bindings.values.map {
            (normalizeBinding($0.descriptionWithKeyNotation), $0.commands.shellOfCommandsDescription)
        })
    }

    private let focusLeft = ShortcutRef(binding: "alt-h", command: "focus left")
    private let focusDown = ShortcutRef(binding: "alt-j", command: "focus down")

    @Test func testChangeKeys() {
        var s = UiSettings()
        s.changeShortcut(focusLeft, to: "ctrl-alt-h", command: "focus left")
        let c = commands(s)
        assertEquals(c["alt-ctrl-h"], "focus left")
        assertEquals(c["alt-h"], nil)
        assertEquals(c["alt-l"], "focus right") // Others are untouched
        // Changing it again doesn't pile up changes
        s.changeShortcut(ShortcutRef(binding: "ctrl-alt-h", command: "focus left"), to: "cmd-alt-h", command: "focus left")
        assertEquals(s.shortcuts.count, 1)
        assertEquals(commands(s)["alt-cmd-h"], "focus left")
        // Back to the default keys removes the change
        s.changeShortcut(ShortcutRef(binding: "cmd-alt-h", command: "focus left"), to: "alt-h", command: "focus left")
        assertEquals(s.shortcuts, [])
    }

    @Test func testTurnOffAndOn() {
        var s = UiSettings()
        s.changeShortcut(focusLeft, to: nil, command: "focus left")
        assertEquals(commands(s)["alt-h"], nil)
        assertEquals(s.turnedOffShortcuts.map(\.replaces), ["alt-h"])
        let turnedOffId = s.turnedOffShortcuts[0].id
        s.shortcuts.removeAll { $0.id == turnedOffId } // "Turn On"
        assertEquals(commands(s)["alt-h"], "focus left")
    }

    @Test func testSwapKeys() {
        var s = UiSettings()
        // alt-h takes over alt-j. The old alt-j shortcut is turned off, not lost
        s.changeShortcut(focusLeft, to: "alt-j", command: "focus left", conflicting: focusDown)
        let c = commands(s)
        assertEquals(c["alt-j"], "focus left")
        assertEquals(c["alt-h"], nil)
        assertEquals(s.turnedOffShortcuts.map(\.command), ["focus down"])
    }

    @Test func testAddAndDelete() {
        var s = UiSettings()
        s.changeShortcut(nil, to: "ctrl-alt-n", command: "workspace next")
        assertEquals(commands(s)["alt-ctrl-n"], "workspace next")
        assertEquals(s.customShortcut(for: ShortcutRef(binding: "alt-ctrl-n", command: "workspace next"))?.replaces, nil)
        // Turning off a shortcut that was added in the Settings window deletes it
        s.changeShortcut(ShortcutRef(binding: "ctrl-alt-n", command: "workspace next"), to: nil, command: "workspace next")
        assertEquals(s.shortcuts, [])
    }

    @Test func testWinsOverWorkspaceShortcuts() {
        var s = UiSettings()
        s.workspaces = [UiWorkspace(name: "1", key: "1")]
        s.changeShortcut(nil, to: "alt-shift-1", command: "fullscreen")
        assertEquals(commands(s)["alt-shift-1"], "fullscreen")
        assertEquals(commands(s)["alt-1"], "workspace 1")
    }

    @Test func testCodable() throws {
        var s = UiSettings()
        s.changeShortcut(focusLeft, to: "ctrl-h", command: "focus left")
        s.bar.titleApps = [UiApp(appId: "com.apple.Safari", appName: "Safari")]
        let decoded = try JSONDecoder().decode(UiSettings.self, from: JSONEncoder().encode(s))
        assertEquals(decoded, s)
        // Older settings files don't have these
        let old = try JSONDecoder().decode(UiSettings.self, from: Data(#"{"bar": {"enabled": true}}"#.utf8))
        assertEquals(old.shortcuts, [])
        assertEquals(old.bar.titleApps, [])
    }

    @Test func testCommonActionsAreValidCommands() {
        for action in commonShortcutActions {
            if case .failure(let failure) = parseCommand(action.command, allowExecAndForget: true, allowEval: false) {
                Issue.record("\(action.command): \(failure.msg)")
            }
        }
    }

    @Test func testShortcutNotation() {
        func notation(_ key: Key, _ mods: NSEvent.ModifierFlags) -> Result<String, ShortcutNotationError> {
            shortcutNotation(keyCode: UInt16(key.carbonKeyCode), modifiers: mods)
        }
        assertEquals(notation(.h, [.option]), .success("alt-h"))
        assertEquals(notation(.one, [.option, .shift]), .success("alt-shift-1"))
        assertEquals(notation(.leftArrow, [.control, .command]), .success("ctrl-cmd-left"))
        assertEquals(notation(.f5, []), .success("f5"))
        assertEquals(notation(.semicolon, [.option, .capsLock]), .success("alt-semicolon"))
        // A plain letter would break typing
        if case .success = notation(.h, []) { Issue.record("Plain keys must be rejected") }
    }

    @Test func testAppendingApps() {
        let a = UiApp(appId: "a", appName: "A")
        let b = UiApp(appId: "b", appName: "B")
        let c = UiApp(appId: "c", appName: "C")
        assertEquals(appending([b, c, c], to: [a, b]), [a, b, c])
    }
}
