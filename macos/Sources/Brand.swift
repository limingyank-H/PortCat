import SwiftUI
import AppKit

struct BrandIcon: View {
    let side: CGFloat
    private static let image: NSImage = {
        if let url = Bundle.main.url(forResource: "PortLamp", withExtension: "icns"),
           let image = NSImage(contentsOf: url) { return image }
        #if WINDOW_TEST || MENU_TEST || VISUAL_CHECK
        if let image = NSImage(contentsOfFile: "build/PortLamp.app/Contents/Resources/PortLamp.icns") { return image }
        if let image = NSImage(contentsOfFile: "assets/PortLamp.png") { return image }
        #endif
        return NSApp.applicationIconImage
    }()
    var body: some View {
        Image(nsImage: Self.image).resizable().interpolation(.high)
            .frame(width: side,height: side).accessibilityHidden(true)
    }
}

// Keep the open handle, sloping cap and two rays readable at menu-bar size.
enum StatusGlyph {
    static func lantern() -> NSImage {
        let image = NSImage(size: NSSize(width:18,height:18),flipped:true) { _ in
            NSColor.black.setFill()
            NSColor.black.setStroke()
            let handle = NSBezierPath()
            handle.move(to:.init(x:6,y:5))
            handle.curve(to:.init(x:12,y:5),controlPoint1:.init(x:6,y:0),controlPoint2:.init(x:12,y:0))
            handle.lineWidth = 1.55
            handle.stroke()
            let cap = NSBezierPath()
            cap.move(to:.init(x:2.75,y:6.5))
            cap.line(to:.init(x:6,y:4))
            cap.line(to:.init(x:12,y:4))
            cap.line(to:.init(x:15.25,y:6.5))
            cap.close()
            cap.lineWidth = 1
            cap.lineJoinStyle = .round
            cap.fill()
            cap.stroke()
            let frame = NSBezierPath(roundedRect:.init(x:4,y:6,width:10,height:10.75),xRadius:1.85,yRadius:1.85)
            frame.appendRoundedRect(.init(x:5.6,y:7.1,width:6.8,height:6),xRadius:1.25,yRadius:1.25)
            frame.appendOval(in:.init(x:8.1,y:14,width:1.8,height:1.8))
            frame.windingRule = .evenOdd
            frame.fill()
            for x in [CGFloat(0.5),14.8] {
                NSBezierPath(roundedRect:.init(x:x,y:9.35,width:2.7,height:1.5),xRadius:0.75,yRadius:0.75).fill()
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "PortLamp"
        return image
    }
}
