import AppKit
import Foundation

guard CommandLine.arguments.count == 3 else {
    fatalError("Usage: package-icon.swift INPUT_PNG OUTPUT_ICNS")
}

let inputURL = URL(fileURLWithPath: CommandLine.arguments[1])
let outputURL = URL(fileURLWithPath: CommandLine.arguments[2])

guard let source = NSImage(contentsOf: inputURL) else {
    fatalError("Unable to load source icon")
}

let representations: [(type: String, size: Int)] = [
    ("icp4", 16),
    ("icp5", 32),
    ("icp6", 64),
    ("ic07", 128),
    ("ic08", 256),
    ("ic09", 512),
    ("ic10", 1024)
]

func pngData(size: Int) -> Data {
    let target = NSImage(size: NSSize(width: size, height: size))
    target.lockFocus()
    NSGraphicsContext.current?.imageInterpolation = .high
    source.draw(
        in: NSRect(x: 0, y: 0, width: size, height: size),
        from: .zero,
        operation: .copy,
        fraction: 1
    )
    target.unlockFocus()

    guard let tiff = target.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiff),
          let png = bitmap.representation(using: .png, properties: [:]) else {
        fatalError("Unable to encode \(size)x\(size) icon")
    }
    return png
}

func appendUInt32(_ value: UInt32, to data: inout Data) {
    var bigEndian = value.bigEndian
    withUnsafeBytes(of: &bigEndian) { data.append(contentsOf: $0) }
}

var chunks = Data()
for representation in representations {
    let png = pngData(size: representation.size)
    chunks.append(representation.type.data(using: .ascii)!)
    appendUInt32(UInt32(png.count + 8), to: &chunks)
    chunks.append(png)
}

var icon = Data("icns".utf8)
appendUInt32(UInt32(chunks.count + 8), to: &icon)
icon.append(chunks)
try icon.write(to: outputURL)
