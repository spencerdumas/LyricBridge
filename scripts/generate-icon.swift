import AppKit
import Foundation

guard CommandLine.arguments.count == 2 else {
    fatalError("Usage: generate-icon.swift OUTPUT_PATH")
}

let outputURL = URL(fileURLWithPath: CommandLine.arguments[1])
let size = NSSize(width: 1024, height: 1024)
let image = NSImage(size: size)

image.lockFocus()
guard let context = NSGraphicsContext.current?.cgContext else {
    fatalError("Unable to create drawing context")
}

let canvas = CGRect(origin: .zero, size: size)
let backgroundPath = NSBezierPath(roundedRect: canvas.insetBy(dx: 48, dy: 48), xRadius: 220, yRadius: 220)
let gradient = NSGradient(colors: [
    NSColor(calibratedRed: 0.14, green: 0.12, blue: 0.42, alpha: 1),
    NSColor(calibratedRed: 0.48, green: 0.16, blue: 0.70, alpha: 1),
    NSColor(calibratedRed: 0.96, green: 0.24, blue: 0.48, alpha: 1)
])!
gradient.draw(in: backgroundPath, angle: -45)

context.setShadow(offset: CGSize(width: 0, height: -22), blur: 34, color: NSColor.black.withAlphaComponent(0.28).cgColor)

let configuration = NSImage.SymbolConfiguration(pointSize: 430, weight: .semibold)
guard let symbol = NSImage(systemSymbolName: "music.note.list", accessibilityDescription: "LyricBridge")?
    .withSymbolConfiguration(configuration) else {
    fatalError("Unable to load music.note.list system symbol")
}

let symbolSize = symbol.size
let symbolRect = CGRect(
    x: (size.width - symbolSize.width) / 2,
    y: (size.height - symbolSize.height) / 2,
    width: symbolSize.width,
    height: symbolSize.height
)
symbol.draw(in: symbolRect, from: .zero, operation: .sourceOver, fraction: 1)

image.unlockFocus()

guard let tiff = image.tiffRepresentation,
      let bitmap = NSBitmapImageRep(data: tiff),
      let png = bitmap.representation(using: .png, properties: [:]) else {
    fatalError("Unable to encode app icon")
}
try png.write(to: outputURL)
