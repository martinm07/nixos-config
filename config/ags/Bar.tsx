// AGS port of the ironbar bar (~/.config/system/config/ironbar/config.toml).
//
// Widget layout mirrors the ironbar config:
//   start: power menu (suspend/shutdown/reboot + uptime), workspaces
//   center: MPRIS music (title / artist, play-pause)
//   end: settings menu, sysinfo (cpu/mem/disk/net), volume, clock,
//        battery (hidden when absent), tray, notification counter
//
// Notes vs the ironbar original:
//   - Workspaces filter to the focused monitor (ironbar: all_monitors = false).
//     Focused workspace/monitor are polled because the Astal Hyprland library
//     does not emit property notifications for them.
//   - Volume scroll bindings are not implemented yet (use the slider in the
//     popup, or the existing XF86 keybinds).
//   - Net interface is configurable below; ironbar hardcoded "eno1" which does
//     not exist on dm01 (this host uses enp9s0).

import app from "ags/gtk4/app"
import GLib from "gi://GLib?version=2.0"
import Gtk from "gi://Gtk?version=4.0"
import Pango from "gi://Pango"
import Astal from "gi://Astal?version=4.0"
import AstalBattery from "gi://AstalBattery"
import AstalHyprland from "gi://AstalHyprland"
import AstalMpris from "gi://AstalMpris"
import AstalNotifd from "gi://AstalNotifd"
import AstalTray from "gi://AstalTray"
import AstalWp from "gi://AstalWp"
import { For, createBinding, onCleanup } from "ags"
import { createPoll } from "ags/time"
import { execAsync } from "ags/process"

// Nerd Font glyphs, taken from the ironbar config (codepoints verified against
// its config.toml).
const GLYPH = {
  power: "\u{F011}",
  suspend: "\u{F0377}",
  reboot: "\u{EAD2}",
  settings: "\u{E690}",
  play: "\u{F04B}",
  pause: "\u{F04C}",
  cpu: "\u{F2DB}",
  memory: "\u{F0C9}",
  disk: "\u{F02CA}",
  network: "\u{F04E2}",
  clock: "\u{F43A}",
  notifNone: "\u{F0361}",
  notifDnd: "\u{F116E}",
}

// Wired interface shown by the sysinfo module. Change per host if needed.
const NET_IFACE = "enp9s0"

// Fire-and-forget command runner (logs failures instead of throwing).
const run = (cmd: string | string[]) =>
  execAsync(cmd).catch((error) => console.error(error))

// ---------------------------------------------------------------- power menu

function PowerMenu() {
  const uptime = createPoll("", 30_000, "cat /proc/uptime", (out) => {
    const seconds = Math.floor(Number(out.trim().split(/\s+/)[0]))
    const days = Math.floor(seconds / 86400)
    const hours = Math.floor((seconds % 86400) / 3600)
    const minutes = Math.floor((seconds % 3600) / 60)

    const parts: string[] = []
    if (days > 0) parts.push(`${days} day${days > 1 ? "s" : ""}`)
    if (hours > 0) parts.push(`${hours} hour${hours > 1 ? "s" : ""}`)
    if (minutes > 0 || parts.length === 0)
      parts.push(`${minutes} minute${minutes > 1 ? "s" : ""}`)
    return `Up: ${parts.join(", ")}`
  })

  return (
    <menubutton class="power-menu">
      <label label={GLYPH.power} />
      <popover>
        <box
          orientation={Gtk.Orientation.VERTICAL}
          spacing={8}
          class="power-popup"
        >
          <label label="Power menu" class="popup-header" />

          <button onClicked={() => run("systemctl suspend")}>
            <box spacing={12}>
              <label label={GLYPH.suspend} class="power-btn-icon" />
              <label label="Suspend" />
            </box>
          </button>

          <button
            onClicked={() =>
              run([
                "bash",
                "-c",
                "hyprshutdown -t 'Shutting down...' --post-cmd 'shutdown now' > /tmp/hyprshutdown.log 2>&1",
              ])
            }
          >
            <box spacing={12}>
              <label label={GLYPH.power} class="power-btn-icon" />
              <label label="Power off" />
            </box>
          </button>

          <button
            onClicked={() =>
              run([
                "bash",
                "-c",
                "hyprshutdown -t 'Restarting...' --post-cmd reboot > /tmp/hyprshutdown.log 2>&1",
              ])
            }
          >
            <box spacing={12}>
              <label label={GLYPH.reboot} class="power-btn-icon" />
              <label label="Reboot" />
            </box>
          </button>

          <label label={uptime} class="uptime" />
        </box>
      </popover>
    </menubutton>
  )
}

// --------------------------------------------------------------- workspaces

function Workspaces() {
  const hyprland = AstalHyprland.get_default()
  const workspaces = createBinding(hyprland, "workspaces")

  // focused_workspace / focused_monitor are not notified by the Astal library,
  // so poll them (cheap in-memory reads, no subprocesses).
  const focusedId = createPoll(0, 500, () => hyprland.focused_workspace?.id ?? 0)
  const focusedMonitor = createPoll(
    null,
    500,
    () => hyprland.focused_monitor ?? null,
  )

  return (
    <box class="workspaces">
      <For each={workspaces}>
        {(workspace) => (
          <button
            // ironbar runs with all_monitors = false: only show workspaces of
            // the focused monitor
            visible={focusedMonitor(
              (monitor) => monitor === null || workspace.monitor === monitor,
            )}
            onClicked={() => workspace.focus()}
          >
            <label
              visible={focusedId((id) => id !== workspace.id)}
              label={workspace.name}
            />
            <label
              visible={focusedId((id) => id === workspace.id)}
              label={workspace.name}
              class="ws-focused"
            />
          </button>
        )}
      </For>
    </box>
  )
}

// -------------------------------------------------------------------- music

function Music() {
  const mpris = AstalMpris.get_default()
  const players = createBinding(mpris, "players")

  return (
    <box class="music">
      <For each={players}>
        {(player) => (
          <button onClicked={() => player.play_pause()}>
            <label
              label={createBinding(player, "playbackStatus")(
                (status) =>
                  status === AstalMpris.PlaybackStatus.PLAYING
                    ? GLYPH.play
                    : GLYPH.pause,
              )}
            />
            <label
              class="music-title"
              ellipsize={Pango.EllipsizeMode.END}
              maxWidthChars={32}
              label={createBinding(player, "title")}
            />
            <label
              class="music-sep"
              visible={createBinding(player, "artist")((artist) => !!artist)}
              label="/"
            />
            <label
              class="music-artist"
              ellipsize={Pango.EllipsizeMode.END}
              maxWidthChars={24}
              label={createBinding(player, "artist")}
            />
          </button>
        )}
      </For>
    </box>
  )
}

// ------------------------------------------------------------ settings menu

const SETTINGS_APPS: [string, string][] = [
  ["Network", "nm-connection-editor"],
  ["Bluetooth", "blueman-manager"],
  ["Audio", "pwvucontrol"],
  ["Display", "nwg-displays"],
  ["GTK Theme", "nwg-look"],
  ["System Resources", "kitty --hold btop"],
]

function SettingsMenu() {
  return (
    <menubutton class="settings">
      <label label={GLYPH.settings} />
      <popover>
        <box
          orientation={Gtk.Orientation.VERTICAL}
          spacing={4}
          class="settings-popup"
        >
          <label label="Settings" class="popup-header" />
          {SETTINGS_APPS.map(([name, command]) => (
            <button onClicked={() => run(command)}>
              <label label={name} xalign={0} />
            </button>
          ))}
        </box>
      </popover>
    </menubutton>
  )
}

// ------------------------------------------------------------------ sysinfo

function SysInfo() {
  // CPU usage from /proc/stat deltas (ironbar interval: 1s)
  let prevIdle = 0
  let prevTotal = 0
  const cpu = createPoll(0, 1_000, async (prev) => {
    try {
      const out = await execAsync("head -1 /proc/stat")
      const nums = out.trim().split(/\s+/).slice(1).map(Number)
      const idle = (nums[3] || 0) + (nums[4] || 0)
      const total = nums.slice(0, 8).reduce((sum, n) => sum + (n || 0), 0)

      let value = prev
      if (prevTotal > 0 && total > prevTotal) {
        const busy = total - prevTotal - (idle - prevIdle)
        value = Math.round((100 * busy) / (total - prevTotal))
      }
      prevIdle = idle
      prevTotal = total
      return value
    } catch {
      return prev
    }
  })

  // Memory in use (ironbar interval: 30s)
  const memory = createPoll(
    "",
    30_000,
    ["bash", "-c", "grep -E 'MemTotal|MemAvailable' /proc/meminfo"],
    (out) => {
      const total = Number(out.match(/MemTotal:\s+(\d+)/)?.[1] ?? 0)
      const available = Number(out.match(/MemAvailable:\s+(\d+)/)?.[1] ?? 0)
      return `${((total - available) / 1024 / 1024).toFixed(1)}G`
    },
  )

  // Root disk usage (ironbar interval: 300s)
  const disk = createPoll("", 300_000, "df -P /", (out) => {
    const line = out.trim().split("\n").pop() ?? ""
    const percent = line.split(/\s+/)[4]?.replace("%", "") ?? "?"
    return `${percent}%`
  })

  // Network throughput in Mbps (ironbar interval: 3s)
  let prevRx = 0
  let prevTx = 0
  let prevTime = 0
  const net = createPoll("0.0/0.0", 3_000, async (prev) => {
    try {
      const out = await execAsync(
        `cat /sys/class/net/${NET_IFACE}/statistics/rx_bytes /sys/class/net/${NET_IFACE}/statistics/tx_bytes`,
      )
      const [rx, tx] = out.trim().split(/\s+/).map(Number)
      const now = Date.now()

      let value = prev
      if (prevTime > 0) {
        const seconds = Math.max((now - prevTime) / 1000, 0.1)
        const down = ((rx - prevRx) * 8) / seconds / 1e6
        const up = ((tx - prevTx) * 8) / seconds / 1e6
        value = `${down.toFixed(1)}/${up.toFixed(1)}`
      }
      prevRx = rx
      prevTx = tx
      prevTime = now
      return value
    } catch {
      return prev
    }
  })

  return (
    <box class="sysinfo">
      <box class="sysinfo-item">
        <label label={GLYPH.cpu} />
        <label label={cpu((percent) => `${percent}%`)} />
      </box>
      <box class="sysinfo-item">
        <label label={GLYPH.memory} />
        <label label={memory} />
      </box>
      <box class="sysinfo-item">
        <label label={GLYPH.disk} />
        <label label={disk} />
      </box>
      <box class="sysinfo-item">
        <label label={GLYPH.network} />
        <label label={net} />
      </box>
    </box>
  )
}

// ------------------------------------------------------------------- volume

function Volume() {
  const { defaultSpeaker: speaker } = AstalWp.get_default()!

  const percent = createBinding(speaker, "volume")(
    (volume) => `${Math.round(volume * 100)}%`,
  )

  return (
    <menubutton class="volume">
      <box>
        <image iconName={createBinding(speaker, "volumeIcon")} />
        <label label={percent} />
      </box>
      <popover>
        <box
          orientation={Gtk.Orientation.VERTICAL}
          spacing={6}
          class="volume-popup"
        >
          <slider
            widthRequest={220}
            value={createBinding(speaker, "volume")}
            onChangeValue={({ value }) => speaker.set_volume(value)}
          />
          <button onClicked={() => run("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle")}>
            <label label="Mute / unmute" />
          </button>
        </box>
      </popover>
    </menubutton>
  )
}

// -------------------------------------------------------------------- clock

function Clock() {
  const time = createPoll("", 1_000, () =>
    GLib.DateTime.new_now_local().format(
      `${GLYPH.clock} %H:%M:%S %d/%m/%Y`,
    ) ?? "",
  )

  return (
    <menubutton class="clock">
      <label label={time} />
      <popover>
        <Gtk.Calendar />
      </popover>
    </menubutton>
  )
}

// ------------------------------------------------------------------ battery

function Battery() {
  const battery = AstalBattery.get_default()

  // ironbar hid this module on dm01 via a NIXOS_HOST check; isPresent does the
  // same more robustly (desktop without a battery -> hidden).
  const percent = createBinding(battery, "percentage")(
    (p) => `${Math.floor(p * 100)}%`,
  )

  return (
    <box visible={createBinding(battery, "isPresent")} class="battery">
      <image iconName={createBinding(battery, "iconName")} />
      <label label={percent} />
    </box>
  )
}

// --------------------------------------------------------------------- tray

function Tray() {
  const tray = AstalTray.get_default()
  const items = createBinding(tray, "items")

  const init = (btn: Gtk.MenuButton, item: AstalTray.TrayItem) => {
    btn.menuModel = item.menuModel
    btn.insert_action_group("dbusmenu", item.actionGroup)
    item.connect("notify::action-group", () => {
      btn.insert_action_group("dbusmenu", item.actionGroup)
    })
  }

  return (
    <box class="tray">
      <For each={items}>
        {(item) => (
          <menubutton $={(self) => init(self, item)}>
            <image gicon={createBinding(item, "gicon")} />
          </menubutton>
        )}
      </For>
    </box>
  )
}

// ------------------------------------------------------------- notifications

function Notifications() {
  const notf = AstalNotifd.get_default()

  // Poll the notification count; swaync is the notification daemon on this host.
  const count = createPoll(0, 2_000, () => notf.get_n_items())
  const dnd = createBinding(notf, "dontDisturb")

  return (
    <box class="notifications">
      <label
        label={dnd((isDnd) => (isDnd ? GLYPH.notifDnd : GLYPH.notifNone))}
      />
      <label
        class="notif-count"
        visible={count((n) => n > 0)}
        label={count((n) => `${n}`)}
      />
    </box>
  )
}

// ---------------------------------------------------------------------- bar

export default function Bar() {
  const { BOTTOM, LEFT, RIGHT } = Astal.WindowAnchor
  let win: Astal.Window

  onCleanup(() => win?.destroy())

  return (
    <window
      $={(self) => (win = self)}
      name="Bar"
      application={app}
      visible
      namespace="ags-bar"
      class="bar"
      exclusivity={Astal.Exclusivity.EXCLUSIVE}
      anchor={BOTTOM | LEFT | RIGHT}
    >
      <box class="bar-root" orientation={Gtk.Orientation.HORIZONTAL}>
        <centerbox>
          <box $type="start" class="bar-start">
            <PowerMenu />
            <Workspaces />
          </box>
          <box $type="center" class="bar-center">
            <Music />
          </box>
          <box $type="end" class="bar-end">
            <SettingsMenu />
            <SysInfo />
            <Volume />
            <Clock />
            <Battery />
            <Tray />
            <Notifications />
          </box>
        </centerbox>
      </box>
    </window>
  )
}