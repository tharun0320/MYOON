@echo off
title Launch WearNow App
echo ========================================================
echo   Launching WearNow Pixel 8 Emulator on your Desktop...
echo ========================================================
start "" "%LOCALAPPDATA%\Android\Sdk\emulator\emulator.exe" -avd WearNow_Pixel_8_API_36
echo Waiting for emulator device to attach...
adb wait-for-device
echo Waiting for emulator system to finish booting...
:wait_boot
for /f "tokens=*" %%a in ('adb shell getprop sys.boot_completed 2^>nul') do set BOOT=%%a
if not "%BOOT%"=="1" (
    timeout /t 2 /nobreak >nul
    goto wait_boot
)
echo Installing/Updating WearNow App...
adb install -r "%~dp0build\app\outputs\flutter-apk\app-debug.apk"
echo Launching WearNow Customer App...
adb shell am start -n com.wearnow.wearnow_customer/com.wearnow.wearnow_customer.MainActivity
echo.
echo ========================================================
echo   WearNow App is now open on your Pixel 8 screen!
echo ========================================================
pause
