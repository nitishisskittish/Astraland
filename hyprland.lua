------------------
---- MONITORS ----
------------------

require("monitors")

---------------------
---- MY PROGRAMS ----
---------------------

local terminal    = "kitty"
local fileManager = "thunar"
local menu        = "qs -c /home/skittish/.config/hypr/quickshell ipc call launcher toggle"

-------------------
---- AUTOSTART ----
-------------------

hl.on("hyprland.start", function()
        hl.exec_cmd("awww-daemon")
    hl.exec_cmd("systemctl --user start hyprpolkitagent")
    hl.exec_cmd(
        "dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE DISPLAY DBUS_SESSION_BUS_ADDRESS && " ..
        "systemctl --user import-environment WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE DISPLAY DBUS_SESSION_BUS_ADDRESS && " ..
        "systemctl --user restart quickshell"
    )
end)

-------------------------------
---- ENVIRONMENT VARIABLES ----
-------------------------------

hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "wayland")
hl.env("XDG_DATA_DIRS", "/var/lib/flatpak/exports/share:" .. (os.getenv("XDG_DATA_DIRS") or "/usr/local/share:/usr/share") .. ":~/.local/share/flatpak/exports/share")

-----------------------
----- The rest of it -----
-----------------------

local colors = dofile(os.getenv("HOME") .. "/.config/hypr/colors/colors.lua")
hl.config({

    xwayland = { force_zero_scaling = true },

    general = {
        gaps_in  = 4,
        gaps_out = 6,

        border_size = 2,

        col = {
            active_border   = { colors = {colors.highlight1, colors.highlight2}, angle = 45 },
            inactive_border = "#2a2538",
        },

        -- Set to true to enable resizing windows by clicking and dragging on borders and gaps
        resize_on_border = true,

        -- Please see https://wiki.hypr.land/Configuring/Advanced-and-Cool/Tearing/ before you turn this on
        allow_tearing = false,

        layout = "dwindle",
    },

    decoration = {
        rounding       = 8,
        rounding_power = 4,

        -- Change transparency of focused and unfocused windows
        active_opacity   = 1,
        inactive_opacity = 1,

        shadow = {
            enabled      = true,
            range        = 4,
            render_power = 3,
            color        = 0xee1a1a1a,
        },

        blur = {
            enabled   = true,
            size      = 3,
            passes    = 1,
            vibrancy  = 0.1696,
        },
    },

    animations = {
        enabled = true,
    },

})

-- Default curves and animations, see https://wiki.hypr.land/Configuring/Advanced-and-Cool/Animations/
hl.curve("easeOutQuint",   { type = "bezier", points = { {0.23, 1},    {0.32, 1}    } })
hl.curve("easeInOutCubic", { type = "bezier", points = { {0.65, 0.05}, {0.36, 1}    } })
hl.curve("linear",         { type = "bezier", points = { {0, 0},       {1, 1}       } })
hl.curve("almostLinear",   { type = "bezier", points = { {0.5, 0.5},   {0.75, 1}    } })
hl.curve("quick",          { type = "bezier", points = { {0.15, 0},    {0.1, 1}     } })
-- Extra curves
hl.curve("easeInCubic",    { type = "bezier", points = { {0.32, 0},    {0.67, 0}    } }) -- clean exits
hl.curve("easeOutExpo",    { type = "bezier", points = { {0.16, 1},    {0.3, 1}     } }) -- fast start, long soft landing

-- Default springs
hl.curve("easy",   { type = "spring", mass = 0.6, stiffness = 200, dampening = 15 })
-- Extra springs
hl.curve("snappy", { type = "spring", mass = 0.6, stiffness = 320, dampening = 22 }) -- quick, barely overshoots
hl.curve("pop", { type = "spring", mass = 0.8, stiffness = 420, dampening = 28 })

hl.animation({ leaf = "global",        enabled = true,  speed = 3,    bezier = "default" })
hl.animation({ leaf = "border",        enabled = true,  speed = 4,    bezier = "easeOutQuint" })
hl.animation({ leaf = "borderangle",   enabled = true,  speed = 60,   bezier = "linear",       style = "once" }) -- change to "loop" for a constantly rotating gradient border (costs a bit more battery)
hl.animation({ leaf = "windows",       enabled = true,  speed = 3,    spring = "snappy" })      -- move/resize
hl.animation({ leaf = "windowsIn",     enabled = true,  speed = 3,    spring = "pop",          style = "popin 80%" })
hl.animation({ leaf = "windowsOut",    enabled = true,  speed = 2,    bezier = "easeInCubic",  style = "popin 80%" })
hl.animation({ leaf = "fadeIn",        enabled = true,  speed = 2,    bezier = "almostLinear" })
hl.animation({ leaf = "fadeOut",       enabled = true,  speed = 1.6,  bezier = "almostLinear" })
hl.animation({ leaf = "fade",          enabled = true,  speed = 2,    bezier = "quick" })
hl.animation({ leaf = "fadeSwitch",    enabled = true,  speed = 2,    bezier = "almostLinear" }) -- focus change opacity
hl.animation({ leaf = "fadeShadow",    enabled = true,  speed = 2,    bezier = "quick" })
hl.animation({ leaf = "fadeDim",       enabled = true,  speed = 2,    bezier = "quick" })
hl.animation({ leaf = "layers",        enabled = true,  speed = 2.5,  bezier = "easeOutExpo" })
hl.animation({ leaf = "layersIn",      enabled = true,  speed = 2.5,  bezier = "easeOutExpo",  style = "popin 92%" }) -- rofi, quickshell popups
hl.animation({ leaf = "layersOut",     enabled = true,  speed = 1.6,  bezier = "easeInCubic",  style = "fade" })
hl.animation({ leaf = "fadeLayersIn",  enabled = true,  speed = 1.5,  bezier = "almostLinear" })
hl.animation({ leaf = "fadeLayersOut", enabled = true,  speed = 1.3,  bezier = "almostLinear" })
hl.animation({ leaf = "specialWorkspace",    enabled = true,  speed = 3,    bezier = "easeOutExpo",  style = "slidevert" }) -- Super+S scratchpad slides up/down
hl.animation({ leaf = "specialWorkspaceIn",  enabled = true,  speed = 3,    bezier = "easeOutExpo",  style = "slidevert" })
hl.animation({ leaf = "specialWorkspaceOut", enabled = true,  speed = 3,    bezier = "easeOutExpo",  style = "slidevert" })
hl.animation({ leaf = "workspaces",    enabled = true,  speed = 3,    bezier = "easeOutExpo",  style = "slide" }) -- matches your 3-finger swipe
hl.animation({ leaf = "workspacesIn",  enabled = true,  speed = 3,    bezier = "easeOutExpo",  style = "slide" })
hl.animation({ leaf = "workspacesOut", enabled = true,  speed = 3,    bezier = "easeOutExpo",  style = "slide" })
hl.animation({ leaf = "zoomFactor",    enabled = true,  speed = 2,    bezier = "quick" })


hl.window_rule({
    name  = "idleinhibit_fullscreen",
    match = {
        class = ".*",
    },
    idle_inhibit = "fullscreen",
})

hl.window_rule({
    name  = "vscode_transparency",
    match = {
        class = "com.microsoft.VSCode",
    },
    opacity = "0.9 0.9 override 0.9 override"
})

-- See https://wiki.hypr.land/Configuring/Layouts/Dwindle-Layout/ for more
hl.config({
    dwindle = {
        preserve_split = true, -- You probably want this
    },
})

-- See https://wiki.hypr.land/Configuring/Layouts/Master-Layout/ for more
hl.config({
    master = {
        new_status = "master",
    },
})

-- See https://wiki.hypr.land/Configuring/Layouts/Scrolling-Layout/ for more
hl.config({
    scrolling = {
        fullscreen_on_one_column = true,
    },
})

----------------s
----  MISC  ----
----------------

hl.config({
    misc = {
        force_default_wallpaper = 0,    -- Set to 0 or 1 to disable the anime mascot wallpapers
        disable_hyprland_logo   = true, -- If true disables the random hyprland logo / anime girl background. :(
    },
})


---------------
---- INPUT ----
---------------

hl.config({
    input = {
        kb_layout  = "us",
        kb_variant = "",
        kb_model   = "",
        kb_options = "",
        kb_rules   = "",

        follow_mouse = 1,

        sensitivity = 0, -- -1.0 - 1.0, 0 means no modification.

        touchpad = {
            natural_scroll = true,
        },
    },
})

hl.gesture({
    fingers = 3,
    direction = "horizontal",
    action = "workspace"
})

-- Example per-device config
-- See https://wiki.hypr.land/Configuring/Advanced-and-Cool/Devices/ for more
hl.device({
    name        = "epic-mouse-v1",
    sensitivity = -0.5,
})


---------------------
---- KEYBINDINGS ----
---------------------

local mainMod = "SUPER" -- Sets "Windows" key as main modifier

-- Example binds, see https://wiki.hypr.land/Configuring/Basics/Binds/ for more
hl.bind(mainMod .. " + Q", hl.dsp.exec_cmd(terminal))
local closeWindowBind = hl.bind(mainMod .. " + C", hl.dsp.window.close())
-- closeWindowBind:set_enabled(false)
hl.bind(mainMod .. " + M", hl.dsp.exec_cmd("command -v hyprshutdown >/dev/null 2>&1 && hyprshutdown || hyprctl dispatch 'hl.dsp.exit()'"))
hl.bind(mainMod .. " + E", hl.dsp.exec_cmd(fileManager))
hl.bind(mainMod .. " + V", hl.dsp.window.float({ action = "toggle" }))
hl.bind(mainMod .. " + Space", hl.dsp.exec_cmd(menu))
hl.bind(mainMod .. " + P", hl.dsp.window.pseudo())
hl.bind(mainMod .. " + J", hl.dsp.layout("togglesplit"))    -- dwindle only

-- Move focus with mainMod + arrow keys
hl.bind(mainMod .. " + left",  hl.dsp.focus({ direction = "left" }))
hl.bind(mainMod .. " + right", hl.dsp.focus({ direction = "right" }))
hl.bind(mainMod .. " + up",    hl.dsp.focus({ direction = "up" }))
hl.bind(mainMod .. " + down",  hl.dsp.focus({ direction = "down" }))

-- Switch workspaces with mainMod + [0-9]
-- Move active window to a workspace with mainMod + SHIFT + [0-9]
for i = 1, 10 do
    local key = i % 10 -- 10 maps to key 0
    hl.bind(mainMod .. " + " .. key,             hl.dsp.focus({ workspace = i}))
    hl.bind(mainMod .. " + SHIFT + " .. key,     hl.dsp.window.move({ workspace = i }))
end

-- Example special workspace (scratchpad)
hl.bind(mainMod .. " + S",         hl.dsp.workspace.toggle_special("magic"))
hl.bind(mainMod .. " + SHIFT + S", hl.dsp.window.move({ workspace = "special:magic" }))

-- Scroll through existing workspaces with mainMod + scroll
hl.bind(mainMod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mainMod .. " + mouse_up",   hl.dsp.focus({ workspace = "e-1" }))

-- Move/resize windows with mainMod + LMB/RMB and dragging
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

-- Laptop multimedia keys for volume and LCD brightness
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"), { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),      { locked = true, repeating = true })
hl.bind("XF86AudioMute",        hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),     { locked = true, repeating = true })
hl.bind("XF86AudioMicMute",     hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"),   { locked = true, repeating = true })
hl.bind("XF86MonBrightnessUp",  hl.dsp.exec_cmd("brightnessctl -e4 -n2 set 5%+"),                  { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown",hl.dsp.exec_cmd("brightnessctl -e4 -n2 set 5%-"),                  { locked = true, repeating = true })

-- Requires playerctl
hl.bind("XF86AudioNext",  hl.dsp.exec_cmd("playerctl next"),       { locked = true })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd
("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioPlay",  hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioPrev",  hl.dsp.exec_cmd("playerctl previous"),   { locked = true })

-- Mine

hl.bind(mainMod .. " + SHIFT+ F", hl.dsp.window.fullscreen())
hl.bind(mainMod .. " + F", hl.dsp.window.fullscreen_state({ internal = 1, client = 0, action = "toggle", layout_aware = true}))

-- Copy eDP-2's real mode / position / scale from monitors.lua into this table
local laptop = { output = "eDP-2", mode = "preferred", position = "auto", scale = 1 }

local function otherMonitorActive()
    for _, m in ipairs(hl.get_monitors() or {}) do
        if m.name ~= laptop.output and not m.disabled then
            return true
        end
    end
    return false
end

-- Lid closed: only drop the laptop panel if something else stays on
hl.bind("switch:on:Lid Switch", function()
    if otherMonitorActive() then
        hl.monitor({ output = laptop.output, disabled = true })
    end
end, { locked = true })

-- Lid open: bring it back with its real settings, then repaint the wallpaper
hl.bind("switch:off:Lid Switch", function()
    hl.monitor({ output = laptop.output, mode = laptop.mode, position = laptop.position, scale = laptop.scale, disabled = false })
    hl.exec_cmd("sleep 1 && awww restore")
end, { locked = true })

-- Brightness Controls
hl.bind("XF86MonBrightnessUp", function()
hl.exec_cmd("brightnessctl set +5%") end)
hl.bind("XF86MonBrightnessDown", function()
hl.exec_cmd("brightnessctl set 5%-") end)

-- Notification Toggle
hl.bind(mainMod .. " + N", function()
    hl.exec_cmd("qs -c /home/skittish/.config/hypr/quickshell ipc call notifications toggle") end)

-- Screenshots with HyprQuickFrame
hl.bind(mainMod .. " + ALT + S", function()
    hl.exec_cmd("quickshell -c HyprQuickFrame -n") end)
hl.bind(mainMod .. " + SHIFT + ALT + S", function()
    hl.exec_cmd("env HQF_ACTION=temp quickshell -c HyprQuickFrame -n") end)

-- Control center and lock screen
hl.bind(mainMod .. " + A", function()
    hl.exec_cmd("qs -c /home/skittish/.config/hypr/quickshell ipc call control toggle") end)
hl.bind(mainMod .. " + L", function()
    hl.exec_cmd("qs -c /home/skittish/.config/hypr/quickshell ipc call lock lock") end)

--------------------------------
---- WINDOWS AND WORKSPACES ----
--------------------------------

-- See https://wiki.hypr.land/Configuring/Basics/Window-Rules/
-- and https://wiki.hypr.land/Configuring/Basics/Workspace-Rules/

-- Example window rules that are useful

local suppressMaximizeRule = hl.window_rule({
    -- Ignore maximize requests from all apps. You'll probably like this.
    name  = "suppress-maximize-events",
    match = { class = ".*" },

    suppress_event = "maximize",
})
-- suppressMaximizeRule:set_enabled(false)

hl.window_rule({
    -- Fix some dragging issues with XWayland
    name  = "fix-xwayland-drags",
    match = {
        class      = "^$",
        title      = "^$",
        xwayland   = true,
        float      = true,
        fullscreen = false,
        pin        = false,
    },

    no_focus = true,
})

hl.layer_rule({
    name    = "no-anim-wallpaper",
    match   = { namespace = "^(awww|swww)-daemon" },
    no_anim = true,
})

-- Hyprland-run windowrule
hl.window_rule({
    name  = "move-hyprland-run",
    match = { class = "hyprland-run" },

    move  = "20 monitor_h-120",
    float = true,
})