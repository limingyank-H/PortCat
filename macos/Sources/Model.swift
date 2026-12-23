import Foundation
import Darwin

struct Notice: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

struct Endpoint: Hashable {
    let host: String
    let port: Int
    let v6: Bool

    init?(_ field: String, v6: Bool = false) {
        guard let split = field.lastIndex(of: ":"), let number = Int(field[field.index(after: split)...]),
              (1...65535).contains(number), split > field.startIndex else { return nil }
        host = String(field[..<split])
        port = number
        self.v6 = v6 || host.contains(":")
    }
    var loopback: Bool { host.hasPrefix("127.") || host == "[::1]" || host == "::1" || host == "[::ffff:127.0.0.1]" }
    var browserHost: String? {
        if host == "*" || host == "0.0.0.0" || host == "[::]" || host == "::" {
            return v6 ? "[::1]" : "127.0.0.1"
        }
        if host == "[::1]" || host == "::1" { return "[::1]" }
        if host == "[::ffff:127.0.0.1]" { return "127.0.0.1" }
        var ip = in_addr()
        if host.hasPrefix("127.") && inet_pton(AF_INET, host, &ip) == 1 { return host }
        return nil
    }
    var address: String { "\(host):\(port)" }
}

struct Listener: Equatable {
    let pid: Int32
    let name: String
    var endpoints: Set<Endpoint>
    var ports: [Int] { Set(endpoints.map(\.port)).sorted() }
    var isLocal: Bool { endpoints.allSatisfy(\.loopback) }
    var addresses: [String] { Set(endpoints.map(\.address)).sorted() }
    var portText: String { ports.map(String.init).joined(separator: "、") }
}

struct Identity: Equatable {
    let pid: Int32
    let uid: UInt32
    let started: UInt64  // Unix microseconds, stable across polling.
    let executable: String
    let directory: String
    var startDate: Date? {
        started == 0 ? nil : Date(timeIntervalSince1970: Double(started) / 1_000_000)
    }
}

enum Project: String, CaseIterable {
    case staticWeb = "网页预览"
    case node = "Node.js"
    case python = "Python"
    case php = "PHP"
    case dev = "开发服务"
    case other = "其他监听"

    var symbol: String {
        switch self {
        case .staticWeb: return "globe"
        case .node: return "hexagon.fill"
        case .python: return "terminal.fill"
        case .php: return "curlybraces"
        case .dev: return "chevron.left.forwardslash.chevron.right"
        case .other: return "app.dashed"
        }
    }
}

struct Service: Identifiable, Equatable {
    let process: Listener
    let identity: Identity
    let parent: Int32
    let memory: UInt64?
    let project: Project
    let name: String
    let commandLabel: String
    let canBrowse: Bool
    let trusted: Bool
    var https = false
    var id: String { "\(identity.pid)-\(identity.started)" }
    var product: Bool { project != .other }
    var canStop: Bool {
        trusted && product && project != .dev && process.isLocal && process.ports.count == 1 &&
        identity.pid > 1 && identity.uid == getuid() && identity.started != 0 &&
        !identity.directory.isEmpty && !identity.executable.isEmpty
    }
    var webURL: URL? {
        guard canBrowse, let primary = process.ports.first,
              let host = process.endpoints.filter({ $0.port == primary }).compactMap(\.browserHost).sorted().first
        else { return nil }
        let value = (https ? "https://" : "http://") + "\(host):\(primary)/"
        return URL(string: value)
    }
    var endpointText: String {
        if let url = webURL, let port = url.port, let host = url.host { return "\(host):\(port)" }
        return process.addresses.joined(separator: "  ")
    }
    var displayMemory: String {
        guard let memory else { return "—" }
        let mb = Double(memory) / 1_048_576
        if mb >= 1024 { return String(format: "%.1f GB", mb / 1024) }
        return String(format: mb >= 100 ? "%.0f MB" : "%.1f MB", mb)
    }
    func age(_ now: Date) -> Int? {
        identity.startDate.map { max(0, Int(now.timeIntervalSince($0))) }
    }
    func duration(_ now: Date) -> String {
        guard let seconds = age(now) else { return "—" }
        let minutes = seconds / 60, hours = minutes / 60
        if hours >= 24 { return "\(hours / 24) 天 \(hours % 24) 小时" }
        if hours > 0 { return "\(hours) 小时 \(minutes % 60) 分" }
        return minutes > 0 ? "\(minutes) 分钟" : "不足 1 分钟"
    }
    func matches(_ filter: String) -> Bool {
        let haystack = [name, process.name, String(process.pid), identity.directory,
                        commandLabel, process.portText, endpointText, webURL?.absoluteString ?? "",
                        process.addresses.joined(separator: " ")].joined(separator: " ")
        return filter.split(whereSeparator: \.isWhitespace).allSatisfy { haystack.localizedCaseInsensitiveContains(String($0)) }
    }
    func sameTarget(_ other: Self) -> Bool {
        identity == other.identity && process == other.process && project == other.project &&
        commandLabel == other.commandLabel && trusted == other.trusted && https == other.https
    }
}
