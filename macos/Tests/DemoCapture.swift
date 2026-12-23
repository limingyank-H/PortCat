#if VISUAL_CHECK
import Foundation
import AppKit
import SwiftUI

/// This target deliberately skips scanning and uses fictional project names,
/// PIDs, paths and runtimes for all screenshots published with PortCat.
enum DemoCapture {
    static func sample(_ name:String,_ exe:String,_ args:[String],_ port:Int,_ minutes:Int,_ mb:Double) -> Service {
        let pid=Int32(10000+port)
        let listener=Listener(pid:pid,name:exe,endpoints:[Endpoint("127.0.0.1:\(port)")!])
        let identity=Identity(pid:pid,uid:getuid(),started:UInt64(Date().addingTimeInterval(-Double(minutes*60)).timeIntervalSince1970*1e6),
                              executable:"/tools/"+exe,directory:"/Projects/"+name)
        let process=ProcessInfoSample(identity:identity,parent:1,memory:UInt64(mb*1048576))
        return Catalog.match(listener,process,[exe]+args)
    }
    static func save(_ view:NSView, _ name:String) {
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        let rep=view.bitmapImageRepForCachingDisplay(in:view.bounds)!
        view.cacheDisplay(in:view.bounds,to:rep)
        let url=URL(fileURLWithPath:"docs/images/"+name+".png")
        try! rep.representation(using:.png,properties:[:])!.write(to:url)
    }
    static func render(window:NSWindow,host:NSHostingView<Content>,state:ServiceStore){
        state.all=[
            sample("周末咖啡馆","node",["node_modules/vite/bin/vite.js"],5173,677,73.5),
            sample("数据仪表盘","Python",["-m","streamlit","run","app.py"],8501,151,142.7),
            sample("Portfolio","Python",["-m","http.server","--bind","127.0.0.1"],8080,97,17.8),
            sample("订单接口 Demo","Python",["-m","uvicorn","main:app"],8000,42,58.2),
            sample("产品帮助中心","node",["node_modules/vite/bin/vite.js","preview"],4173,6,49.3)
        ]
        state.lastUpdate=Date()
        let menu=NSHostingView(rootView:QuickPanel(state:state,showWindow:{},browse:{_ in},quit:{}))
        let overlay=NSWindow(contentRect:NSRect(x:-5000,y:-5000,width:366,height:396),
                             styleMask:[.borderless],backing:.buffered,defer:false)
        overlay.contentView=menu
        overlay.setContentSize(menu.fittingSize)
        overlay.appearance=NSAppearance(named:.darkAqua)
        window.appearance=NSAppearance(named:.aqua)
        window.setContentSize(NSSize(width:960,height:545))
        window.setFrameOrigin(NSPoint(x:-6000,y:-6000))
        overlay.orderBack(nil)
        window.orderBack(nil)
        DispatchQueue.main.asyncAfter(deadline:.now()+1.2) {
            save(host,"macos")
            save(menu,"menu")
            withExtendedLifetime(overlay) { NSApp.terminate(nil) }
        }
    }
}
#endif
