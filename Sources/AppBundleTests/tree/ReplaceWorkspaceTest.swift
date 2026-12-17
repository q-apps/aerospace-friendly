@testable import AppBundle
import AppKit
import Common
import Testing

@MainActor
@Suite(.serializedGlobally)
struct ReplaceWorkspaceTest {
    init() { setUpWorkspacesForTests() }

    @Test func testRenameFloatingWorkspaceKeepsWindowsFloating() async {
        config.persistentWorkspaces = ["a"]
        config.floatingWorkspaces = ["a"]
        let a = Workspace.get(byName: "a")
        let window1 = TestWindow.new(id: 1, parent: a.rootTilingContainer)
        let window2 = TestWindow.new(id: 2, parent: a.rootTilingContainer)
        assertTrue(window1.focusWindow())
        await enforceFloatingWorkspaces()

        config.persistentWorkspaces = ["b"]
        config.floatingWorkspaces = ["b"]
        renameWorkspace("a", to: "b")
        // Windows must be in the new workspace before anything gets a chance to tile them
        assertEquals(Set(Workspace.get(byName: "b").floatingWindows), [window1, window2])
        await enforceFloatingWorkspaces()
        await refreshModel_nonCancellable()
        assertEquals(Set(Workspace.get(byName: "b").floatingWindows), [window1, window2])
        assertEquals(globalFocus.windowOrNil, window1)
        assertEquals(Workspace.all.map(\.name), ["b"])

        // They are still known to be floating only because of the workspace
        config.floatingWorkspaces = []
        await enforceFloatingWorkspaces()
        assertEquals(Workspace.get(byName: "b").floatingWindows, [])
    }

    @Test func testRenameKeepsArrangement() async {
        config.persistentWorkspaces = ["a"]
        let a = Workspace.get(byName: "a")
        let root = a.rootTilingContainer
        TestWindow.new(id: 1, parent: root, adaptiveWeight: 3)
        let nested = TilingContainer.newVTiles(parent: root, adaptiveWeight: 1, index: INDEX_BIND_LAST)
        let focused = TestWindow.new(id: 2, parent: nested)
        TestWindow.new(id: 3, parent: nested)
        let floating = TestWindow.new(id: 4, parent: a.floatingWindowsContainer)
        assertTrue(focused.focusWindow())
        let before = root.layoutDescription

        config.persistentWorkspaces = ["b"]
        renameWorkspace("a", to: "b", layout: .accordion)
        await refreshModel_nonCancellable()
        let b = Workspace.get(byName: "b")
        assertTrue(b.rootTilingContainer === root)
        assertEquals(root.layout, .accordion)
        root.layout = .tiles
        assertEquals(root.layoutDescription, before)
        assertEquals(b.floatingWindows, [floating])
        assertEquals(globalFocus.windowOrNil, focused)
        assertEquals(b.mostRecentWindowRecursive, focused)
        assertEquals(Workspace.all.map(\.name), ["b"])
    }

    @Test func testRenameToWorkspaceThatHasWindows() {
        config.persistentWorkspaces = ["b"]
        let window1 = TestWindow.new(id: 1, parent: Workspace.get(byName: "a").rootTilingContainer)
        let window2 = TestWindow.new(id: 2, parent: Workspace.get(byName: "b").rootTilingContainer)
        renameWorkspace("a", to: "b")
        assertEquals(Set(Workspace.get(byName: "b").allLeafWindowsRecursive), [window1, window2])
    }

    @Test func testRenameAndDeleteOnSecondMonitor() async {
        let secondRect = Rect(topLeftX: 1920, topLeftY: 0, width: 100, height: 100)
        unsafe secondaryMonitorInfosForTests = [SecondMonitor(rect: secondRect, visibleRect: secondRect)]
        let second = unsafe secondaryMonitorInfosForTests[0]
        gcMonitors()

        config.persistentWorkspaces = ["a", "b", "c"]
        let a = Workspace.get(byName: "a")
        let b = Workspace.get(byName: "b")
        assertTrue(second.setVisibleWorkspace(b))
        assertTrue(a.focusWorkspace())
        let window = TestWindow.new(id: 1, parent: b.rootTilingContainer)

        // Visible, but not focused. It must stay where it is
        config.persistentWorkspaces = ["a", "b2", "c"]
        renameWorkspace("b", to: "b2")
        await refreshModel_nonCancellable()
        assertEquals(second.visibleWorkspace.name, "b2")
        assertEquals(second.visibleWorkspace.allLeafWindowsRecursive, [window])
        assertEquals(globalFocus.workspace.name, "a")

        // The monitor gets a workspace from the list instead of the deleted one
        config.persistentWorkspaces = ["a", "c"]
        deleteWorkspace("b2", moveWindowsTo: "a")
        await refreshModel_nonCancellable()
        assertEquals(second.visibleWorkspace.name, "c")
        assertEquals(a.allLeafWindowsRecursive, [window])
        assertEquals(Workspace.existing(byName: "b2") == nil, true)

        unsafe secondaryMonitorInfosForTests = []
        gcMonitors()
        await refreshModel_nonCancellable()
    }

    @Test func testDeletedWorkspaceDoesntComeBack() async {
        config.persistentWorkspaces = ["a", "b", "c"]
        assertTrue(Workspace.get(byName: "c").focusWorkspace())
        await refreshModel_nonCancellable()
        assertTrue(Workspace.get(byName: "b").focusWorkspace())
        await refreshModel_nonCancellable()
        assertTrue(Workspace.get(byName: "a").focusWorkspace())
        await refreshModel_nonCancellable()
        assertEquals(prevFocusedWorkspace?.name, "b")

        config.persistentWorkspaces = ["a", "c"]
        deleteWorkspace("b", moveWindowsTo: "c")
        await refreshModel_nonCancellable()
        assertEquals(prevFocusedWorkspace?.name, "c")
        _ = prevFocus
        _ = getStubWorkspace(for: mainMonitorInfo)
        assertEquals(Workspace.all.map(\.name), ["a", "c"])

        // Delete the focused one
        let window = TestWindow.new(id: 1, parent: Workspace.get(byName: "a").rootTilingContainer)
        assertTrue(window.focusWindow())
        config.persistentWorkspaces = ["c"]
        deleteWorkspace("a", moveWindowsTo: "c")
        await refreshModel_nonCancellable()
        assertEquals(globalFocus.windowOrNil, window)
        assertEquals(globalFocus.workspace.name, "c")
        assertEquals(Workspace.all.map(\.name), ["c"])
    }
}

private struct SecondMonitor: MonitorInfo {
    let monitorAppKitNsScreenScreensId: Int = 2
    let name: String = "second"
    let rect: Rect
    let visibleRect: Rect
    let isMain: Bool = false
    var width: CGFloat { rect.width }
    var height: CGFloat { rect.height }
}
