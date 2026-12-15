import AppKit
import Common

extension MonitorInfo {
    /// ``visibleRect`` without the space that is reserved for the workspace bar
    @MainActor var visibleRectWithoutBar: Rect {
        let bar = config.bar
        guard bar.reserveSpace && bar.isShown(onMainMonitor: isMain) && TrayMenuModel.shared.isEnabled else { return visibleRect }
        let height = CGFloat(bar.height)
        return Rect(
            topLeftX: visibleRect.topLeftX,
            topLeftY: visibleRect.topLeftY + (bar.position == .top ? height : 0),
            width: visibleRect.width,
            height: visibleRect.height - height,
        )
    }
}

extension Rect {
    /// Moves the rect vertically to fit into the container. Shrinks the rect only if it's higher than the container.
    /// nil if the rect already fits
    func fittedVertically(into container: Rect) -> Rect? {
        if minY >= container.minY && maxY <= container.maxY { return nil }
        let newHeight = min(height, container.height)
        let newY = min(max(minY, container.minY), container.maxY - newHeight)
        return Rect(topLeftX: topLeftX, topLeftY: newY, width: width, height: newHeight)
    }
}

@MainActor private var barOfFittedWorkspaces: UiBar? = nil
@MainActor private var fittedWorkspaces: Set<String> = []

/// Tiling windows never overlap the bar, but nothing lays out floating windows. Move them away from the bar once, when
/// the bar appears. After that, users are free to drag windows wherever they want, similar to the Dock
@MainActor func moveFloatingWindowsAwayFromBar(_ workspace: Workspace) async throws {
    if barOfFittedWorkspaces != config.bar {
        barOfFittedWorkspaces = config.bar
        fittedWorkspaces = []
    }
    let monitor = workspace.workspaceMonitorInfo
    if !config.bar.reserveSpace || !config.bar.isShown(onMainMonitor: monitor.isMain) { return }
    let key = "\(workspace.name) \(monitor.rect.topLeftCorner)" // Once per monitor
    if fittedWorkspaces.contains(key) || isLeftMouseButtonDown { return }
    let container = monitor.visibleRectWithoutBar
    for window in workspace.floatingWindows {
        guard let rect = try await window.getAxRect(.cancellable), monitor.rect.contains(rect.center) else { continue }
        guard let new = rect.fittedVertically(into: container) else { continue }
        window.setAxFrame(new.topLeftCorner, new.height == rect.height ? nil : CGSize(width: new.width, height: new.height))
    }
    fittedWorkspaces.insert(key)
}
