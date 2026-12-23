import Foundation
import Darwin

var passed = 0
func check(_ value: @autoclosure () -> Bool, _ label: String) {
    if !value() { print("FAIL:",label); exit(1) }
    print("PASS",label)
    passed += 1
}
func blocked(_ label: String, _ fn: () throws -> Void) {
    do { try fn(); check(false,label) } catch { check(error is Notice,label) }
}
let uid = getuid()
let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Projects/Coffee Studio").path
let start = UInt64(Date().addingTimeInterval(-9*3600).timeIntervalSince1970*1_000_000)
func sample(_ exe: String, _ args: [String], _ address: String, dir: String=folder, pid: Int32=71234, time: UInt64=start, owner: UInt32=uid) -> Service {
    let listener = Listener(pid:pid,name:exe,endpoints:[Endpoint(address)!])
    let id = Identity(pid:pid,uid:owner,started:time,executable:"/tools/"+exe,directory:dir)
    return Catalog.match(listener,ProcessInfoSample(identity:id,parent:1,memory:2621440),[exe]+args)
}
let raw = Data("p10\0cPython\0u\(uid)\0\nf3\0tIPv4\0n127.0.0.1:8100\0\nf4\0tIPv4\0n127.0.0.1:8100\0\nf5\0tIPv6\0n[::1]:8100\0\np11\0cTool\0u\(uid+1)\0\nf3\0tIPv4\0n*:8080\0\np12\0cApp\0u\(uid)\0\nf7\0tIPv4\0n*:3333\0\nf8\0tIPv4\0n*:2222\0\n".utf8)
let parsed = Discovery.parse(raw,uid:uid)
check(parsed.count==2 && parsed[0].endpoints.count==2 && parsed[0].ports==[8100],"group by process and restrict to current user")
check(parsed[1].ports==[2222,3333] && !parsed[1].isLocal,"sort and group multiple ports")
check(Endpoint("noport")==nil && Endpoint("*:70000")==nil && Endpoint("x:0")==nil,"reject invalid ports")
let address="127.0.0.1:8100"
let args=["-B","-m","http.server","--bind","127.0.0.1","--directory","/tmp/静态网页"]
let preview=sample("Python",args,address)
let vite=sample("node",["node_modules/vite/bin/vite.js","preview","--https"],"127.0.0.1:5173")
let unknown=sample("ChatApp",["server.py"],address)
check(preview.name=="静态网页" && preview.canStop && preview.webURL?.absoluteString=="http://127.0.0.1:8100/","static preview and non-ASCII directory")
check(vite.canStop && vite.webURL?.absoluteString=="https://127.0.0.1:5173/" && vite.name=="Coffee Studio","Vite preview and HTTPS")
check(sample("PHP",["-S","localhost:8100"],address).canStop,"PHP local server")
check(!sample("node",["vite.js"],address).canStop,"unknown vite.js is read-only")
check(!sample("Python",["app.py"],address).canStop,"custom Python script is read-only")
check(!sample("python3",args+["--cgi"],address).canStop,"CGI is read-only")
check(!sample("node",["/tmp/.vscode/extensions/example/index.js"],address).product,"IDE helper excluded")
check(!sample("Python",args,address,owner:uid+1).canStop,"no operations against other users")
check(!unknown.product && unknown.webURL==nil && !unknown.canStop,"port alone is insufficient")
check(!sample("python3",args,"*:8100").canStop,"wildcard listener protected")
check(sample("python3",args,"[::1]:8100").webURL?.absoluteString=="http://[::1]:8100/","IPv6 loopback")
check(sample("python3",args,"10.0.0.2:8100").webURL==nil,"never navigate to LAN addresses")
check(preview.matches("静态 8100") && preview.matches("71234") && !preview.matches("9999"),"multi-term name, port and PID search")
check(preview.displayMemory=="2.5 MB" && preview.duration(Date()).hasPrefix("9 小时"),"resident memory and uptime")
blocked("reused PID, different start") { try Stop.compare(preview, with:[sample("Python",args,address,time:start+1)]) }
blocked("shared port") { try Stop.compare(preview,with:[preview,sample("other",[],address,pid:8888)]) }
blocked("read-only listener") { try Stop.compare(unknown,with:[unknown]) }
blocked("exited process") { try Stop.compare(preview,with:[]) }
let store=ServiceStore()
check(store.indicator=="–","loading is distinct from zero")
store.all=[preview,vite,unknown]; store.lastUpdate=Date()
check(store.productCount==2 && store.longCount==2,"count and long-running filter")
store.changeSort(.port)
check(store.filtered.first?.project == .node,"sort by port")
store.tab=1; store.query="no match"
check(store.filtered.isEmpty && store.indicator=="2","filters do not affect the menu count")
check(!store.menuSummary.contains(folder) && !store.menuSummary.contains("PID"),"summary excludes directories and PID")
store.automatic=false
check(store.indicator=="2 Ⅱ","paused badge")
store.scanError="unavailable"
store.beginQuickStop(preview)
check(store.indicator=="!" && store.quickTarget==nil,"scan failures disable stop")
store.scanError=nil
store.beginQuickStop(preview)
check(store.confirming && store.stopping==nil,"first action asks for confirmation")
store.cancelQuickStop()
check(!store.confirming && store.stopping==nil,"cancel keeps the service")

func exercise() throws {
    let dir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("build/临时 测试-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at:dir) }
    var launched = [Process]()
    // Only start fixtures in a new empty directory and only clean up our own children.
    defer {
        for job in launched where job.isRunning { job.terminate(); job.waitUntilExit() }
    }
    func fixture(_ port: Int) throws -> (Service, Process) {
        let job = Process()
        job.executableURL = URL(fileURLWithPath:"/usr/bin/python3")
        job.currentDirectoryURL = dir
        job.arguments = ["-B","-m","http.server",String(port),"--bind","127.0.0.1"]
        job.standardOutput = FileHandle.nullDevice
        job.standardInput = FileHandle.nullDevice
        try job.run()
        launched.append(job)
        for _ in 0..<24 {
            if !job.isRunning { break }
            if let live = try Discovery.scan().first(where: { $0.process.pid == job.processIdentifier }) {
                guard live.project == .staticWeb,live.canStop,live.identity.directory == dir.path,
                      live.process.ports.count == 1,live.process.isLocal,job.isRunning else {
                    throw Notice("测试服务身份与预期不符")
                }
                return (live,job)
            }
            Thread.sleep(forTimeInterval:0.15)
        }
        throw Notice("临时本机监听未就绪")
    }
    let (first,p1) = try fixture(0)
    let (second,p2) = try fixture(0)
    check(first.process.ports != second.process.ports, "两个独立的随机本机端口都能识别")
    try Stop.request(first)
    p1.waitUntilExit()
    check(!p1.isRunning && p2.isRunning, "请求正常终止仅影响选定的临时进程")
    let (replacement,p3) = try fixture(first.process.ports[0])
    blocked("真实端口被另一个进程复用，旧操作会被拦截") { try Stop.request(first) }
    check(p2.isRunning && p3.isRunning && first.process.pid != replacement.process.pid,"复用端口和相邻进程均未受影响")
    try Stop.request(replacement)
    try Stop.request(second)
    p2.waitUntilExit()
    p3.waitUntilExit()
    check(!launched.contains(where: { $0.isRunning }),"所有测试用临时服务已退出")
}
if CommandLine.arguments.contains("--live-fixtures") {
    do { try exercise() } catch {
        print("Fixture error:",error.localizedDescription)
        exit(2)
    }
}
print("通过 \(passed) 项")
