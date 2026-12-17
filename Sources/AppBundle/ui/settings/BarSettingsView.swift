import Common
import SwiftUI

struct BarSettingsView: View {
    @EnvironmentObject var model: SettingsModel

    var body: some View {
        Form {
            Section {
                Toggle("Show the bar", isOn: binding(\.enabled))
                Text("Shows your workspaces and the apps that are open in each of them, even if you're not there. Click a workspace or an app to go to it.")
                    .font(.callout)
                    .foregroundColor(.secondary)
                WorkspaceBarView(content: preview)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .allowsHitTesting(false)
                    .accessibilityLabel("Preview of the bar")
            } header: {
                Text("Bar")
            }

            Section {
                Picker("Position", selection: binding(\.position)) {
                    Text("Bottom of the screen").tag(UiBar.Position.bottom)
                    Text("Top of the screen").tag(UiBar.Position.top)
                }
                Stepper(value: binding(\.height), in: UiBar.heightRange, step: 2) {
                    Text("Height: \(model.settings.bar.height) pt")
                }
                Picker("Background", selection: binding(\.style)) {
                    Text("Translucent").tag(UiBar.Style.translucent)
                    Text("Solid").tag(UiBar.Style.solid)
                }
                Toggle("Show on all monitors", isOn: binding(\.showOnAllMonitors))
                Picker("With several monitors, each bar shows", selection: binding(\.workspaces)) {
                    Text("Workspaces on its monitor").tag(UiBar.Workspaces.sameMonitor)
                    Text("All workspaces").tag(UiBar.Workspaces.all)
                }
                Toggle("Keep windows clear of the bar", isOn: binding(\.reserveSpace))
                    .help("Tiled windows never go under the bar. Floating windows are moved away when the bar appears, but you can drag them back")
            } header: {
                Text("Look")
            }
            .disabled(!model.settings.bar.enabled)
        }
        .formStyle(.grouped)
    }

    private var preview: BarContent {
        let sampleApps = [["Safari", "Notes"], ["Mail", "iCal", "Music"], ["Preview"]]
        return BarContent(
            bar: model.settings.bar,
            workspaces: model.workspaceRows.enumerated().map { index, row in
                .init(
                    name: row.name,
                    shortcut: nil,
                    isFocused: index == 0,
                    isVisible: index == 0,
                    isListed: true,
                    apps: (sampleApps.getOrNil(atIndex: index) ?? []).enumerated().map { appIndex, app in
                        .init(id: app, name: app, appId: "com.apple.\(app)", bundlePath: nil, windowIds: [], isFocused: index == 0 && appIndex == 0)
                    },
                )
            },
            mode: nil,
        )
    }

    private func binding<T>(_ keyPath: WritableKeyPath<UiBar, T>) -> Binding<T> {
        Binding(
            get: { model.settings.bar[keyPath: keyPath] },
            set: { newValue in model.update { $0.bar[keyPath: keyPath] = newValue } },
        )
    }
}

/// Separate view, because the menu bar menu doesn't observe SettingsModel
struct BarMenuToggle: View {
    @ObservedObject var model: SettingsModel = .shared

    var body: some View {
        Toggle("Show Bar", isOn: Binding(
            get: { model.settings.bar.enabled },
            set: { newValue in model.update { $0.bar.enabled = newValue } },
        ))
    }
}
