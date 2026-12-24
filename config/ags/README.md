# AGS status bar

AGS port of the ironbar bar in `../ironbar`. Runs alongside ironbar; switch
between the two at runtime with `config/hypr/barctl.sh` (bound to
SUPER + SHIFT + B in the Hyprland config).

## Run

    ags run ~/.config/ags          # start (or: barctl.sh toggle)
    barctl.sh reload               # restart after editing the config (SUPER + R)
    barctl.sh status               # which bar is preferred / running

`~/.config/ags` is a symlink to this directory (see ../linked-locations.txt).

## Files

- `app.tsx` — entry point (theme, CSS, main window)
- `Bar.tsx` — the bar and all widgets
- `style.scss` — styling (palette ported from the ironbar style.css)

## Notes

- AGS was removed from nixpkgs in 2026; it is provided by the `ags`/`astal`
  flake inputs in the repo flake.nix (`agsFull` package = CLI + all Astal
  libraries).
- Workspaces: only the focused monitor's workspaces are shown (same as the
  ironbar config's `all_monitors = false`).
- The sysinfo network module uses `enp9s0` (dm01's wired interface); adjust
  `NET_IFACE` in Bar.tsx per host. The ironbar config hardcoded `eno1`, which
  does not exist on this host.
- Known gaps vs ironbar (first pass):
  - Volume scroll bindings aren't wired (use the popup slider / mute button,
    or the existing XF86 keybinds).
  - Notification counter: AstalNotifd can't proxy a standalone swaync (it wants
    to own the notification DBus name), so the count reads 0 — the bell icon
    still shows. Wiring it to swaync needs a swaync-specific poll.
  - Single bar window for now (no per-monitor bars).