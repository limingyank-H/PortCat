@echo off
setlocal
cd /d "%~dp0.."
set "CSC=%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if not exist "%CSC%" set "CSC=%WINDIR%\Microsoft.NET\Framework\v4.0.30319\csc.exe"
if not exist "%CSC%" (
    echo Missing .NET Framework 4.8 compiler.
    exit /b 1
)
if not exist build mkdir build
"%CSC%" /nologo /noconfig /codepage:65001 /target:winexe /platform:anycpu /optimize+ /win32manifest:windows\PortLamp.manifest /win32icon:assets\PortLamp.ico /out:build\PortLamp.exe /reference:System.dll,System.Core.dll,System.Drawing.dll,System.Windows.Forms.dll,System.Management.dll,System.Xml.dll windows\src\*.cs
if errorlevel 1 exit /b 1
echo Built build\PortLamp.exe
