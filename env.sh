#!/usr/bin/env bash
# Source this file to configure your shell for the Android SDK.
# Usage: source env.sh

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

export ANDROID_HOME="$SCRIPT_DIR/android-sdk"
export ANDROID_AVD_HOME="$SCRIPT_DIR/avd"
export JAVA_HOME="/usr/lib/jvm/java-21-openjdk-amd64"

# Wayland workaround: the emulator's bundled Qt lacks a Wayland plugin.
if [ -n "$WAYLAND_DISPLAY" ]; then
  export QT_QPA_PLATFORM=xcb
fi

export PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$PATH"
