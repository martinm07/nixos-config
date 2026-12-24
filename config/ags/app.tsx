// AGS status bar — port of the ironbar config (../ironbar/config.toml).
// Run manually with:  ags run ~/.config/ags
// Hyprland starts it via ../hypr/barctl.sh (see barctl.sh for switching).

import app from "ags/gtk4/app"
import style from "./style.scss"
import Bar from "./Bar"

app.start({
  css: style,
  // Adwaita as the base theme so system theme changes don't affect the bar
  gtkTheme: "Adwaita",
  main() {
    return <Bar />
  },
})