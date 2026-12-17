#!/usr/bin/env bash
# Renders Sources/AppBundle/ui/AppIconArt.swift to resources/Assets.xcassets/AppIcon.appiconset
set -euo pipefail
cd "$(dirname "$0")/.."

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/main.swift" <<'SWIFT'
import AppKit

func png(_ pixels: Int, _ path: String, _ draw: (CGContext) -> Void) throws {
    let context = CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue,
    )!
    draw(context)
    try NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(filePath: path))
}

let out = CommandLine.arguments[1]
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = scale == 1 ? "icon_\(points).png" : "icon_\(points)@2x.png"
        try png(points * scale, "\(out)/\(name)") { AppIconArt.drawAppIcon($0, size: CGFloat(points * scale)) }
    }
}
if CommandLine.arguments.count > 2 { // Preview of the menu bar icon
    try png(144, CommandLine.arguments[2]) { context in
        context.setFillColor(.white)
        context.fill(CGRect(x: 0, y: 0, width: 144, height: 144))
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        AppIconArt.menuBarImage().draw(in: NSRect(x: 0, y: 0, width: 144, height: 144))
    }
}
SWIFT

swiftc -o "$tmp/render" "$tmp/main.swift" Sources/AppBundle/ui/AppIconArt.swift
"$tmp/render" resources/Assets.xcassets/AppIcon.appiconset "$@"
