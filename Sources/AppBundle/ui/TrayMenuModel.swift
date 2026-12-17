import AppKit
import Common

public final class TrayMenuModel: ObservableObject {
    @MainActor public static let shared = TrayMenuModel()

    private init() {}

    /// Is "layouting" enabled
    @Published var isEnabled: Bool = true
    @Published var lastReloadConfigContainedWarnings: Bool = false
    @Published var axPermissionStatus: AxPermissionStatus = .waitingWithPrompt {
        didSet { axPermissionStatusPoll?.cancel() }
    }
    var axPermissionStatusPoll: Task<Void, Never>? = nil
}

enum AxPermissionStatus: Equatable {
    case granted
    case waiting
    case waitingWithPrompt
}

/// Updates everything in the UI that depends on windows and workspaces
@MainActor func updateTrayText() {
    SettingsModel.shared.refreshLiveIfVisible()
    WorkspaceBar.refresh()
}
