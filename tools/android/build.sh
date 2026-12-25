#!/bin/bash
set -eu
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
sdk=${ANDROID_HOME:-"$HOME/Library/Android/sdk"}
for cand in \
  "${JAVA_HOME:-}" \
  "/Applications/Android Studio.app/Contents/jbr/Contents/Home" \
  "/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home" \
  "/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home" \
  "$HOME/.gradle/jdks"/*/*/Contents/Home; do
  if [ -n "$cand" ] && [ -x "$cand/bin/javac" ]; then
    ver=$("$cand/bin/javac" -version 2>&1 | awk '{print $2}' | cut -d. -f1)
    if [ "${ver:-0}" -ge 17 ]; then
      export JAVA_HOME="$cand"
      export PATH="$JAVA_HOME/bin:$PATH"
      break
    fi
  fi
done
unzip -p game/android/build/libs/release/godot-lib.template_release.aar classes.jar > "$work/godot.jar"
javac --release 17 -cp "$sdk/platforms/android-36/android.jar:$work/godot.jar" -d "$work/out" tools/android/DeadDecibel.java
jar cf "$work/classes.jar" -C "$work/out" .
mkdir -p game/addons
jar cf game/addons/DeadDecibel.aar -C "$work" classes.jar -C tools/android AndroidManifest.xml
rm -r "$work"
