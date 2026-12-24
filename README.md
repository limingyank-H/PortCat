<div align="center">
  <img src="assets/PortLamp.png" width="104" alt="PortLamp 提灯图标">
  <h1>PortLamp · 还亮着</h1>
  <p>网页关了，还有哪些工具开着？</p>
  <p><strong><a href="https://github.com/limingyank-H/PortLamp/releases/download/v0.2.0/PortLamp-macOS-Universal.zip">下载 macOS 版</a></strong>　·　<strong><a href="https://github.com/limingyank-H/PortLamp/releases/download/v0.2.0/PortLamp-Windows.zip">下载 Windows 版</a></strong>　·　<a href="https://github.com/limingyank-H/PortLamp/releases/download/v0.2.0/SHA256SUMS.txt">校验值</a>　·　<a href="README.en.md">English</a></p>
</div>

PortLamp 把电脑上仍在运行的网页预览、开发服务器和本地看板列在一起。你可以按项目名称或端口找到它们、重新打开网页，或在确认测试已经结束后停止受支持的预览进程。**不需要注册，不用接入项目，也不用让 PortLamp 帮你启动服务。**

![PortLamp 在 macOS 上显示五个示例服务，包含名称、地址、已运行时间、内存和操作](docs/images/macos.png)

上图是 macOS 实际界面，使用虚构的项目数据。Windows 版采用原生表格和通知区域菜单，界面为简体中文。

## 下载安装

**v0.2.0 公开测试版**　直接下载下表中的 ZIP 即可。GitHub 的「Code → Download ZIP」包含整个项目源码。

| 系统 | 下载 | 启动方法 |
| --- | --- | --- |
| macOS 14 或更新版本，Intel 与 Apple 芯片 | [PortLamp-macOS-Universal.zip](https://github.com/limingyank-H/PortLamp/releases/download/v0.2.0/PortLamp-macOS-Universal.zip) | 解压，把 `PortLamp.app` 拖进「应用程序」，双击打开 |
| Windows 10 / 11，.NET Framework 4.8 或更新的 4.x 版本 | [PortLamp-Windows.zip](https://github.com/limingyank-H/PortLamp/releases/download/v0.2.0/PortLamp-Windows.zip) | 右键「全部解压」，打开文件夹，双击 `PortLamp.exe` |

如果下载没有开始，请打开 [v0.2.0 发布页](https://github.com/limingyank-H/PortLamp/releases/tag/v0.2.0)，在 **Assets** 下选择对应的 ZIP。Windows 提示缺少运行库时，请从 [微软官网](https://dotnet.microsoft.com/zh-cn/download/dotnet-framework/net48) 下载运行时。使用客户端不需要安装 Node.js、Python 或编译工具。

> **首次打开前**　Mac 包使用本地签名，尚未经过 Apple 公证。Windows 包没有发布者证书。系统可能提示无法验证开发者或阻止运行。请确认文件来源，核对 [SHA-256](https://github.com/limingyank-H/PortLamp/releases/download/v0.2.0/SHA256SUMS.txt)。如果无法确认或设备策略不允许，请勿关闭系统防护，可选择 [从源码构建](docs/BUILD.md)。参阅 [Apple 的应用安全说明](https://support.apple.com/zh-cn/102445) 和 [Microsoft Defender SmartScreen](https://learn.microsoft.com/zh-cn/windows/security/operating-system-security/virus-and-threat-protection/microsoft-defender-smartscreen/)。

## 第一次使用

1. **找到服务。** 打开 PortLamp，默认按进程运行时长排序。试着搜索 `5173` 或 `Vite`。漏掉的项目可以在「其他监听」里按端口查找。
2. **确认是哪一个。** 查看名称、启动入口、端口、PID 和启动时间。点「打开」或「打开网页」在浏览器查看。只需要发链接时点「复制地址」。`127.0.0.1` 和 `[::1]` 只能在运行服务的电脑上访问。
3. **收起窗口。** 关掉主窗口，PortLamp 仍在菜单栏或通知区域工作。数字表示识别到的开发服务进程数，不受搜索和筛选影响。默认每 15 秒更新一次，可手动刷新或暂停。
4. **用完再停。** 确认文件已保存、没有任务在处理，再选择「停止」或「结束进程」。核对名称、端口和 PID 后确认。只想关掉 PortLamp，选择「退出 PortLamp」即可，原来的服务会保留。

### Mac 菜单栏与 Windows 通知区域

<img align="right" width="314" src="docs/images/menu.png" alt="macOS 快捷面板，使用示例数据">

**Mac**　点屏幕右上角的小灯，直接打开网页、复制地址或停止服务。右键可刷新、复制列表和退出。主窗口按 `⌘F` 搜索，`⌘R` 刷新，`⌘W` 收起，`⌘Q` 退出。

**Windows**　在任务栏右侧找数字图标。看不到时点展开箭头。左键展开服务，选择服务查看操作。右键可刷新、复制列表和退出。在主窗口按 `Ctrl+F` 搜索，`F5` 刷新，`Ctrl+Q` 退出。双击一行可打开网页或查看详情。

**复制运行列表**只包含服务名称、端口和运行时长。名称可能含项目名，发给别人前请先检查。

<br clear="right">

## 哪些服务可以停？

| 情况 | 行为 |
| --- | --- |
| 已识别的 Python `-m http.server`、常见 Vite 开发或预览命令、部分 Node 静态预览、PHP `-S` | 仅在当前用户、单端口、仅监听本机且通过二次核验时允许停止 |
| 自定义 Python / Node 脚本、部分 API 服务、命令信息不足的进程 | 尽量显示名称、入口和地址。仅供查看，必要时回原终端或应用停止 |
| 监听所有网卡、多个端口、其他桌面应用或系统组件 | 只读。识别到的开发服务依然计数，其他监听进程单独列出 |
| 仍有已建立的 TCP 连接、进程被重启或端口被复用 | 拒绝本次停止。可先关闭预览页面，等传输结束后刷新 |

**注意**　Mac 会向所选进程发送一次 `SIGTERM`。Windows 确认后会直接结束对应进程，未保存的数据可能丢失。两端都不会自动停止长时间运行的服务，也不会批量结束进程树。看不到活动连接也不能证明服务完全空闲，运行时长同样不能代表空闲时间。

## 常见问题

**为什么网页还开着，列表却是空的？**

PortLamp 检查当前用户在这台电脑上的 TCP 监听。直接打开的 HTML、远程网址、已停止的服务、仅用 UDP 或 Unix 套接字的程序都可能不在列表里。Docker、WSL、开发工具代理和权限受限的进程可能只显示转发程序或无法识别。数字 `0` 表示没有识别到开发服务，`!` 表示扫描出错。

**为什么点击打开会显示 404？**

PortLamp 根据本机监听地址生成根地址。某些应用使用 HTTPS 或自定义路径，可能要改用启动终端里的完整链接。PortLamp 不会为了识别页面而逐个访问端口。

**为什么停止后又出现了？**

父进程或开发工具可能自动重启它。请先检查原来的运行任务，再看列表里的 PID 是否已经改变。

**想试一下又没有现成的项目？**

如果已经安装 Python 3，可以在一个空文件夹中运行下方命令。用 PortLamp 找到端口 `8760`，打开页面，关闭网页后再停止服务。也可以在原终端按 `Ctrl+C`。

```bash
# macOS
python3 -m http.server 8760 --bind 127.0.0.1

# Windows
py -m http.server 8760 --bind 127.0.0.1
```

**怎么更新或卸载？**

先从菜单栏或通知区域退出 PortLamp。更新时替换应用，卸载时移除应用或解压文件夹。PortLamp 不添加开机自启项，不要求管理员权限。

## 隐私与反馈

扫描在本机完成。为识别服务，PortLamp 读取监听端口、进程信息及部分开发运行时的启动参数。它不保存完整命令行、不上传进程清单、不开新监听端口。只有用户选择「打开」时才交给默认浏览器访问页面。

[构建与验证记录](docs/BUILD.md) · [反馈问题](https://github.com/limingyank-H/PortLamp/issues) · [MIT 许可证](LICENSE)

反馈时请附系统版本、启动工具、预期行为和实际表现。请先遮盖项目名、真实目录、账号、密钥和客户信息。
