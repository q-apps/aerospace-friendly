import Common
import SwiftUI

struct BarSettingsView: View {
    @EnvironmentObject var model: SettingsModel
    @State private var showAddTitleApps = false

    var body: some View {
        Form {
            Section {
                Toggle("Show the bar", isOn: binding(\.enabled))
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
                    .help("Windows stay out from under the bar")
            } header: {
                Text("Look")
            }
            .disabled(!model.settings.bar.enabled)

            Section {
                ForEach(model.settings.bar.titleApps) { app in
                    HStack(spacing: 10) {
                        AppIconView(bundlePath: nil, appId: app.appId, size: 20)
                        Text(app.appName)
                        Spacer()
                        Button {
                            model.removeBarTitleApp(app.appId)
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.borderless)
                        .help("Show only the icon of \(app.appName)")
                    }
                }
                Button {
                    showAddTitleApps = true
                } label: {
                    Label("Add Apps…", systemImage: "plus")
                }
            } header: {
                Text("Window titles")
            }
            .disabled(!model.settings.bar.enabled)
        }
        .formStyle(.grouped)
        .sheet(isPresented: $showAddTitleApps) {
            AppPickerSheet(mode: .barTitles, isPresented: $showAddTitleApps)
        }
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
                        // The first app of the first workspace shows what a title looks like, if any titles are on
                        let title = index == 0 && appIndex == 0 && !model.settings.bar.titleApps.isEmpty ? "Window title" : nil
                        return .init(id: app, name: app, appId: "com.apple.\(app)", bundlePath: nil, windowIds: [], isFocused: index == 0 && appIndex == 0, title: title)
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
