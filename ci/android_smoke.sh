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

  # press "Offline" on the main menu (like the user did) and see whether the app survives the scene change
  DIM="$(python3 -c "import struct,sys;d=open('out/${NAME}_70s.png','rb').read(24);print(*struct.unpack('>II',d[16:24]))" 2>/dev/null)"
  W="${DIM% *}"; H="${DIM#* }"
  if [ -n "$W" ] && [ -n "$H" ]; then
    TX=$(( W * 11 / 100 )); TY=$(( H * 34 / 100 ))
    echo "$NAME tapping Offline at ${TX},${TY} (screen ${W}x${H})" | tee -a out/status.txt
    adb shell input tap "$TX" "$TY"
    for T in 3 10 25; do
      sleep $T
      PID="$(adb shell pidof "$PKG" | tr -d '\r')"
      echo "$NAME after-tap +${T}s pid=[${PID}]" | tee -a out/status.txt
      adb exec-out screencap -p > "out/${NAME}_tap_${T}s.png" || true
    done
  fi

  adb logcat -d > "out/${NAME}_logcat_full.txt"
  adb logcat -b crash -d > "out/${NAME}_crash.txt"
  grep -iE "godot|AndroidRuntime|FATAL|signal [0-9]|backtrace|tombstone|lowmemory|lmkd|Out of memory|SCRIPT ERROR|ERROR:|am_crash|am_proc_died|am_kill|$PKG" \
    "out/${NAME}_logcat_full.txt" | grep -vE "AppsFilter|BLOCKED|Program linking|_compile_specialization|_display_error|Method/function failed" | tail -250 > "out/${NAME}_logcat_filtered.txt"
  rm -f "out/${NAME}_logcat_full.txt"
done
ls -la out
exit 0
