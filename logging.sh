#!/usr/bin/env bash
# Shared logging infrastructure for setup.sh and launch.sh.
# Source this file, then call log_init <name> to begin.

# Guard against double-sourcing.
[[ -n "${_LOGGING_SH_LOADED:-}" ]] && return 0
_LOGGING_SH_LOADED=1

# ── State ────────────────────────────────────────────────────────────────
_LOG_FILE=""
_LOG_STEP_NAME=""
_LOG_STEP_NUM=0
_LOG_STEP_START=0
_LOG_STEPS_PASSED=0
_LOG_STEPS_FAILED=0
_LOG_SCRIPT_NAME=""

# ── Colours (disabled when stdout is not a terminal) ─────────────────────
if [[ -t 1 ]]; then
  _C_GREEN=$'\033[32m'
  _C_RED=$'\033[31m'
  _C_YELLOW=$'\033[33m'
  _C_BOLD=$'\033[1m'
  _C_RESET=$'\033[0m'
else
  _C_GREEN="" _C_RED="" _C_YELLOW="" _C_BOLD="" _C_RESET=""
fi

# ── Helpers ──────────────────────────────────────────────────────────────

_log_raw() {
  # Write a timestamped line to the log file only (FD 3).
  # Guard against writes after log_close has shut FD 3.
  { true >&3; } 2>/dev/null || return 0
  local ts
  ts="$(date '+%Y-%m-%d %H:%M:%S')"
  printf '[%s] %s\n' "$ts" "$*" >&3
}

log_info() {
  _log_raw "INFO  $*"
  printf '    %s\n' "$*"
}

log_warn() {
  _log_raw "WARN  $*"
  printf '    %s%s%s\n' "$_C_YELLOW" "$*" "$_C_RESET"
}

log_error() {
  _log_raw "ERROR $*"
  printf '    %s%s%s\n' "$_C_RED" "$*" "$_C_RESET" >&2
}

log_trace() {
  # Log file only — verbose detail.
  _log_raw "TRACE $*"
}

# ── Steps ────────────────────────────────────────────────────────────────

step_start() {
  _LOG_STEP_NAME="$1"
  (( ++_LOG_STEP_NUM ))
  _LOG_STEP_START="$SECONDS"
  _log_raw "──── STEP $_LOG_STEP_NUM: $_LOG_STEP_NAME ────"
  printf '\n%s[%d] %s%s\n' "$_C_BOLD" "$_LOG_STEP_NUM" "$_LOG_STEP_NAME" "$_C_RESET"
}

step_end() {
  local rc="${1:-0}"
  local elapsed=$(( SECONDS - _LOG_STEP_START ))

  if [[ "$rc" -eq 0 ]]; then
    (( ++_LOG_STEPS_PASSED ))
    _log_raw "──── STEP $_LOG_STEP_NUM PASSED (${elapsed}s) ────"
    printf '    %s✓ done (%ds)%s\n' "$_C_GREEN" "$elapsed" "$_C_RESET"
  else
    (( ++_LOG_STEPS_FAILED ))
    _log_raw "──── STEP $_LOG_STEP_NUM FAILED (exit $rc, ${elapsed}s) ────"
    printf '    %s✗ failed (exit %d, %ds)%s\n' "$_C_RED" "$rc" "$elapsed" "$_C_RESET"
  fi
}

# ── run_cmd ──────────────────────────────────────────────────────────────

run_cmd() {
  # Run a command with stdout/stderr captured to the log file only.
  # Returns the command's exit code without triggering ERR trap.
  _log_raw "CMD   $*"
  local rc=0
  "$@" >&3 2>&3 || rc=$?
  _log_raw "CMD   exit code: $rc"
  return "$rc"
}

# ── Traps ────────────────────────────────────────────────────────────────

_on_error() {
  local rc=$? line="${BASH_LINENO[0]}"
  local elapsed=$(( SECONDS - _LOG_STEP_START ))

  # Mark current step as failed if one is in progress.
  if [[ -n "$_LOG_STEP_NAME" ]]; then
    (( ++_LOG_STEPS_FAILED ))
    _log_raw "──── STEP $_LOG_STEP_NUM FAILED (exit $rc, ${elapsed}s) ────"
    printf '    %s✗ failed (exit %d, %ds)%s\n' "$_C_RED" "$rc" "$elapsed" "$_C_RESET"
  fi

  printf '\n%s══════════════════════════════════════════════%s\n' "$_C_RED" "$_C_RESET" >&2
  printf '%s  FAILURE in step: %s%s\n' "$_C_RED" "${_LOG_STEP_NAME:-<unknown>}" "$_C_RESET" >&2
  printf '%s  Exit code: %d | Line: %d%s\n' "$_C_RED" "$rc" "$line" "$_C_RESET" >&2
  printf '%s══════════════════════════════════════════════%s\n' "$_C_RED" "$_C_RESET" >&2
  printf '\n  Log file: %s\n' "$_LOG_FILE" >&2
  printf '  Last 20 lines of log:\n' >&2
  tail -20 "$_LOG_FILE" | sed 's/^/    /' >&2
  printf '\n' >&2
}

_on_exit() {
  local rc=$?
  local total=$(( _LOG_STEPS_PASSED + _LOG_STEPS_FAILED ))

  if [[ "$total" -eq 0 ]]; then
    return "$rc"
  fi

  _log_raw "──── SUMMARY: $_LOG_STEPS_PASSED passed, $_LOG_STEPS_FAILED failed out of $total ────"

  if [[ "$_LOG_STEPS_FAILED" -gt 0 ]]; then
    printf '\n%s%d of %d steps failed.%s\n' "$_C_RED" "$_LOG_STEPS_FAILED" "$total" "$_C_RESET"
  else
    printf '\n%sAll %d steps completed successfully.%s\n' "$_C_GREEN" "$total" "$_C_RESET"
  fi
  printf 'Full log: %s\n' "$_LOG_FILE"
}

# ── Initialisation ───────────────────────────────────────────────────────

log_init() {
  _LOG_SCRIPT_NAME="${1:?log_init requires a name argument}"
  local log_dir
  log_dir="$(cd "$(dirname "${BASH_SOURCE[1]}")" && pwd)/logs"
  mkdir -p "$log_dir"

  _LOG_FILE="$log_dir/${_LOG_SCRIPT_NAME}-$(date '+%Y%m%d-%H%M%S').log"

  # Open FD 3 for log file writing.
  # SDK tools use \r for progress bar animation; convert to \n for the log file.
  exec 3> >(tr '\r' '\n' >> "$_LOG_FILE")

  # Install traps.
  trap '_on_error' ERR
  trap '_on_exit' EXIT

  # Write environment snapshot to log.
  _log_raw "=== ${_LOG_SCRIPT_NAME} started ==="
  _log_raw "Hostname : $(hostname 2>/dev/null || echo unknown)"
  _log_raw "Kernel   : $(uname -srm 2>/dev/null || echo unknown)"
  _log_raw "Java     : $(java -version 2>&1 | head -1 || echo 'not found')"
  _log_raw "Disk free: $(df -h . 2>/dev/null | tail -1 || echo unknown)"
  _log_raw "Memory   : $(free -h 2>/dev/null | grep '^Mem:' || echo unknown)"
  _log_raw "ANDROID_HOME  = ${ANDROID_HOME:-<unset>}"
  _log_raw "ANDROID_AVD_HOME = ${ANDROID_AVD_HOME:-<unset>}"
  _log_raw "JAVA_HOME     = ${JAVA_HOME:-<unset>}"
  _log_raw "PATH          = $PATH"
}

# ── Cleanup helper (for launch.sh before exec) ──────────────────────────

log_close() {
  # Close FD 3 and clear traps so exec doesn't trigger misleading output.
  trap - ERR EXIT
  exec 3>&-
}
