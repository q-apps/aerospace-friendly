/// Settings of the workspace bar. Only configurable in the Settings window. See: ``WorkspaceBar``
struct UiBar: Codable, Equatable, Sendable {
    enum Position: String, Codable, CaseIterable, Sendable { case bottom, top }
    /// If there are several monitors: the bar shows only workspaces of its monitor or all workspaces
    enum Workspaces: String, Codable, CaseIterable, Sendable { case sameMonitor, all }
    enum Style: String, Codable, CaseIterable, Sendable { case translucent, solid }

    static let heightRange = 20 ... 48

    var enabled: Bool = false
    var position: Position = .bottom
    var height: Int = 28
    var workspaces: Workspaces = .sameMonitor
    var style: Style = .translucent
    /// false means "only on the main monitor"
    var showOnAllMonitors: Bool = true
    /// Keep windows from being placed under the bar
    var reserveSpace: Bool = true
    /// Apps that show the title of their window next to their icon. Titles are off for all the other apps
    var titleApps: [UiApp] = []

    init() {}

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = UiBar()
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? d.enabled
        position = try c.decodeIfPresent(Position.self, forKey: .position) ?? d.position
        let rawHeight = try c.decodeIfPresent(Int.self, forKey: .height) ?? d.height
        height = min(max(rawHeight, UiBar.heightRange.lowerBound), UiBar.heightRange.upperBound)
        workspaces = try c.decodeIfPresent(Workspaces.self, forKey: .workspaces) ?? d.workspaces
        style = try c.decodeIfPresent(Style.self, forKey: .style) ?? d.style
        showOnAllMonitors = try c.decodeIfPresent(Bool.self, forKey: .showOnAllMonitors) ?? d.showOnAllMonitors
        reserveSpace = try c.decodeIfPresent(Bool.self, forKey: .reserveSpace) ?? d.reserveSpace
        titleApps = try c.decodeIfPresent([UiApp].self, forKey: .titleApps) ?? []
    }

    func isShown(onMainMonitor isMain: Bool) -> Bool { enabled && (showOnAllMonitors || isMain) }
}
