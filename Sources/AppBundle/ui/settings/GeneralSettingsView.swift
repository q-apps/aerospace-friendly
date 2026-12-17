import AppKit
import Common
import SwiftUI

struct GeneralSettingsView: View {
    @EnvironmentObject var model: SettingsModel
    @EnvironmentObject var trayModel: TrayMenuModel
    @State private var confirmReset = false

    var body: some View {
        _ = model.configGeneration
        return Form {
            Section {
                Toggle("Arrange windows", isOn: Binding(get: { trayModel.isEnabled }, set: { setAeroSpaceEnabled($0) }))
                    .help("Turn off to pause AeroSpace. Shortcuts and the bar are off until you turn it on again")
                Toggle("Start AeroSpace when I log in", isOn: boolBinding(\.startAtLogin, current: config.startAtLogin))
                Toggle("Focus follows mouse", isOn: boolBinding(\.focusFollowsMouse, current: config.focusFollowsMouse.enabled))
                    .help("Windows get focus when you hover over them, without clicking")
                Toggle("Don't let apps be hidden with ⌘H", isOn: boolBinding(\.automaticallyUnhideMacosHiddenApps, current: config.automaticallyUnhideMacosHiddenApps))
                    .help("Hidden apps are brought back automatically. Useful if you hit ⌘H by accident.")
            } header: {
                Text("General")
            }

            Section {
                Stepper(value: gapBinding(\.innerGap, current: constantValue(config.gaps.inner.horizontal)), in: 0 ... 64, step: 2) {
                    Text("Space between windows: \(model.settings.innerGap ?? constantValue(config.gaps.inner.horizontal)) pt")
                }
                Stepper(value: gapBinding(\.outerGap, current: constantValue(config.gaps.outer.top)), in: 0 ... 64, step: 2) {
                    Text("Space around the screen edges: \(model.settings.outerGap ?? constantValue(config.gaps.outer.top)) pt")
                }
            } header: {
                Text("Look")
            }

            Section {
                HStack {
                    Button("Open config file") { openConfigFileInEditor() }
                    Button("Reload config") { model.reloadConfig() }
                    Button("Show settings file in Finder") {
                        let url = uiSettingsUrl()
                        if FileManager.default.fileExists(atPath: url.path) {
                            NSWorkspace.shared.activateFileViewerSelecting([url])
                        } else {
                            NSWorkspace.shared.open(url.deletingLastPathComponent())
                        }
                    }
                }
                if trayModel.lastReloadConfigContainedWarnings {
                    HStack {
                        Label("Your config file has warnings", systemImage: "exclamationmark.triangle")
                        Spacer()
                        Button("Show…") { showConfigWarnings() }
                    }
                }
                Text("Settings you change in this window are saved to \(uiSettingsUrl().path) and applied on top of " +
                    "\(configUrl.path). The config file itself is never modified, so anything you write there by hand keeps working.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Toggle("Use the workspace list from my config file instead", isOn: Binding(
                    get: { model.settings.useConfigFileWorkspaces },
                    set: { model.useConfigFileWorkspaces($0) },
                ))
                .help("For people who manage persistent-workspaces and workspace shortcuts by hand in the config file")
                Button("Reset everything changed in this window…", role: .destructive) { confirmReset = true }
            } header: {
                Text("Advanced")
            }
        }
        .formStyle(.grouped)
        .confirmationDialog("Reset all settings made in this window?", isPresented: $confirmReset) {
            Button("Reset", role: .destructive) { model.resetAllUiSettings() }
        } message: {
            Text("Workspaces, app assignments and the options above go back to what your config file says.")
        }
    }

    private func showConfigWarnings() {
        guard let token: RunSessionGuard = .isServerEnabled else { return }
        Task.startUnstructured {
            try await runLightSession(.menuBarButton, token) {
                _ = await reloadConfig_nonCancellable(args: ReloadConfigCmdArgs(rawArgs: []).with(\.warningsAsErrors, true))
            }
        }
    }

    private func constantValue(_ value: DynamicConfigValue<Int>) -> Int {
        switch value {
            case .constant(let v): v
            case .perMonitor(_, let defaultValue): defaultValue
        }
    }

    private func boolBinding(_ keyPath: WritableKeyPath<UiSettings, Bool?>, current: Bool) -> Binding<Bool> {
        Binding(
            get: { model.settings[keyPath: keyPath] ?? current },
            set: { newValue in model.update { $0[keyPath: keyPath] = newValue } },
        )
    }

    private func gapBinding(_ keyPath: WritableKeyPath<UiSettings, Int?>, current: Int) -> Binding<Int> {
        Binding(
            get: { model.settings[keyPath: keyPath] ?? current },
            set: { newValue in model.update { $0[keyPath: keyPath] = newValue } },
        )
    }
}
