@echo off
setlocal EnableDelayedExpansion
rem ============================================================
rem  Tera - compile-all.bat
rem  Builds every shippable target from this Windows machine:
rem    [1/3] Android APKs (release, split per ABI)
rem          -> build\app\outputs\flutter-apk\app-<abi>-release.apk
rem             (armeabi-v7a, arm64-v8a, x86_64)
rem    [2/3] Windows     (release) -> build\windows\x64\runner\Release\tera.exe
rem    [3/3] Linux       (release) -> build\linux-wsl\bundle\tera
rem
rem  Linux is cross-built inside WSL (%WSL_DISTRO%), which needs a
rem  native Flutter SDK at ~/flutter plus ninja-build, gtk3-devel,
rem  clang, cmake, and rsync. The project is rsynced into the WSL
rem  filesystem first so the Windows and Linux .dart_tool/build
rem  dirs never collide; the finished bundle is copied back.
rem ============================================================

set "PROJECT_DIR=%~dp0"
rem Strip the trailing backslash - it would escape the closing quote
rem when the path is passed to wsl.exe.
set "PROJECT_DIR=%PROJECT_DIR:~0,-1%"
set "WSL_DISTRO=FedoraLinux-43"
set "FAILED="

cd /d "%PROJECT_DIR%"

echo.
echo ============ [1/3] Android APKs (release, split per ABI) ============
call flutter build apk --split-per-abi --release
if errorlevel 1 set "FAILED=!FAILED! android"

echo.
echo ============ [2/3] Windows (release) ============
call flutter build windows --release
if errorlevel 1 set "FAILED=!FAILED! windows"

echo.
echo ============ [3/3] Linux (release, via WSL %WSL_DISTRO%) ============
wsl -d %WSL_DISTRO% -e bash -lc "test -x ~/flutter/bin/flutter"
if errorlevel 1 (
    echo Linux Flutter SDK not found at ~/flutter in WSL '%WSL_DISTRO%'.
    echo Install one there ^(tar from flutter.dev^) and re-run. Skipping.
    set "FAILED=!FAILED! linux"
    goto :summary
)
wsl -d %WSL_DISTRO% --cd "%PROJECT_DIR%" -e bash -lc "rsync -a --delete --exclude build --exclude .dart_tool --exclude .git --exclude .idea ./ ~/tera-build/ && cd ~/tera-build && ~/flutter/bin/flutter build linux --release && mkdir -p $OLDPWD/build/linux-wsl && rsync -a --delete build/linux/x64/release/bundle/ $OLDPWD/build/linux-wsl/bundle/"
if errorlevel 1 set "FAILED=!FAILED! linux"

:summary
echo.
echo ==================== SUMMARY ====================
if "!FAILED!"=="" (
    echo All targets built:
    echo   Android : build\app\outputs\flutter-apk\app-^<abi^>-release.apk
    echo   Windows : build\windows\x64\runner\Release\tera.exe
    echo   Linux   : build\linux-wsl\bundle\tera
    exit /b 0
) else (
    echo FAILED targets:!FAILED!
    exit /b 1
)
