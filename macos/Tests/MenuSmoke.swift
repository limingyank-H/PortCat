#if MENU_TEST
import AppKit
import SwiftUI
import Foundation

// This executable opens only its own temporary status item. The only service
// it ever confirms stopping is the child it starts in a private empty folder.
final class MenuSmoke {
    static let shared = MenuSmoke()
    private var app: AppDelegate!
    private var state: ServiceStore { app.state }
    private var bar: ServiceMenuBar { app.menuBar }
    private var panel: NSView? { bar.popover.contentViewController?.view }
    private let fixture = Process()
    private var testDirectory: URL?
    private var checks = 0
    private var real = [Service]()

    func check(_ ok:Bool, _ label:String) {
        if !ok {
            cleanup()
            print("FAIL",label)
            fflush(stdout)
            exit(2)
        }
        checks += 1
        print("✓",label)
        fflush(stdout)
    }
    func later(_ delay:Double,_ body:@escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline:.now()+delay,execute:body)
    }
    func wait(_ name:String, timeout:Double = 6, _ ready:@escaping () -> Bool, next:@escaping () -> Void) {
        let end = Date().addingTimeInterval(timeout)
        func spin() {
            if ready() { self.check(true,name); next(); return }
            if Date() >= end { self.check(false,name + " 等待超时"); return }
            self.later(0.2,spin)
        }
        spin()
    }
    private func cleanup() {
        if fixture.isRunning { fixture.terminate(); fixture.waitUntilExit() }
        if let dir = testDirectory { try? FileManager.default.removeItem(at:dir) }
    }
    func begin(_ delegate: AppDelegate) {
        app = delegate
        wait("菜单栏初次扫描完成",{ self.state.lastUpdate != nil && !self.state.scanning }) {
            self.later(0.3) { self.verifyMenu() }
        }
        later(60) { self.check(false,"测试超时") }
    }
    private func verifyMenu() {
        real = state.all
        let listener = Listener(pid:Int32.max-1,name:"Python",endpoints:[Endpoint("127.0.0.1:8100")!])
        let id = Identity(pid:listener.pid,uid:getuid(),started:1700000000_000000,executable:"/tools/Python",directory:"/tmp/example")
        let sample=ProcessInfoSample(identity:id,parent:1,memory:nil)
        real = [Catalog.match(listener,sample,["python","-m","http.server"])]
        check(bar.item.button?.image?.isTemplate == true && bar.item.button?.title == String(state.productCount),"菜单栏模板图标和开发服务计数")
        check(bar.item.button?.window != nil,"系统菜单栏已接收按钮")
        let shortcuts = bar.secondaryMenu().items.map(\.title)
        check(shortcuts.contains("立即刷新") && shortcuts.contains("退出 PortLamp") && shortcuts.contains("打开主窗口"),"右键菜单和退出入口")
        bar.item.button?.performClick(nil)
        later(0.65) {
            self.check(self.bar.popover.isShown && self.state.quickShowing,"点击图标打开快捷面板")
            self.panel?.window?.appearance = NSAppearance(named:.darkAqua)
            self.later(0.45) {
                self.bar.dismiss()
                self.app.window.performClose(nil)
                self.later(0.35) { self.verifyHidden() }
            }
        }
    }
    private func verifyHidden() {
        check(NSApp.activationPolicy() == .accessory && !app.window.isVisible && !state.quickShowing && bar.item.button != nil,"关闭主窗口后菜单栏仍在，面板正常收起")
        state.tab = 1
        state.query = "nonexistent"
        state.longOnly = true
        state.automatic = false
        let old = state.lastUpdate
        bar.poll()
        check(!state.scanning && old == state.lastUpdate,"暂停时定时刷新不再扫描")
        later(0.25) {
            self.check(self.bar.item.button?.title == "\(self.state.productCount) Ⅱ","暂停标识和主窗口筛选互不影响")
            self.state.all = self.real.filter { !$0.product }
            self.bar.present()
            self.later(0.55) { self.verifyEmpty() }
        }
    }
    private func verifyEmpty() {
        check(bar.popover.isShown && bar.item.button?.title == "0 Ⅱ","主窗口关闭后仍可查看无服务状态")
        state.all = real
        if let selected = real.first(where: { $0.canStop }) {
            state.beginQuickStop(selected)
            later(0.7) {
                self.check(self.state.quickTarget == selected && self.state.stopping == nil,"示例服务只预览确认框")
                self.bar.dismiss()
                self.later(0.3) { self.checkCancel() }
            }
        } else { bar.dismiss(); later(0.3){ self.checkCancel() } }
    }
    private func checkCancel() {
        check(state.quickTarget == nil && state.stopping == nil,"点开确认后关闭面板等同取消")
        state.all = (0..<9).map { index in
            let pid = Int32(100000 + index)
            let listener = Listener(pid:pid,name:"Python",endpoints:[Endpoint("127.0.0.1:" + String(10980+index))!])
            let id = Identity(pid:pid,uid:getuid(),started:1797995000_000000 + UInt64(index),executable:"/usr/bin/Python",directory:"/tmp/Prototype-\(index)")
            let proc = ProcessInfoSample(identity:id,parent:1,memory:nil)
            return Catalog.match(listener,proc,["python","-m","http.server",String(10980+index)])
        }
        bar.present()
        later(0.4) {
            self.check((self.panel?.bounds.height ?? 0) <= 480 && self.bar.item.button?.title == "9 Ⅱ","多服务列表可以滚动，面板高度受限")
            self.bar.dismiss()
            self.state.all = self.real
            self.verifyError()
        }
    }
    private func verifyError() {
        state.scanError = "模拟故障"
        bar.present()
        later(0.45) {
            self.check(self.bar.item.button?.title == "!","扫描失败不显示计数零")
            self.bar.dismiss()
            self.state.scanError = nil
            self.state.query = ""
            self.state.tab = 0
            self.state.longOnly = false
            self.bar.revealWindow()
            self.later(0.4) {
                self.check(self.app.window.isVisible && NSApp.activationPolicy() == .regular,"可从菜单栏重新打开主窗口，恢复 Dock 图标")
                self.app.window.performClose(nil)
                self.state.automatic = true
                self.wait("恢复自动刷新立即扫描",{ !self.state.scanning && self.state.scanError == nil }) {
                    self.startFixture()
                }
            }
        }
    }
    private func startFixture() {
        do {
            let dir = URL(fileURLWithPath:FileManager.default.currentDirectoryPath)
                .appendingPathComponent("build/菜单栏验证-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
            testDirectory = dir
            fixture.currentDirectoryURL = dir
            fixture.executableURL = URL(fileURLWithPath:"/usr/bin/python3")
            fixture.arguments = ["-B","-m","http.server","0","--bind","127.0.0.1"]
            fixture.standardInput = FileHandle.nullDevice
            fixture.standardOutput = FileHandle.nullDevice
            try fixture.run()
            // This waits for the actual 15-second AppKit timer while the main
            // window is closed, never calling refresh manually during the wait.
            wait("真实定时器在关窗后检测到新进程",timeout:22,{
                self.state.all.contains { $0.process.pid == self.fixture.processIdentifier } &&
                self.bar.item.button?.title == String(self.state.productCount)
            }) { self.confirmFixture() }
        } catch { check(false,error.localizedDescription) }
    }
    private func confirmFixture() {
        guard fixture.isRunning, let row = state.all.first(where: { $0.process.pid == fixture.processIdentifier }),
              row.project == .staticWeb, row.identity.directory == testDirectory?.path,
              row.canStop, row.process.isLocal else { check(false,"临时服务身份");return }
        bar.present()
        later(0.6) {
            self.state.beginQuickStop(row)
            self.later(0.55) {
                self.check(self.state.confirming && self.fixture.isRunning,"关窗时也能独立确认")
                self.state.acceptQuickStop(row)
                self.wait("仅停止临时进程，计数自动更新",timeout:12,{
                    !self.fixture.isRunning && self.state.stopping == nil && !self.state.scanning &&
                    !self.state.menuServices.contains { $0.process.pid == row.process.pid } &&
                    self.bar.item.button?.title == String(self.state.productCount)
                }) {
                    self.check(self.state.quickError == nil && !self.app.window.isVisible,"操作无需弹主窗口")
                    self.bar.dismiss()
                    self.cleanup()
                    print("菜单栏通过 \(self.checks) 项")
                    fflush(stdout)
                    NSApp.terminate(nil)
                }
            }
        }
    }
}
#endif
