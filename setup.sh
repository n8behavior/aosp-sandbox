#!/usr/bin/env bash
# One-time setup: downloads SDK command-line tools, installs packages, creates AVD.
# Idempotent — safe to re-run; skips completed steps.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/env.sh"

# --- Preflight checks ---
missing=()
for cmd in curl unzip java; do
  command -v "$cmd" >/dev/null 2>&1 || missing+=("$cmd")
done
if [ ${#missing[@]} -gt 0 ]; then
  echo "ERROR: Missing required commands: ${missing[*]}" >&2
  echo "       Install them with: sudo apt install ${missing[*]/java/openjdk-21-jdk}" >&2
  exit 1
fi

if [ ! -e /dev/kvm ]; then
  echo "ERROR: /dev/kvm not found. KVM is required for x86_64 emulation." >&2
  echo "" >&2
  echo "  1. Ensure your CPU supports virtualization (VT-x / AMD-V)" >&2
  echo "  2. Enable it in BIOS/UEFI if disabled" >&2
  echo "  3. Load the kernel module:" >&2
  echo "       sudo modprobe kvm_intel   # Intel" >&2
  echo "       sudo modprobe kvm_amd     # AMD" >&2
  exit 1
fi

if [ ! -r /dev/kvm ] || [ ! -w /dev/kvm ]; then
  echo "ERROR: No read/write access to /dev/kvm." >&2
  echo "" >&2
  echo "  Fix with:" >&2
  echo "    sudo usermod -aG kvm $USER" >&2
  echo "  Then log out and back in for the group change to take effect." >&2
  exit 1
fi

echo "==> Preflight checks passed (curl, unzip, java, KVM)."

CMDLINE_TOOLS_URL="https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip"
CMDLINE_TOOLS_DIR="$ANDROID_HOME/cmdline-tools/latest"
TMP_DIR="$SCRIPT_DIR/tmp"
AVD_NAME="aosp-test"
DEVICE_PROFILE="pixel_8_pro"

# --- Step 1: Download and extract command-line tools ---
if [ ! -x "$CMDLINE_TOOLS_DIR/bin/sdkmanager" ]; then
  echo "==> Downloading Android SDK command-line tools..."
  mkdir -p "$TMP_DIR"
  curl -fSL -o "$TMP_DIR/cmdline-tools.zip" "$CMDLINE_TOOLS_URL"

  echo "==> Extracting command-line tools..."
  mkdir -p "$ANDROID_HOME/cmdline-tools"
  # The zip extracts to a directory called "cmdline-tools"; rename to "latest"
  unzip -q -o "$TMP_DIR/cmdline-tools.zip" -d "$TMP_DIR"
  rm -rf "$CMDLINE_TOOLS_DIR"
  mv "$TMP_DIR/cmdline-tools" "$CMDLINE_TOOLS_DIR"
else
  echo "==> Command-line tools already installed, skipping download."
fi

# --- Step 2: Accept licenses ---
echo "==> Accepting SDK licenses..."
yes 2>/dev/null | sdkmanager --licenses >/dev/null 2>&1 || true

# --- Step 3: Install SDK packages ---
API_LEVEL="34"
SYS_IMAGE="system-images;android-${API_LEVEL};default;x86_64"

echo "==> Installing SDK packages (system image: $SYS_IMAGE)..."
sdkmanager --install \
  "platform-tools" \
  "emulator" \
  "platforms;android-${API_LEVEL}" \
  "$SYS_IMAGE"

# --- Step 4: Create AVD ---
if avdmanager list avd 2>/dev/null | grep -q "Name: $AVD_NAME"; then
  echo "==> AVD '$AVD_NAME' already exists, skipping creation."
else
  echo "==> Creating AVD '$AVD_NAME' (device: $DEVICE_PROFILE)..."
  echo "no" | avdmanager create avd \
    --name "$AVD_NAME" \
    --package "$SYS_IMAGE" \
    --device "$DEVICE_PROFILE" \
    --force
fi

# --- Step 5: Customize AVD config ---
AVD_CONFIG="$ANDROID_AVD_HOME/${AVD_NAME}.avd/config.ini"
if [ -f "$AVD_CONFIG" ]; then
  echo "==> Customizing AVD config..."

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
  set_config "hw.gpu.mode" "auto"
  set_config "hw.keyboard" "yes"
  set_config "hw.camera.back" "none"
  set_config "hw.camera.front" "none"
fi

# --- Cleanup ---
if [ -d "$TMP_DIR" ]; then
  echo "==> Cleaning up temp files..."
  rm -rf "$TMP_DIR"
fi

echo ""
echo "Setup complete. To start the emulator:"
echo "  source env.sh"
echo "  ./launch.sh"
