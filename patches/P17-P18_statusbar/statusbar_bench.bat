@echo off
rem SPDX-License-Identifier: GPL-3.0-or-later
setlocal EnableExtensions
rem ============================================================
rem  RYune - status bar bench: the variants base, a, b and c at WQHD+, FHD+ and HD+
rem  Run it in CMD from the folder that has adb.exe:  statusbar_bench.bat
rem  The phone must be booted with the three test overlays of
rem  `build_statusbar_rro.py bench` in /product/overlay (P18).
rem  It only switches the overlays and the display size on and off and reads data. Nothing is flashed.
rem  Do not touch the phone while it runs (about 4 minutes).
rem  It ends with the display at FHD+ and no test overlay on. If you normally use another size, set it again.
rem ============================================================
set OUT=sbtest
if exist %OUT% rmdir /s /q %OUT%
mkdir %OUT%

echo [1] waiting for the phone...
adb wait-for-device
adb shell input keyevent KEYCODE_WAKEUP
adb shell svc power stayon true

echo [2] checking the test overlays
adb shell "cmd overlay list | grep -i ryune" > %OUT%\overlays_at_start.txt
type %OUT%\overlays_at_start.txt
findstr /c:"org.ryune.sb.a" %OUT%\overlays_at_start.txt >nul
if errorlevel 1 (
  echo The test overlays are not on the phone. Stopping.
  exit /b 1
)

echo [3] testing
for %%V in (base a b c) do (
  call :setvar %%V
  for %%R in (wqhd fhd hd) do call :capture %%V %%R
)

echo [4] putting the phone back
call :setvar base
call :setres fhd
adb shell svc power stayon false
tar -a -c -f sbtest.zip %OUT% >nul 2>&1
echo.
echo DONE. Keep the file sbtest.zip, or all of the folder %OUT%.
goto :eof

:alloff
for %%X in (a b c) do adb shell cmd overlay disable --user 0 org.ryune.sb.%%X >nul 2>&1
exit /b 0

:setvar
echo.
echo === variant %1 ===
call :alloff
if /i not "%1"=="base" adb shell cmd overlay enable --user 0 org.ryune.sb.%1 >> %OUT%\enable_log.txt 2>&1
adb shell "dumpsys overlay | grep -i -A9 org.ryune.sb" > %OUT%\overlay_%1.txt
exit /b 0

:setres
if "%1"=="wqhd" (
  adb shell wm size reset
  adb shell wm density 560
)
if "%1"=="fhd" (
  adb shell wm size 1080x2280
  adb shell wm density reset
)
if "%1"=="hd" (
  adb shell wm size 720x1520
  adb shell wm density 280
)
exit /b 0

:capture
echo   size %2
call :setres %2
timeout /t 4 /nobreak >nul
adb logcat -c
adb shell am force-stop com.android.systemui
timeout /t 10 /nobreak >nul
adb logcat -d -s IndicatorBasicGardener > %OUT%\gard_%1_%2.txt
adb shell "dumpsys window | grep -E 'baseCutout'" > %OUT%\cut_%1_%2.txt
adb exec-out screencap -p > %OUT%\shot_%1_%2.png
exit /b 0
