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

    @Test func testContent() {
        let a = Workspace.get(byName: "a")
        let window1 = TestWindow.new(id: 1, parent: a.rootTilingContainer)
        TestWindow.new(id: 2, parent: a.floatingWindowsContainer)
        assertTrue(window1.focusWindow())
        config.floatingWorkspaces = ["a"]

        let content = BarContent(visibleWorkspace: a)
        assertEquals(content.workspaces.filter(\.isVisible).map(\.name), ["a"])
        assertEquals(content.workspaces.first { $0.name == "a" }?.isFloating, true)
        assertEquals(content.apps.count, 1) // One item per app
        assertEquals(Set(content.apps.first.orDie().windowIds), [1, 2])
        assertEquals(content.apps.first?.isFocused, true)

        config.bar.showAllWorkspaces = false
        assertEquals(BarContent(visibleWorkspace: a).workspaces.map(\.name), ["a"])
    }

    @Test func testWindowToFocus() {
        assertEquals(windowToFocus([1, 2, 3], focused: nil, mostRecent: 2), 2)
        assertEquals(windowToFocus([1, 2, 3], focused: 9, mostRecent: 9), 1)
        assertEquals(windowToFocus([1, 2, 3], focused: 3, mostRecent: 3), 1)
        assertEquals(windowToFocus([1], focused: 1, mostRecent: 1), 1)
        assertEquals(windowToFocus([], focused: 1, mostRecent: 1), nil)
    }

    @Test func testSettings() throws {
        let decoded = try JSONDecoder().decode(UiSettings.self, from: Data(#"{"bar": {"enabled": true, "height": 500}}"#.utf8))
        assertEquals(decoded.bar.enabled, true)
        assertEquals(decoded.bar.height, 48)
        assertEquals(decoded.bar.position, .bottom)
        assertEquals(parseConfig("", uiSettings: .success(decoded)).config.bar, decoded.bar)
        assertEquals(parseConfig("", uiSettings: .success(UiSettings())).config.bar.enabled, false)
    }
}
