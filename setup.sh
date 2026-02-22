#!/usr/bin/env bash
# One-time setup: downloads SDK command-line tools, installs packages, creates AVD.
# Idempotent — safe to re-run; skips completed steps.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/env.sh"
source "$SCRIPT_DIR/logging.sh"
log_init "setup"

CMDLINE_TOOLS_URL="https://dl.google.com/android/repository/commandlinetools-linux-14742923_latest.zip"
CMDLINE_TOOLS_DIR="$ANDROID_HOME/cmdline-tools/latest"
TMP_DIR="$SCRIPT_DIR/tmp"
AVD_NAME="aosp-test"
DEVICE_PROFILE="pixel_8_pro"
API_LEVEL="34"
SYS_IMAGE="system-images;android-${API_LEVEL};default;x86_64"

# ── Step 1: Preflight checks ────────────────────────────────────────────
step_start "Preflight checks"

ARCH="$(uname -m)"
if [ "$ARCH" != "x86_64" ]; then
  log_error "Unsupported architecture: $ARCH. This project requires x86_64."
  exit 1
fi
log_trace "Architecture: $ARCH"

missing=()
for cmd in curl unzip java; do
  if command -v "$cmd" >/dev/null 2>&1; then
    log_trace "Found $(command -v "$cmd")"
  else
    missing+=("$cmd")
  fi
done
if [ ${#missing[@]} -gt 0 ]; then
  log_error "Missing required commands: ${missing[*]}"
  log_error "Install them with: sudo apt install ${missing[*]/java/openjdk-21-jdk}"
  exit 1
fi

JAVA_VER="$(java -version 2>&1 | head -1)"
log_trace "Java version: $JAVA_VER"
JAVA_MAJOR="$(echo "$JAVA_VER" | sed -n 's/.*"\([0-9]\+\)\..*/\1/p')"
if [ -z "$JAVA_MAJOR" ] || [ "$JAVA_MAJOR" -lt 17 ]; then
  log_error "Java 17 or newer is required. Found: $JAVA_VER"
  log_error "Install with: sudo apt install openjdk-21-jdk"
  exit 1
fi

DISK_AVAIL_MB="$(df -BM --output=avail "$SCRIPT_DIR" | tail -1 | tr -d ' M')"
log_trace "Disk available: ${DISK_AVAIL_MB}MB"
if [ "$DISK_AVAIL_MB" -lt 3072 ]; then
  log_error "Insufficient disk space: ${DISK_AVAIL_MB}MB available, 3GB required."
  exit 1
fi

if [ ! -e /dev/kvm ]; then
  log_error "/dev/kvm not found. KVM is required for x86_64 emulation."
  log_error ""
  log_error "  1. Ensure your CPU supports virtualization (VT-x / AMD-V)"
  log_error "  2. Enable it in BIOS/UEFI if disabled"
  log_error "  3. Load the kernel module:"
  log_error "       sudo modprobe kvm_intel   # Intel"
  log_error "       sudo modprobe kvm_amd     # AMD"
  exit 1
fi

if [ ! -r /dev/kvm ] || [ ! -w /dev/kvm ]; then
  log_error "No read/write access to /dev/kvm."
  log_error ""
  log_error "  Fix with:"
  log_error "    sudo usermod -aG kvm $USER"
  log_error "  Then log out and back in for the group change to take effect."
  exit 1
fi

log_trace "KVM: /dev/kvm readable and writable"
log_info "Preflight passed (x86_64, curl, unzip, java, disk, KVM)."
step_end

# ── Step 2: Download SDK command-line tools ──────────────────────────────
step_start "Download SDK command-line tools"

if [ ! -x "$CMDLINE_TOOLS_DIR/bin/sdkmanager" ]; then
  log_info "Downloading from $CMDLINE_TOOLS_URL"
  mkdir -p "$TMP_DIR"
  run_cmd curl -fSL -o "$TMP_DIR/cmdline-tools.zip" "$CMDLINE_TOOLS_URL"

  log_info "Extracting command-line tools..."
  mkdir -p "$ANDROID_HOME/cmdline-tools"
  run_cmd unzip -q -o "$TMP_DIR/cmdline-tools.zip" -d "$TMP_DIR"
  rm -rf "$CMDLINE_TOOLS_DIR"
  mv "$TMP_DIR/cmdline-tools" "$CMDLINE_TOOLS_DIR"
else
  log_info "Already installed, skipping download."
  log_trace "sdkmanager at $CMDLINE_TOOLS_DIR/bin/sdkmanager"
fi

step_end

# ── Step 3: Accept SDK licenses ──────────────────────────────────────────
step_start "Accept SDK licenses"

log_trace "Running: yes | sdkmanager --licenses"
yes 2>/dev/null | sdkmanager --licenses >&3 2>&3 || true
log_info "Licenses accepted."

step_end

# ── Step 4: Install SDK packages ─────────────────────────────────────────
step_start "Install SDK packages"

log_info "Installing system image: $SYS_IMAGE"
run_cmd sdkmanager --install \
  "platform-tools" \
  "emulator" \
  "platforms;android-${API_LEVEL}" \
  "$SYS_IMAGE"

log_info "SDK packages installed."
step_end

# ── Step 5: Create AVD ───────────────────────────────────────────────────
step_start "Create AVD"

if avdmanager list avd 2>/dev/null | grep -q "Name: $AVD_NAME"; then
  log_info "AVD '$AVD_NAME' already exists, skipping creation."
else
  log_info "Creating AVD '$AVD_NAME' (device: $DEVICE_PROFILE)..."
  mkdir -p "$ANDROID_AVD_HOME"
  echo "no" | avdmanager create avd \
    --name "$AVD_NAME" \
    --package "$SYS_IMAGE" \
    --device "$DEVICE_PROFILE" \
    --path "$ANDROID_AVD_HOME/${AVD_NAME}.avd" \
    --force >&3 2>&3
fi

step_end

# ── Step 6: Customize AVD config ─────────────────────────────────────────
step_start "Customize AVD config"

AVD_CONFIG="$ANDROID_AVD_HOME/${AVD_NAME}.avd/config.ini"
if [ -f "$AVD_CONFIG" ]; then
  set_config() {
    local key="$1" value="$2"
    if grep -q "^${key}\s*=" "$AVD_CONFIG" 2>/dev/null; then
      sed -i "s|^${key}\s*=.*|${key}=${value}|" "$AVD_CONFIG"
    else
      echo "${key}=${value}" >> "$AVD_CONFIG"
    fi
  }

  set_config "hw.ramSize" "4096"
  set_config "hw.gpu.enabled" "yes"
  set_config "hw.gpu.mode" "host"
  set_config "hw.keyboard" "yes"
  set_config "hw.camera.back" "none"
  set_config "hw.camera.front" "none"

  log_info "AVD config updated."
  log_trace "Config file: $AVD_CONFIG"
  log_trace "$(cat "$AVD_CONFIG")"
else
  log_warn "AVD config file not found at $AVD_CONFIG, skipping customization."
fi

step_end

# ── Step 7: Cleanup ──────────────────────────────────────────────────────
step_start "Cleanup"

if [ -d "$TMP_DIR" ]; then
  log_info "Removing temp files..."
  rm -rf "$TMP_DIR"
else
  log_info "No temp files to clean."
fi

step_end

# ── Step 8: Verify installation ──────────────────────────────────────────
step_start "Verify installation"

verify_ok=true
for tool in adb emulator avdmanager sdkmanager; do
  if command -v "$tool" >/dev/null 2>&1; then
    log_trace "$tool: $(command -v "$tool")"
  else
    log_error "$tool not found on PATH."
    log_error "Expected in: $ANDROID_HOME"
    verify_ok=false
  fi
done

if [ "$verify_ok" = false ]; then
  exit 1
fi

log_info "All tools verified: adb, emulator, avdmanager, sdkmanager."
step_end

printf '\nTo start the emulator:\n  source env.sh\n  ./launch.sh\n'
