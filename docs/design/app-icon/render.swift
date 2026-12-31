// Draws SVG files at 1024 pixels without an alpha channel, as the App Store asks: render.swift in.svg out.png …
import AppKit
let files = Array(CommandLine.arguments.dropFirst()), side = 1024
for pair in stride(from: 0, to: files.count - 1, by: 2) {
  let image = NSImage(contentsOfFile: files[pair])!
  let canvas = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                         space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
  canvas.interpolationQuality = .high
  NSGraphicsContext.current = NSGraphicsContext(cgContext: canvas, flipped: false)
  image.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
  let data = NSBitmapImageRep(cgImage: canvas.makeImage()!).representation(using: .png, properties: [:])!
  try! data.write(to: URL(fileURLWithPath: files[pair + 1]))
}
