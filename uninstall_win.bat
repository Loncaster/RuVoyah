@echo off
setlocal EnableExtensions
chcp 65001 > nul
pushd "%~dp0" > nul

if not exist "overlay-packages.txt" (
    echo Не найден список пакетов overlay-packages.txt!
    pause
    exit /b 1
)
set "HAS_PACKAGES="
for /f "usebackq delims=" %%P in ("overlay-packages.txt") do set "HAS_PACKAGES=1"
if not defined HAS_PACKAGES (
    echo Список overlays пуст!
    pause
    exit /b 1
)

echo ====================================================
echo   Удаление русификации VOYAH FREE
echo ====================================================
echo.

if not exist "adb.exe" (
    echo Не найден adb.exe. Убедитесь, что скрипт лежит в одной папке с adb.
    pause
    exit /b 1
)

echo Ожидание устройства...
adb wait-for-device

echo Перезапускаем adb в режим root...
adb root
timeout /t 3 > nul

echo Монтируем системный раздел...
adb remount
timeout /t 3 > nul
adb wait-for-device

echo Деактивация overlays...
for /f "usebackq delims=" %%P in ("overlay-packages.txt") do (
    adb shell cmd overlay disable --user 0 %%P
)
timeout /t 2 > nul

echo Удаление overlays...
for /f "usebackq delims=" %%P in ("overlay-packages.txt") do (
    adb shell rm -f /vendor/overlay/%%P.apk
    adb shell rm -f /system/product/overlay/%%P.apk
)
timeout /t 2 > nul

echo Перезагрузка для восстановления оригинального интерфейса...
adb reboot

echo ==============================================
echo Русификация удалена!
echo ==============================================
echo.
pause
exit /b 0
