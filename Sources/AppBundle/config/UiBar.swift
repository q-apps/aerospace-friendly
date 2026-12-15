/// Settings of the workspace bar. Only configurable in the Settings window. See: ``WorkspaceBar``
struct UiBar: Codable, Equatable, Sendable {
    enum Position: String, Codable, CaseIterable, Sendable { case bottom, top }
    enum AppLabels: String, Codable, CaseIterable, Sendable { case both, icons, names }
    enum Style: String, Codable, CaseIterable, Sendable { case translucent, solid }

    static let heightRange = 20 ... 48

    var enabled: Bool = false
    var position: Position = .bottom
    var height: Int = 28
    var appLabels: AppLabels = .both
    /// false means "only the workspace that is visible on the monitor"
    var showAllWorkspaces: Bool = true
    var style: Style = .translucent
    /// false means "only on the main monitor"
    var showOnAllMonitors: Bool = true
    /// Keep windows from being placed under the bar
    var reserveSpace: Bool = true

    init() {}

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = UiBar()
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? d.enabled
        position = try c.decodeIfPresent(Position.self, forKey: .position) ?? d.position
        let rawHeight = try c.decodeIfPresent(Int.self, forKey: .height) ?? d.height
        height = min(max(rawHeight, UiBar.heightRange.lowerBound), UiBar.heightRange.upperBound)
        appLabels = try c.decodeIfPresent(AppLabels.self, forKey: .appLabels) ?? d.appLabels
        showAllWorkspaces = try c.decodeIfPresent(Bool.self, forKey: .showAllWorkspaces) ?? d.showAllWorkspaces
        style = try c.decodeIfPresent(Style.self, forKey: .style) ?? d.style
        showOnAllMonitors = try c.decodeIfPresent(Bool.self, forKey: .showOnAllMonitors) ?? d.showOnAllMonitors
        reserveSpace = try c.decodeIfPresent(Bool.self, forKey: .reserveSpace) ?? d.reserveSpace
    }

    func isShown(onMainMonitor isMain: Bool) -> Bool { enabled && (showOnAllMonitors || isMain) }
}
