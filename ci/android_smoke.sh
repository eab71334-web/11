#!/usr/bin/env bash
# Runs inside the Android emulator: install the debug APK, launch it, record what happens.
PKG="com.minmax.OblinParty"
APK="$(ls apk/*.apk | head -1)"
mkdir -p out

echo "== device =="; adb shell getprop ro.build.version.release; adb shell getprop ro.product.cpu.abi
echo "== install $APK =="; adb install -r "$APK" 2>&1 | tee out/install.txt
adb logcat -c
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 2>&1 | tee out/launch.txt

for t in 8 20 40 60; do
  sleep $(( t == 8 ? 8 : (t == 20 ? 12 : 20) ))
  PID="$(adb shell pidof "$PKG" | tr -d '\r')"
  echo "t=${t}s pid=[${PID}]" | tee -a out/status.txt
  adb exec-out screencap -p > "out/shot_${t}s.png" || true
  if [ -n "$PID" ]; then
    adb shell dumpsys meminfo "$PKG" 2>&1 | head -25 >> out/meminfo.txt
  fi
done

adb logcat -d > out/logcat_full.txt
grep -iE "godot|AndroidRuntime|FATAL|signal [0-9]|backtrace|tombstone|lowmemory|lmkd|Out of memory|SCRIPT ERROR|ERROR:|am_crash|am_proc_died|am_kill|$PKG" out/logcat_full.txt | tail -400 > out/logcat_filtered.txt
wc -l out/logcat_full.txt out/logcat_filtered.txt
exit 0
