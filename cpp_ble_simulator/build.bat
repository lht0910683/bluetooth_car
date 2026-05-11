@echo off
setlocal

set "VSDEVCMD=C:\Program Files\Microsoft Visual Studio\18\Community\Common7\Tools\VsDevCmd.bat"
if not exist "%VSDEVCMD%" (
  echo Cannot find VsDevCmd.bat: %VSDEVCMD%
  exit /b 1
)

call "%VSDEVCMD%" -arch=x64
if errorlevel 1 exit /b 1

cl /std:c++20 /EHsc /utf-8 /permissive- /W4 /DUNICODE /D_UNICODE main.cpp /Fe:ble_car_simulator.exe /link windowsapp.lib
exit /b %ERRORLEVEL%
