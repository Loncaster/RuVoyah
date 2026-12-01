@echo off
setlocal EnableExtensions
chcp 65001 > nul
pushd "%~dp0" > nul

echo =====================================================
echo   УСТАНОВКА РУСИФИКАЦИИ VOYAH FREE (рестайлинг/318)
echo =====================================================
echo.

if not exist "adb.exe" (
    echo Не найден adb.exe. Поместите скрипт в папку с adb!
    pause
    exit /b 1
)

if not exist "overlay-packages.txt" (
    echo Не найден список пакетов overlay-packages.txt!
    pause
    exit /b 1
)
set "HAS_PACKAGES="
for /f "usebackq delims=" %%P in ("overlay-packages.txt") do (
    set "HAS_PACKAGES=1"
    if not exist "overlay apk\%%P.apk" (
        echo Не найден файл "%%P.apk" в папке "overlay apk"!
        pause
        exit /b 1
    )
)

if not defined HAS_PACKAGES (
    echo Список overlays пуст!
    pause
    exit /b 1
)

adb -d wait-for-device
echo Переключение adb в режим root
adb -d root
timeout /t 5 > nul

echo Ожидание устройства
adb -d wait-for-device

echo Отключение verity
adb -d disable-verity
timeout /t 3 > nul

echo Машина сейчас перезагрузится
adb -d reboot
call :wait-for

echo Переключение adb в режим root
adb -d root > nul

echo Ожидание устройства
adb -d wait-for-device

echo Переключение adb в режим root
adb -d root
timeout /t 5 > nul

echo Ожидание устройства...
adb wait-for-device

echo Переключение adb в режим root...
adb root
timeout /t 3 > nul

echo Разрешение записи в system...
adb remount
timeout /t 3 > nul

echo Копирование overlays...
for /f "usebackq delims=" %%P in ("overlay-packages.txt") do (
    adb push "overlay apk\%%P.apk" "/system/product/overlay/%%P.apk"
)
timeout /t 2 > nul

echo Установка прав для overlays...
for /f "usebackq delims=" %%P in ("overlay-packages.txt") do (
    adb shell chown root:root /system/product/overlay/%%P.apk
    adb shell chmod 644 /system/product/overlay/%%P.apk
)

echo Очистка кэша шрифтов...
adb shell rm -rf /data/system/font_cache
adb shell rm -rf /data/fonts_cache
timeout /t 2 > nul

echo Перезагрузка для регистрации overlays...
adb reboot

echo Дождитесь полной загрузки мультимедиа, затем нажмите Enter
pause > nul

echo Ожидание устройства после перезагрузки...
adb wait-for-device

echo Переключение adb в режим root...
adb root
timeout /t 3 > nul
adb wait-for-device

echo Включение overlays...
for /f "usebackq delims=" %%P in ("overlay-packages.txt") do (
    adb shell cmd overlay enable --user 0 %%P
)
timeout /t 2 > nul

echo Принудительное обновление UI ресурсов
adb shell cmd uimode night no
adb shell cmd uimode night yes

echo ==============================================
echo Установка завершена!
echo ==============================================
echo.
pause
exit /b 0

:wait-for
echo Дождитесь, пока устройство перезагрузится.
echo После полной загрузки мультимедиа нажмите Enter для продолжения.
pause > nul
exit /b 0
