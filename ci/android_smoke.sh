#!/usr/bin/env bash
# Runs inside the Android emulator: install each APK, launch it, record what happens.
PKG="com.minmax.OblinParty"
mkdir -p out
echo "== device =="; adb shell getprop ro.build.version.release; adb shell getprop ro.product.cpu.abi
# hide the "Viewing full screen" first-run hint that covers the game
adb shell settings put secure immersive_mode_confirmations confirmed

for APK in apk/*.apk; do
  NAME="$(basename "$APK" .apk)"
  echo "================ $NAME ================" | tee -a out/status.txt
  adb uninstall "$PKG" >/dev/null 2>&1
  adb install -r "$APK" 2>&1 | tee -a out/install.txt
  adb logcat -c
  adb logcat -b crash -c
  adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 2>&1 | tee -a out/launch.txt

  for T in 6 30 70; do
    sleep $(( T == 6 ? 6 : (T == 30 ? 24 : 40) ))
    PID="$(adb shell pidof "$PKG" | tr -d '\r')"
    echo "$NAME t=${T}s pid=[${PID}]" | tee -a out/status.txt
    adb exec-out screencap -p > "out/${NAME}_${T}s.png" || true
  done

  adb logcat -d > "out/${NAME}_logcat_full.txt"
  adb logcat -b crash -d > "out/${NAME}_crash.txt"
  grep -iE "godot|AndroidRuntime|FATAL|signal [0-9]|backtrace|tombstone|lowmemory|lmkd|Out of memory|SCRIPT ERROR|ERROR:|am_crash|am_proc_died|am_kill|$PKG" \
    "out/${NAME}_logcat_full.txt" | grep -vE "AppsFilter|BLOCKED|Program linking|_compile_specialization|_display_error|Method/function failed" | tail -250 > "out/${NAME}_logcat_filtered.txt"
  rm -f "out/${NAME}_logcat_full.txt"
done
ls -la out
exit 0
