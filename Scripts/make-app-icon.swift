#!/usr/bin/env swift
// Draws NotchDeck's app icon and writes the asset catalog's AppIcon set.
//
//   swift Scripts/make-app-icon.swift            # writes NotchDeck/Assets.xcassets/AppIcon.appiconset
//
// The design: a colorful "screen" with a translucent menu bar, and NotchDeck's black notch hanging from its
// center, opened into a small deck (album art + visualizer, like the Media live activity) with a coral glow.
// Drawn on Apple's macOS icon grid: 1024 canvas, 824 body, 100 margin, 185.4 corner radius, so macOS shows it
// as a standard icon. Edit the drawing below and re-run; then rebuild the app.
import AppKit
import CoreGraphics

let size = 1024
let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let setURL = root.appending(path: "NotchDeck/Assets.xcassets/AppIcon.appiconset", directoryHint: .isDirectory)
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
// Flip to top-left origin so coordinates read like a design file.
ctx.translateBy(x: 0, y: CGFloat(size))
ctx.scaleBy(x: 1, y: -1)

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

let body = CGRect(x: 100, y: 100, width: 824, height: 824)
let bodyPath = CGPath(roundedRect: body, cornerWidth: 185.4, cornerHeight: 185.4, transform: nil)   // Apple's macOS grid

// Soft drop shadow of the whole icon (Apple's template has one).
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: 10), blur: 28, color: color(0x000000, 0.35))
ctx.addPath(bodyPath)
ctx.setFillColor(color(0x1A1640))
ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(bodyPath)
ctx.clip()

// Wallpaper: indigo → violet → coral.
let wallpaper = CGGradient(colorsSpace: space, colors: [color(0x2B2F9E), color(0x7B3FD0), color(0xF06E8E), color(0xFFB36B)] as CFArray,
                           locations: [0, 0.42, 0.82, 1])!
ctx.drawLinearGradient(wallpaper, start: CGPoint(x: 160, y: 100), end: CGPoint(x: 880, y: 924), options: [])
// A soft light bloom low on the screen.
let bloom = CGGradient(colorsSpace: space, colors: [color(0xFFFFFF, 0.28), color(0xFFFFFF, 0)] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(bloom, startCenter: CGPoint(x: 512, y: 860), startRadius: 0, endCenter: CGPoint(x: 512, y: 860), endRadius: 420, options: [])

// A translucent menu bar across the top, with tiny menu items on both sides.
let menuBar = CGRect(x: 100, y: 100, width: 824, height: 74)
ctx.setFillColor(color(0xFFFFFF, 0.16))
ctx.fill(menuBar)
ctx.setFillColor(color(0xFFFFFF, 0.85))
ctx.fillEllipse(in: CGRect(x: 198, y: 124, width: 26, height: 26))                       // the  menu
for (x, w) in [(CGFloat(238), CGFloat(30)), (280, 20)] {                                 // app menus
    ctx.addPath(CGPath(roundedRect: CGRect(x: x, y: 131, width: w, height: 12), cornerWidth: 6, cornerHeight: 6, transform: nil))
}
for (x, w) in [(CGFloat(732), CGFloat(20)), (764, 44)] {                                 // status items
    ctx.addPath(CGPath(roundedRect: CGRect(x: x, y: 131, width: w, height: 12), cornerWidth: 6, cornerHeight: 6, transform: nil))
}
ctx.setFillColor(color(0xFFFFFF, 0.7))
ctx.fillPath()

// The notch, opened into a deck: hangs from the top edge, concave "ears" flaring into the menu bar.
let deckWidth: CGFloat = 396, deckHeight: CGFloat = 348, ear: CGFloat = 30, bottomRadius: CGFloat = 88
let left = (CGFloat(size) - deckWidth) / 2, right = left + deckWidth, top: CGFloat = 100, bottom = top + deckHeight
let deck = CGMutablePath()
deck.move(to: CGPoint(x: left - ear, y: top))
deck.addQuadCurve(to: CGPoint(x: left, y: top + ear), control: CGPoint(x: left, y: top))
deck.addLine(to: CGPoint(x: left, y: bottom - bottomRadius))
deck.addCurve(to: CGPoint(x: left + bottomRadius, y: bottom), control1: CGPoint(x: left, y: bottom - bottomRadius * 0.3),
              control2: CGPoint(x: left + bottomRadius * 0.3, y: bottom))
deck.addLine(to: CGPoint(x: right - bottomRadius, y: bottom))
deck.addCurve(to: CGPoint(x: right, y: bottom - bottomRadius), control1: CGPoint(x: right - bottomRadius * 0.3, y: bottom),
              control2: CGPoint(x: right, y: bottom - bottomRadius * 0.3))
deck.addLine(to: CGPoint(x: right, y: top + ear))
deck.addQuadCurve(to: CGPoint(x: right + ear, y: top), control: CGPoint(x: right, y: top))
deck.closeSubpath()

// Colored glow behind the deck (the ambient glow while music plays).
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: 30), blur: 80, color: color(0xFF4F86, 0.9))
ctx.addPath(deck)
ctx.setFillColor(color(0x000000))
ctx.fillPath()
ctx.restoreGState()
ctx.addPath(deck)
ctx.setFillColor(color(0x050507))
ctx.fillPath()
// Faint rim light along the deck's lower edge.
ctx.saveGState()
ctx.addPath(deck)
ctx.setStrokeColor(color(0xFFFFFF, 0.10))
ctx.setLineWidth(3)
ctx.strokePath()
ctx.restoreGState()

// Inside the deck: album art + visualizer, like the Media live activity.
let art = CGRect(x: left + 42, y: top + 140, width: 128, height: 128)
ctx.saveGState()
ctx.addPath(CGPath(roundedRect: art, cornerWidth: 32, cornerHeight: 32, transform: nil))
ctx.clip()
let artGradient = CGGradient(colorsSpace: space, colors: [color(0xFF6B9A), color(0xFFB347)] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(artGradient, start: CGPoint(x: art.minX, y: art.minY), end: CGPoint(x: art.maxX, y: art.maxY), options: [])
// A little vinyl disc on the cover.
ctx.setFillColor(color(0xFFFFFF, 0.9))
ctx.fillEllipse(in: art.insetBy(dx: 41, dy: 41))
ctx.setFillColor(color(0xFF7A8F))
ctx.fillEllipse(in: art.insetBy(dx: 57, dy: 57))
ctx.restoreGState()

// Visualizer bars.
let heights: [CGFloat] = [0.45, 0.82, 1.0, 0.6, 0.88]
let barWidth: CGFloat = 21, gap: CGFloat = 14
let barsLeft = art.maxX + 32, barsBottom = art.maxY, maxBar: CGFloat = 128
let barGradient = CGGradient(colorsSpace: space, colors: [color(0xFF5C8A), color(0xFFB36B)] as CFArray, locations: [0, 1])!
for (i, h) in heights.enumerated() {
    let height = maxBar * h
    let rect = CGRect(x: barsLeft + CGFloat(i) * (barWidth + gap), y: barsBottom - height, width: barWidth, height: height)
    ctx.saveGState()
    ctx.addPath(CGPath(roundedRect: rect, cornerWidth: barWidth / 2, cornerHeight: barWidth / 2, transform: nil))
    ctx.clip()
    ctx.drawLinearGradient(barGradient, start: CGPoint(x: rect.minX, y: barsBottom - maxBar), end: CGPoint(x: rect.minX, y: barsBottom), options: [])
    ctx.restoreGState()
}

ctx.restoreGState()   // body clip

// Subtle top-edge highlight on the icon body.
ctx.saveGState()
ctx.addPath(bodyPath)
ctx.setStrokeColor(color(0xFFFFFF, 0.12))
ctx.setLineWidth(2)
ctx.strokePath()
ctx.restoreGState()

let master = ctx.makeImage()!

/// The master drawing scaled to `pixels` (high-quality downsampling).
func png(_ pixels: Int) -> Data {
    let small = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    small.interpolationQuality = .high
    small.draw(master, in: CGRect(x: 0, y: 0, width: pixels, height: pixels))
    return NSBitmapImageRep(cgImage: small.makeImage()!).representation(using: .png, properties: [:])!
}

// Every size macOS uses: 16, 32, 128, 256 and 512 points, each at 1x and 2x.
let fm = FileManager.default
try! fm.createDirectory(at: setURL, withIntermediateDirectories: true)
var images: [[String: String]] = []
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try! png(points * scale).write(to: setURL.appending(path: name))
        images.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": name])
    }
}
let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
try! JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
    .write(to: setURL.appending(path: "Contents.json"))
let catalog = setURL.deletingLastPathComponent().appending(path: "Contents.json")
if !fm.fileExists(atPath: catalog.path) {
    try! JSONSerialization.data(withJSONObject: ["info": ["author": "xcode", "version": 1]], options: [.prettyPrinted, .sortedKeys])
        .write(to: catalog)
}
print("Wrote \(images.count) icon images to \(setURL.path)")
