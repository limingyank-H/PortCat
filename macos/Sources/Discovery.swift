import Darwin
import Foundation

struct ProcessInfoSample {
    let identity: Identity
    let parent: Int32
    let memory: UInt64?
    static func read(_ pid: Int32) -> Self? {
        var data = proc_taskallinfo()
        let n = Int32(MemoryLayout.size(ofValue: data))
        guard proc_pidinfo(pid, PROC_PIDTASKALLINFO, 0, &data, n) == n,
              data.pbsd.pbi_uid == getuid(), data.pbsd.pbi_pid == pid else { return nil }
        var path = [CChar](repeating: 0, count: 4096)
        let exe = proc_pidpath(pid, &path, UInt32(path.count)) > 0 ? String(cString: path) : ""
        var vnode = proc_vnodepathinfo()
        let size = Int32(MemoryLayout.size(ofValue: vnode))
        var cwd = ""
        if proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &vnode, size) == size {
            cwd = withUnsafeBytes(of: &vnode.pvi_cdir.vip_path) {
                String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self)
            }
        }
        let timestamp = data.pbsd.pbi_start_tvsec * 1_000_000 + data.pbsd.pbi_start_tvusec
        let id = Identity(pid: pid, uid: data.pbsd.pbi_uid, started: timestamp, executable: exe, directory: cwd)
        return Self(identity: id, parent: Int32(data.pbsd.pbi_ppid), memory: data.ptinfo.pti_resident_size)
    }
    // Read argv for development runtimes only. Never interpret the environment
    // following argv, store the command line, or display arbitrary arguments.
    static func arguments(_ pid: Int32) -> [String] {
        var mib = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 1024 * 1024
        var bytes = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &bytes, &size, nil, 0) == 0, size > 4 else { return [] }
        let count = Int(bytes.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) })
        guard (1...16384).contains(count) else { return [] }
        var pos = 4
        while pos < size && bytes[pos] != 0 { pos += 1 }
        while pos < size && bytes[pos] == 0 { pos += 1 }
        var args: [String] = []
        for _ in 0..<min(40, count) {
            let start = pos
            while pos < size && bytes[pos] != 0 { pos += 1 }
            guard pos < size else { return [] }
            args.append(String(decoding: bytes[start..<pos], as: UTF8.self))
            pos += 1
        }
        return args
    }
}

enum Discovery {
    static func parse(_ data: Data, uid: UInt32) -> [Listener] {
        var result = [Int32:Listener]()
        var pid: Int32 = 0, cmd = "", mine = false, v6 = false, validFD = false
        for chunk in data.split(separator: 0, omittingEmptySubsequences: true) {
            let field = chunk.drop(while: { $0 == 10 })
            guard let tag = field.first else { continue }
            let value = String(decoding: field.dropFirst(), as: UTF8.self)
            switch tag {
            case 112: // p
                pid = Int32(value) ?? 0
                cmd = ""; mine = false; validFD = false
            case 99: cmd = value   // c
            case 117: mine = UInt32(value) == uid  // u
            case 102: validFD = Int(value) != nil; v6 = false  // f
            case 116: v6 = value == "IPv6"  // t
            case 110:  // n
                guard pid > 1, mine, validFD, !cmd.isEmpty, let item = Endpoint(value, v6: v6) else { continue }
                result[pid, default: Listener(pid: pid, name: cmd, endpoints: [])].endpoints.insert(item)
            default: break
            }
        }
        return result.values.sorted { $0.pid < $1.pid }
    }

    static func listeners() throws -> [Listener] {
        let result = try LocalCommand.run("/usr/sbin/lsof", [
            "-nP", "-a", "-u", String(getuid()), "-iTCP", "-sTCP:LISTEN", "-F0pcuftn"])
        if result.code == 1 && result.bytes.isEmpty && !result.warning { return [] }
        let records = parse(result.bytes, uid: getuid())
        guard result.code == 0, !records.isEmpty else {
            throw Notice("未能完整读取本机端口，请稍后重新扫描。")
        }
        return records
    }

    static func describe(_ item: Listener) -> Service {
        guard let sample = ProcessInfoSample.read(item.pid) else {
            let missing = Identity(pid: item.pid, uid: getuid(), started: 0, executable: "", directory: "")
            return Service(process: item, identity: missing, parent: 0, memory: nil, project: .other,
                           name: item.name, commandLabel: "进程信息不可用", canBrowse: false, trusted: false)
        }
        let dev = Catalog.runtime(item.name) || Catalog.runtime((sample.identity.executable as NSString).lastPathComponent)
        let args = dev ? ProcessInfoSample.arguments(item.pid) : []
        return Catalog.match(item, sample, args)
    }
    static func scan() throws -> [Service] { try listeners().map(describe) }
}
