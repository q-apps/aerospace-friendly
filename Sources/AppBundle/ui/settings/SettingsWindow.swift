import AppKit
import Common
import SwiftUI

@MainActor
public func getSettingsWindow(settingsModel: SettingsModel) -> some Scene {
    // Using SwiftUI.Window because another class in AeroSpace is already called Window
    SwiftUI.Window("AeroSpace Settings", id: settingsWindowId) {
        SettingsRootView()
            .environmentObject(settingsModel)
            .environmentObject(TrayMenuModel.shared)
            .onAppear {
                // Otherwise, AeroSpace windows can't receive focus and keyboard input
                NSApp.setActivationPolicy(.accessory)
                NSApp.activate(ignoringOtherApps: true)
                settingsModel.isWindowVisible = true
                settingsModel.reloadSettingsFromDisk()
                settingsModel.refreshLive()
            }
            .onDisappear {
                settingsModel.isWindowVisible = false
            }
    }
    .defaultSize(width: 980, height: 680)
}

struct SettingsRootView: View {
    @EnvironmentObject var model: SettingsModel

    var body: some View {
        NavigationSplitView {
            List(SettingsTab.allCases, selection: selection) { tab in
                Label(tab.title, systemImage: tab.systemImage).tag(tab)
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 210, max: 260)
        } detail: {
            VStack(spacing: 0) {
                if let error = model.loadError ?? model.saveError {
                    ErrorBanner(text: error)
                }
                switch model.selectedTab {
                    case .gettingStarted: GettingStartedView()
                    case .workspaces: WorkspacesView()
                    case .appRules: AppRulesView()
                    case .bar: BarSettingsView()
                    case .shortcuts: ShortcutsView()
                    case .general: GeneralSettingsView()
                }
            }
            .frame(minWidth: 640, minHeight: 480)
        }
    }

    private var selection: Binding<SettingsTab?> {
        Binding(get: { model.selectedTab }, set: { if let tab = $0 { model.selectedTab = tab } })
    }
}

struct ErrorBanner: View {
    let text: String
    var body: some View {
        HStack {
            Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.yellow)
            Text(text).font(.callout).textSelection(.enabled)
            Spacer()
        }
        .padding(10)
        .background(Color.yellow.opacity(0.15))
    }
}

// MARK: - Shared bits

struct PageHeader: View {
    let title: String
    var subtitle: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.largeTitle.weight(.semibold))
            if let subtitle {
                Text(subtitle).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct KeyBadge: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(.callout, design: .rounded).weight(.semibold))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 5).fill(Color(nsColor: .controlBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.secondary.opacity(0.4), lineWidth: 1))
    }
}

@MainActor private var appIconCache: [String: NSImage] = [:]

@MainActor
func appIcon(bundlePath: String?, appId: String?) -> NSImage {
    let cacheKey = bundlePath ?? appId ?? ""
    if let cached = appIconCache[cacheKey] { return cached }
    let path = bundlePath ?? appId.flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0)?.path }
    let icon = path.map { NSWorkspace.shared.icon(forFile: $0) }
        ?? NSImage(systemSymbolName: "app", accessibilityDescription: nil)
        ?? NSImage()
    appIconCache[cacheKey] = icon
    return icon
}

struct AppIconView: View {
    let bundlePath: String?
    let appId: String?
    var size: CGFloat = 20
    var body: some View {
        Image(nsImage: appIcon(bundlePath: bundlePath, appId: appId))
            .resizable()
            .frame(width: size, height: size)
    }
}
