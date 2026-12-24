import SwiftUI
import AppKit

let accent = Color(nsColor: NSColor(name:nil) { appearance in
    if appearance.bestMatch(from:[.aqua,.darkAqua]) == .darkAqua {
        return NSColor(srgbRed:0.40,green:0.90,blue:0.83,alpha:1)
    }
    return NSColor(srgbRed:0.00,green:0.45,blue:0.44,alpha:1)
})
private let mint = Color(red: 0.09, green: 0.66, blue: 0.45)
private let panel = Color(nsColor: .controlBackgroundColor)
private let neutral = Color.primary.opacity(0.045)
private let separator = Color.primary.opacity(0.085)
private let addrWidth: CGFloat = 184, timeWidth: CGFloat = 127, rssWidth: CGFloat = 90, actionWidth: CGFloat = 149
private let rowInset: CGFloat = 19
let clockFormatter: DateFormatter = {
    let f = DateFormatter(); f.dateFormat = "HH:mm:ss"; return f
}()
private let dateFormatter: DateFormatter = {
    let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm:ss"; return f
}()
private func whenStarted(_ date: Date) -> String {
    let formatter = DateFormatter()
    let cal = Calendar.current
    formatter.dateFormat = cal.isDateInToday(date) ? "'今天' HH:mm" : cal.isDateInYesterday(date) ? "'昨天' HH:mm" : "M 月 d 日 HH:mm"
    return formatter.string(from: date)
}
private extension Project {
    var tint: Color {
        switch self {
        case .node: return .purple
        case .staticWeb: return .blue
        case .python: return .teal
        case .php: return .orange
        case .other: return .secondary
        default: return mint
        }
    }
}
struct ServiceIcon: View {
    let service: Service
    var side: CGFloat = 36
    var body: some View {
        Image(systemName: service.project.symbol)
            .font(.system(size: side * 0.47, weight: .medium)).foregroundStyle(service.project.tint)
            .frame(width: side, height: side)
            .background(service.project.tint.opacity(0.11), in: RoundedRectangle(cornerRadius: side * 0.28))
    }
}

private struct SmallButton: ButtonStyle {
    let color: Color
    var filled = true
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(enabled ? color : .secondary)
            .frame(minWidth: 45, minHeight: 27)
            .background(color.opacity(configuration.isPressed ? 0.22 : (filled ? 0.09 : 0)), in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
    }
}

private struct Header: View {
    @ObservedObject var store: ServiceStore
    @FocusState private var focused: Bool
    var body: some View {
        VStack(spacing: 20) {
            HStack(spacing: 12) {
                BrandIcon(side: 54).frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 4) {
                    Text("PortLamp · 还亮着").font(.system(size: 21, weight: .bold))
                    HStack(spacing: 5) {
                        Circle().fill(store.scanError != nil ? .orange : (store.lastUpdate == nil ? .secondary : mint)).frame(width: 7,height: 7)
                        if store.scanError != nil { Text("扫描未完成，以下为上次结果") }
                        else if store.lastUpdate == nil { Text("正在读取本机服务…") }
                        else if store.productCount == 0 { Text("当前没有开发服务在运行") }
                        else { Text("本机有 \(store.productCount) 个开发服务正在运行") }
                    }.font(.system(size: 12)).foregroundStyle(.secondary)
                }
                Spacer()
                if let time = store.lastUpdate {
                    Text(clockFormatter.string(from: time) + " 更新").monospacedDigit().font(.system(size: 12)).foregroundStyle(.secondary)
                }
                Button { store.refresh() } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.clockwise")
                        Text(store.scanning ? "扫描中" : "刷新")
                    }.frame(width: 64,height: 24)
                }.buttonStyle(.bordered).disabled(store.scanning || store.stopping != nil)
                    .keyboardShortcut("r", modifiers: .command).help("重新扫描本机服务（⌘R）")
            }
            HStack(spacing: 14) {
                Picker("服务分类", selection: $store.tab) {
                    Text("开发服务  \(store.productCount)").tag(0)
                    Text("其他监听  \(store.all.count - store.productCount)").tag(1)
                }.labelsHidden().pickerStyle(.segmented).frame(width: 232).controlSize(.large)
                if store.tab == 0 {
                    Toggle(isOn: $store.longOnly) {
                        Text("超过 8 小时 (\(store.longCount))").font(.system(size: 12.5))
                    }.toggleStyle(.checkbox).help("按进程运行时长筛选，不代表服务空闲")
                }
                Spacer(minLength: 0)
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("搜索名称、端口或 PID", text: $store.query)
                        .textFieldStyle(.plain).focused($focused).font(.system(size: 13))
                        .onExitCommand { store.query = ""; focused = false }
                    if !store.query.isEmpty {
                        Button { store.query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                            .buttonStyle(.plain).help("清空搜索")
                    }
                }.padding(.horizontal, 10).frame(width: 235, height: 31)
                    .background(panel, in: RoundedRectangle(cornerRadius: 9))
                    .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(focused ? accent.opacity(0.7) : separator, lineWidth: focused ? 1.5 : 1))
                    .onReceive(NotificationCenter.default.publisher(for: .focusSearch)) { _ in focused = true }
            }
        }
    }
}

private struct ColumnTitles: View {
    @ObservedObject var store: ServiceStore
    func title(_ label: String, _ key: SortKey) -> some View {
        Button { store.changeSort(key) } label: {
            HStack(spacing: 5) {
                Text(label)
                if store.sort == key {
                    Image(systemName: store.descending ? "chevron.down" : "chevron.up")
                        .font(.system(size: 9,weight: .bold))
                }
            }.contentShape(Rectangle())
        }.buttonStyle(.plain).help("按" + label + "排序")
    }
    var body: some View {
        HStack(spacing: 0) {
            title(store.tab == 0 ? "服务名称" : "应用或进程", .name).frame(maxWidth: .infinity, alignment: .leading)
            title(store.tab == 0 ? "访问地址" : "监听端口", .port).frame(width: addrWidth, alignment: .leading)
            title("运行时长", .age).frame(width: timeWidth, alignment: .leading)
            title("内存", .memory).frame(width: rssWidth, alignment: .leading).help("进程当前的常驻内存（RSS）")
            Text("操作").frame(width: actionWidth, alignment: .center)
        }.font(.system(size: 12,weight: .medium)).foregroundStyle(.secondary)
            .padding(.horizontal, rowInset).frame(height: 36).background(neutral)
    }
}

private struct DetailPanel: View {
    @ObservedObject var store: ServiceStore
    let item: Service
    func field(_ title: String, _ value: String, copy: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline,spacing: 12) {
            Text(title).foregroundStyle(.secondary).frame(width: 56, alignment: .leading)
            Text(value).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            if copy {
                Button { store.copy(value, what: title) } label: { Image(systemName: "doc.on.doc") }
                    .buttonStyle(.borderless).help("复制" + title)
            }
        }.font(.system(size: 12.5))
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                ServiceIcon(service: item)
                Text(item.name).font(.system(size: 16, weight: .semibold))
            }
            Divider()
            if let url = item.webURL { field("访问地址",url.absoluteString,copy: true) }
            field("监听地址",item.process.addresses.joined(separator: "  "),copy: true)
            field("进程",item.process.name + " · PID \(item.identity.pid)",copy: false)
            if item.product { field("启动入口", item.commandLabel) }
            if let start = item.identity.startDate { field("启动时间", dateFormatter.string(from: start)) }
            if let parent = store.all.first(where: { $0.product && $0.process.pid == item.parent }) {
                field("由谁启动",parent.name)
            }
            if !item.identity.directory.isEmpty { field("工作目录", item.identity.directory, copy: true) }
            if !item.process.isLocal {
                Label("包含非回环地址，其他设备可能也能访问。", systemImage: "network").foregroundStyle(.orange).font(.caption)
            }
            if !item.canStop {
                Text("此进程仅供查看。如需停止，请回到启动它的终端或应用。").foregroundStyle(.secondary).font(.caption)
            }
            HStack {
                if !item.identity.directory.isEmpty && item.identity.directory != "/" {
                    Button { store.reveal(item.identity.directory) } label: { Label("打开目录",systemImage: "folder") }
                }
                Spacer()
                Button("复制 PID") { store.copy(String(item.process.pid), what: "PID") }
            }
        }.padding(19).frame(width: 400)
    }
}

private struct ServiceRow: View {
    @ObservedObject var store: ServiceStore
    let item: Service
    @State private var details = false
    @State private var hovering = false
    var subhead: String {
        let label = item.product ? item.commandLabel : item.process.name
        return "\(label)  ·  PID \(item.process.pid)"
    }
    var compactAddress: String {
        if item.product && item.process.ports.count == 1 { return item.endpointText }
        let ports = item.process.ports
        if ports.count < 4 { return item.process.portText }
        return ports.prefix(2).map(String.init).joined(separator: "、") + "  +\(ports.count-2)"
    }
    var addressHint: String {
        if !item.process.isLocal { return "不限本机" }
        if item.product && !item.canStop { return "自动识别 · 仅查看" }
        return "仅本机"
    }
    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 11) {
                ServiceIcon(service: item)
                VStack(alignment: .leading,spacing: 5) {
                    Text(item.name).font(.system(size: 14, weight: .semibold))
                        .lineLimit(1).truncationMode(.middle)
                    Text(subhead).font(.system(size: 11.5)).foregroundStyle(.secondary)
                        .lineLimit(1).truncationMode(.middle)
                }
            }.padding(.trailing, 12).frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle()).onTapGesture { details = true }
                .help(item.identity.directory.isEmpty ? item.name : item.identity.directory)
            VStack(alignment: .leading, spacing: 5) {
                Button {
                    store.copy(item.webURL?.absoluteString ?? item.process.addresses.joined(separator: "\n"), what: "地址")
                } label: {
                    Text(compactAddress)
                        .font(.system(size: 12.5, design: .monospaced))
                        .lineLimit(1).truncationMode(.tail)
                }.buttonStyle(.plain)
                    .help("点击复制 " + (item.webURL?.absoluteString ?? item.process.addresses.joined(separator: "  ")))
                Text(addressHint).font(.system(size: 11.5))
                    .foregroundStyle(item.process.isLocal ? Color.secondary : .orange)
            }.padding(.trailing, 10).frame(width: addrWidth, alignment: .leading)
            VStack(alignment: .leading,spacing: 5) {
                Text(item.duration(store.now)).font(.system(size: 13, weight: .medium)).monospacedDigit()
                    .foregroundStyle(store.isLong(item) && item.product ? Color.orange : .primary)
                if let start = item.identity.startDate {
                    Text(whenStarted(start)).font(.system(size: 11.5)).monospacedDigit().foregroundStyle(.secondary)
                }
            }.frame(width: timeWidth, alignment: .leading).help("进程运行时长与启动时间")
            Text(item.displayMemory).font(.system(size: 12.5)).monospacedDigit().frame(width: rssWidth, alignment: .leading)
            HStack(spacing: 9) {
                if item.webURL != nil {
                    Button("打开") { store.browse(item) }.buttonStyle(SmallButton(color: .blue))
                        .disabled(store.stopping == item.id || store.scanError != nil).help("在默认浏览器中打开")
                }
                if item.canStop {
                    if store.stopping == item.id {
                        ProgressView().controlSize(.small).frame(width: 45)
                    } else {
                        Button("停止") { store.confirmStop(item) }.buttonStyle(SmallButton(color: .red,filled: false))
                            .disabled(store.stopping != nil || store.scanError != nil).help("确认后停止这一个服务")
                    }
                } else {
                    Text("只读").foregroundStyle(.secondary).font(.system(size: 12)).frame(width: 45)
                }
                Button { details.toggle() } label: {
                    Image(systemName: "info.circle").font(.system(size: 15))
                        .foregroundStyle(.secondary).frame(width: 25,height: 26).contentShape(Rectangle())
                }.buttonStyle(.plain).help("查看进程详情和工作目录")
                    .popover(isPresented: $details, arrowEdge: .leading) { DetailPanel(store: store,item: item) }
            }.frame(width: actionWidth,alignment: item.product && item.webURL != nil ? .center : .trailing)
        }.padding(.horizontal,rowInset).frame(height: 65)
            .background(hovering ? accent.opacity(0.045) : Color.clear)
            .onHover { hovering = $0 }
            .contextMenu {
                Button("查看详情") { details = true }
                if let url = item.webURL {
                    Button("复制访问地址") { store.copy(url.absoluteString, what: "地址") }
                }
                Button("复制 PID") { store.copy(String(item.process.pid), what: "PID") }
                if !item.identity.directory.isEmpty && item.identity.directory != "/" {
                    Button("打开工作目录") { store.reveal(item.identity.directory) }
                }
            }
    }
}

struct Content: View {
    @ObservedObject var store: ServiceStore
    var filtering: Bool { !store.query.isEmpty || (store.tab == 0 && store.longOnly) }

    var empty: some View {
        VStack(spacing: 10) {
            if store.lastUpdate == nil && store.scanError == nil {
                ProgressView().controlSize(.small)
                Text("正在扫描本机端口…").foregroundStyle(.secondary)
            } else if let err = store.scanError {
                Image(systemName:"exclamationmark.triangle").foregroundStyle(.orange).font(.title)
                Text(err)
                Button("重新扫描") { store.refresh() }
            } else {
                Image(systemName: filtering ? "magnifyingglass" : "checkmark.circle")
                    .font(.system(size: 28)).foregroundStyle(filtering ? Color.secondary : mint)
                Text(filtering ? "没有符合条件的服务" : (store.tab == 0 ? "没有发现正在运行的开发服务" : "没有其他监听进程"))
                    .font(.system(size: 15,weight: .medium))
                if filtering {
                    Button("清除筛选") { store.query = ""; store.longOnly = false }
                } else if store.tab == 0 {
                    Text("未识别的服务可在「其他监听」中查找。").foregroundStyle(.secondary)
                }
            }
        }.frame(maxWidth: .infinity,maxHeight: .infinity)
    }

    var body: some View {
        let list = store.filtered
        return VStack(alignment: .leading, spacing: 15) {
            Header(store: store)
            VStack(spacing: 0) {
                ColumnTitles(store: store)
                Rectangle().fill(separator).frame(height: 1)
                if list.isEmpty { empty }
                else {
                    ScrollView(.vertical) {
                        LazyVStack(spacing: 0) {
                            ForEach(list) { item in
                                ServiceRow(store: store,item: item)
                                if item.id != list.last?.id {
                                    Rectangle().fill(separator).frame(height: 1).padding(.horizontal, rowInset)
                                }
                            }
                        }
                    }.id("\(store.tab):\(store.longOnly):\(store.sort):\(store.descending)")
                }
            }.frame(maxWidth: .infinity,maxHeight: .infinity)
                .background(panel).clipShape(RoundedRectangle(cornerRadius: 14,style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14,style: .continuous).strokeBorder(separator))
            HStack(spacing: 7) {
                if let failure = store.scanError {
                    Label(failure,systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                } else if store.stopping != nil {
                    Label("正在核对进程和任务状态，请稍候…",systemImage: "clock")
                } else if let message = store.banner {
                    Label(message,systemImage: "checkmark.circle.fill").foregroundStyle(mint)
                } else {
                    if filtering { Text("匹配 \(list.count) 个").foregroundStyle(.primary) }
                    Label(store.tab == 0 ? "关窗后保留在菜单栏，按 ⌘Q 退出管家。" : "当前用户的其他 TCP 监听进程，仅供查看。",systemImage: store.tab == 0 ? "info.circle" : "lock")
                }
                Spacer()
                Toggle("每 15 秒刷新",isOn: $store.automatic).toggleStyle(.switch).controlSize(.small)
            }.font(.system(size: 12)).foregroundStyle(.secondary).frame(height: 21)
        }.padding(.horizontal,24).padding(.top, 10).padding(.bottom, 18)
            .frame(minWidth: 860,minHeight: 460)
            .background(Color(nsColor:.windowBackgroundColor))

    }
}

extension Notification.Name {
    static let focusSearch = Notification.Name("io.github.portlamp.search")
}
