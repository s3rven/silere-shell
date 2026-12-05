-- A starter Hyprland config with Silere Shell: Hyprland 0.57 or later, which reads only Lua.
-- Copy it to ~/.config/hypr/hyprland.lua when you have no config of your own yet; with one, take the pieces you
-- want from it. The Silere parts are marked "Silere". Hyprland's own options: https://wiki.hypr.land/configuring/

-- Where the installer puts Silere. `silere` on your PATH works too, but a login started by a display manager
-- often has no ~/.local/bin on it, so the binds name the launcher itself
local silere = '"$HOME/.config/silere-shell/scripts/silere"'

local terminal    = "kitty"
local fileManager = "dolphin"
local launcher    = "hyprlauncher"
local mainMod     = "SUPER"

hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })

-- Silere: the bar, notifications, the OSD and the menus. run --startup waits for the Wayland socket at login.
-- The installer knows the blocks between silere-shell markers as its own, and leaves them be
-- silere-shell begin
hl.on("hyprland.start", function()
    hl.exec_cmd("exec " .. silere .. " run --startup")
end)
-- silere-shell end

hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")

hl.config({
    general = {
        gaps_in     = 4,
        gaps_out    = 8,
        border_size = 2,
        layout      = "dwindle",
    },
    decoration = {
        rounding = 10,
        shadow   = { enabled = true, range = 8, render_power = 3 },
        -- Silere asks for blur behind its translucent bar and cards; this is how soft it is
        blur     = { enabled = true, size = 4, passes = 2 },
    },
    animations = { enabled = true },
    dwindle    = { preserve_split = true },
    misc       = { force_default_wallpaper = 0, disable_hyprland_logo = true },
    input = {
        kb_layout    = "us",
        follow_mouse = 1,
        touchpad     = { natural_scroll = false },
    },
})

-- Silere animates its own layers; Hyprland's fade on top of that makes popups and the OSD feel slow
-- silere-shell layers begin
hl.layer_rule({ name = "silere-no-anim", match = { namespace = "^silere-.*$" }, no_anim = true })
-- silere-shell layers end

-- Silere: windows, workspaces and focus moving at the shell's pace. Opt in by removing the two dashes
-- dofile(os.getenv("HOME") .. "/.config/silere-shell/hyprland/silere-motion.lua")

-- Silere doesn't lock when you step away; an idle daemon does. Opt in by removing the two dashes once hypridle is
-- installed, with a ~/.config/hypr/hypridle.conf such as the one in Silere's docs/companions.md
-- hl.on("hyprland.start", function() hl.exec_cmd("hypridle") end)

hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })

-- Apps and windows
hl.bind(mainMod .. " + Q", hl.dsp.exec_cmd(terminal))
hl.bind(mainMod .. " + R", hl.dsp.exec_cmd(launcher))
hl.bind(mainMod .. " + E", hl.dsp.exec_cmd(fileManager))
hl.bind(mainMod .. " + C", hl.dsp.window.close())
hl.bind(mainMod .. " + V", hl.dsp.window.float({ action = "toggle" }))
hl.bind(mainMod .. " + F", hl.dsp.window.fullscreen())
hl.bind(mainMod .. " + J", hl.dsp.layout("togglesplit"))
hl.bind(mainMod .. " + M", hl.dsp.exec_cmd("command -v hyprshutdown >/dev/null 2>&1 && hyprshutdown || hyprctl dispatch 'hl.dsp.exit()'"))

for _, dir in ipairs({ "left", "right", "up", "down" }) do
    hl.bind(mainMod .. " + " .. dir, hl.dsp.focus({ direction = dir }))
end
for i = 1, 10 do
    local key = i % 10
    hl.bind(mainMod .. " + " .. key,         hl.dsp.focus({ workspace = i }))
    hl.bind(mainMod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }))
end
-- the scratchpad; Silere's workspace strip shows it while it holds a window
hl.bind(mainMod .. " + S",         hl.dsp.workspace.toggle_special("magic"))
hl.bind(mainMod .. " + SHIFT + S", hl.dsp.window.move({ workspace = "special:magic" }))
hl.bind(mainMod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mainMod .. " + mouse_up",   hl.dsp.focus({ workspace = "e-1" }))
hl.bind(mainMod .. " + mouse:272",  hl.dsp.window.drag(),   { mouse = true })
hl.bind(mainMod .. " + mouse:273",  hl.dsp.window.resize(), { mouse = true })

-- Silere. Hyprland lists a Lua bind without its command, so Settings › System › Keybinds knows these by their
-- descriptions; keep them as they are. The menu and the tray are global shortcuts: a press starts no process
local function shell(keys, words, description, opts)
    opts = opts or {}
    opts.description = description
    hl.bind(keys, hl.dsp.exec_cmd(silere .. " " .. words), opts)
end
-- silere-shell keybind begin
hl.bind(mainMod .. " + slash",         hl.dsp.global("silere:menu"), { description = "Open or close the Silere menu" })
hl.bind(mainMod .. " + SHIFT + slash", hl.dsp.global("silere:tray"), { description = "Open the first tray app's menu" })
-- silere-shell keybind end
shell(mainMod .. " + A",           "quick",         "Open or close quick actions")
shell(mainMod .. " + ALT + C",     "calendar",      "Open or close the calendar")
shell(mainMod .. " + ALT + N",     "toggle dnd",    "Turn Do Not Disturb on or off")
shell(mainMod .. " + SHIFT + N",   "dismiss",       "Dismiss the newest notification")
shell(mainMod .. " + SHIFT + O",   "ipc notifications invoke", "Open the newest notification")
shell(mainMod .. " + L",           "lock",          "Lock the screen")
-- screenshots need grim and slurp, recording wf-recorder
shell("Print",                     "ipc capture screenshot", "Take a screenshot")
shell(mainMod .. " + Print",       "ipc capture record",     "Record the screen, or stop")

-- Volume through PipeWire: Silere's OSD follows any change, so the keys need no process of Silere's.
-- Brightness through Silere, which moves the panel and monitors over DDC/CI together
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"), { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),      { locked = true, repeating = true })
hl.bind("XF86AudioMute",        hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),     { locked = true })
hl.bind("XF86AudioMicMute",     hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"),   { locked = true })
shell("XF86MonBrightnessUp",   "brightness up",   "Brightness up, every display",   { locked = true, repeating = true })
shell("XF86MonBrightnessDown", "brightness down", "Brightness down, every display", { locked = true, repeating = true })
shell("XF86AudioPlay",  "media play-pause", "Play or pause",  { locked = true })
shell("XF86AudioPause", "media play-pause", "Play or pause",  { locked = true })
shell("XF86AudioNext",  "media next",       "Next track",     { locked = true })
shell("XF86AudioPrev",  "media previous",   "Previous track", { locked = true })

hl.window_rule({ name = "suppress-maximize-events", match = { class = ".*" }, suppress_event = "maximize" })
hl.window_rule({
    name  = "fix-xwayland-drags",
    match = { class = "^$", title = "^$", xwayland = true, float = true, fullscreen = false, pin = false },
    no_focus = true,
})
