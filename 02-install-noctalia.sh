#!/usr/bin/env bash
# ==============================================================================
# 02-install-noctalia.sh
# 第 2 部分：安装并配置 Noctalia v5 桌面壳（Nord 深色主题 + 顶栏 + 全窗口 Dock）
# 用法：./02-install-noctalia.sh（内部仅在安装软件时调用 sudo，也可直接 sudo 运行）
# ==============================================================================
set -euo pipefail

if [ "${EUID:-$(id -u)}" -eq 0 ]; then
    TARGET_USER="${SUDO_USER:-root}"
    TARGET_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6)"
    SUDO_CMD=""
else
    TARGET_USER="$USER"
    TARGET_HOME="$HOME"
    SUDO_CMD="sudo"
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "=== [1/2] 安装 Noctalia v5 ==="
if command -v noctalia >/dev/null 2>&1; then
    echo "检测到 noctalia 已安装，跳过安装步骤。"
elif dnf list --available noctalia >/dev/null 2>&1; then
    ${SUDO_CMD} dnf install -y noctalia
else
    echo "错误：当前启用的软件源中未找到 noctalia 包。"
    echo "说明：Fedora 44+ 官方源已直接收录 Noctalia v5；"
    echo "      若使用较早版本的 Fedora，请先启用对应的 Noctalia v5 COPR 源后重试。"
    exit 1
fi

echo "=== [2/2] 写入 Noctalia v5 配置 (~/.config/noctalia/config.toml) ==="
mkdir -p "${TARGET_HOME}/.config/noctalia" "${TARGET_HOME}/.local/share/wallpapers"

for wp in "${SCRIPT_DIR}"/wallpaper*.{jpg,jpeg,png,webp}; do
    if [ -f "$wp" ]; then
        cp -f "$wp" "${TARGET_HOME}/.local/share/wallpapers/$(basename "$wp")"
    fi
done

WALLPAPER_PATH="${TARGET_HOME}/.local/share/wallpapers/wallpaper1.jpg"
if [ ! -f "$WALLPAPER_PATH" ]; then
    if [ -f /etc/greetd/wallpaper.jpg ]; then
        cp -f /etc/greetd/wallpaper.jpg "$WALLPAPER_PATH"
    elif [ -f "${TARGET_HOME}/.local/share/wallpapers/niri-wallpaper.png" ]; then
        WALLPAPER_PATH="${TARGET_HOME}/.local/share/wallpapers/niri-wallpaper.png"
    elif [ -f /etc/greetd/wallpaper.png ]; then
        WALLPAPER_PATH="${TARGET_HOME}/.local/share/wallpapers/niri-wallpaper.png"
        cp -f /etc/greetd/wallpaper.png "$WALLPAPER_PATH"
    fi
fi

# 自动探测默认浏览器 desktop ID（优先 Google Chrome，其次 Firefox）
BROWSER_ID="org.mozilla.firefox"
if [ -f /usr/share/applications/google-chrome.desktop ] || [ -f "${TARGET_HOME}/.local/share/applications/google-chrome.desktop" ]; then
    BROWSER_ID="google-chrome"
fi

cat > "${TARGET_HOME}/.config/noctalia/config.toml" << EOF
# Noctalia v5 通用配置 — Niri (Nord Dark + 底部全窗口 Dock)
# 图形化设置面板：Super+Shift+,（修改会自动保存到 ~/.local/state/noctalia/settings.toml）

[accessibility]
ui_scale      = 1.0
font_scale    = 1.0
high_contrast = false

[shell]
corner_radius_scale                  = 1.0
font_family                          = ""
time_format                          = "{:%H:%M}"
date_format                          = "%m/%d %A"
telemetry_enabled                    = false
polkit_agent                         = true
niri_overview_type_to_launch_enabled = true
app_icon_source                      = "desktop"
clipboard_enabled                    = true
clipboard_history_max_entries        = 100
clipboard_keep_from_closed_apps      = true
clipboard_auto_paste                 = "auto"
shared_gl_context                    = true
settings_show_advanced               = true

[shell.animation]
enabled = true
speed   = 1.25

[shell.panel]
transparency_mode  = "soft"
borders            = true
border_color       = "outline_variant"
border_width       = 1.0
shadow             = true
launcher_placement = "floating"
launcher_position  = "center"
clipboard_position = "center"

[shell.launcher]
layout                = "full"
width                 = 760
default_view          = "recent"
show_icons            = true
show_settings_button  = true
show_session_button   = true
track_usage           = true
sort_by_usage         = true
pinned                = ["Alacritty", "${BROWSER_ID}", "thunar", "org.gnome.DiskUtility"]

[shell.window_switcher]
style         = "carousel"
mru           = true
show_caption  = true
show_count    = true
show_app_icon = true

# ── 主题：Nord 深色 ──
[theme]
mode    = "dark"
source  = "builtin"
builtin = "Nord"

# ── 壁纸与 Niri Overview 模糊背景 ──
[wallpaper]
enabled               = true
fill_mode             = "crop"
directory             = "${TARGET_HOME}/.local/share/wallpapers"
transition            = ["fade"]
transition_duration   = 600
transition_on_startup = false

[wallpaper.default]
path = "${WALLPAPER_PATH}"

[backdrop]
enabled        = true
blur_intensity = 0.5
tint_intensity = 0.3

# ── 通知与 OSD ──
[notification]
enable_daemon             = true
show_app_name             = true
show_actions              = true
keep_dismissed_in_history = true
group_by_app              = true
layer                     = "overlay"
background_opacity        = 0.95
border                    = true
border_color              = "outline_variant"
border_width              = 1
offset_x                  = 16
offset_y                  = 8

[osd]
position           = "top_right"
orientation        = "horizontal"
hide_delay_ms      = 1400
background_opacity = 0.95
border             = true
border_color       = "outline_variant"
border_width       = 1
offset_x           = 16
offset_y           = 8

[osd.kinds]
volume          = true
volume_output   = true
volume_input    = true
brightness      = true
wifi            = true
bluetooth       = true
power_profile   = true
caffeine        = true
nightlight      = true
dnd             = true
lock_keys       = false
keyboard_layout = false
privacy         = true

# ── 锁屏与空闲休眠 ──
[lockscreen]
enabled             = true
transition          = ["fade"]
transition_duration = 500
blur_intensity      = 0.5
tint_intensity      = 0.3
tint_color          = "surface"

[idle.behavior.lock]
timeout = 600
action  = "lock"
enabled = true

[idle.behavior.screen-off]
timeout = 900
action  = "screen_off"
enabled = true

# ── 系统监控 / DDC/CI 亮度 / 护眼色温 ──
[system.monitor]
enabled              = true
cpu_poll_seconds     = 2.0
gpu_poll_seconds     = 5.0
memory_poll_seconds  = 2.0
network_poll_seconds = 3.0
disk_poll_seconds    = 10.0

[brightness]
enable_ddcutil = true

[nightlight]
enabled           = false
temperature_day   = 6500
temperature_night = 4500

[location]
auto_locate = false
# 如需自动日出日落色温，可在图形设置中开启自动定位或取消下面注释填写经纬度：
# latitude  = 31.2
# longitude = 121.5

# ── 顶栏 ──
[bar.main]
layer              = "top"
position           = "top"
thickness          = 34
background_opacity = 0.92
compositor_blur    = false
radius             = 12
margin_ends        = 12
margin_edge        = 6
padding            = 12
widget_spacing     = 6
scale              = 1.0
font_scale         = 1.0
shadow             = true
auto_hide          = false
reserve_space      = true
capsule            = false

start  = ["launcher", "workspaces"]
center = ["clock"]
end    = ["media", "tray", "notifications", "clipboard", "network", "bluetooth", "volume", "brightness", "control-center", "session"]

# ── 底部 Dock（常驻 + 显示所有运行中窗口 + 悬停放大）──
[dock]
enabled             = true
position            = "bottom"
icon_size           = 42
icon_shadow         = false
main_axis_padding   = 14
cross_axis_padding  = 6
item_spacing        = 6
background_opacity  = 0.90
compositor_blur     = false
radius              = 16
radius_top_left     = 16
radius_top_right    = 16
radius_bottom_left  = 16
radius_bottom_right = 16
margin_ends         = 0
margin_edge         = 6
shadow              = true
show_running        = true
auto_hide           = false
reserve_space       = true
layer               = "top"
active_scale        = 1.0
inactive_scale      = 0.9
magnification       = true
magnification_scale = 1.35
active_opacity      = 1.0
inactive_opacity    = 0.9
icon_saturation     = 1.0
show_dots           = true
show_instance_count = true
launcher_position   = "start"
launcher_icon       = "grid-dots"
active_monitor_only = false
pinned              = ["Alacritty", "${BROWSER_ID}", "thunar"]

[control_center.media]
show_visualizer = true
EOF

if [ "${EUID:-$(id -u)}" -eq 0 ] && [ "$TARGET_USER" != "root" ]; then
    chown "${TARGET_USER}:${TARGET_USER}" "${TARGET_HOME}/.config" "${TARGET_HOME}/.local" "${TARGET_HOME}/.local/share"
    chown -R "${TARGET_USER}:${TARGET_USER}" \
        "${TARGET_HOME}/.config/noctalia" \
        "${TARGET_HOME}/.local/share/wallpapers"
fi

echo ""
echo "第 2 部分（安装并配置 Noctalia v5）完成！"
echo -n "noctalia 版本："; noctalia --version 2>/dev/null || command -v noctalia
echo "下一步请运行：./03-install-plugins.sh"
