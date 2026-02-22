#!/usr/bin/env bash
# Start the aosp-test emulator.
# Extra args are passed through: ./launch.sh -no-window, ./launch.sh -wipe-data, etc.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/env.sh"
source "$SCRIPT_DIR/logging.sh"
log_init "launch"

AVD_NAME="aosp-test"

# ── Step 1: Validate environment ─────────────────────────────────────────
step_start "Validate environment"

if ! avdmanager list avd 2>/dev/null | grep -q "Name: $AVD_NAME"; then
  log_error "AVD '$AVD_NAME' not found. Run ./setup.sh first."
  exit 1
fi
log_trace "AVD '$AVD_NAME' found."

if [ ! -x "$ANDROID_HOME/emulator/emulator" ]; then
  log_error "Emulator binary not found at $ANDROID_HOME/emulator/emulator"
  log_error "Run ./setup.sh first."
  exit 1
fi
log_trace "Emulator binary: $ANDROID_HOME/emulator/emulator"

if [ ! -e /dev/kvm ]; then
  log_error "/dev/kvm not found. KVM is required for x86_64 emulation."
  exit 1
fi

if [ ! -r /dev/kvm ] || [ ! -w /dev/kvm ]; then
  log_error "No read/write access to /dev/kvm."
  log_error "Try: sudo usermod -aG kvm \$USER  (then log out and back in)"
  exit 1
fi
log_trace "KVM: /dev/kvm readable and writable"

log_info "All checks passed."
step_end

# ── Launch ───────────────────────────────────────────────────────────────
log_info "Starting emulator '$AVD_NAME'..."
log_info "Log file: $_LOG_FILE"
log_info "Stop with: Ctrl-C or 'adb emu kill' from another terminal"
log_close

# Disable strict error handling for the emulator process.
# Ctrl-C (SIGINT) exits the pipeline with 130; treat that as normal.
set +eo pipefail
trap - ERR EXIT
trap 'exit 0' INT TERM
emulator -avd "$AVD_NAME" -accel on -gpu host -no-snapshot "$@" 2>&1 \
  | tee -a "$_LOG_FILE"
