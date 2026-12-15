@testable import AppBundle
import AppKit
import Common
import Foundation
import Testing

@MainActor
@Suite(.serializedGlobally)
struct WorkspaceBarTest {
    init() { setUpWorkspacesForTests() }

    @Test func testReservedSpace() {
        let full = mainMonitorInfo.visibleRectPaddedByOuterGaps
        config.bar.height = 30
        assertEquals(mainMonitorInfo.visibleRectPaddedByOuterGaps.height, full.height) // Disabled by default

        config.bar.enabled = true
        assertEquals(mainMonitorInfo.visibleRectPaddedByOuterGaps.topLeftY, full.topLeftY)
        assertEquals(mainMonitorInfo.visibleRectPaddedByOuterGaps.height, full.height - 30)

        config.bar.position = .top
        assertEquals(mainMonitorInfo.visibleRectPaddedByOuterGaps.topLeftY, full.topLeftY + 30)
        assertEquals(mainMonitorInfo.visibleRectPaddedByOuterGaps.height, full.height - 30)

        config.bar.reserveSpace = false
        assertEquals(mainMonitorInfo.visibleRectPaddedByOuterGaps.height, full.height)
    }

    @Test func testFittedVertically() {
        let container = Rect(topLeftX: 0, topLeftY: 20, width: 1000, height: 700)
        func fit(_ y: CGFloat, _ height: CGFloat) -> [CGFloat]? {
            Rect(topLeftX: 5, topLeftY: y, width: 100, height: height).fittedVertically(into: container).map { [$0.topLeftY, $0.height] }
        }
        assertEquals(fit(100, 200), nil)
        assertEquals(fit(600, 200), [520, 200]) // Moved, not resized
        assertEquals(fit(0, 200), [20, 200])
        assertEquals(fit(20, 730), [20, 700]) // Doesn't fit. Must be resized
    }

    @Test func testAppsOfAllWorkspaces() {
        config.persistentWorkspaces = ["a", "b", "c"]
        Workspace.garbageCollectUnusedWorkspaces()
        let a = Workspace.get(byName: "a")
        let window1 = TestWindow.new(id: 1, parent: a.rootTilingContainer)
        TestWindow.new(id: 2, parent: a.floatingWindowsContainer)
        TestWindow.new(id: 3, parent: Workspace.get(byName: "b").rootTilingContainer)
        assertTrue(window1.focusWindow())

        for mode in UiBar.Workspaces.allCases {
            config.bar.workspaces = mode
            let items = BarContent(monitor: mainMonitorInfo).workspaces
            assertEquals(items.map(\.name), ["a", "b", "c"])
            assertEquals(items.map(\.isFocused), [true, false, false])
            // One item per app. Workspaces that aren't visible show their apps as well
            assertEquals(items.map { $0.apps.map { Set($0.windowIds) } }, [[[1, 2]], [[3]], []])
            assertEquals(items.map { $0.apps.map(\.isFocused) }, [[true], [false], []])
        }
    }

    @Test func testWindowToFocus() {
        assertEquals(windowToFocus([1, 2, 3], focused: nil, mostRecent: 2), 2)
        assertEquals(windowToFocus([1, 2, 3], focused: 9, mostRecent: 9), 1)
        assertEquals(windowToFocus([1, 2, 3], focused: 3, mostRecent: 3), 1)
        assertEquals(windowToFocus([1], focused: 1, mostRecent: 1), 1)
        assertEquals(windowToFocus([], focused: 1, mostRecent: 1), nil)
    }

    @Test func testSettings() throws {
        let decoded = try JSONDecoder().decode(UiSettings.self, from: Data(#"{"bar": {"enabled": true, "height": 500, "appLabels": "both", "showAllWorkspaces": true}}"#.utf8))
        assertEquals(decoded.bar.enabled, true)
        assertEquals(decoded.bar.height, 48)
        assertEquals(decoded.bar.position, .bottom)
        assertEquals(parseConfig("", uiSettings: .success(decoded)).config.bar, decoded.bar)
        assertEquals(parseConfig("", uiSettings: .success(UiSettings())).config.bar.enabled, false)
    }
}
