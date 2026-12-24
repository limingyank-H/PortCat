# PortLamp 构建与验证

公开测试版 v0.2.0。请从仓库根目录运行下列命令。系统对应的界面、进程查询和托盘使用平台原生 API。

## macOS

需要 macOS 14 或更新版本及支持 SwiftUI、Swift 和 `iconutil` 的 Xcode 或 Command Line Tools。

```bash
./macos/build.sh
./macos/test.sh
./macos/test.sh --live-fixtures
./macos/test.sh --menu
```

- 打包脚本分别编译 x86_64、arm64，用 `lipo` 合并后写入图标和许可证，以本地签名生成 `build/PortLamp.app` 和 `build/PortLamp-macOS-Universal.zip`。
- `--live-fixtures` 在空目录中短暂启动只监听 127.0.0.1 的 Python 预览，检查停止、相邻进程和端口复用保护。需要 `/usr/bin/python3`。
- `--menu` 需要图形会话，会临时显示测试图标，用新建的测试进程验证定时器和确认操作。只结束测试自己启动的进程。
- `./macos/test.sh --screenshots` 只加载示例数据，覆盖 `docs/images/` 中的应用预览，避免将本机信息放入公开截图。

## Windows

需要安装 .NET Framework 4.8 或更高的 4.x 版本。打开命令提示符，依次执行以下命令。

```bat
windows\build.cmd
windows\test.cmd
```

构建脚本调用 .NET Framework 目录下的 C# 编译器，输出 `build\PortLamp.exe`。默认测试验证 TCP 数据解析、地址选择、命令识别和停止保护。如果需要做真实进程测试，可把可信的 Python 3 可执行文件的完整路径传给测试脚本。

```bat
windows\test.cmd "C:\Python313\python.exe"
```

此参数为示例。测试会在空目录中启动指定的 Python，等待它绑定本机随机端口，核验 PID 和创建时间后，仅结束它自己的子进程。普通用户运行 PortLamp 无需 Python。

### Windows 手工验收

1. 双击 EXE，检查刷新、筛选、按列排序和「其他监听」。启动两次，核对只有一个托盘图标。
2. 用一个空目录和 `py -m http.server 8760 --bind 127.0.0.1` 启动测试预览，确认服务出现。双击打开页面，再关闭页面。
3. 关闭 PortLamp 窗口，确认通知区域保留数字。左键选择服务，取消一次「结束进程」，确认预览仍在运行。
4. 在没有未保存任务时确认结束该测试预览，检查服务消失。右键退出 PortLamp，确认其他服务不受影响。

## 发布包的验证边界

- Mac 通用包在 Intel Mac 上构建。两个架构的最低系统和签名均已检查。在 Intel Mac 上通过了 35 项核心与真实临时服务检查、19 项菜单栏检查。Apple 芯片版本尚未在对应硬件运行。
- Windows 包在 Mac 上用 Microsoft Roslyn C# 编译器和 [.NET Framework 4.8 参考程序集](https://www.nuget.org/packages/Microsoft.NETFramework.ReferenceAssemblies.net48) 交叉编译为 AnyCPU WinForms EXE。相同的 C# 核心代码在 .NET 上通过了 28 项测试。Windows 的进程查询、实际结束和托盘交互仍需在 Windows 实机验证。
- 两个平台都不使用网络探测来识别页面。检测的是监听状态，无法保证网站响应正常，端口空闲也无法证明没有计算任务。
- 发布包不含 Developer ID 公证或 Windows Authenticode 发布者签名。校验值用于检查下载是否与仓库中的文件一致，不能证明作者身份。

## 核对下载文件

在下载目录打开终端，选择对应命令，把结果与 [SHA256SUMS.txt](../downloads/SHA256SUMS.txt) 中同名文件的值比较。

```bash
shasum -a 256 PortLamp-macOS-Universal.zip
```

```powershell
Get-FileHash .\PortLamp-Windows.zip -Algorithm SHA256
```

如要更新图标，先运行 Mac 构建脚本，再运行 `python3 tools/make-ico.py` 为 Windows 生成多尺寸图标。常规 Windows 构建使用仓库已包含的 ICO。
