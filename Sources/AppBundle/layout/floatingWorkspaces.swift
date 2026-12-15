import AppKit
import Common

// Floating workspaces: workspaces where nothing is tiled (see `floating-workspaces` config option / Settings window).
// Every window that lands in such a workspace becomes floating. When a window that was floated only because of
// its workspace is moved to a regular workspace, it gets tiled again.

@MainActor private var windowsFloatedByWorkspace: Set<OpaqueWindowId> = []

extension Workspace {
    @MainActor var isFloatingWorkspace: Bool { config.floatingWorkspaces.contains(name) }
}

@MainActor func markFloatedByWorkspace(_ windowId: OpaqueWindowId) {
    windowsFloatedByWorkspace.insert(windowId)
}

@MainActor func enforceFloatingWorkspaces() async {
    windowsFloatedByWorkspace = windowsFloatedByWorkspace.filter { Window.get(byId: $0) != nil }
    for workspace in Workspace.all {
        if workspace.isFloatingWorkspace {
            for window in workspace.rootTilingContainer.allLeafWindowsRecursive {
                window.bindAsFloatingWindow(to: workspace)
                windowsFloatedByWorkspace.insert(window.windowId)
            }
        } else if !windowsFloatedByWorkspace.isEmpty {
            for window in workspace.floatingWindows where windowsFloatedByWorkspace.contains(window.windowId) {
                windowsFloatedByWorkspace.remove(window.windowId)
                if config.floatingAppIds.contains(window.app.rawAppBundleId ?? "") { continue }
                _ = try? await window.relayoutWindow(on: workspace, .nonCancellable, forceTile: true)
            }
        }
    }
}

/// The configured layout is only used when the root container gets created. If the user changes the layout of a workspace
/// that is already in use, it must be applied explicitly
@MainActor func applyChangedWorkspaceLayouts(old: [String: Layout]) {
    for workspace in Workspace.all where old[workspace.name] != config.workspaceLayouts[workspace.name] {
        workspace.rootTilingContainer.layout = config.workspaceLayouts[workspace.name] ?? config.defaultRootContainerLayout
    }
}
