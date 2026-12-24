import Foundation
import Darwin

enum Stop {
    static let changed = Notice("服务已退出或进程已变化。请刷新后确认，未发送停止信号。")
    static let protected = Notice("这个进程仅供查看，未执行停止操作。")
    static func compare(_ selected: Service, with snapshot: [Service]) throws {
        guard selected.canStop else { throw protected }
        let matching = snapshot.filter { !Set($0.process.ports).isDisjoint(with: selected.process.ports) }
        guard matching.count == 1, let live = matching.first, live.canStop, selected.sameTarget(live)
        else { throw changed }
    }
    static func ensureQuiet(_ service: Service) throws {
        let connections = try LocalCommand.run("/usr/sbin/lsof",[
            "-nP","-a","-p",String(service.process.pid),"-iTCP","-sTCP:ESTABLISHED","-Ft"])
        if connections.code == 0 && !connections.bytes.isEmpty {
            throw Notice("仍有连接。请先关闭预览页面或等待传输结束，再来停止服务。")
        }
        guard connections.code == 1, connections.bytes.isEmpty, !connections.warning else {
            throw Notice("无法确认连接状态，已保留服务。")
        }
    }
    static func request(_ target: Service) throws {
        guard target.canStop else { throw protected }
        try compare(target,with:Discovery.scan())
        try ensureQuiet(target)
        try compare(target,with:Discovery.scan())
        let pid = target.process.pid
        guard ProcessInfoSample.read(pid)?.identity == target.identity else { throw changed }
        guard Darwin.kill(pid,SIGTERM) == 0 else { throw Notice("系统未能停止该进程，请重新检查。") }
        for _ in 0..<28 {
            Thread.sleep(forTimeInterval:0.15)
            if ProcessInfoSample.read(pid)?.identity != target.identity { break }
        }
        let latest = try Discovery.listeners()
        if latest.contains(where: { $0.pid == pid && !$0.endpoints.isDisjoint(with:target.process.endpoints) }) {
            throw Notice("已请求退出，但地址仍在监听。PortLamp 不会强制结束进程。")
        }
        if latest.contains(where: { !Set($0.ports).isDisjoint(with:target.process.ports) }) {
            throw Notice("原进程已不再监听，另一个进程在用相同端口。请确认服务是否自动重启。")
        }
    }
}
