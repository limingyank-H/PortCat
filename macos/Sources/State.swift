import SwiftUI
import AppKit

enum SortKey: String { case name, port, age, memory }

final class ServiceStore: ObservableObject {
    @Published var all: [Service] = []
    @Published var lastUpdate: Date?
    @Published var scanning = false
    @Published var stopping: String?
    @Published var scanError: String?
    @Published var tab = 0
    @Published var query = ""
    @Published var longOnly = false
    @Published var sort: SortKey = .age
    @Published var descending = true
    @Published var banner: String?
    @Published var automatic = true {
        didSet { if automatic && !oldValue { refresh() } }
    }
    @Published var quickTarget: Service?
    @Published var quickError: String?
    var quickShowing = false
    weak var mainWindow: NSWindow?
    private var sheetOpen = false
    var confirming: Bool { sheetOpen || quickTarget != nil }
    var menuServices: [Service] {
        all.filter(\.product).sorted { lhs, rhs in
            let a = lhs.identity.started, b = rhs.identity.started
            if a != b { return (a == 0 ? UInt64.max : a) < (b == 0 ? UInt64.max : b) }
            return lhs.process.pid < rhs.process.pid
        }
    }
    var indicator: String {
        if scanError != nil { return "!" }
        guard lastUpdate != nil else { return "–" }
        return String(productCount) + (automatic ? "" : " Ⅱ")
    }
    var menuSummary: String {
        menuServices.map { "\($0.name) · \($0.process.portText) · \($0.duration(now))" }.joined(separator:"\n")
    }
    private let queue = DispatchQueue(label: "io.github.portlamp.work", qos: .userInitiated)
    private var toastToken = UUID()
    var productCount: Int { all.filter(\.product).count }
    var now: Date { lastUpdate ?? Date() }
    var longCount: Int { all.filter { $0.product && isLong($0) }.count }
    func isLong(_ item: Service) -> Bool { (item.age(now) ?? 0) >= 8 * 3600 }
    var filtered: [Service] {
        let values = all.filter { ($0.product == (tab == 0)) && (tab != 0 || !longOnly || isLong($0)) && $0.matches(query) }
        return values.sorted { a,b in
            if sort == .name && a.name.localizedStandardCompare(b.name) != .orderedSame {
                return (a.name.localizedStandardCompare(b.name) == .orderedAscending) != descending
            }
            func number(_ s: Service) -> Int {
                switch sort {
                case .port: return s.process.ports.first ?? 0
                case .age: return s.age(now) ?? -1
                case .memory: return Int(s.memory ?? 0)
                case .name: return 0
                }
            }
            let x = number(a), y = number(b)
            return x == y ? a.process.pid < b.process.pid : (x > y) == descending
        }
    }
    func changeSort(_ key: SortKey) {
        if sort == key { descending.toggle() }
        else { sort = key; descending = key == .age || key == .memory }
    }
    func refresh() {
        guard !scanning && stopping == nil && !confirming else { return }
        scanning = true
        queue.async {
            let result = Result { try Discovery.scan() }
            DispatchQueue.main.async {
                self.scanning = false
                switch result {
                case .success(let found):
                    self.all = found
                    self.lastUpdate = Date()
                    self.scanError = nil
                case .failure(let error):
                    self.scanError = error.localizedDescription
                }
            }
        }
    }
    func toast(_ message: String) {
        let token = UUID()
        toastToken = token
        banner = message
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            if self.toastToken == token { self.banner = nil }
        }
    }
    func copy(_ text: String, what: String) {
        let board = NSPasteboard.general
        board.clearContents()
        if board.setString(text, forType: .string) { toast(what + "已复制") }
    }
    func reveal(_ directory: String) {
        var isFolder = ObjCBool(false)
        guard FileManager.default.fileExists(atPath: directory, isDirectory: &isFolder), isFolder.boolValue else {
            alert("目录不可用", "工作目录可能已经移动。")
            return
        }
        NSWorkspace.shared.open(URL(fileURLWithPath: directory, isDirectory: true))
    }
    func browse(_ service: Service) {
        guard let url = service.webURL else { return }
        queue.async {
            let stillHere = (try? Discovery.scan().contains { $0.sameTarget(service) }) == true
            DispatchQueue.main.async {
                guard stillHere else {
                    self.alert("服务已变化", "请刷新列表后再打开。")
                    self.refresh()
                    return
                }
                if !NSWorkspace.shared.open(url) { self.alert("未能打开浏览器", "请复制服务地址后访问。") }
            }
        }
    }
    func alert(_ title: String, _ detail: String) {
        if quickShowing || mainWindow?.isVisible == false || mainWindow?.isMiniaturized == true {
            quickError = title + "。 " + detail
            return
        }
        let box = NSAlert()
        box.messageText = title
        box.informativeText = detail
        box.addButton(withTitle: "知道了")
        if let w = mainWindow ?? NSApp.mainWindow { box.beginSheetModal(for: w) }
        else { box.runModal() }
    }
    func canRequestStop(_ service: Service) -> Bool {
        service.canStop && !confirming && stopping == nil && scanError == nil &&
        all.contains(where: { $0.sameTarget(service) })
    }
    func stopImpact(_ service: Service) -> String {
        let children = all.filter { $0.product && $0.parent == service.process.pid }
        var notes = ["停止后该地址将无法访问，未完成的任务可能中断。请确认已保存工作。"]
        if !children.isEmpty { notes.append("只停止当前进程。关联的服务可能仍在运行。") }
        return notes.joined(separator:"\n")
    }
    func beginQuickStop(_ service: Service) {
        guard canRequestStop(service) else { return }
        quickError = nil
        quickTarget = service
    }
    func cancelQuickStop() { quickTarget = nil }
    func acceptQuickStop(_ shown: Service) {
        guard let target = quickTarget, target.sameTarget(shown) else { return }
        quickTarget = nil
        executeStop(target)
    }
    func confirmStop(_ service: Service) {
        guard canRequestStop(service), let window = mainWindow ?? NSApp.mainWindow else { return }
        sheetOpen = true
        let box = NSAlert()
        box.alertStyle = .warning
        box.messageText = "停止「" + service.name + "」？"
        box.informativeText = "端口 \(service.process.portText)   ·   PID \(service.process.pid)   ·   已运行 \(service.duration(now))\n\n" + stopImpact(service)
        let cancel = box.addButton(withTitle: "取消")
        cancel.keyEquivalent = "\r"
        let stop = box.addButton(withTitle: "停止服务")
        stop.hasDestructiveAction = true
        stop.keyEquivalent = ""
        box.beginSheetModal(for: window) { choice in
            self.sheetOpen = false
            guard choice == .alertSecondButtonReturn else { self.refresh(); return }
            self.executeStop(service)
        }
    }
    private func executeStop(_ service: Service) {
        guard canRequestStop(service) else {
            alert("服务状态已变化","请重新确认要停止的服务。")
            refresh()
            return
        }
        stopping = service.id
        queue.async {
            let outcome = Result { try Stop.request(service) }
            DispatchQueue.main.async {
                self.stopping = nil
                switch outcome {
                case .success: self.toast("已停止 " + service.name)
                case .failure(let error): self.alert("停止结果 · " + service.name, error.localizedDescription)
                }
                self.refresh()
            }
        }
    }
}
