#!/usr/bin/env bash
# Start the aosp-test emulator.
# Extra args are passed through: ./launch.sh -no-window, ./launch.sh -wipe-data, etc.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/env.sh"

AVD_NAME="aosp-test"

# --- Validate ---
if ! avdmanager list avd 2>/dev/null | grep -q "Name: $AVD_NAME"; then
  echo "ERROR: AVD '$AVD_NAME' not found. Run ./setup.sh first." >&2
  exit 1
fi

if [ ! -x "$ANDROID_HOME/emulator/emulator" ]; then
  echo "ERROR: Emulator binary not found at $ANDROID_HOME/emulator/emulator" >&2
  echo "       Run ./setup.sh first." >&2
  exit 1
fi

if [ ! -e /dev/kvm ]; then
  echo "ERROR: /dev/kvm not found. KVM is required for x86_64 emulation." >&2
  exit 1
fi

if [ ! -r /dev/kvm ] || [ ! -w /dev/kvm ]; then
  echo "ERROR: No read/write access to /dev/kvm." >&2
  echo "       Try: sudo usermod -aG kvm \$USER  (then log out and back in)" >&2
  exit 1
fi

# --- Launch ---
echo "Starting emulator '$AVD_NAME'..."
exec emulator -avd "$AVD_NAME" -accel on -gpu auto -no-snapshot "$@"
