import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let state = ServiceStore()
    var window: NSWindow!
    var menuBar: ServiceMenuBar!
    private var terminating = false
    let title = "PortLamp"

    func applicationDidFinishLaunching(_ notification: Notification) {
        let rect = NSRect(x: 0, y: 0, width: 958, height: 635)
        window = NSWindow(contentRect: rect, styleMask: [.titled,.closable,.miniaturizable,.resizable],
                          backing: .buffered, defer: false)
        if let icon = Bundle.main.url(forResource:"PortLamp",withExtension:"icns") {
            NSApp.applicationIconImage = NSImage(contentsOf:icon)
        }
        window.title = title
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.isMovableByWindowBackground = true
        window.delegate = self
        state.mainWindow = window
        let host = NSHostingView(rootView: Content(store: state))
        host.sizingOptions = [.minSize]
        window.contentView = host
        window.setContentSize(rect.size)
        window.contentMinSize = NSSize(width: 860,height: 460)
        window.center()
        #if VISUAL_CHECK
        DemoCapture.render(window:window,host:host,state:state)
        #else
        installMenus()
        menuBar = ServiceMenuBar(state:state) { [weak self] in self?.showWindow() }
        #if MENU_TEST
        window.setFrameOrigin(NSPoint(x:-6000,y:-6000))
        window.orderBack(nil)
        state.refresh()
        MenuSmoke.shared.begin(self)
        #else
        window.setFrameAutosaveName("PortLampWindow")
        showWindow()
        #endif
        #endif
    }

    func installMenus() {
        let bar = NSMenu()
        func group(_ title: String) -> NSMenu {
            let item = NSMenuItem()
            bar.addItem(item)
            let menu = NSMenu(title: title)
            item.submenu = menu
            return menu
        }
        let app = group(title)
        app.addItem(withTitle: "关于" + title, action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: "隐藏" + title, action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(withTitle: "退出" + title, action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let edit = group("编辑")
        edit.addItem(withTitle:"撤销", action: Selector(("undo:")), keyEquivalent:"z")
        edit.addItem(withTitle:"剪切", action:#selector(NSText.cut(_:)), keyEquivalent:"x")
        edit.addItem(withTitle:"复制", action:#selector(NSText.copy(_:)), keyEquivalent:"c")
        edit.addItem(withTitle:"粘贴", action:#selector(NSText.paste(_:)), keyEquivalent:"v")
        edit.addItem(withTitle:"全选", action:#selector(NSText.selectAll(_:)), keyEquivalent:"a")
        edit.addItem(.separator())
        edit.addItem(withTitle:"查找服务", action:#selector(focus), keyEquivalent:"f").target = self
        let view = group("显示")
        view.addItem(withTitle:"刷新", action:#selector(refresh), keyEquivalent:"r").target = self
        view.addItem(withTitle:"开发服务", action:#selector(tests), keyEquivalent:"1").target = self
        view.addItem(withTitle:"其他监听", action:#selector(others), keyEquivalent:"2").target = self
        let win = group("窗口")
        win.addItem(withTitle:"最小化",action:#selector(NSWindow.performMiniaturize(_:)),keyEquivalent:"m")
        win.addItem(withTitle:"收起到菜单栏",action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
        NSApp.mainMenu = bar
        NSApp.windowsMenu = win
    }
    @objc func refresh() { state.refresh() }
    @objc func tests() { state.tab = 0 }
    @objc func others() { state.tab = 1 }
    @objc func focus() { NotificationCenter.default.post(name: .focusSearch, object: nil) }
    func showWindow() {
        guard !terminating else { return }
        menuBar?.dismiss()
        if NSApp.activationPolicy() != .regular { NSApp.setActivationPolicy(.regular) }
        if NSApp.isHidden { NSApp.unhide(nil) }
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
        #if !MENU_TEST
        NSApp.activate(ignoringOtherApps:true)
        #endif
        if let message = state.quickError {
            state.quickError = nil
            state.alert("服务操作提示",message)
        }
        if state.lastUpdate == nil || state.automatic { state.refresh() }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func windowWillClose(_ notification: Notification) {
        guard !terminating else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.terminating, !self.window.isVisible, self.menuBar?.item.button != nil else { return }
            if NSApp.activationPolicy() != .accessory { NSApp.setActivationPolicy(.accessory) }
        }
    }
    func applicationWillTerminate(_ notification: Notification) {
        terminating = true
        menuBar?.invalidate()
    }
    func applicationDidBecomeActive(_ notification: Notification) {
        if let last = state.lastUpdate, Date().timeIntervalSince(last) > 5, state.automatic { state.refresh() }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showWindow()
        return true
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
#if VISUAL_CHECK
app.setActivationPolicy(.accessory)
#else
app.setActivationPolicy(.regular)
#endif
app.run()
