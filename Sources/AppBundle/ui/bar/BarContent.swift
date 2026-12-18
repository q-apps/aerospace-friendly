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
        /// Title of the app's window. Only for the apps that are configured to show titles
        var title: String? = nil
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
        let titleAppIds = Set(config.bar.titleApps.map(\.appId))
        // Monitors must always show some workspace. If there are more monitors than workspaces, it's not in the list
        let unlisted = Workspace.all.filter { !names.contains($0.name) && ($0.isVisible || !$0.isEffectivelyEmpty) }
        bar = config.bar
        workspaces = (names.map { Workspace.get(byName: $0) } + unlisted)
            .filter { config.bar.workspaces == .all || $0.workspaceMonitorInfo.rect.topLeftCorner == monitor.rect.topLeftCorner }
            .sorted { barWorkspaceOrder($0.name, $1.name) }
            .map { workspace in
                WorkspaceItem(
                    name: workspace.name,
                    shortcut: keys[workspace.name].flatMap { $0 }.map { prettyShortcut("\(modifier)-\($0)") },
                    isFocused: workspace == focus.workspace,
                    isVisible: workspace.isVisible,
                    isListed: names.contains(workspace.name),
                    apps: barApps(workspace.allLeafWindowsRecursive, focused: focus.windowOrNil, titleAppIds: titleAppIds, titles: barWindowTitles),
                )
            }
        mode = activeMode?.takeIf { $0 != mainModeId }
    }
}

/// Numbered workspaces go first, by number (2 before 10). Then the rest, alphabetically
func barWorkspaceOrder(_ a: String, _ b: String) -> Bool {
    switch (Int(a), Int(b)) {
        case let (x?, y?): x != y ? x < y : a < b
        case (_?, nil): true
        case (nil, _?): false
        case (nil, nil): a.localizedStandardCompare(b) == .orderedAscending
    }
}

/// One item per app, in the order of windows
@MainActor func barApps(
    _ windows: [Window],
    focused: Window?,
    titleAppIds: Set<String> = [],
    titles: [OpaqueWindowId: String] = [:],
) -> [BarContent.AppItem] {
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
        // The focused window, otherwise the first one
        let titleWindow = windows.first { $0 == focused } ?? windows.first.orDie()
        let showsTitle = app.rawAppBundleId.map(titleAppIds.contains) == true
        return BarContent.AppItem(
            id: id,
            name: app.name ?? "Unknown app",
            appId: app.rawAppBundleId,
            bundlePath: app.bundlePath,
            windowIds: windows.map(\.windowId),
            isFocused: windows.contains { $0 == focused },
            title: showsTitle ? titles[titleWindow.windowId]?.takeIf { !$0.isEmpty } : nil,
        )
    }
}

/// Titles of the windows of the apps that show titles in the bar. Fetching titles is slow, so they are fetched in the background
@MainActor var barWindowTitles: [OpaqueWindowId: String] = [:]

/// Windows whose titles the bar shows
@MainActor func windowsWithBarTitles() -> [Window] {
    let appIds = Set(config.bar.titleApps.map(\.appId))
    if appIds.isEmpty || !config.bar.enabled { return [] }
    return Workspace.all.flatMap(\.allLeafWindowsRecursive).filter { $0.app.rawAppBundleId.map(appIds.contains) == true }
}

/// Clicking an app focuses its most recent window. Clicking it again goes through its other windows
func windowToFocus(_ windowIds: [OpaqueWindowId], focused: OpaqueWindowId?, mostRecent: OpaqueWindowId?) -> OpaqueWindowId? {
    if let focused, let index = windowIds.firstIndex(of: focused) {
        return windowIds[(index + 1) % windowIds.count]
    }
    return mostRecent.flatMap { windowIds.contains($0) ? $0 : nil } ?? windowIds.first
}
