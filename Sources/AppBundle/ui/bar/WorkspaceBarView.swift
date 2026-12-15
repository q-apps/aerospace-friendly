import AppKit
import Common
import SwiftUI

struct WorkspaceBarView: View {
    let content: BarContent
    var onWorkspaceClick: @MainActor (String) -> Void = { _ in }
    var onAppClick: @MainActor (BarContent.AppItem) -> Void = { _ in }

    private var height: CGFloat { CGFloat(content.bar.height) }
    private var itemHeight: CGFloat { height - 6 }
    private var font: Font { .system(size: (height * 0.43).rounded()) }

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 4) {
                ForEach(content.workspaces) { workspaceItem($0) }
            }
            .fixedSize()
            Divider().frame(height: height * 0.55)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(content.apps) { appItem($0) }
                    if content.apps.isEmpty {
                        Text("No windows").foregroundColor(.secondary)
                    }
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
        Button { onWorkspaceClick(item.name) } label: {
            HStack(spacing: 4) {
                Text(item.name).fontWeight(.semibold)
                if item.isFloating {
                    Image(systemName: "macwindow.on.rectangle").imageScale(.small).opacity(0.7)
                }
            }
            .padding(.horizontal, 8)
            .frame(minWidth: itemHeight)
            .frame(height: itemHeight)
            .foregroundColor(item.isVisible ? .white : .primary)
            .background(RoundedRectangle(cornerRadius: 6).fill(item.isVisible ? Color.accentColor : Color.primary.opacity(0.08)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Go to workspace \(item.name)" + (item.shortcut.map { " (\($0))" } ?? ""))
    }

    private func appItem(_ item: BarContent.AppItem) -> some View {
        Button { onAppClick(item) } label: {
            HStack(spacing: 5) {
                if content.bar.appLabels != .names {
                    AppIconView(bundlePath: item.bundlePath, appId: item.appId, size: (height * 0.6).rounded())
                }
                if content.bar.appLabels != .icons {
                    Text(item.name)
                }
                if item.windowIds.count > 1 {
                    Text("\(item.windowIds.count)").foregroundColor(.secondary)
                }
            }
            .padding(.horizontal, 7)
            .frame(height: itemHeight)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(item.isFocused ? 0.16 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .help(item.windowIds.count > 1 ? "\(item.name): \(item.windowIds.count) windows" : item.name)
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
