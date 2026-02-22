# AOSP Sandbox

A minimal, terminal-based Android emulator environment for testing app
compatibility without Google Play Services

This project automates setting up that environment with no Android Studio required.

## Requirements

- **Linux x86_64** with KVM support
- **Java 17+** (21 recommended), **curl**, **unzip**
- **~3GB disk** for initial setup, growing to ~10GB with AVD use
- **Wayland or X11** display server (Wayland is handled automatically via XWayland)

`setup.sh` checks for all prerequisites (missing commands, KVM availability,
KVM permissions) and exits with specific instructions if anything is missing.

## Quick Start

```bash
git clone <repo-url> && cd aosp-sandbox
./setup.sh       # Downloads SDK, installs packages, creates AVD (~2GB download)
./launch.sh      # Starts the emulator
```

In a second terminal:

```bash
source env.sh
adb wait-for-device && adb devices
```

## Usage

### Launch options

`launch.sh` passes extra arguments directly to the emulator:

```bash
./launch.sh                  # Default launch
./launch.sh -no-window       # Headless (useful for CI or adb-only testing)
./launch.sh -wipe-data       # Factory reset the AVD
./launch.sh -no-boot-anim    # Skip boot animation
```

### Installing APKs

```bash
source env.sh
adb install path/to/app.apk
```

### Verifying no Google services

```bash
source env.sh
adb shell pm list packages | grep -i google
# No output = no Google packages installed
```

### Using adb

```bash
source env.sh
adb devices                          # List connected devices
adb shell                            # Open a shell on the emulator
adb logcat                           # Stream device logs
adb push local-file /sdcard/         # Copy file to device
adb pull /sdcard/remote-file .       # Copy file from device
```

### Checking KVM acceleration

```bash
source env.sh
emulator -accel-check
```
