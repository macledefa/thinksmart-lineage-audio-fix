@echo off
setlocal
cd /d "%~dp0"
title ThinkSmart View - LineageOS audio fix (uninstall)

set "ADB=adb"
where adb >nul 2>&1
if not errorlevel 1 goto adb_ok
set "ADB=%ProgramFiles(x86)%\ADB and Fastboot++\adb.exe"
if exist "%ADB%" goto adb_ok
set "ADB=%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe"
if exist "%ADB%" goto adb_ok
echo [ERROR] adb.exe not found.
goto fail
:adb_ok

"%ADB%" wait-for-device
"%ADB%" root >nul 2>&1
timeout /t 3 /nobreak >nul
"%ADB%" wait-for-device
"%ADB%" shell mount -o rw,remount /vendor >nul 2>&1
"%ADB%" shell rm -f /vendor/bin/tasdump /vendor/etc/lenovo_amp_eq.txt /vendor/etc/init/lenovo_amp_eq.rc
"%ADB%" shell sync
echo Files removed. Rebooting: the amplifier will get LineageOS' default programming back.
"%ADB%" reboot
pause
exit /b 0

:fail
pause
exit /b 1
