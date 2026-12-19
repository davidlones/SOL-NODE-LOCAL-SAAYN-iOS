import AppKit

let rep = NSBitmapImageRep(
  bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8, samplesPerPixel: 3,
  hasAlpha: false, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 32)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let sky = NSColor(red: 0.04, green: 0.08, blue: 0.14, alpha: 1)
let gold = NSColor(red: 1, green: 0.71, blue: 0.35, alpha: 1)
let mint = NSColor(red: 0.38, green: 0.9, blue: 0.79, alpha: 1)
sky.setFill()
NSRect(x: 0, y: 0, width: 1024, height: 1024).fill()
func circle(_ x: Double, _ y: Double, _ radius: Double, _ color: NSColor, _ width: Double = 0) {
  let p = NSBezierPath(
    ovalIn: NSRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius))
  color.set()
  p.lineWidth = width
  if width > 0 { p.stroke() } else { p.fill() }
}
circle(512, 512, 325, gold, 22)
circle(512, 512, 204, gold)
circle(741.8, 741.8, 93, sky)
circle(741.8, 741.8, 63, mint)
try rep.representation(using: .png, properties: [:])!.write(
  to: URL(fileURLWithPath: "App/Assets.xcassets/AppIcon.appiconset/Icon.png"))
