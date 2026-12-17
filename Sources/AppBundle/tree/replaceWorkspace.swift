import Common

// Workspaces are identified by name. When a workspace gets renamed or deleted in the Settings window, everything that
// belonged to the old name must be handed over to another workspace.
//
// Must be called after the config that contains the new list of workspaces is loaded, but before the next layout.
// Otherwise, windows get laid out according to the settings of a workspace that isn't in the list anymore.
// e.g. windows of a floating workspace would get tiled and lose their size

extension Workspace {
    @MainActor static func existing(byName name: String) -> Workspace? { all.first { $0.name == name } }
}

/// The new workspace takes the place of the old one: same windows, same arrangement, same monitor
@MainActor func renameWorkspace(_ oldName: String, to newName: String, layout: Layout? = nil) {
    guard oldName != newName, let old = Workspace.existing(byName: oldName) else { return }
    let wasVisible = old.isVisible
    let focus = globalFocus
    let new = Workspace.get(byName: newName)
    // It's fine if it fails. It means that the new workspace must be on another monitor
    _ = old.workspaceMonitorInfo.bindWorkspace(new)

    let mostRecentWindow = old.mostRecentWindowRecursive
    if new.rootTilingContainer.children.isEmpty {
        let root = old.rootTilingContainer
        new.rootTilingContainer.unbindFromParent()
        root.bind(to: new, adaptiveWeight: 1, index: INDEX_BIND_LAST)
        if let layout { root.layout = layout }
    }
    moveWindows(from: old, to: new)
    mostRecentWindow?.markAsMostRecentChild()

    if focus.workspace == old {
        _ = focus.windowOrNil?.focusWindow() ?? new.focusWorkspace()
    } else if wasVisible {
        _ = new.workspaceMonitorInfo.setVisibleWorkspace(new)
    }
    forgetWorkspace(oldName, replacement: newName)
}

/// Moves windows to the target workspace. If the old workspace was visible, its monitor shows another workspace
@MainActor func deleteWorkspace(_ oldName: String, moveWindowsTo targetName: String) {
    guard oldName != targetName, let old = Workspace.existing(byName: oldName) else { return }
    let target = Workspace.get(byName: targetName)
    let monitor = old.workspaceMonitorInfo
    let focus = globalFocus

    let mostRecentWindowOfTarget = target.mostRecentWindowRecursive
    moveWindows(from: old, to: target)
    mostRecentWindowOfTarget?.markAsMostRecentChild()

    if focus.workspace == old {
        _ = focus.windowOrNil?.focusWindow() ?? target.focusWorkspace()
    }
    if old.isVisible {
        let candidates = config.persistentWorkspaces.map { Workspace.get(byName: $0) }.filter { !$0.isVisible }
        let isOnSameMonitor = { (it: Workspace) in it.workspaceMonitorInfo.rect.topLeftCorner == monitor.rect.topLeftCorner }
        _ = (candidates.filter(isOnSameMonitor) + candidates.filter { !isOnSameMonitor($0) })
            .first { monitor.setVisibleWorkspace($0) }
    }
    forgetWorkspace(oldName, replacement: targetName)
}

@MainActor private func moveWindows(from old: Workspace, to new: Workspace) {
    func move(_ windows: [Window], _ container: NonLeafTreeNodeObject) {
        for window in windows { window.bind(to: container, adaptiveWeight: WEIGHT_AUTO, index: INDEX_BIND_LAST) }
    }
    move(old.rootTilingContainer.allLeafWindowsRecursive, new.rootTilingContainer)
    move(old.floatingWindows, new.floatingWindowsContainer)
    move(old.macOsNativeFullscreenWindowsContainer.allLeafWindowsRecursive, new.macOsNativeFullscreenWindowsContainer)
    move(old.macOsNativeHiddenAppsWindowsContainer.allLeafWindowsRecursive, new.macOsNativeHiddenAppsWindowsContainer)
}

/// Otherwise, 'workspace-back-and-forth' and friends would bring the old workspace back
@MainActor private func forgetWorkspace(_ oldName: String, replacement: String) {
    replaceWorkspaceInFocusHistory(oldName, with: replacement)
    for monitor in globalUnsortedMonitorInfos {
        let container = monitor.toMonitorOrRearrangeMonitors().getWorkspacesContainerOrCreate()
        if container.prevVisibleWorkspaceName == oldName { container.prevVisibleWorkspaceName = nil }
    }
}
