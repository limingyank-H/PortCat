import SwiftUI
import AppKit

private struct ShortcutButton: View {
    let symbol: String
    let title: String
    var tint: Color = .primary
    let run: () -> Void
    @State private var hover = false
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        Button(action:run) {
            Image(systemName:symbol).font(.system(size:13.5,weight:.medium))
                .foregroundStyle(enabled ? (hover ? tint : tint.opacity(0.78)) : .secondary)
                .frame(width:27,height:27).contentShape(Rectangle())
                .background(hover && enabled ? tint.opacity(0.10) : .clear, in: RoundedRectangle(cornerRadius:7))
        }.buttonStyle(.plain).onHover { hover = $0 }.help(title).accessibilityLabel(title)
    }
}

// A menu can be opened while the foreground application remains active.
// Use a clearly colored track even in that inactive-window appearance.
private struct QuickSwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing:7) {
                configuration.label
                Capsule().fill(configuration.isOn ? Color(red:0.02,green:0.56,blue:0.49) : Color.secondary.opacity(0.33))
                    .frame(width:31,height:17)
                    .overlay(alignment:configuration.isOn ? .trailing : .leading) {
                        Circle().fill(.white).frame(width:13,height:13)
                            .shadow(color:.black.opacity(0.14),radius:1,y:0.5).padding(.horizontal,2)
                    }
            }.contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityValue(configuration.isOn ? "已开启" : "已暂停")
    }
}

private struct ShortcutRow: View {
    @ObservedObject var state: ServiceStore
    let item: Service
    let open: (Service) -> Void
    @State private var hover = false
    var body: some View {
        HStack(spacing:10) {
            ServiceIcon(service:item,side:32)
            VStack(alignment:.leading,spacing:4) {
                Text(item.name).font(.system(size:13.5,weight:.semibold)).lineLimit(1).truncationMode(.middle)
                HStack(spacing:6) {
                    Text("端口 " + item.process.portText).font(.system(size:11.5)).monospacedDigit()
                        .lineLimit(1).truncationMode(.tail).foregroundStyle(.secondary)
                    Text("·").foregroundStyle(.tertiary)
                    Text(item.duration(state.now)).font(.system(size:11.5))
                        .foregroundStyle(state.isLong(item) ? Color.orange : .secondary).lineLimit(1)
                        .fixedSize(horizontal:true,vertical:false)
                }
            }.frame(maxWidth:.infinity,alignment:.leading)
                .help(item.identity.directory.isEmpty ? item.name : item.identity.directory)
            HStack(spacing:2) {
                if item.webURL != nil {
                    ShortcutButton(symbol:"arrow.up.right.square",title:"打开" + item.name,tint:.blue) { open(item) }
                        .disabled(state.stopping == item.id || state.scanError != nil)
                }
                ShortcutButton(symbol:"doc.on.doc",title:"复制访问地址") {
                    state.copy(item.webURL?.absoluteString ?? item.process.addresses.joined(separator:"\n"),what:"地址")
                }
                if state.stopping == item.id {
                    ProgressView().controlSize(.small).frame(width:27,height:27)
                } else if item.canStop {
                    ShortcutButton(symbol:"stop.circle",title:"停止" + item.name + "…",tint:.red) { state.beginQuickStop(item) }
                        .disabled(!state.canRequestStop(item))
                } else {
                    Image(systemName:"lock").font(.system(size:12)).foregroundStyle(.secondary)
                        .frame(width:27,height:27).help("此进程仅供查看")
                }
            }
        }.padding(.horizontal,10).frame(height:55)
            .background(hover ? Color.primary.opacity(0.04) : .clear,in:RoundedRectangle(cornerRadius:10))
            .onHover { hover = $0 }
    }
}

struct QuickPanel: View {
    static let width:CGFloat = 366
    @ObservedObject var state: ServiceStore
    let showWindow: () -> Void
    let browse: (Service) -> Void
    let quit: () -> Void
    private var stamp: String {
        if state.scanError != nil { return "扫描失败，显示上次结果" }
        if state.stopping != nil { return "正在检查服务和任务状态…" }
        if let msg = state.banner { return msg }
        guard let last = state.lastUpdate else { return "正在读取本机服务…" }
        let time = clockFormatter.string(from:last)
        if !state.automatic { return "已暂停自动刷新 · " + time }
        return time + " 更新" + (state.longCount > 0 ? " · \(state.longCount) 个超过 8 小时" : "")
    }
    private var heading: some View {
        HStack(spacing:10) {
            BrandIcon(side:46).frame(width:37,height:37)
            VStack(alignment:.leading,spacing:3) {
                HStack(spacing:6) {
                    Text("PortLamp").font(.system(size:15,weight:.bold))
                    if state.lastUpdate != nil && state.scanError == nil {
                        Text("\(state.productCount)").monospacedDigit().font(.system(size:12,weight:.semibold))
                            .foregroundStyle(accent)
                            .padding(.horizontal,6).frame(minWidth:21,minHeight:18)
                            .background(accent.opacity(0.12),in:Capsule())
                    }
                }
                Text(stamp).font(.system(size:11.5)).monospacedDigit()
                    .lineLimit(1).foregroundStyle(state.scanError == nil ? (state.banner == nil ? Color.secondary : accent) : .orange)
            }
            Spacer(minLength:0)
            HStack(spacing:3) {
                ShortcutButton(symbol:"list.clipboard",title:"复制运行列表（名称、端口和时长）") {
                    state.copy(state.menuSummary,what:"运行列表")
                }.disabled(state.productCount == 0 || state.scanError != nil)
                if state.scanning { ProgressView().controlSize(.small).frame(width:27,height:27) }
                else {
                    ShortcutButton(symbol:"arrow.clockwise",title:"立即刷新") { state.refresh() }
                        .disabled(state.stopping != nil || state.confirming)
                }
            }
        }.padding(.horizontal,16).padding(.vertical,14)
    }
    private var empty: some View {
        VStack(spacing:9) {
            if state.scanError != nil {
                Image(systemName:"exclamationmark.triangle").foregroundStyle(.orange).font(.title2)
                Text("暂时无法读取服务，请重新刷新。")
            } else if state.lastUpdate == nil {
                ProgressView().controlSize(.small)
            } else {
                Image(systemName:"checkmark.circle").foregroundStyle(accent).font(.system(size:24))
                Text("当前没有运行中的测试服务")
            }
        }.font(.system(size:13)).foregroundStyle(.secondary).frame(maxWidth:.infinity,minHeight:103)
    }
    private func serviceList(_ items: [Service]) -> some View {
        VStack(spacing:0) {
            ForEach(items) { item in
                ShortcutRow(state:state,item:item,open:browse)
            }
        }.padding(.horizontal,6).padding(.vertical,5)
    }
    private func confirm(_ item: Service) -> some View {
        VStack(alignment:.leading,spacing:13) {
            HStack(spacing:11) {
                ServiceIcon(service:item,side:36)
                VStack(alignment:.leading,spacing:4) {
                    Text("停止「\(item.name)」？").font(.system(size:15,weight:.semibold))
                        .lineLimit(2).truncationMode(.middle)
                    Text("端口 \(item.process.portText)  ·  PID \(String(item.process.pid))  ·  \(item.duration(state.now))")
                        .font(.system(size:11.5)).foregroundStyle(.secondary)
                }
                Spacer(minLength:0)
            }
            Text(state.stopImpact(item)).font(.system(size:13)).lineSpacing(3)
                .fixedSize(horizontal:false,vertical:true).foregroundStyle(.secondary)
            HStack(spacing:10) {
                Spacer()
                Button("取消") { state.cancelQuickStop() }.keyboardShortcut(.cancelAction)
                Button(role:.destructive) { state.acceptQuickStop(item) } label: {
                    Text("停止服务").font(.system(size:13,weight:.medium)).foregroundStyle(.white)
                        .frame(width:85,height:28).background(Color(red:0.81,green:0.17,blue:0.17),in:Capsule())
                }.buttonStyle(.plain).accessibilityLabel("确认停止" + item.name)
            }.controlSize(.large)
        }.padding(18)
    }
    var body: some View {
        VStack(spacing:0) {
            if let target = state.quickTarget {
                confirm(target)
            } else {
                heading
                Divider()
                if let warning = state.quickError {
                    HStack(alignment:.top,spacing:8) {
                        Image(systemName:"exclamationmark.triangle.fill").foregroundStyle(.orange)
                        Text(warning).font(.system(size:12)).fixedSize(horizontal:false,vertical:true)
                        Spacer(minLength:0)
                        Button { state.quickError = nil } label: { Image(systemName:"xmark") }
                            .buttonStyle(.plain).help("知道了")
                    }.padding(12).background(Color.orange.opacity(0.075))
                }
                let items = state.menuServices
                if items.isEmpty { empty }
                else if items.count > 6 {
                    ScrollView(.vertical) { serviceList(items) }.frame(height:340)
                } else { serviceList(items) }
                Divider()
                HStack(spacing:12) {
                    Button(action:showWindow) {
                        Label("打开主窗口",systemImage:"macwindow").font(.system(size:12.5,weight:.medium))
                    }.buttonStyle(.plain).help("显示完整服务列表")
                    Spacer(minLength:0)
                    Toggle("每 15 秒刷新",isOn:$state.automatic)
                        .toggleStyle(QuickSwitch()).font(.system(size:11.5)).foregroundStyle(.secondary)
                    Divider().frame(height:15)
                    ShortcutButton(symbol:"power",title:"退出 PortLamp，保留运行中的服务",run:quit)
                }.padding(.leading,16).padding(.trailing,11).frame(height:44)
            }
        }.frame(width:Self.width).fixedSize(horizontal:true,vertical:true)
            .background(Color(nsColor:.windowBackgroundColor))
    }
}
