@echo off
setlocal EnableDelayedExpansion
cd /d "%~dp0"
title ThinkSmart View - LineageOS audio fix (install)

echo ============================================================
echo  Lenovo ThinkSmart View - LineageOS 15.1 speaker fix
echo  Restores Lenovo's TAS5782M DSP calibration (bass / EQ)
echo ============================================================
echo.

rem ---- locate adb -------------------------------------------------------
set "ADB=adb"
where adb >nul 2>&1
if not errorlevel 1 goto adb_ok
set "ADB=%ProgramFiles(x86)%\ADB and Fastboot++\adb.exe"
if exist "%ADB%" goto adb_ok
set "ADB=%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe"
if exist "%ADB%" goto adb_ok
echo [ERROR] adb.exe not found. Install Android platform-tools and add adb to PATH.
goto fail
:adb_ok

echo Connect the tablet by USB (USB debugging ON, Root access = "ADB only").
"%ADB%" wait-for-device

rem ---- check ROM --------------------------------------------------------
"%ADB%" shell getprop ro.build.display.id | find /i "lineage_starfire" >nul
if not errorlevel 1 goto rom_ok
echo [WARNING] This does not look like LineageOS 15.1 "starfire" for the ThinkSmart View.
choice /m "Continue anyway"
if errorlevel 2 goto fail
:rom_ok

rem ---- root -------------------------------------------------------------
"%ADB%" root >nul 2>&1
timeout /t 3 /nobreak >nul
"%ADB%" wait-for-device
"%ADB%" shell id | find "uid=0(root)" >nul
if not errorlevel 1 goto root_ok
echo [ERROR] adb is not running as root.
echo         On the tablet: Settings ^> System ^> Developer options ^> Root access ^> "ADB only".
goto fail
:root_ok

rem ---- make /vendor writable ---------------------------------------------
set VERITY_DONE=0
:remount
"%ADB%" shell mount -o rw,remount /vendor >nul 2>&1
"%ADB%" shell "touch /vendor/.rwtest && rm /vendor/.rwtest && echo RW_OK" | find "RW_OK" >nul
if not errorlevel 1 goto rw_ok
if "%VERITY_DONE%"=="1" (
  echo [ERROR] /vendor is still read-only after disabling verity.
  goto fail
)
echo /vendor is read-only: disabling dm-verity once and rebooting...
"%ADB%" disable-verity
"%ADB%" reboot
set VERITY_DONE=1
timeout /t 10 /nobreak >nul
"%ADB%" wait-for-device
:waitboot
"%ADB%" shell getprop sys.boot_completed | find "1" >nul
if errorlevel 1 (
  timeout /t 3 /nobreak >nul
  goto waitboot
)
"%ADB%" root >nul 2>&1
timeout /t 3 /nobreak >nul
"%ADB%" wait-for-device
goto remount
:rw_ok

rem ---- install files -----------------------------------------------------
echo Installing files to /vendor ...
"%ADB%" push "bin\tasdump" /vendor/bin/tasdump || goto fail
"%ADB%" push "patch\lenovo_amp_eq.txt" /vendor/etc/lenovo_amp_eq.txt || goto fail
"%ADB%" push "patch\lenovo_amp_eq.rc" /vendor/etc/init/lenovo_amp_eq.rc || goto fail
"%ADB%" shell chmod 755 /vendor/bin/tasdump
"%ADB%" shell chmod 644 /vendor/etc/lenovo_amp_eq.txt /vendor/etc/init/lenovo_amp_eq.rc
"%ADB%" shell restorecon /vendor/bin/tasdump /vendor/etc/lenovo_amp_eq.txt /vendor/etc/init/lenovo_amp_eq.rc
"%ADB%" shell sync
echo.
"%ADB%" shell ls -l /vendor/bin/tasdump /vendor/etc/lenovo_amp_eq.txt /vendor/etc/init/lenovo_amp_eq.rc
echo.

rem ---- apply right away ----------------------------------------------------
echo Applying the calibration now (pause any playback, keep volume low)...
"%ADB%" shell /vendor/bin/tasdump apply /vendor/etc/lenovo_amp_eq.txt 2>&1 | find "4200 registers written"
if errorlevel 1 (
  echo [ERROR] The calibration could not be written to the amplifier.
  goto fail
)

echo.
echo [OK] Done. The fix is active now and will be re-applied at every boot.
echo      To remove it, run uninstall.bat.
echo.
pause
exit /b 0

:fail
echo.
echo Installation aborted.
pause
exit /b 1
