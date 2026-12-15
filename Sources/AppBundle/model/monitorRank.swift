import Common

/// The main monitor is the first one. The rest go from left to right, then from top to bottom
func sortedByRank(_ monitors: [MonitorInfo]) -> [MonitorInfo] {
    monitors.filter(\.isMain) + monitors.filter { !$0.isMain }.sortedBy([\.rect.minX, \.rect.minY])
}

/// rank is one-based. Falls back to the previous monitor if there are fewer monitors: fourth -> third -> second -> main
func resolveMonitorRank(_ rank: Int, _ monitors: [MonitorInfo]) -> MonitorInfo? {
    sortedByRank(monitors).getOrNil(atIndex: min(max(rank, 1), monitors.count) - 1)
}

extension Workspace {
    /// Moves workspaces to the monitors that are picked in the Settings window. Monitors may get connected and
    /// disconnected at any time, that's why it's done in every refresh session
    @MainActor static func assignWorkspacesToRankedMonitors() {
        if config.workspaceMonitorRanks.isEmpty { return }
        let focusedWorkspace = globalFocus.workspace
        let names = config.persistentWorkspaces.filter { config.workspaceMonitorRanks[$0] != nil }
        for name in names {
            let workspace = Workspace.get(byName: name)
            guard let monitor = workspace.forceAssignedMonitorInfo,
                  monitor.rect.topLeftCorner != workspace.workspaceMonitorInfo.rect.topLeftCorner else { continue }
            _ = monitor.bindWorkspace(workspace)
        }
        // The focused workspace must stay visible if it was moved, or if its monitor was disconnected
        if !focusedWorkspace.isVisible { _ = focusedWorkspace.workspaceMonitorInfo.setVisibleWorkspace(focusedWorkspace) }
        // A monitor that had no workspaces shows an automatically created one. Replace it once there is a real one
        for monitor in globalUnsortedMonitorInfos {
            let visible = monitor.visibleWorkspace
            if config.persistentWorkspaces.contains(visible.name) || !visible.isEffectivelyEmpty { continue }
            let replacement = names.lazy.map { Workspace.get(byName: $0) }
                .first { !$0.isVisible && $0.workspaceMonitorInfo.rect.topLeftCorner == monitor.rect.topLeftCorner }
            guard let replacement else { continue }
            _ = visible == globalFocus.workspace ? replacement.focusWorkspace() : monitor.setVisibleWorkspace(replacement)
        }
    }
}
