-- Boot handoff from the TTFX splash (omarchy-ttfx-bootloader; its uninstaller
-- removes this block). Starts the continuity client, which keeps the splash's
-- last frame on screen until the desktop is ready, with the layer rules it
-- needs. Does nothing once the files are gone.
do
  local handoff_config = "/usr/share/omarchy/default/hypr/plymouth-handoff.lua"
  local handoff = "/usr/share/omarchy/bin/omarchy-plymouth-handoff"
  local config = io.open(handoff_config, "r")
  if config then
    config:close()
    dofile(handoff_config)
    hl.on("hyprland.start", function()
      hl.exec_cmd(handoff)
    end)
  end
end
