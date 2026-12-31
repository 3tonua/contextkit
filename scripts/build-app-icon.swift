#!/usr/bin/env swift
// Original ContextKit icon: two brackets around a sheet.
import AppKit
import Foundation

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let out = root.appendingPathComponent("App/Resources/Assets.xcassets/AppIcon.appiconset")
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

struct Spec { var name: String; var px: Int }
let specs = [
    Spec(name: "icon_16.png", px: 16),
    Spec(name: "icon_16@2x.png", px: 32),
    Spec(name: "icon_32.png", px: 32),
    Spec(name: "icon_32@2x.png", px: 64),
    Spec(name: "icon_128.png", px: 128),
    Spec(name: "icon_128@2x.png", px: 256),
    Spec(name: "icon_256.png", px: 256),
    Spec(name: "icon_256@2x.png", px: 512),
    Spec(name: "icon_512.png", px: 512),
    Spec(name: "icon_512@2x.png", px: 1024),
]

func draw(size: Int) -> NSBitmapImageRep {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { fatalError("bitmap") }
    rep.size = NSSize(width: size, height: size)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let rect = NSRect(x: 0, y: 0, width: size, height: size)
    let inset = CGFloat(size) * 0.08
    let squircle = NSBezierPath(roundedRect: rect.insetBy(dx: inset / 2, dy: inset / 2), xRadius: CGFloat(size) * 0.22, yRadius: CGFloat(size) * 0.22)
    NSColor(calibratedRed: 0.16, green: 0.20, blue: 0.28, alpha: 1).setFill()
    squircle.fill()

    let sheet = NSRect(
        x: CGFloat(size) * 0.34,
        y: CGFloat(size) * 0.24,
        width: CGFloat(size) * 0.32,
        height: CGFloat(size) * 0.50
    )
    NSColor(calibratedWhite: 0.95, alpha: 1).setFill()
    NSBezierPath(roundedRect: sheet, xRadius: CGFloat(size) * 0.03, yRadius: CGFloat(size) * 0.03).fill()

    NSColor(calibratedRed: 0.55, green: 0.78, blue: 0.95, alpha: 1).setStroke()
    let stroke = max(1.2, CGFloat(size) * 0.055)
    func bracket(left: Bool) {
        let path = NSBezierPath()
        path.lineWidth = stroke
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        let xOuter = left ? CGFloat(size) * 0.22 : CGFloat(size) * 0.78
        let xInner = left ? CGFloat(size) * 0.30 : CGFloat(size) * 0.70
        path.move(to: NSPoint(x: xInner, y: CGFloat(size) * 0.72))
        path.line(to: NSPoint(x: xOuter, y: CGFloat(size) * 0.72))
        path.line(to: NSPoint(x: xOuter, y: CGFloat(size) * 0.28))
        path.line(to: NSPoint(x: xInner, y: CGFloat(size) * 0.28))
        path.stroke()
    }
    bracket(left: true)
    bracket(left: false)
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

for spec in specs {
    let rep = draw(size: spec.px)
    guard let png = rep.representation(using: .png, properties: [:]) else { fatalError("png") }
    try png.write(to: out.appendingPathComponent(spec.name))
}

let contents = """
{
  "images" : [
    { "filename" : "icon_16.png", "idiom" : "mac", "scale" : "1x", "size" : "16x16" },
    { "filename" : "icon_16@2x.png", "idiom" : "mac", "scale" : "2x", "size" : "16x16" },
    { "filename" : "icon_32.png", "idiom" : "mac", "scale" : "1x", "size" : "32x32" },
    { "filename" : "icon_32@2x.png", "idiom" : "mac", "scale" : "2x", "size" : "32x32" },
    { "filename" : "icon_128.png", "idiom" : "mac", "scale" : "1x", "size" : "128x128" },
    { "filename" : "icon_128@2x.png", "idiom" : "mac", "scale" : "2x", "size" : "128x128" },
    { "filename" : "icon_256.png", "idiom" : "mac", "scale" : "1x", "size" : "256x256" },
    { "filename" : "icon_256@2x.png", "idiom" : "mac", "scale" : "2x", "size" : "256x256" },
    { "filename" : "icon_512.png", "idiom" : "mac", "scale" : "1x", "size" : "512x512" },
    { "filename" : "icon_512@2x.png", "idiom" : "mac", "scale" : "2x", "size" : "512x512" }
  ],
  "info" : { "author" : "xcode", "version" : 1 }
}
"""
try Data(contents.utf8).write(to: out.appendingPathComponent("Contents.json"))
print("Wrote app icon to \(out.path)")
