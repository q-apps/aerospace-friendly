import AppKit
import Common

/// Everything that the bar of a single monitor shows
struct BarContent: Equatable {
    struct WorkspaceItem: Equatable, Identifiable {
        let name: String
        let shortcut: String?
        let isFocused: Bool
        /// Visible on some monitor, not necessarily focused
        let isVisible: Bool
        /// false for automatically created workspaces. They don't have any settings
        let isListed: Bool
        let apps: [AppItem]
        var id: String { name }
    }

    struct AppItem: Equatable, Identifiable {
        let id: String
        let name: String
        let appId: String?
        let bundlePath: String?
        let windowIds: [OpaqueWindowId]
        let isFocused: Bool
    }

    var bar: UiBar
    var workspaces: [WorkspaceItem]
    var mode: String?
}

extension BarContent {
    @MainActor init(monitor: MonitorInfo) {
        let model = SettingsModel.shared
        let modifier = model.effectiveWorkspaceModifier
        let focus = globalFocus
        let keys = Dictionary(model.workspaceRows.map { ($0.name, $0.key) }, uniquingKeysWith: { a, _ in a })
        let names = config.persistentWorkspaces.elements
        // Monitors must always show some workspace. If there are more monitors than workspaces, it's not in the list
        let unlisted = Workspace.all.filter { !names.contains($0.name) && ($0.isVisible || !$0.isEffectivelyEmpty) }
        bar = config.bar
        workspaces = (names.map { Workspace.get(byName: $0) } + unlisted)
            .filter { config.bar.workspaces == .all || $0.workspaceMonitorInfo.rect.topLeftCorner == monitor.rect.topLeftCorner }
            .map { workspace in
                WorkspaceItem(
                    name: workspace.name,
                    shortcut: keys[workspace.name].flatMap { $0 }.map { prettyShortcut("\(modifier)-\($0)") },
                    isFocused: workspace == focus.workspace,
                    isVisible: workspace.isVisible,
                    isListed: names.contains(workspace.name),
                    apps: barApps(workspace.allLeafWindowsRecursive, focused: focus.windowOrNil),
                )
            }
        mode = activeMode?.takeIf { $0 != mainModeId }
    }
}

/// One item per app, in the order of windows
@MainActor func barApps(_ windows: [Window], focused: Window?) -> [BarContent.AppItem] {
    var order: [String] = []
    var byApp: [String: [Window]] = [:]
    for window in windows {
        let id = "\(window.app.pid)"
        if byApp[id] == nil { order.append(id) }
        byApp[id, default: []].append(window)
    }
    return order.map { id in
        let windows = byApp[id].orDie()
        let app = windows.first.orDie().app
        return BarContent.AppItem(
            id: id,
            name: app.name ?? "Unknown app",
            appId: app.rawAppBundleId,
            bundlePath: app.bundlePath,
            windowIds: windows.map(\.windowId),
            isFocused: windows.contains { $0 == focused },
        )
    }
}

/// Clicking an app focuses its most recent window. Clicking it again goes through its other windows
func windowToFocus(_ windowIds: [OpaqueWindowId], focused: OpaqueWindowId?, mostRecent: OpaqueWindowId?) -> OpaqueWindowId? {
    if let focused, let index = windowIds.firstIndex(of: focused) {
        return windowIds[(index + 1) % windowIds.count]
    }
    return mostRecent.flatMap { windowIds.contains($0) ? $0 : nil } ?? windowIds.first
}
