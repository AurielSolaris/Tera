#!/usr/bin/env bash
# ============================================================
#  Tera - compile-all.sh
#  Builds every shippable target from a Linux machine:
#    [1/2] Android APKs (release, split per ABI)
#          -> build/app/outputs/flutter-apk/app-<abi>-release.apk
#             (armeabi-v7a, arm64-v8a, x86_64)
#    [2/2] Linux       (release) -> build/linux/x64/release/bundle/tera
#
#  Windows is intentionally omitted: Flutter cannot cross-compile a
#  Windows desktop build from Linux. Build that on Windows with
#  compile-all.bat (its [3/3] step cross-builds Linux via WSL, the
#  mirror image of this script).
#
#  Requirements: a Flutter SDK on PATH, the Android SDK/NDK for the
#  APK step, and ninja, GTK3 dev headers, clang, cmake, and pkg-config
#  for the Linux step.
# ============================================================
set -u

# Run from the script's own directory regardless of where it's invoked.
cd "$(dirname "$(readlink -f "$0")")" || exit 1

failed=""

echo
echo "============ [1/2] Android APKs (release, split per ABI) ============"
if ! flutter build apk --split-per-abi --release; then
    failed="$failed android"
fi

echo
echo "============ [2/2] Linux (release) ============"
if ! flutter build linux --release; then
    failed="$failed linux"
fi

echo
echo "==================== SUMMARY ===================="
if [ -z "$failed" ]; then
    echo "All targets built:"
    echo "  Android : build/app/outputs/flutter-apk/app-<abi>-release.apk"
    echo "  Linux   : build/linux/x64/release/bundle/tera"
    exit 0
else
    echo "FAILED targets:$failed"
    exit 1
fi
