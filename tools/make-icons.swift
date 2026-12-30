// Turns "ginkgo logo.svg" into the app icon (1024px).
// usage: swift make-icons.swift <logo.svg> <app-icon.png>
import AppKit

let args = CommandLine.arguments
guard let logo = NSImage(contentsOfFile: args[1]) else { fatalError("can't read \(args[1])") }
let art = NSRect(x: 44, y: 15.5, width: 152, height: 183.5)  // the drawn part of the 216pt artboard, from the top

func render(_ pixels: Int, to path: String, draw: (CGFloat) -> Void) {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    draw(CGFloat(pixels))
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

/// Draws the logo centred, with its drawn part `height` pixels tall.
func drawLogo(in canvas: CGFloat, height: CGFloat) {
    let k = height / art.height
    let x = canvas / 2 - art.midX * k
    let y = canvas / 2 - (216 - art.midY) * k
    logo.draw(in: NSRect(x: x, y: y, width: 216 * k, height: 216 * k))
}

render(1024, to: args[2]) { size in
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    NSGradient(starting: NSColor(srgbRed: 0.13, green: 0.23, blue: 0.19, alpha: 1),
               ending: NSColor(srgbRed: 0.24, green: 0.39, blue: 0.31, alpha: 1))!.draw(in: tile, angle: 90)
    drawLogo(in: size, height: 620)
}
