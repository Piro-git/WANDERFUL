// Renders each SVG with Apple's own SVG engine (the one the asset catalog uses) to a transparent PNG.
import AppKit
let a = CommandLine.arguments, out = a[1], width = Int(a[2])!
for f in a.dropFirst(3) {
  guard let img = NSImage(contentsOfFile: f) else { print("cannot read", f); continue }
  let h = Int((Double(width) * img.size.height / img.size.width).rounded())
  let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
  NSGraphicsContext.current!.imageInterpolation = .high
  img.draw(in: NSRect(x: 0, y: 0, width: width, height: h)); NSGraphicsContext.restoreGraphicsState()
  var edge = 0
  for x in 0..<width { for y in [0, h - 1] where rep.colorAt(x: x, y: y)!.alphaComponent > 0.02 { edge += 1 } }
  for y in 0..<h { for x in [0, width - 1] where rep.colorAt(x: x, y: y)!.alphaComponent > 0.02 { edge += 1 } }
  let name = ((f as NSString).lastPathComponent as NSString).deletingPathExtension
  try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/\(name).png"))
  print(name, "\(width)x\(h)", "pixels touching the edge:", edge)
}
