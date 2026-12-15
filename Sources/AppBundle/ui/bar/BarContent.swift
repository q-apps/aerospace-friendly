import AppKit
import Common

/// Everything that the workspace bar of a single monitor shows
struct BarContent: Equatable {
    struct WorkspaceItem: Equatable, Identifiable {
        let name: String
        let shortcut: String?
        let isVisible: Bool
        let isFloating: Bool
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
    var apps: [AppItem]
    var mode: String?
}

extension BarContent {
    @MainActor init(visibleWorkspace: Workspace) {
        let model = SettingsModel.shared
        let modifier = model.effectiveWorkspaceModifier
        bar = config.bar
        var rows = model.workspaceRows.map { (name: $0.name, key: $0.key) }
        // Monitors must always show some workspace. If there are more monitors than workspaces, it's not in the list
        if !rows.contains(where: { $0.name == visibleWorkspace.name }) { rows.append((visibleWorkspace.name, nil)) }
        workspaces = rows
            .filter { config.bar.showAllWorkspaces || $0.name == visibleWorkspace.name }
            .map { row in
                WorkspaceItem(
                    name: row.name,
                    shortcut: row.key.map { prettyShortcut("\(modifier)-\($0)") },
                    isVisible: row.name == visibleWorkspace.name,
                    isFloating: config.floatingWorkspaces.contains(row.name),
                )
            }
        apps = barApps(visibleWorkspace.allLeafWindowsRecursive, focused: globalFocus.windowOrNil)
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
