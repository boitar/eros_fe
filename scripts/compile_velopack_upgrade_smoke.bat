@echo off
setlocal

set "VSWHERE=%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe"
for /f "usebackq tokens=*" %%i in (`"%VSWHERE%" -latest -products * -property installationPath`) do set "VSROOT=%%i"
if not defined VSROOT (
  echo Visual Studio Build Tools were not found.
  exit /b 1
)

call "%VSROOT%\Common7\Tools\VsDevCmd.bat" -arch=amd64 -host_arch=amd64
if errorlevel 1 exit /b %errorlevel%

if not exist build\upgrade-test mkdir build\upgrade-test
cl.exe /nologo /EHsc /std:c++17 /MT ^
  /I windows\third_party\velopack\include ^
  scripts\velopack_upgrade_smoke.cpp ^
  /link /LIBPATH:windows\third_party\velopack\lib ^
  velopack_libc_win_x64_msvc.dll.lib ^
  /OUT:build\upgrade-test\velopack_upgrade_smoke.exe
exit /b %errorlevel%
