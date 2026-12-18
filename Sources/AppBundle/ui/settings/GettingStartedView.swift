import AppKit
import Common
import SwiftUI

struct GettingStartedView: View {
    @EnvironmentObject var model: SettingsModel

    var body: some View {
        _ = model.configGeneration
        let mod = model.effectiveWorkspaceModifier
        let keyed = model.workspaceRows.filter { $0.key != nil }.sorted { barWorkspaceOrder($0.name, $1.name) }
        let ws1 = keyed.getOrNil(atIndex: 0)
        let ws2 = keyed.getOrNil(atIndex: 1)
        let labels = [ws1.map { workspaceDisplayName($0.name) } ?? "1", ws2.map { workspaceDisplayName($0.name) } ?? "2"]
        let goHints = [ws1, ws2].map { $0.map { prettyShortcut("\(mod)-\($0.key!)") } }
        let moveHint = ws2.map { prettyShortcut("\(mod)-shift-\($0.key!)") }
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 16) {
                    Image(nsImage: AppIconArt.appIcon(size: 64))
                    PageHeader(title: "Welcome to AeroSpace")
                }
                GuideCard(
                    title: "Windows tile themselves",
                    text: "New windows split the screen. No dragging.",
                    shortcuts: [
                        ("Focus", group(["focus left", "focus down", "focus up", "focus right"])),
                        ("Move", group(["move left", "move down", "move up", "move right"])),
                        ("Resize", group(["resize smart +50", "resize smart -50"])),
                    ],
                ) {
                    LoopingDemo(steps: 4) { tilingDemo($0) }
                }
                GuideCard(
                    title: "Workspaces",
                    text: "Each workspace has its own windows. Switch instantly.",
                    shortcuts: [
                        ("Go to workspace", goHints[0].map { "\($0) …" }),
                        ("Back and forth", shortcutFor(command: "workspace-back-and-forth")),
                    ],
                    action: ("Workspaces", { model.selectedTab = .workspaces }),
                ) {
                    LoopingDemo(steps: 2) { workspacesDemo($0, labels: labels, hints: goHints) }
                }
                GuideCard(
                    title: "Send a window to a workspace",
                    text: "It moves, and you go with it.",
                    shortcuts: [("Move window", moveHint.map { "\($0) …" })],
                ) {
                    LoopingDemo(steps: 3, animateWrap: false) { moveDemo($0, labels: labels, goHint: goHints[0], moveHint: moveHint) }
                }
                GuideCard(
                    title: "Layouts",
                    text: "Side by side, or stacked.",
                    shortcuts: [
                        ("Tiles", shortcutFor(command: "layout tiles horizontal vertical")),
                        ("Accordion", shortcutFor(command: "layout accordion horizontal vertical")),
                        ("Fullscreen", shortcutFor(command: "fullscreen")),
                    ],
                ) {
                    LoopingDemo(steps: 2, interval: 2) { layoutDemo($0) }
                }
                GuideCard(
                    title: "Floating windows",
                    text: "Move and size them freely, above the tiles.",
                    shortcuts: [("Float / tile", shortcutFor(command: "layout floating tiling"))],
                ) {
                    LoopingDemo(steps: 3) { floatingDemo($0) }
                }
                GuideCard(
                    title: "Service mode",
                    text: "A second set of keys. Esc to leave.",
                    shortcuts: [("Enter", shortcutFor(command: "mode service"))],
                    action: ("Keyboard Shortcuts", { model.selectedTab = .shortcuts }),
                ) {
                    LoopingDemo(steps: 2, interval: 2) { serviceDemo($0) }
                }
            }
            .padding(24)
        }
    }

    private func group(_ commands: [String]) -> String? {
        let found = commands.compactMap { shortcutFor(command: $0) }
        return found.isEmpty ? nil : found.joined(separator: " ")
    }
}

// MARK: - Demos

@MainActor private func tilingDemo(_ step: Int) -> MiniScreen {
    let count = [1, 2, 3, 3][step]
    let focus = [0, 1, 2, 1][step]
    let windows = tileColumns(count).enumerated().map { DemoWindow(id: $0.offset, rect: $0.element, isFocused: $0.offset == focus) }
    return MiniScreen(windows: windows, hint: step == 3 ? shortcutFor(command: "focus left") : nil)
}

private func workspacesDemo(_ step: Int, labels: [String], hints: [String?]) -> MiniScreen {
    let first = tileColumns(2).enumerated().map { DemoWindow(id: $0.offset, rect: $0.element, isFocused: $0.offset == 0) }
    let second = tileColumns(3, screen: 1).enumerated().map { DemoWindow(id: $0.offset + 2, rect: $0.element, isFocused: $0.offset == 2) }
    return MiniScreen(windows: first + second, screens: 2, viewed: step, labels: labels, hint: hints[step])
}

private func moveDemo(_ step: Int, labels: [String], goHint: String?, moveHint: String?) -> MiniScreen {
    let windows: [DemoWindow] = switch step {
        case 0: zip([0, 1], tileColumns(2)).map { DemoWindow(id: $0, rect: $1, isFocused: $0 == 1) } +
        [DemoWindow(id: 2, rect: tileColumns(1, screen: 1)[0])]
        case 1: [DemoWindow(id: 0, rect: tileColumns(1)[0])] +
        zip([2, 1], tileColumns(2, screen: 1)).map { DemoWindow(id: $0, rect: $1, isFocused: $0 == 1) }
        default: [DemoWindow(id: 0, rect: tileColumns(1)[0], isFocused: true)] +
        zip([2, 1], tileColumns(2, screen: 1)).map { DemoWindow(id: $0, rect: $1) }
    }
    let viewed = step == 1 ? 1 : 0
    return MiniScreen(windows: windows, screens: 2, viewed: viewed, labels: labels, hint: [nil, moveHint, goHint][step])
}

@MainActor private func layoutDemo(_ step: Int) -> MiniScreen {
    let rects = step == 0 ? tileColumns(3) : accordionRects(3)
    let windows = rects.enumerated().map { DemoWindow(id: $0.offset, rect: $0.element, isFocused: $0.offset == 1) }
    let hint = step == 0
        ? shortcutFor(command: "layout tiles horizontal vertical")
        : shortcutFor(command: "layout accordion horizontal vertical")
    return MiniScreen(windows: windows, hint: hint)
}

private func floatingDemo(_ step: Int) -> MiniScreen {
    let centers = [CGPoint(x: 150, y: 48), CGPoint(x: 80, y: 72), CGPoint(x: 165, y: 82)]
    let size = CGSize(width: step == 2 ? 70 : 90, height: step == 2 ? 46 : 56)
    let floating = DemoWindow(
        id: 2,
        rect: CGRect(x: centers[step].x - size.width / 2, y: centers[step].y - size.height / 2, width: size.width, height: size.height),
        isFocused: true,
        isFloating: true,
    )
    return MiniScreen(windows: tileColumns(2).enumerated().map { DemoWindow(id: $0.offset, rect: $0.element) } + [floating])
}

@MainActor private func serviceDemo(_ step: Int) -> MiniScreen {
    let windows = tileColumns(2).enumerated().map { DemoWindow(id: $0.offset, rect: $0.element, isFocused: $0.offset == 0) }
    return MiniScreen(windows: windows, mode: step == 1 ? "service" : nil, hint: step == 1 ? shortcutFor(command: "mode service") : "esc")
}

// MARK: - Mini screen

private let demoWidth: CGFloat = 240
private let demoHeight: CGFloat = 140
private let demoBarHeight: CGFloat = 18
private let demoGap: CGFloat = 5
private let demoColors: [Color] = [.blue, .purple, .orange, .teal, .pink, .green]

private func demoArea(screen: Int) -> CGRect {
    CGRect(
        x: CGFloat(screen) * demoWidth + demoGap,
        y: demoGap,
        width: demoWidth - 2 * demoGap,
        height: demoHeight - demoBarHeight - 2 * demoGap,
    )
}

private func tileColumns(_ count: Int, screen: Int = 0) -> [CGRect] {
    let area = demoArea(screen: screen)
    let width = (area.width - CGFloat(count - 1) * demoGap) / CGFloat(count)
    return (0 ..< count).map { CGRect(x: area.minX + CGFloat($0) * (width + demoGap), y: area.minY, width: width, height: area.height) }
}

private func accordionRects(_ count: Int, peek: CGFloat = 24) -> [CGRect] {
    let area = demoArea(screen: 0)
    return (0 ..< count).map {
        CGRect(x: area.minX + CGFloat($0) * peek, y: area.minY, width: area.width - CGFloat(count - 1) * peek, height: area.height)
    }
}

private struct DemoWindow: Identifiable {
    let id: Int
    let rect: CGRect
    var isFocused = false
    var isFloating = false
}

/// A tiny drawing of a screen: windows, the workspace bar and the keys that were "pressed".
/// With several screens, they are laid out side by side and `viewed` slides to one of them
private struct MiniScreen: View {
    let windows: [DemoWindow]
    var screens: Int = 1
    var viewed: Int = 0
    var labels: [String] = ["1"]
    var mode: String? = nil
    var hint: String? = nil

    var body: some View {
        ZStack(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                LinearGradient(
                    colors: [Color(red: 0.16, green: 0.2, blue: 0.34), Color(red: 0.34, green: 0.24, blue: 0.42)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing,
                )
                ForEach(windows) { window in
                    DemoWindowView(color: demoColors[window.id % demoColors.count], isFocused: window.isFocused)
                        .frame(width: window.rect.width, height: window.rect.height)
                        .shadow(color: .black.opacity(window.isFloating ? 0.5 : 0), radius: 5, y: 2)
                        .position(x: window.rect.midX, y: window.rect.midY)
                        .zIndex(window.isFloating ? 2 : window.isFocused ? 1 : 0)
                        .transition(.scale(scale: 0.5).combined(with: .opacity))
                }
            }
            .frame(width: demoWidth * CGFloat(screens), height: demoHeight, alignment: .topLeading)
            .offset(x: -CGFloat(viewed) * demoWidth)
            .frame(width: demoWidth, height: demoHeight, alignment: .topLeading)
            .clipped()

            bar.frame(maxHeight: .infinity, alignment: .bottom)

            if let hint {
                Text(hint)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.black.opacity(0.65)))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.bottom, demoBarHeight)
                    .id(hint)
                    .transition(.scale(scale: 0.8).combined(with: .opacity))
                    .zIndex(3)
            }
        }
        .frame(width: demoWidth, height: demoHeight)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .accessibilityHidden(true)
    }

    private var bar: some View {
        HStack(spacing: 3) {
            ForEach(labels.indices, id: \.self) { i in
                Text(labels[i])
                    .font(.system(size: 9, weight: .semibold))
                    .lineLimit(1)
                    .foregroundColor(.white.opacity(i == viewed ? 1 : 0.6))
                    .padding(.horizontal, 4)
                    .frame(minWidth: 16, minHeight: 12)
                    .background(RoundedRectangle(cornerRadius: 3).fill(Color.white.opacity(i == viewed ? 0.3 : 0)))
            }
            Spacer(minLength: 0)
            if let mode {
                Text(mode)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundColor(.black)
                    .padding(.horizontal, 5)
                    .background(Capsule().fill(Color.yellow))
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, 5)
        .frame(width: demoWidth, height: demoBarHeight)
        .background(Color.black.opacity(0.35))
    }
}

private struct DemoWindowView: View {
    let color: Color
    let isFocused: Bool

    var body: some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(color.opacity(isFocused ? 0.95 : 0.6))
            .overlay(alignment: .topLeading) {
                HStack(spacing: 2) {
                    ForEach(0 ..< 3, id: \.self) { _ in Circle().fill(Color.white.opacity(0.7)).frame(width: 3, height: 3) }
                }
                .padding(4)
            }
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.white.opacity(isFocused ? 0.9 : 0), lineWidth: 1.5))
    }
}

/// Steps through `0 ..< steps` forever while visible. Shows the first step only when Reduce Motion is on
private struct LoopingDemo<Content: View>: View {
    let steps: Int
    var interval: Double = 1.6
    /// When false, going from the last step back to the first one isn't animated
    var animateWrap = true
    @ViewBuilder let content: (Int) -> Content
    @State private var step = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        content(reduceMotion ? 0 : step)
            .task(id: reduceMotion) {
                if reduceMotion { return }
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
                    if Task.isCancelled { return }
                    let next = (step + 1) % steps
                    if next == 0 && !animateWrap {
                        step = next
                    } else {
                        withAnimation(.spring(response: 0.55, dampingFraction: 0.82)) { step = next }
                    }
                }
            }
    }
}

// MARK: - Card

struct GuideCard<Demo: View>: View {
    let title: String
    let text: String
    let shortcuts: [(String, String?)]
    var action: (String, () -> Void)? = nil
    @ViewBuilder let demo: () -> Demo

    var body: some View {
        HStack(alignment: .center, spacing: 20) {
            demo()
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.title3.weight(.semibold))
                Text(text).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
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
