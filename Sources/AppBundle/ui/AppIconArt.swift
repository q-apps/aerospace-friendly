import AppKit

// The app icon and the menu bar icon. They are drawn by code, so that they are sharp at any size and always match.
// resources/Assets.xcassets/AppIcon.appiconset is generated from this file. See: script/generate-app-icon.sh

enum AppIconArt {
    /// Tiled windows: a big one on the left, two small ones on the right, and the bar at the bottom.
    /// The unit is the side of the square that the glyph is drawn in. The origin is in the bottom left corner
    private static let left = CGRect(x: 0, y: 0.25, width: 0.56, height: 0.75)
    private static let topRight = CGRect(x: 0.65, y: 0.67, width: 0.35, height: 0.33)
    private static let bottomRight = CGRect(x: 0.65, y: 0.25, width: 0.35, height: 0.33)
    private static let bar = CGRect(x: 0, y: 0, width: 1, height: 0.15)

    /// Black and transparent. macOS picks the color that is readable in the menu bar
    static func menuBarImage(isPaused: Bool = false) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            let area = CGRect(x: 2, y: 2, width: 14, height: 14)
            context.setFillColor(NSColor.black.withAlphaComponent(isPaused ? 0.4 : 1).cgColor)
            for rect in [left, topRight, bottomRight, bar] {
                fill(context, rect.scaled(to: area), radius: rect == bar ? 1 : 1.5)
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = isPaused ? "AeroSpace (paused)" : "AeroSpace"
        return image
    }

    static func appIcon(size: CGFloat) -> NSImage {
        NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            drawAppIcon(context, size: rect.width)
            return true
        }
    }

    /// Follows the macOS icon grid: 1024 canvas, 824 rounded square
    static func drawAppIcon(_ context: CGContext, size: CGFloat) {
        let u = size / 1024
        let plate = CGRect(x: 100 * u, y: 100 * u, width: 824 * u, height: 824 * u)
        let platePath = unsafe CGPath(roundedRect: plate, cornerWidth: 186 * u, cornerHeight: 186 * u, transform: nil)

        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -10 * u), blur: 24 * u, color: color(0x000000, 0.35))
        context.addPath(platePath)
        context.setFillColor(color(0x0B3B8C))
        context.fillPath()
        context.restoreGState()

        context.saveGState()
        context.addPath(platePath)
        context.clip()
        fillGradient(context, plate, top: 0x2F8CFF, bottom: 0x0A2F86)
        context.restoreGState()

        let glyph = plate.insetBy(dx: 152 * u, dy: 152 * u)
        let radius = 44 * u
        context.setShadow(offset: CGSize(width: 0, height: -8 * u), blur: 22 * u, color: color(0x03154A, 0.4))
        context.setFillColor(color(0xFFFFFF))
        fill(context, left.scaled(to: glyph), radius: radius)
        context.setFillColor(color(0xFFB938)) // The focused window
        fill(context, topRight.scaled(to: glyph), radius: radius)
        context.setFillColor(color(0xB9DAFF))
        fill(context, bottomRight.scaled(to: glyph), radius: radius)
        context.setFillColor(color(0xFFFFFF, 0.92))
        fill(context, bar.scaled(to: glyph), radius: 26 * u)
        context.setShadow(offset: .zero, blur: 0, color: nil)

        // Workspaces in the bar
        let barRect = bar.scaled(to: glyph)
        let item = CGSize(width: 62 * u, height: barRect.height - 34 * u)
        for (index, hex) in [0xFFB938, 0x7FB2F5, 0x7FB2F5].enumerated() {
            context.setFillColor(color(hex))
            let x = barRect.minX + 20 * u + CGFloat(index) * (item.width + 14 * u)
            fill(context, CGRect(origin: CGPoint(x: x, y: barRect.midY - item.height / 2), size: item), radius: 14 * u)
        }
    }

    private static func fill(_ context: CGContext, _ rect: CGRect, radius: CGFloat) {
        unsafe context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        context.fillPath()
    }

    private static func fillGradient(_ context: CGContext, _ rect: CGRect, top: Int, bottom: Int) {
        guard let gradient = unsafe CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [color(top), color(bottom)] as CFArray, locations: nil) else { return }
        context.drawLinearGradient(gradient, start: CGPoint(x: rect.midX, y: rect.maxY), end: CGPoint(x: rect.midX, y: rect.minY), options: [])
    }

    private static func color(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha,
        )
    }
}

extension CGRect {
    fileprivate func scaled(to area: CGRect) -> CGRect {
        CGRect(x: area.minX + minX * area.width, y: area.minY + minY * area.height, width: width * area.width, height: height * area.height)
    }
}
