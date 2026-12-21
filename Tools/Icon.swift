import AppKit
// Original vector mark, drawn at the native AppIcon asset resolution.
let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
let context = NSGraphicsContext.current!.cgContext
let colors = [NSColor(srgbRed: 0.06, green: 0.49, blue: 0.41, alpha: 1).cgColor,
              NSColor(srgbRed: 0.01, green: 0.19, blue: 0.21, alpha: 1).cgColor]
let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: [0,1])!
context.drawLinearGradient(gradient, start: CGPoint(x: 0,y: 1024), end: CGPoint(x:1024,y:0), options: [])
for (i,h) in [128,305,530,345,184].enumerated() {
    let y = 480 - h / 2
    let bar = NSBezierPath(roundedRect: NSRect(x: 180 + i*140, y: y, width: 100, height:h), xRadius:50, yRadius:50)
    NSColor.white.setFill()
    bar.fill()
}
let spark = NSBezierPath()
spark.move(to: .init(x:755,y:901))
spark.curve(to: .init(x:899,y:757), controlPoint1: .init(x:770,y:793), controlPoint2: .init(x:790,y:773))
spark.curve(to: .init(x:755,y:613), controlPoint1: .init(x:790,y:741), controlPoint2: .init(x:770,y:721))
spark.curve(to: .init(x:611,y:757), controlPoint1: .init(x:740,y:721), controlPoint2: .init(x:720,y:741))
spark.curve(to: .init(x:755,y:901), controlPoint1: .init(x:720,y:773), controlPoint2: .init(x:740,y:793))
NSColor(srgbRed: 0.77, green: 0.97, blue: 0.45, alpha: 1).setFill()
spark.fill()
try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath:"App/Assets.xcassets/AppIcon.appiconset/Icon.png"))
