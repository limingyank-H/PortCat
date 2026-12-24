import AppKit
import SwiftUI
import Combine

final class ServiceMenuBar: NSObject, NSPopoverDelegate {
    let state: ServiceStore
    let item = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
    let popover = NSPopover()
    let showMain: () -> Void
    private var subscriptions = Set<AnyCancellable>()
    private var clock: Timer?
    private var closedByMouseDown: Int?
    private var menuHost: NSHostingController<QuickPanel>?
    private var invalidated = false

    init(state: ServiceStore, showMain: @escaping () -> Void) {
        self.state = state
        self.showMain = showMain
        super.init()
        item.autosaveName = "PortLampCounter"
        if let button = item.button {
            button.image = StatusGlyph.lantern()
            button.imagePosition = .imageLeading
            button.imageScaling = .scaleNone
            button.font = NSFont.monospacedDigitSystemFont(ofSize:13,weight:.medium)
            button.target = self
            button.action = #selector(clicked(_:))
            button.sendAction(on:[.leftMouseDown,.rightMouseDown])
        }
        popover.delegate = self
        popover.behavior = .transient
        popover.animates = false
        renderIndicator()
        state.$all.combineLatest(state.$lastUpdate,state.$scanError,state.$automatic)
            .receive(on:DispatchQueue.main)
            .sink { [weak self] _ in self?.renderIndicator() }
            .store(in:&subscriptions)
        state.$all.combineLatest(state.$quickTarget,state.$quickError)
            .receive(on:DispatchQueue.main)
            .sink { [weak self] _ in self?.fitPanel() }
            .store(in:&subscriptions)
        NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.didWakeNotification)
            .receive(on:DispatchQueue.main)
            .sink { [weak self] _ in self?.poll() }.store(in:&subscriptions)

        // This is the only polling timer. Closing the main window must not
        // freeze the count or create additional timers when it is reopened.
        let timer = Timer(timeInterval:15,repeats:true) { [weak self] _ in self?.poll() }
        timer.tolerance = 1
        RunLoop.main.add(timer,forMode:.common)
        clock = timer
    }
    func poll() {
        if !invalidated && state.automatic { state.refresh() }
    }
    func invalidate() {
        guard !invalidated else { return }
        invalidated = true
        clock?.invalidate()
        clock = nil
        subscriptions.removeAll()
        dismiss()
        NSStatusBar.system.removeStatusItem(item)
    }

    func renderIndicator() {
        guard let button = item.button else { return }
        button.title = state.indicator
        let text: String
        if state.scanError != nil { text = "本机服务扫描失败，请重新刷新" }
        else if let date = state.lastUpdate {
            text = "\(state.productCount) 个开发服务 · " + clockFormatter.string(from:date) +
                (state.automatic ? " 更新" : " 更新，已暂停自动刷新")
        } else { text = "正在扫描本机服务…" }
        button.toolTip = "PortLamp · " + text + "\n点击查看服务，右键打开快捷菜单"
        button.setAccessibilityLabel("PortLamp，" + text)
    }
    @objc func clicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        let context = event?.type == .rightMouseDown || event?.modifierFlags.contains(.control) == true
        if context {
            dismiss()
            let menu = secondaryMenu()
            sender.highlight(true)
            menu.popUp(positioning:nil,at:NSPoint(x:0,y:sender.isFlipped ? sender.bounds.height+3 : -3),in:sender)
            sender.highlight(false)
            return
        }
        if event?.type == .leftMouseDown, let previous = closedByMouseDown, event?.eventNumber == previous { return }
        if popover.isShown { dismiss() } else { present() }
    }

    func present() {
        guard let button = item.button, !invalidated, !popover.isShown else { return }
        if state.mainWindow?.attachedSheet != nil { revealWindow(); return }
        state.quickShowing = true
        let content = QuickPanel(state:state,
                                 showWindow:{ [weak self] in self?.revealWindow() },
                                 browse:{ [weak self] service in
                                     guard let self else { return }
                                     self.state.browse(service)
                                     self.dismiss()
                                 },
                                 quit:{ [weak self] in self?.quitApp() })
        let host = NSHostingController(rootView:content)
        host.sizingOptions = [.preferredContentSize]
        menuHost = host
        popover.contentViewController = host
        fitPanel()
        popover.show(relativeTo:button.bounds,of:button,preferredEdge:.minY)
        button.highlight(true)
        if state.automatic { state.refresh() }
    }
    private func fitPanel() {
        guard let host = menuHost else { return }
        host.view.layoutSubtreeIfNeeded()
        let size = host.sizeThatFits(in:NSSize(width:QuickPanel.width,height:1200))
        let desired = NSSize(width:QuickPanel.width,height:ceil(size.height))
        if desired.height > 0 && popover.contentSize != desired { popover.contentSize = desired }
    }
    func dismiss() {
        if popover.isShown { popover.performClose(nil) }
    }
    func popoverWillClose(_ notification: Notification) {
        if let e = NSApp.currentEvent, e.type == .leftMouseDown { closedByMouseDown = e.eventNumber }
        state.quickShowing = false
        state.cancelQuickStop()
        item.button?.highlight(false)
    }
    func popoverDidClose(_ notification: Notification) {
        popover.contentViewController = nil
        menuHost = nil
    }
    func secondaryMenu() -> NSMenu {
        let popup = NSMenu()
        popup.autoenablesItems = false
        func command(_ title:String, _ icon:String, _ action:Selector, _ key:String = "") -> NSMenuItem {
            let row = NSMenuItem(title:title,action:action,keyEquivalent:key)
            row.target = self
            if !icon.isEmpty { row.image = NSImage(systemSymbolName:icon,accessibilityDescription:nil) }
            popup.addItem(row)
            return row
        }
        _ = command("打开主窗口","macwindow",#selector(revealWindow))
        command("立即刷新","arrow.clockwise",#selector(refreshNow),"r").isEnabled = !state.scanning && !state.confirming && state.stopping == nil
        command("复制运行列表","list.clipboard",#selector(copyList)).isEnabled = state.productCount > 0 && state.scanError == nil
        popup.addItem(.separator())
        command("每 15 秒自动刷新","",#selector(toggleAutomatic)).state = state.automatic ? .on : .off
        popup.addItem(.separator())
        _ = command("退出 PortLamp","power",#selector(quitApp),"q")
        return popup
    }
    @objc func revealWindow() { dismiss(); showMain() }
    @objc func refreshNow() { state.refresh() }
    @objc func toggleAutomatic() { state.automatic.toggle() }
    @objc func copyList() {
        if state.productCount > 0 && state.scanError == nil { state.copy(state.menuSummary,what:"运行列表") }
    }
    @objc func quitApp() { dismiss(); NSApp.terminate(nil) }
}
