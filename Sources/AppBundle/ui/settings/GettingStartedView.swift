import AppKit
import Common
import SwiftUI

struct GettingStartedView: View {
    @EnvironmentObject var model: SettingsModel

    var body: some View {
        _ = model.configGeneration
        let mod = model.effectiveWorkspaceModifier
        let firstWs = model.workspaceRows.first { $0.key != nil }
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 16) {
                    Image(nsImage: AppIconArt.appIcon(size: 80))
                    PageHeader(
                        title: "Welcome to AeroSpace",
                        subtitle: "AeroSpace arranges your windows for you so they never overlap, and gives you workspaces: " +
                            "separate desktops you can flip between instantly. Here's everything you need to get going.",
                    )
                }
                GuideCard(
                    icon: "rectangle.split.3x1",
                    title: "Windows arrange themselves",
                    text: "Open a few apps and they line up side by side, filling the screen. You don't drag or resize windows by hand.",
                    shortcuts: [
                        ("Move focus between windows", group(["focus left", "focus down", "focus up", "focus right"])),
                        ("Move a window around", group(["move left", "move down", "move up", "move right"])),
                        ("Make a window bigger / smaller", group(["resize smart +50", "resize smart -50"])),
                    ],
                )
                GuideCard(
                    icon: "square.grid.3x3",
                    title: "Workspaces are like separate desktops",
                    text: "Each workspace holds its own set of windows. Switch to one and only its windows are shown. " +
                        "You start with one workspace and can add more whenever you like. Each one has its own settings: " +
                        "a shortcut key, a layout, and the apps that open in it. Set a workspace to Floating " +
                        "if you want normal, untiled macOS windows there.",
                    shortcuts: [
                        ("Go to a workspace", firstWs.map { prettyShortcut("\(mod)-\($0.key!)") + "  (\(prettyModifiers(mod)) + its key)" }),
                        ("Send the focused window to a workspace", firstWs.map { prettyShortcut("\(mod)-shift-\($0.key!)") + "  (\(prettyModifiers(mod))⇧ + its key)" }),
                        ("Jump back to the last workspace", shortcutFor(command: "workspace-back-and-forth")),
                    ],
                    action: ("Manage workspaces", { model.selectedTab = .workspaces }),
                )
                GuideCard(
                    icon: "app.badge.checkmark",
                    title: "Give every app a home",
                    text: "Tell AeroSpace where apps belong, e.g. your browser on 1, chat on 2, code on 3. " +
                        "Their windows will always open there, so you always know where to find them.",
                    shortcuts: [],
                    action: ("Assign apps to workspaces", { model.selectedTab = .appRules }),
                )
                GuideCard(
                    icon: "rectangle.stack",
                    title: "Layouts",
                    text: "Tiles puts windows side by side. Accordion stacks them on top of each other with a little peek of each, " +
                        "which is handy on small screens. Press the same shortcut again to flip between horizontal and vertical.",
                    shortcuts: [
                        ("Tiles layout", shortcutFor(command: "layout tiles horizontal vertical")),
                        ("Accordion layout", shortcutFor(command: "layout accordion horizontal vertical")),
                        ("Float / tile the focused window", shortcutFor(command: "layout floating tiling")),
                        ("Fullscreen", shortcutFor(command: "fullscreen")),
                    ],
                )
                GuideCard(
                    icon: "wand.and.stars",
                    title: "Service mode, for less common actions",
                    text: "Service mode swaps your keys to a second set of commands, like resetting a messy layout or " +
                        "grouping windows together. Press Esc to leave it.",
                    shortcuts: [
                        ("Enter service mode", shortcutFor(command: "mode service")),
                    ],
                    action: ("See every shortcut", { model.selectedTab = .shortcuts }),
                )
                GuideCard(
                    icon: "lightbulb",
                    title: "Good to know",
                    text: "• Pause AeroSpace any time: General → Arrange windows.\n" +
                        "• Settings made here are saved to \(uiSettingsUrl().path) and layered on top of your config file. " +
                        "Your config file is never rewritten.\n" +
                        "• Power users can still edit the config file for anything not covered here.",
                    shortcuts: [],
                )
            }
            .padding(24)
        }
    }

    private func group(_ commands: [String]) -> String? {
        let found = commands.compactMap { shortcutFor(command: $0) }
        return found.isEmpty ? nil : found.joined(separator: "  ")
    }
}

struct GuideCard: View {
    let icon: String
    let title: String
    let text: String
    let shortcuts: [(String, String?)]
    var action: (String, () -> Void)? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: icon)
                .font(.system(size: 26))
                .foregroundColor(.accentColor)
                .frame(width: 36)
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.title3.weight(.semibold))
                Text(text).fixedSize(horizontal: false, vertical: true)
                let visible: [GuideShortcut] = shortcuts.compactMap { pair in pair.1.map { GuideShortcut(label: pair.0, keys: $0) } }
                if !visible.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(visible) { item in
                            HStack(spacing: 10) {
                                KeyBadge(text: item.keys)
                                Text(item.label).foregroundColor(.secondary)
                            }
                        }
                    }
                    .padding(.top, 2)
                }
                if let action {
                    Button(action.0, action: action.1).padding(.top, 2)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(nsColor: .controlBackgroundColor)))
    }
}

struct GuideShortcut: Identifiable {
    let label: String
    let keys: String
    var id: String { label }
}
