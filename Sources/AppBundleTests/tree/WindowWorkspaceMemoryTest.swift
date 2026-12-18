@testable import AppBundle
import Common
import Foundation
import Testing

struct WindowWorkspaceMemoryTest {
    typealias W = WindowWorkspaceMemory.LiveWindow
    let boot = Date(timeIntervalSince1970: 1_000_000)

    @Test func testWindowsGoBackAfterRestart() {
        var m = WindowWorkspaceMemory()
        assertTrue(m.record([W(windowId: 1, appId: "a", workspace: "2"), W(windowId: 2, appId: "b", workspace: "Web")], bootDate: boot))
        assertEquals(m.workspace(windowId: 1, appId: "a", isAppJustLaunched: false), "2")
        assertEquals(m.workspace(windowId: 2, appId: "b", isAppJustLaunched: false), "Web")
        assertFalse(m.record([W(windowId: 1, appId: "a", workspace: "2")], bootDate: boot)) // Nothing changed
        // Windows that are gone for now (e.g. minimized) are still remembered
        assertEquals(m.workspace(windowId: 2, appId: "b", isAppJustLaunched: false), "Web")
    }

    @Test func testReopenedAppGoesBack() {
        var m = WindowWorkspaceMemory()
        _ = m.record([W(windowId: 1, appId: "a", workspace: "3")], bootDate: boot)
        // New window id. Only a reopened app goes back, new windows of a running app open on the focused workspace
        assertEquals(m.workspace(windowId: 7, appId: "a", isAppJustLaunched: true), "3")
        assertEquals(m.workspace(windowId: 7, appId: "a", isAppJustLaunched: false), nil)
        assertEquals(m.workspace(windowId: 7, appId: "unknown", isAppJustLaunched: true), nil)
        assertEquals(m.workspace(windowId: 7, appId: nil, isAppJustLaunched: true), nil)
    }

    @Test func testAppGoesWhereMostOfItsWindowsAre() {
        var m = WindowWorkspaceMemory()
        _ = m.record([W(windowId: 1, appId: "a", workspace: "1"), W(windowId: 2, appId: "a", workspace: "2"), W(windowId: 3, appId: "a", workspace: "2")], bootDate: boot)
        assertEquals(m.apps["a"], "2")
        // Tie. Stays where it was
        _ = m.record([W(windowId: 1, appId: "a", workspace: "1"), W(windowId: 2, appId: "a", workspace: "2")], bootDate: boot)
        assertEquals(m.apps["a"], "2")
        _ = m.record([W(windowId: 1, appId: "a", workspace: "1")], bootDate: boot)
        assertEquals(m.apps["a"], "1")
    }

    @Test func testRebootForgetsWindowsButNotApps() {
        var m = WindowWorkspaceMemory()
        _ = m.record([W(windowId: 1, appId: "a", workspace: "3")], bootDate: boot)
        _ = m.record([W(windowId: 5, appId: "b", workspace: "1")], bootDate: boot.addingTimeInterval(30)) // Same boot
        assertEquals(m.windows, ["1": "3", "5": "1"])
        _ = m.record([W(windowId: 9, appId: "b", workspace: "1")], bootDate: boot.addingTimeInterval(86400))
        assertEquals(m.windows, ["9": "1"])
        assertEquals(m.apps, ["a": "3", "b": "1"])
    }

    @Test func testCodable() throws {
        var m = WindowWorkspaceMemory()
        _ = m.record([W(windowId: 1, appId: "a", workspace: "3")], bootDate: boot)
        assertEquals(try JSONDecoder().decode(WindowWorkspaceMemory.self, from: JSONEncoder().encode(m)), m)
    }
}
