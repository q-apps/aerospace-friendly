import AppKit
import Common

/// Remembers which workspace every window and every app was on, so that windows go back to their workspaces:
/// - When AeroSpace is restarted. Window ids survive the restart, so every window goes back exactly where it was
/// - When an app is reopened. Its windows have new ids, so the app goes back to the workspace where it was last seen
///
/// Window ids are only unique until reboot, that's why window entries are dropped after reboot. App entries are kept.
/// App rules (on-window-detected callbacks) are run afterwards, so they still win
struct WindowWorkspaceMemory: Codable, Equatable {
    var bootDate: Date? = nil
    var windows: [String: String] = [:] // Window id -> workspace name
    var apps: [String: String] = [:] // App bundle id -> workspace name

    static let maxWindowEntries = 1000

    struct LiveWindow {
        let windowId: UInt32
        let appId: String?
        let workspace: String
    }

    /// - Parameter isAppJustLaunched: true for windows that the app opens right after it was launched.
    ///   Otherwise, new windows of an already running app open on the focused workspace, as usual
    func workspace(windowId: UInt32, appId: String?, isAppJustLaunched: Bool) -> String? {
        windows[String(windowId)] ?? (isAppJustLaunched ? appId.flatMap { apps[$0] } : nil)
    }

    /// - Returns: true if anything has changed
    mutating func record(_ live: [LiveWindow], bootDate newBootDate: Date) -> Bool {
        let before = self
        if bootDate.map({ abs($0.timeIntervalSince(newBootDate)) > 60 }) ?? true {
            windows = [:] // Rebooted. Window ids may be reused by other windows
            bootDate = newBootDate
        }
        // Windows that aren't detected at the moment (minimized, or not registered yet) keep their old entries
        var newWindows = windows
        for window in live { newWindows[String(window.windowId)] = window.workspace }
        if newWindows.count > Self.maxWindowEntries {
            let liveIds = Set(live.map { String($0.windowId) })
            newWindows = newWindows.filter { liveIds.contains($0.key) }
        }
        windows = newWindows
        // An app that has windows on several workspaces goes back to the one with most of its windows
        for (appId, windowsOfApp) in Dictionary(grouping: live.filter { $0.appId != nil }, by: { $0.appId.orDie() }) {
            let counts = Dictionary(grouping: windowsOfApp, by: \.workspace).mapValues(\.count)
            let current = apps[appId]
            let best = counts.max { a, b in a.value != b.value ? a.value < b.value : (b.key == current && a.key != current) }.orDie().key
            if counts[current ?? ""] != counts[best] { apps[appId] = best }
        }
        return self != before
    }
}

@MainActor private var memory: WindowWorkspaceMemory? = nil

private func windowWorkspaceMemoryUrl() -> URL {
    FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first.orDie()
        .appending(path: "AeroSpace").appending(path: "window-workspaces.json")
}

@MainActor private func loadedMemory() -> WindowWorkspaceMemory {
    if let memory { return memory }
    let loaded = (try? Data(contentsOf: windowWorkspaceMemoryUrl()))
        .flatMap { try? JSONDecoder().decode(WindowWorkspaceMemory.self, from: $0) } ?? WindowWorkspaceMemory()
    memory = loaded
    return loaded
}

/// The workspace where a newly detected window should go, or nil if it isn't remembered
@MainActor func rememberedWorkspace(windowId: OpaqueWindowId, macApp: MacApp) -> Workspace? {
    if isUnitTest { return nil }
    guard let nativeId = macApp.nativeWindowId(of: windowId) else { return nil }
    // Apps often restore several windows when they are launched. All of them go back
    let isAppJustLaunched = !MacWindow.allWindows.contains { $0.app.pid == macApp.pid }
        || macApp.nsApp.launchDate.map { $0.timeIntervalSinceNow > -10 } == true
    guard let name = loadedMemory().workspace(windowId: nativeId, appId: macApp.rawAppBundleId, isAppJustLaunched: isAppJustLaunched) else { return nil }
    // Don't bring back workspaces that were deleted in the meantime
    guard config.persistentWorkspaces.contains(name) || Workspace.all.contains(where: { $0.name == name }) else { return nil }
    return Workspace.get(byName: name)
}

/// ProcessInfo.systemUptime doesn't include the time the Mac was asleep, so it can't be used
private func systemBootDate() -> Date? {
    var bootTime = timeval()
    var size = MemoryLayout<timeval>.size
    guard unsafe sysctlbyname("kern.boottime", &bootTime, &size, nil, 0) == 0 else { return nil }
    return Date(timeIntervalSince1970: TimeInterval(bootTime.tv_sec))
}

/// Called after every refresh session
@MainActor func rememberWindowWorkspaces() {
    if isUnitTest || isStartup { return } // During startup, not all windows are detected yet
    let live = MacWindow.allWindows.compactMap { window -> WindowWorkspaceMemory.LiveWindow? in
        guard let workspace = window.nodeWorkspace, let nativeId = window.macApp.nativeWindowId(of: window.windowId) else { return nil }
        return WindowWorkspaceMemory.LiveWindow(windowId: nativeId, appId: window.app.rawAppBundleId, workspace: workspace.name)
    }
    if live.isEmpty { return } // e.g. the screen is locked, and all windows look closed
    var new = loadedMemory()
    guard let bootDate = systemBootDate(), new.record(live, bootDate: bootDate) else { return }
    memory = new
    let url = windowWorkspaceMemoryUrl()
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? JSONEncoder().encode(new).write(to: url, options: .atomic)
}
