<p align="center"><img src="assets/PortLamp.png" width="96" alt="PortLamp"></p>

# PortLamp

[中文说明](README.md) · [macOS download](https://github.com/limingyank-H/PortLamp/releases/download/v0.2.0/PortLamp-macOS-Universal.zip) · [Windows download](https://github.com/limingyank-H/PortLamp/releases/download/v0.2.0/PortLamp-Windows.zip) · [SHA-256](https://github.com/limingyank-H/PortLamp/releases/download/v0.2.0/SHA256SUMS.txt)

A small local utility for finding development servers that are still running after you close the browser. The UI is in Simplified Chinese. Public beta, v0.2.0.

## Install

- **macOS 14+** on Intel or Apple silicon. Extract the ZIP, move PortLamp.app into Applications and open it.
- **Windows 10 / 11** with [.NET Framework 4.8 or a later 4.x release](https://dotnet.microsoft.com/download/dotnet-framework/net48). Extract all files and run PortLamp.exe. No terminal or developer tools are needed to use the app.

The Mac build uses an ad-hoc signature and is not notarized. The Windows build has no publisher signature. Check the source and the checksum before opening. If the file is untrusted or blocked by your organization, leave system protections enabled and review the [build instructions](docs/BUILD.md).

## Use

- Search **开发服务** for a port, name or PID. **其他监听** lists other visible TCP listeners for the current user. Double-click a Windows row or choose **打开** on Mac to open a recognized local web preview.
- Close the main window to leave the counter in the menu bar or notification area. The counter groups sockets by process, ignores the current filter and updates every 15 seconds by default. Click the icon for shortcuts. Right-click and choose **退出 PortLamp** to quit without stopping any servers.
- **复制地址** copies the local URL or socket address. **复制运行列表** copies project labels, ports and elapsed times. Review labels before sharing.
- **停止** on Mac requests termination with SIGTERM. **结束进程** on Windows terminates the selected process directly after confirmation. Save your work first. The app checks ownership, process identity, listening endpoints and established TCP connections. A quiet socket does not guarantee an idle process.
- Only recognized single-port loopback previews are eligible, including common Vite and Python static servers. **只读** means read-only. Use the originating app or terminal for other services.

PortLamp reads local process metadata and examines arguments of selected development runtimes. It does not upload inventories, store full command lines, start a listener or probe each port. Plain HTML files, remote services, other users, UDP, Unix domain sockets and some containers are outside its scope.

[Report an issue](https://github.com/limingyank-H/PortLamp/issues) after redacting private paths and command arguments. [MIT](LICENSE).
