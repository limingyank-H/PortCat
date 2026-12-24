import AppKit
import Foundation

// Package the original transparent artwork at the scale used by the macOS Dock.
// Use full-size rendering for the 1x and 2x representations of each slot.
guard CommandLine.arguments.count == 3,
      let artwork = NSImage(contentsOfFile:CommandLine.arguments[1]) else {
    fatalError("需要提供应用图标原稿和 iconset 目录。")
}
let dest = URL(fileURLWithPath:CommandLine.arguments[2])
func iconPNG(_ size:Int) -> Data {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:size,pixelsHigh:size,
        bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,
        bytesPerRow:0,bitsPerPixel:0)!
    bitmap.size = NSSize(width:size,height:size)
    let context = NSGraphicsContext(bitmapImageRep:bitmap)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    context.imageInterpolation = .high
    let px = CGFloat(size)
    let edge = (px * (size <= 32 ? 0.98 : 0.94)).rounded()
    let margin = (px - edge) * 0.5
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.20)
    shadow.shadowBlurRadius = px * 0.019
    shadow.shadowOffset = NSSize(width:0,height:-px * 0.011)
    shadow.set()
    artwork.draw(in:NSRect(x:margin+0.004*px,y:margin+0.005*px,width:edge,height:edge),
                 from:.zero,operation:.sourceOver,fraction:1,respectFlipped:false,hints:[.interpolation: NSImageInterpolation.high.rawValue])
    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using:.png,properties:[:])!
}
for size in [16,32,128,256,512] {
    for scale in [1,2] {
        let name = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
        try iconPNG(size * scale).write(to:dest.appendingPathComponent(name))
    }
}
