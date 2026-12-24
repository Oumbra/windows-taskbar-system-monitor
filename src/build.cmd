@echo off
rem Recompile Tuiles.dll (Visual Studio Build Tools, C++ x64). "build.cmd test" genere aussi un apercu.
setlocal
cd /d "%~dp0"
set "VSWHERE=%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe"
if not exist "%VSWHERE%" echo Visual Studio Build Tools introuvable.& exit /b 1
for /f "usebackq delims=" %%i in (`"%VSWHERE%" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath`) do set "VS=%%i"
if not defined VS echo Outils C++ introuvables.& exit /b 1
call "%VS%\VC\Auxiliary\Build\vcvars64.bat" >nul 2>&1
if not exist out mkdir out
cl /nologo /utf-8 /std:c++17 /O2 /EHsc /MT /W3 /LD Tuiles.cpp /Foout\ /Feout\Tuiles.dll user32.lib gdi32.lib gdiplus.lib || exit /b 1
copy /y out\Tuiles.dll ..\app\plugins\ >nul
if not "%1"=="test" exit /b 0
cl /nologo /utf-8 /EHsc /MT /LD fake.cpp /Foout\ /Feout\HardwareMonitor.dll || exit /b 1
cl /nologo /utf-8 /std:c++17 /EHsc /MT test.cpp /Foout\ /Feout\test.exe gdiplus.lib ole32.lib gdi32.lib user32.lib || exit /b 1
cd out && .\test.exe
