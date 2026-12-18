import AppKit
import Common
import SwiftUI

/// The bar with workspaces and apps at the edge of the screen
@MainActor
enum WorkspaceBar {
    private static var panels: [BarPanel] = []

    static func refresh() {
        if isUnitTest { return }
        let isEnabled = config.bar.enabled && TrayMenuModel.shared.isEnabled
        let screens = NSScreen.screens
        let monitors = !isEnabled ? [] : globalUnsortedMonitorInfos.filter {
            config.bar.isShown(onMainMonitor: $0.isMain) && screens.indices.contains($0.monitorAppKitNsScreenScreensId - 1)
        }
        while panels.count > monitors.count { panels.removeLast().close() }
        while panels.count < monitors.count { panels.append(BarPanel()) }
        for (panel, monitor) in zip(panels, monitors) {
            panel.show(BarContent(monitor: monitor), on: screens[monitor.monitorAppKitNsScreenScreensId - 1])
        }
        updateTitles()
    }

    // MARK: - Window titles

    private static var isFetchingTitles = false
    private static var titlePollTimer: Timer? = nil

    /// Titles change without any window events (e.g. switching tabs in a browser), so they are also checked periodically.
    /// Only the windows of the apps that show titles are checked
    private static func updateTitles() {
        let windows = windowsWithBarTitles()
        if windows.isEmpty {
            titlePollTimer?.invalidate()
            titlePollTimer = nil
            barWindowTitles = [:]
            return
        }
        if titlePollTimer == nil {
            titlePollTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { _ in
                Task.startUnstructured { @MainActor in updateTitles() }
            }
        }
        if isFetchingTitles { return }
        isFetchingTitles = true
        Task.startUnstructured { @MainActor in
            defer { isFetchingTitles = false }
            var titles: [OpaqueWindowId: String] = [:]
            for window in windows {
                titles[window.windowId] = (try? await window.getTitle(.nonCancellable)) ?? barWindowTitles[window.windowId]
            }
            if titles != barWindowTitles {
                barWindowTitles = titles
                refresh() // Doesn't fetch again: isFetchingTitles is still true
            }
        }
    }

    fileprivate static func focusWorkspace(_ name: String) {
        guard let token: RunSessionGuard = .isServerEnabled else { return }
        Task.startUnstructured { @MainActor in
            try await runLightSession(.menuBarButton, token) { _ = Workspace.get(byName: name).focusWorkspace() }
        }
    }

    fileprivate static func focusApp(_ item: BarContent.AppItem) {
        guard let token: RunSessionGuard = .isServerEnabled else { return }
        Task.startUnstructured { @MainActor in
            try await runLightSession(.menuBarButton, token) {
                let alive = item.windowIds.filter { Window.get(byId: $0) != nil }
                let mostRecent = alive.first.flatMap { Window.get(byId: $0) }?.nodeWorkspace?.mostRecentWindowRecursive?.windowId
                guard let id = windowToFocus(alive, focused: globalFocus.windowOrNil?.windowId, mostRecent: mostRecent),
                      let window = Window.get(byId: id) else { return }
                _ = window.focusWindow()
                window.nativeFocus() // The window may be focused in AeroSpace but not in macOS. e.g. if Settings window is active
            }
        }
    }
}

private final class BarPanel: NSPanelHud {
    private var hostingView: BarHostingView? = nil
    private var content: BarContent? = nil

    override init() {
        super.init()
        // .floating level: above windows, but below the Dock, so that the Dock is still usable if it hides automatically.
        // No .fullScreenAuxiliary: don't cover native fullscreen apps
        self.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        self.hasShadow = false
        self.animationBehavior = .none
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func show(_ new: BarContent, on screen: NSScreen) {
        let area = screen.visibleFrame
        let height = CGFloat(new.bar.height)
        let newFrame = NSRect(x: area.minX, y: new.bar.position == .bottom ? area.minY : area.maxY - height, width: area.width, height: height)
        if new != content {
            content = new
            let view = WorkspaceBarView(
                content: new,
                onWorkspaceClick: WorkspaceBar.focusWorkspace,
                onAppClick: WorkspaceBar.focusApp,
                onRename: SettingsModel.shared.openRename,
            )
            if let hostingView {
                hostingView.rootView = view
            } else {
                let hostingView = BarHostingView(rootView: view)
                hostingView.sizingOptions = [] // The size is defined by the panel
                self.hostingView = hostingView
                contentView = hostingView
            }
        }
        if frame != newFrame { setFrame(newFrame, display: true) }
        if !isVisible { orderFrontRegardless() }
    }
}

private final class BarHostingView: NSHostingView<WorkspaceBarView> {
    /// The app is never active. Without it, the first click would be ignored
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
