@testable import AppBundle
import AppKit
import Common
import Testing

private struct FakeMonitor: MonitorInfo {
    let monitorAppKitNsScreenScreensId: Int = 1
    let name: String
    let rect: Rect
    let isMain: Bool
    var visibleRect: Rect { rect }
    var width: CGFloat { rect.width }
    var height: CGFloat { rect.height }

    init(_ name: String, x: CGFloat, y: CGFloat = 0) {
        self.name = name
        self.rect = Rect(topLeftX: x, topLeftY: y, width: 100, height: 100)
        self.isMain = x == 0 && y == 0
    }
}

@MainActor
@Suite(.serializedGlobally)
struct MonitorRankTest {
    init() { setUpWorkspacesForTests() }

    @Test func testOrderAndFallback() {
        let main = FakeMonitor("main", x: 0)
        let left = FakeMonitor("left", x: -100)
        let right = FakeMonitor("right", x: 100)
        let rightBelow = FakeMonitor("rightBelow", x: 100, y: 100)
        func resolve(_ monitors: [MonitorInfo]) -> [String?] { (1 ... 4).map { resolveMonitorRank($0, monitors)?.name } }

        assertEquals(resolve([rightBelow, right, main, left]), ["main", "left", "right", "rightBelow"])
        assertEquals(resolve([right, main, left]), ["main", "left", "right", "right"])
        assertEquals(resolve([right, main]), ["main", "right", "right", "right"])
        assertEquals(resolve([main]), ["main", "main", "main", "main"])
        assertEquals(resolve([]), [nil, nil, nil, nil])
    }

    @Test func testExplanation() {
        assertEquals(monitorExplanation(2, monitorNames: ["A", "B"]), "Always on B.")
        assertEquals(monitorExplanation(4, monitorNames: ["A", "B"]), "That monitor isn't connected, so it's on B (second) for now.")
    }

    @Test func testSettings() {
        var s = UiSettings()
        s.workspaces = [UiWorkspace(name: "1", key: "1"), UiWorkspace(name: "2", key: "2", monitor: 3)]
        let result = parseConfig("", uiSettings: .success(s))
        assertEquals(result.errors, [])
        assertEquals(result.config.workspaceMonitorRanks, ["2": 3])
        s.useConfigFileWorkspaces = true
        assertEquals(parseConfig("", uiSettings: .success(s)).config.workspaceMonitorRanks, [:])
    }

    @Test func testAutomaticWorkspaceIsReplaced() {
        // "setUpWorkspacesForTests" is visible, empty and isn't in the list
        config.persistentWorkspaces = ["a", "b"]
        config.workspaceMonitorRanks = ["b": 2]
        Workspace.forceAssignWorkspaces()
        assertEquals(mainMonitorInfo.visibleWorkspace.name, "b")
        assertEquals(globalFocus.workspace.name, "b")

        // Workspaces from the list are never replaced
        assertTrue(Workspace.get(byName: "a").focusWorkspace())
        Workspace.forceAssignWorkspaces()
        assertEquals(globalFocus.workspace.name, "a")
    }

    @Test func testConnectAndDisconnectMonitors() async {
        func connect(_ monitors: [MonitorInfo]) async {
            unsafe secondaryMonitorInfosForTests = monitors
            gcMonitors()
            await refreshModel_nonCancellable()
            await refreshModel_nonCancellable() // Must be stable
        }
        func state() -> [String] {
            let all = sortedByRank(globalUnsortedMonitorInfos)
            return all.map { monitor in
                let names = Workspace.all.filter { $0.workspaceMonitorInfo.rect.topLeftCorner == monitor.rect.topLeftCorner }.map(\.name)
                return "\(monitor.visibleWorkspace.name): \(names.joined(separator: ","))"
            }
        }
        let second = FakeMonitor("second", x: 1920)
        let third = FakeMonitor("third", x: 3000)

        config.persistentWorkspaces = ["a", "b", "c"]
        config.workspaceMonitorRanks = ["a": 1, "b": 2, "c": 3]
        assertTrue(Workspace.get(byName: "a").focusWorkspace())
        TestWindow.new(id: 1, parent: Workspace.get(byName: "b").rootTilingContainer)

        await connect([])
        assertEquals(state(), ["a: a,b,c"])

        await connect([second])
        assertEquals(state().first, "a: a")
        assertEquals(state().last.map { ["b: b,c", "c: b,c"].contains($0) }, true)
        assertEquals(globalFocus.workspace.name, "a")
        assertEquals(BarContent(monitor: second).workspaces.map(\.name), ["b", "c"])
        assertEquals(BarContent(monitor: mainMonitorInfo).workspaces.map(\.name), ["a"])

        await connect([second, third])
        assertEquals(state(), ["a: a", "b: b", "c: c"])

        // The focused workspace stays focused and visible when its monitor disappears and when it comes back
        assertTrue(Workspace.get(byName: "c").focusWorkspace())
        await connect([])
        assertEquals(globalFocus.workspace.name, "c")
        assertEquals(state(), ["c: a,b,c"])
        await connect([second, third])
        assertEquals(globalFocus.workspace.name, "c")
        assertEquals(state(), ["a: a", "b: b", "c: c"])

        // Reassign the visible workspace while monitors are connected
        config.workspaceMonitorRanks = ["a": 1, "b": 2, "c": 1]
        await connect([second, third])
        assertEquals(globalFocus.workspace.name, "c")
        assertEquals(state().prefix(2), ["c: a,c", "b: b"])

        assertTrue(Workspace.get(byName: "a").focusWorkspace())
        await connect([])
    }
}
