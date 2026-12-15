@testable import AppBundle
import Common
import Testing

@MainActor
@Suite(.serializedGlobally)
struct FloatingWorkspacesTest {
    init() { setUpWorkspacesForTests() }

    @Test func testWindowsFloatInFloatingWorkspaceAndTileWhenMovedOut() async {
        config.floatingWorkspaces = ["a"]
        let a = Workspace.get(byName: "a")
        let b = Workspace.get(byName: "b")
        let window = TestWindow.new(id: 1, parent: a.rootTilingContainer)
        let tiled = TestWindow.new(id: 2, parent: b.rootTilingContainer)

        await enforceFloatingWorkspaces()
        assertEquals(a.floatingWindows, [window])
        assertEquals(a.rootTilingContainer.allLeafWindowsRecursive, [])
        assertEquals(b.rootTilingContainer.allLeafWindowsRecursive, [tiled])

        window.bindAsFloatingWindow(to: b)
        await enforceFloatingWorkspaces()
        assertEquals(b.floatingWindows, [])
        assertEquals(Set(b.rootTilingContainer.allLeafWindowsRecursive), [window, tiled])
    }

    @Test func testTurningFloatingOffTilesAgainButKeepsUserFloatedWindows() async {
        let a = Workspace.get(byName: "a")
        let tiled = TestWindow.new(id: 1, parent: a.rootTilingContainer)
        let floatedByUser = TestWindow.new(id: 2, parent: a.floatingWindowsContainer)

        config.floatingWorkspaces = ["a"]
        await enforceFloatingWorkspaces()
        assertEquals(Set(a.floatingWindows), [tiled, floatedByUser])

        config.floatingWorkspaces = []
        await enforceFloatingWorkspaces()
        assertEquals(a.floatingWindows, [floatedByUser])
        assertEquals(a.rootTilingContainer.allLeafWindowsRecursive, [tiled])
    }

    @Test func testAlwaysFloatingAppStaysFloating() async {
        config.floatingWorkspaces = ["a"]
        let a = Workspace.get(byName: "a")
        let window = TestWindow.new(id: 1, parent: a.rootTilingContainer)
        await enforceFloatingWorkspaces()

        config.floatingAppIds = [window.app.rawAppBundleId.orDie()]
        config.floatingWorkspaces = []
        await enforceFloatingWorkspaces()
        assertEquals(a.floatingWindows, [window])
    }

    @Test func testChangedLayoutAppliesToOpenWorkspace() {
        let a = Workspace.get(byName: "a")
        let b = Workspace.get(byName: "b")
        TestWindow.new(id: 1, parent: a.rootTilingContainer)
        b.rootTilingContainer.layout = .accordion // Changed by a shortcut. Must not be reset
        assertEquals(a.rootTilingContainer.layout, .tiles)

        config.workspaceLayouts = ["a": .accordion]
        applyChangedWorkspaceLayouts(old: [:])
        assertEquals(a.rootTilingContainer.layout, .accordion)
        assertEquals(b.rootTilingContainer.layout, .accordion)

        config.workspaceLayouts = [:]
        applyChangedWorkspaceLayouts(old: ["a": .accordion])
        assertEquals(a.rootTilingContainer.layout, .tiles)
        assertEquals(b.rootTilingContainer.layout, .accordion)
    }
}
