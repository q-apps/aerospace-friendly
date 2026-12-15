import Common
import SwiftUI

struct BarSettingsView: View {
    @EnvironmentObject var model: SettingsModel

    var body: some View {
        Form {
            Section {
                Toggle("Show the workspace bar", isOn: binding(\.enabled))
                Text("A bar at the edge of the screen with your workspaces and the apps in the current one. Click a workspace or an app to go to it.")
                    .font(.callout)
                    .foregroundColor(.secondary)
                WorkspaceBarView(content: preview)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .allowsHitTesting(false)
                    .accessibilityLabel("Preview of the workspace bar")
            } header: {
                Text("Workspace Bar")
            }

            Section {
                Picker("Workspaces", selection: binding(\.showAllWorkspaces)) {
                    Text("All workspaces").tag(true)
                    Text("Only the current one").tag(false)
                }
                Picker("Show apps as", selection: binding(\.appLabels)) {
                    Text("Icons and names").tag(UiBar.AppLabels.both)
                    Text("Icons").tag(UiBar.AppLabels.icons)
                    Text("Names").tag(UiBar.AppLabels.names)
                }
            } header: {
                Text("Content")
            }
            .disabled(!model.settings.bar.enabled)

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
        let rows = model.workspaceRows
        return BarContent(
            bar: model.settings.bar,
            workspaces: rows.enumerated()
                .map { .init(name: $1.name, shortcut: nil, isVisible: $0 == 0, isFloating: $1.isFloating) }
                .filter { model.settings.bar.showAllWorkspaces || $0.isVisible },
            apps: [
                .init(id: "1", name: "Safari", appId: "com.apple.Safari", bundlePath: nil, windowIds: [1, 2].map(OpaqueWindowId.init), isFocused: true),
                .init(id: "2", name: "Notes", appId: "com.apple.Notes", bundlePath: nil, windowIds: [OpaqueWindowId(3)], isFocused: false),
                .init(id: "3", name: "Music", appId: "com.apple.Music", bundlePath: nil, windowIds: [OpaqueWindowId(4)], isFocused: false),
            ],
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
        Toggle("Show Workspace Bar", isOn: Binding(
            get: { model.settings.bar.enabled },
            set: { newValue in model.update { $0.bar.enabled = newValue } },
        ))
    }
}
