import SwiftUI
import AppKit

struct BrandIcon: View {
    let side: CGFloat
    private static let image: NSImage = {
        if let url = Bundle.main.url(forResource: "PortCat", withExtension: "icns"),
           let image = NSImage(contentsOf: url) { return image }
        #if WINDOW_TEST || MENU_TEST || VISUAL_CHECK
        if let image = NSImage(contentsOfFile: "build/PortCat.app/Contents/Resources/PortCat.icns") { return image }
        if let image = NSImage(contentsOfFile: "assets/PortCat.png") { return image }
        #endif
        return NSApp.applicationIconImage
    }()
    var body: some View {
        Image(nsImage: Self.image).resizable().interpolation(.high)
            .frame(width: side,height: side).accessibilityHidden(true)
    }
}

// A template image has just one ink color. AppKit picks that color for the
// underlying desktop and for pressed / selected states. Keep the visor open.
enum StatusGlyph {
    static func cat() -> NSImage {
        let image = NSImage(size:NSSize(width:18,height:18),flipped:true) { _ in
            let cat = NSBezierPath()
            cat.move(to:NSPoint(x:1.35,y:8.1))
            cat.curve(to:.init(x:1.65,y:2.1),controlPoint1:.init(x:1.05,y:6.2),controlPoint2:.init(x:0.82,y:3.1))
            cat.curve(to:.init(x:6.65,y:4.1),controlPoint1:.init(x:2.46,y:1.03),controlPoint2:.init(x:4.87,y:2.58))
            cat.curve(to:.init(x:11.35,y:4.1),controlPoint1:.init(x:8.18,y:3.72),controlPoint2:.init(x:9.82,y:3.72))
            cat.curve(to:.init(x:16.35,y:2.1),controlPoint1:.init(x:13.13,y:2.58),controlPoint2:.init(x:15.54,y:1.03))
            cat.curve(to:.init(x:16.65,y:8.1),controlPoint1:.init(x:17.18,y:3.1),controlPoint2:.init(x:16.95,y:6.2))
            cat.curve(to:.init(x:9,y:16.3),controlPoint1:.init(x:18.18,y:13.05),controlPoint2:.init(x:14.30,y:16.3))
            cat.curve(to:.init(x:1.35,y:8.1),controlPoint1:.init(x:3.70,y:16.3),controlPoint2:.init(x:-0.18,y:13.05))
            cat.close()
            cat.appendRoundedRect(.init(x:2.55,y:7.2,width:12.90,height:6.3),xRadius:3.15,yRadius:3.15)
            for x:CGFloat in [5.50,10.50] {
                cat.appendRoundedRect(.init(x:x,y:8.55,width:2,height:3.6),xRadius:1,yRadius:1)
            }
            cat.windingRule = .evenOdd
            NSColor.black.setFill()
            cat.fill()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "PortCat"
        return image
    }
}
