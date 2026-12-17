import Common
import Foundation
import SwiftUI

@MainActor
public func menuBar(viewModel: TrayMenuModel) -> some Scene { // todo should it be converted to "SwiftUI struct"?
    MenuBarExtra {
        if viewModel.axPermissionStatus == .granted {
            if !viewModel.isEnabled { // It can be paused in Settings or by a shortcut
                Button("Resume AeroSpace") { setAeroSpaceEnabled(true) }
                Divider()
            }
            Button("Settings…") { SettingsModel.shared.open() }
                .keyboardShortcut(",", modifiers: .command)
            Button("Workspaces…") { SettingsModel.shared.open(.workspaces) }
            Button("Apps…") { SettingsModel.shared.open(.appRules) }
            Button("Keyboard Shortcuts…") { SettingsModel.shared.open(.shortcuts) }
            Divider()
            BarMenuToggle()
        } else {
            Button("AeroSpace needs permission to move windows…") {
                viewModel.axPermissionStatus = .waitingWithPrompt
            }
        }
        Divider()
        Button("Quit AeroSpace") {
            Task.startUnstructured {
                terminationHandler?.beforeTermination()
                terminateApp()
            }
        }.keyboardShortcut("Q", modifiers: .command)
    } label: {
        switch viewModel.axPermissionStatus {
            case .granted: Image(nsImage: AppIconArt.menuBarImage(isPaused: !viewModel.isEnabled))
            case .waiting, .waitingWithPrompt: Image(systemName: "exclamationmark.triangle.fill")
        }
    }
}

@MainActor
func setAeroSpaceEnabled(_ isEnabled: Bool) {
    Task.startUnstructured {
        try await runLightSession(.menuBarButton, .forceRun) {
            _ = await EnableCommand(args: EnableCmdArgs(rawArgs: [], targetState: isEnabled ? .on : .off))
                .run(.defaultEnv, .emptyStdin)
        }
    }
}

@MainActor @ViewBuilder
func openConfigButton(showShortcutGroup: Bool = false) -> some View {
    let editor = getTextEditorToOpenConfig()
    let button = Button("Open config in '\(editor.lastPathComponent)'") {
        openConfigFileInEditor()
    }.keyboardShortcut(",", modifiers: [.command, .option])
    switch showShortcutGroup {
        case true: shortcutGroup(label: Text("⌥ ⌘ ,"), content: button)
        case false: button
    }
}

@MainActor @ViewBuilder
func reloadConfigButton(showShortcutGroup: Bool = false, warningsAsErrors: Bool) -> some View {
    if let token: RunSessionGuard = .isServerEnabled {
        let button = Button("Reload config") {
            Task.startUnstructured {
                try await runLightSession(.menuBarButton, token) {
                    let args: ReloadConfigCmdArgs = ReloadConfigCmdArgs(rawArgs: []).with(\.warningsAsErrors, warningsAsErrors)
                    _ = await reloadConfig_nonCancellable(args: args)
                }
            }
        }.keyboardShortcut("R", modifiers: .command)
        switch showShortcutGroup {
            case true: shortcutGroup(label: Text("⌘ R"), content: button)
            case false: button
        }
    }
}

@MainActor
func openConfigFileInEditor() {
    let editor = getTextEditorToOpenConfig()
    let fallbackConfig: URL = FileManager.default.homeDirectoryForCurrentUser.appending(path: configDotfileName)
    switch findCustomConfigUrl() {
        case .file(let url):
            url.open(with: editor)
        case .noCustomConfigExists:
            _ = try? FileManager.default.copyItem(atPath: defaultConfigUrl.path, toPath: fallbackConfig.path)
            fallbackConfig.open(with: editor)
        case .ambiguousConfigError:
            fallbackConfig.open(with: editor)
    }
}

func shortcutGroup(label: some View, content: some View) -> some View {
    GroupBox {
        VStack(alignment: .trailing, spacing: 6) {
            label
                .foregroundStyle(Color.secondary)
            content
        }
    }
}

func getTextEditorToOpenConfig() -> URL {
    NSWorkspace.shared.urlForApplication(toOpen: findCustomConfigUrl().urlOrNil ?? defaultConfigUrl)?
        .takeIf { $0.lastPathComponent != "Xcode.app" } // Blacklist Xcode. It is too heavy to open plain text files
        ?? URL(filePath: "/System/Applications/TextEdit.app")
}
