@echo off
setlocal
cd /d "%~dp0.."
set "CSC=%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if not exist "%CSC%" set "CSC=%WINDIR%\Microsoft.NET\Framework\v4.0.30319\csc.exe"
if not exist build mkdir build
"%CSC%" /nologo /noconfig /codepage:65001 /define:WINDOWS /target:exe /optimize+ /out:build\PortLamp.Tests.exe /reference:System.dll,System.Core.dll,System.Management.dll,System.Xml.dll windows\src\Native.cs windows\src\Services.cs windows\tests\CoreTests.cs
if errorlevel 1 exit /b 1
if "%~1"=="" (
    build\PortLamp.Tests.exe
) else (
    if not exist "%~1" exit /b 2
    build\PortLamp.Tests.exe "%~1"
)
exit /b %ERRORLEVEL%
