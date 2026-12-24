#!/usr/bin/env bash
# Manage the Hyprland status bar: switch between ironbar and AGS at runtime.
#
# Subcommands:
#   start               Start the preferred bar (default: ironbar).
#                       Used by the Hyprland autostart entries.
#   toggle              Stop the running bar and start the other one.
#                       Bound to SUPER + SHIFT + B.
#   reload              Reload the running bar: "ironbar reload" for ironbar,
#                       restart for AGS (AGS has no config hot-reload).
#                       Bound to SUPER + R (replaces the old ironbar reload).
#   use <ironbar|ags>   Set the preferred bar for future logins.
#   status              Print the preferred and currently running bar.
#
# The preference is stored in a state file so it survives logins:
#   ${XDG_STATE_HOME:-~/.local/state}/hypr-barctl
#
# Notes:
#   - AGS reads its config from ~/.config/ags (symlink to this repo's
#     config/ags directory). Edit the TSX there, then press SUPER + R to
#     restart the bar with the new config.
#   - ags must be on PATH (provided by the NixOS package or a nix profile).
#   - Bars are detected and stopped via Hyprland's layer list rather than
#     pgrep/pkill: the Nix-wrapped binaries have truncated process names
#     (e.g. ".ironbar-wrappe"), so name matching is unreliable. This means
#     the script needs to run inside a Hyprland session (which it always
#     does: autostart and keybinds inherit the session environment).

set -u

AGS_DIR="$HOME/.config/ags"
STATE_FILE="${XDG_STATE_HOME:-$HOME/.local/state}/hypr-barctl"

# Layer namespaces: ironbar uses "ironbar"; the AGS bar sets namespace="ags-bar"
# in Bar.tsx.
IRONBAR_NS="ironbar"
AGS_NS="ags-bar"

pref() {
  local p=""
  [ -r "$STATE_FILE" ] && p="$(cat "$STATE_FILE" 2>/dev/null)"
  case "$p" in
    ironbar | ags) printf '%s\n' "$p" ;;
    *) printf 'ironbar\n' ;;
  esac
}

set_pref() {
  mkdir -p "$(dirname "$STATE_FILE")"
  printf '%s\n' "$1" >"$STATE_FILE"
}

# Print the pids of all layer surfaces with the given namespace, one per line.
bar_pids() {
  hyprctl layers 2>/dev/null | awk -v ns="namespace: $1" '
    index($0, ns) {
      if (match($0, /pid: [0-9]+/)) print substr($0, RSTART + 5, RLENGTH - 5)
    }'
}

bar_running() { [ -n "$(bar_pids "$1")" ]; }

ironbar_running() { bar_running "$IRONBAR_NS"; }
ags_running() { bar_running "$AGS_NS"; }

# These replace the script process with the bar, so the bar has the same
# lifecycle as a bar started directly by Hyprland (e.g. the old "ironbar").
start_ironbar() {
  exec ironbar
}

start_ags() {
  if ! command -v ags >/dev/null 2>&1; then
    echo "barctl: 'ags' is not on PATH yet — run 'sudo nixos-rebuild switch' to install it." >&2
    return 1
  fi
  exec ags run "$AGS_DIR"
}

stop_ironbar() {
  bar_pids "$IRONBAR_NS" | while IFS= read -r pid; do
    [ -n "$pid" ] && kill "$pid" 2>/dev/null
  done
  sleep 0.2
}

stop_ags() {
  ags quit >/dev/null 2>&1 || true
  bar_pids "$AGS_NS" | while IFS= read -r pid; do
    [ -n "$pid" ] && kill "$pid" 2>/dev/null
  done
  sleep 0.3
  # Fallbacks for lingering processes whose layer surface is already gone.
  pkill -f "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/ags.js" 2>/dev/null || true
  pkill -x ags 2>/dev/null || true
}

start_pref() {
  case "$(pref)" in
    ags) start_ags ;;
    *) start_ironbar ;;
  esac
}

case "${1:-start}" in
  start)
    start_pref
    ;;
  toggle)
    if ironbar_running; then
      if ! command -v ags >/dev/null 2>&1; then
        echo "barctl: cannot switch to AGS — 'ags' is not on PATH yet. Run 'sudo nixos-rebuild switch' to install it." >&2
        exit 1
      fi
      stop_ironbar
      set_pref ags
      start_ags
    elif ags_running; then
      stop_ags
      set_pref ironbar
      start_ironbar
    else
      start_pref
    fi
    ;;
  reload)
    if ironbar_running; then
      exec ironbar reload
    elif ags_running; then
      stop_ags
      start_ags
    else
      echo "barctl: no status bar is running" >&2
      exit 1
    fi
    ;;
  use)
    case "${2:-}" in
      ironbar | ags)
        set_pref "$2"
        echo "barctl: preferred bar set to $2 (takes effect at next login; use 'toggle' to switch now)"
        ;;
      *)
        echo "usage: barctl.sh use <ironbar|ags>" >&2
        exit 2
        ;;
    esac
    ;;
  status)
    echo "preferred: $(pref)"
    ironbar_running && echo "running: ironbar"
    ags_running && echo "running: ags"
    ;;
  *)
    echo "usage: barctl.sh [start|toggle|reload|use <ironbar|ags>|status]" >&2
    exit 2
    ;;
esac