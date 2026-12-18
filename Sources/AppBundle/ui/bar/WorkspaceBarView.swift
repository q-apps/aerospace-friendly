import AppKit
import Common
import SwiftUI

struct WorkspaceBarView: View {
    let content: BarContent
    var onWorkspaceClick: @MainActor (String) -> Void = { _ in }
    var onAppClick: @MainActor (BarContent.AppItem) -> Void = { _ in }
    var onRename: @MainActor (String) -> Void = { _ in }

    private var height: CGFloat { CGFloat(content.bar.height) }
    private var itemHeight: CGFloat { height - 6 }
    private var font: Font { .system(size: (height * 0.43).rounded()) }

    var body: some View {
        HStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(content.workspaces) { workspaceItem($0) }
                }
                .frame(height: height)
            }
            if let mode = content.mode {
                Text("\(mode) mode")
                    .fontWeight(.semibold)
                    .padding(.horizontal, 8)
                    .frame(height: itemHeight)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Color.orange.opacity(0.35)))
                    .fixedSize()
            }
        }
        .font(font)
        .lineLimit(1)
        .padding(.horizontal, 8)
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .background(background)
    }

    @ViewBuilder private var background: some View {
        switch content.bar.style {
            case .translucent: BlurredBackground()
            case .solid: Color(nsColor: .windowBackgroundColor)
        }
    }

    private func workspaceItem(_ item: BarContent.WorkspaceItem) -> some View {
        HStack(spacing: 3) {
            Button { onWorkspaceClick(item.name) } label: {
                Text(workspaceDisplayName(item.name))
                    .fontWeight(.semibold)
                    .foregroundColor(item.isFocused ? .white : .primary)
                    .padding(.horizontal, 5)
                    .frame(minWidth: itemHeight - 6)
                    .frame(height: itemHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Go to \(workspaceDisplayName(item.name))" + (item.shortcut.map { " (\($0))" } ?? ""))
            ForEach(item.apps) { appItem($0) }
        }
        .padding(.horizontal, 3)
        .background(RoundedRectangle(cornerRadius: 6).fill(item.isFocused ? Color.accentColor : Color.primary.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.accentColor, lineWidth: item.isVisible && !item.isFocused ? 1.5 : 0))
        .fixedSize()
        .contextMenu {
            if item.isListed { Button("Rename…") { onRename(item.name) } }
            Button("Workspace Settings…") { SettingsModel.shared.open(.workspaces) }
        }
    }

    private func appItem(_ item: BarContent.AppItem) -> some View {
        Button { onAppClick(item) } label: {
            HStack(spacing: 4) {
                AppIconView(bundlePath: item.bundlePath, appId: item.appId, size: (height * 0.6).rounded())
                if let title = item.title {
                    Text(title)
                        .font(.system(size: (height * 0.4).rounded()))
                        .foregroundColor(.primary)
                        .truncationMode(.tail)
                        .frame(maxWidth: 180, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 2)
            .frame(height: itemHeight - 2)
            .background(RoundedRectangle(cornerRadius: 5).fill(Color.white.opacity(item.isFocused ? 0.35 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help([item.name, item.title, item.windowIds.count > 1 ? "\(item.windowIds.count) windows" : nil].compactMap { $0 }.joined(separator: " — "))
        .accessibilityLabel(item.name)
    }
}

private struct BlurredBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .menu
        view.blendingMode = .behindWindow
        view.state = .active // The app is never active when the bar is used
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}
