#!/usr/bin/env bash
# Source this file to configure your shell for the Android SDK.
# Usage: source env.sh

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

export ANDROID_HOME="$SCRIPT_DIR/android-sdk"
export ANDROID_AVD_HOME="$SCRIPT_DIR/avd"
# Use existing JAVA_HOME if set, otherwise try to detect it.
if [ -z "${JAVA_HOME:-}" ]; then
  if java_bin="$(readlink -f "$(command -v java)" 2>/dev/null)"; then
    export JAVA_HOME="${java_bin%/bin/java}"
  fi
fi

# Wayland workaround: the emulator's bundled Qt lacks a Wayland plugin.
if [ -n "$WAYLAND_DISPLAY" ]; then
  export QT_QPA_PLATFORM=xcb
fi

export PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$PATH"
