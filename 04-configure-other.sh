#!/usr/bin/env bash
# ==============================================================================
# 04-configure-other.sh
# 第 4 部分：用户级配置（Niri 主配置、多显示器快捷键、隐私规则、GTK3/4、Qt6、
#           Fontconfig、Portal 路由、fcitx5 默认拼音方案与皮肤、MIME 关联与校验）
# 用法：以普通用户运行（不要加 sudo）：./04-configure-other.sh
# ==============================================================================
set -euo pipefail

if [ "${EUID:-$(id -u)}" -eq 0 ]; then
    echo "请不要使用 sudo 运行此脚本，直接以普通用户执行：./04-configure-other.sh"
    exit 1
fi

mkdir -p \
    "$HOME/.config/niri" \
    "$HOME/.config/gtk-3.0" \
    "$HOME/.config/gtk-4.0" \
    "$HOME/.config/qt6ct/colors" \
    "$HOME/.config/fontconfig" \
    "$HOME/.config/environment.d" \
    "$HOME/.config/xdg-desktop-portal" \
    "$HOME/.config/xfce4" \
    "$HOME/.config/fcitx5/conf" \
    "$HOME/.local/share/fcitx5/themes/nord-dark" \
    "$HOME/Pictures/Screenshots" \
    "$HOME/Videos/Recordings"

# 自动探测已安装的字体、图标、光标、浏览器与可选 nirius 插件
MONO_FONT="JetBrains Mono"
if command -v fc-list >/dev/null 2>&1 && fc-list : family 2>/dev/null | grep -qx "Maple Mono NF CN"; then
    MONO_FONT="Maple Mono NF CN"
fi

ICON_THEME="Adwaita"
for cand in WhiteSur-dark Papirus-Dark; do
    if [ -d "/usr/share/icons/${cand}" ] || [ -d "${HOME}/.local/share/icons/${cand}" ]; then
        ICON_THEME="$cand"
        break
    fi
done

CURSOR_THEME="Adwaita"
for cand in WhiteSur-cursors breeze_cursors; do
    if [ -d "/usr/share/icons/${cand}" ] || [ -d "${HOME}/.local/share/icons/${cand}" ]; then
        CURSOR_THEME="$cand"
        break
    fi
done

BROWSER_BIN="firefox"
BROWSER_DESKTOP="org.mozilla.firefox.desktop"
if command -v google-chrome-stable >/dev/null 2>&1; then
    BROWSER_BIN="google-chrome-stable"
    BROWSER_DESKTOP="google-chrome.desktop"
elif command -v chromium-browser >/dev/null 2>&1; then
    BROWSER_BIN="chromium-browser"
    BROWSER_DESKTOP="chromium-browser.desktop"
fi

HAS_NIRIUS=0
if [ -x "${HOME}/.local/bin/nirius" ] && [ -x "${HOME}/.local/bin/niriusd" ]; then
    HAS_NIRIUS=1
fi

SHELL_TYPE="noctalia"
if command -v dms >/dev/null 2>&1; then
    SHELL_TYPE="dms"
fi

if [ "$SHELL_TYPE" = "dms" ]; then
    CONFIG_TITLE="Generic Niri configuration (Nord Dark + Flat Mouse + Dux Modular Shell / dms)"
    LAYOUT_BG='    background-color "transparent"'
    SHELL_STARTUP='// DMS (dux-shell) 通过 systemd user unit (niri.service.wants/dms.service) 随 niri-session 自动启动'
    SHELL_LAYER_RULES="$(cat << 'SLEOF'
// DMS (Quickshell) blurred backdrop in Niri Overview
layer-rule {
    match namespace="^quickshell$"
    place-within-backdrop true
}

overview {
    workspace-shadow {
        off
    }
}
SLEOF
)"
    SHELL_WINDOW_RULES=""
    SHELL_BINDS="$(cat << 'SBEOF'
    Mod+Space       hotkey-overlay-title="应用启动器 (DMS Spotlight)" { spawn "dms" "ipc" "call" "spotlight" "toggle"; }
    Mod+D           hotkey-overlay-title="备用启动器 (Fuzzel)" { spawn "fuzzel"; }
    Mod+N           hotkey-overlay-title="控制中心 (DMS)" { spawn "dms" "ipc" "call" "control-center" "toggle"; }
    Mod+Shift+Comma hotkey-overlay-title="桌面壳设置 (DMS)" { spawn "dms" "ipc" "call" "settings" "focusOrToggle"; }
    Mod+E           hotkey-overlay-title="文件管理器 (Thunar)" { spawn "thunar"; }
    Mod+B           hotkey-overlay-title="浏览器 (__BROWSER_BIN__)" { spawn "__BROWSER_BIN__"; }

    // Utilities: Clipboard, Annotate Screenshot, Screen Record, Power Menu, Lock
    Mod+Shift+V   hotkey-overlay-title="剪贴板历史 (DMS)" { spawn "dms" "ipc" "call" "clipboard" "toggle"; }
    Mod+Shift+S   hotkey-overlay-title="选区截图并标注 (swappy)" { spawn-sh "GEOM=\"$(slurp)\" && [ -n \"$GEOM\" ] && grim -g \"$GEOM\" - | swappy -f -"; }
    Mod+Shift+R   hotkey-overlay-title="开始/停止选区录屏 (wf-recorder)" { spawn "__HOME__/.local/bin/screen-record.sh"; }
    Mod+Escape    hotkey-overlay-title="电源菜单 (DMS)" { spawn "dms" "ipc" "call" "powermenu" "toggle"; }
    Super+Alt+L   hotkey-overlay-title="锁屏 (DMS)" { spawn "dms" "ipc" "call" "lock" "lock"; }
SBEOF
)"
    SHELL_BINDS="${SHELL_BINDS//__BROWSER_BIN__/${BROWSER_BIN}}"
    SHELL_BINDS="${SHELL_BINDS//__HOME__/${HOME}}"
    SHELL_BRIGHTNESS_BINDS="$(cat << 'SBBEOF'
    // Monitor Brightness via DMS (DDC/CI or backlight, with OSD)
    XF86MonBrightnessUp   allow-when-locked=true { spawn "dms" "ipc" "call" "brightness" "increment" "5" ""; }
    XF86MonBrightnessDown allow-when-locked=true { spawn "dms" "ipc" "call" "brightness" "decrement" "5" ""; }
    Super+Alt+Up          hotkey-overlay-title="调高显示器亮度" { spawn "dms" "ipc" "call" "brightness" "increment" "5" ""; }
    Super+Alt+Down        hotkey-overlay-title="调低显示器亮度" { spawn "dms" "ipc" "call" "brightness" "decrement" "5" ""; }
SBBEOF
)"
    SHELL_AUDIO_BINDS="$(cat << 'SAEOF'
    // Audio & Media (DMS PipeWire + OSD + MPRIS)
    XF86AudioRaiseVolume allow-when-locked=true { spawn "dms" "ipc" "call" "audio" "increment" "3"; }
    XF86AudioLowerVolume allow-when-locked=true { spawn "dms" "ipc" "call" "audio" "decrement" "3"; }
    XF86AudioMute        allow-when-locked=true { spawn "dms" "ipc" "call" "audio" "mute"; }
    XF86AudioMicMute     allow-when-locked=true { spawn "dms" "ipc" "call" "audio" "micmute"; }
    XF86AudioPlay        allow-when-locked=true { spawn "dms" "ipc" "call" "mpris" "playPause"; }
    XF86AudioPause       allow-when-locked=true { spawn "dms" "ipc" "call" "mpris" "playPause"; }
    XF86AudioNext        allow-when-locked=true { spawn "dms" "ipc" "call" "mpris" "next"; }
    XF86AudioPrev        allow-when-locked=true { spawn "dms" "ipc" "call" "mpris" "previous"; }
SAEOF
)"
    SHELL_INCLUDES="$(cat << 'SIEOF'

// Include DMS optional generated files
include optional=true "dms/colors.kdl"
include optional=true "dms/outputs.kdl"
SIEOF
)"
else
    CONFIG_TITLE="Generic Niri configuration (Nord Dark + Flat Mouse + Noctalia v5)"
    LAYOUT_BG=""
    SHELL_STARTUP='// Startup services (Noctalia natively handles bar, dock, wallpaper, notifications, OSD, clipboard, nightlight, lock, idle & polkit)
spawn-at-startup "noctalia"'
    SHELL_LAYER_RULES="$(cat << 'SLEOF'
// Noctalia blurred backdrop in Niri Overview
layer-rule {
    match namespace="^noctalia-backdrop"
    place-within-backdrop true
}
SLEOF
)"
    SHELL_WINDOW_RULES="$(cat << 'SWEOF'
window-rule {
    match app-id="dev.noctalia.Noctalia"
    open-floating true
    default-column-width { fixed 1080; }
    default-window-height { fixed 920; }
}
SWEOF
)"
    SHELL_BINDS="$(cat << 'SBEOF'
    Mod+Space       hotkey-overlay-title="应用启动器 (Noctalia)" { spawn "noctalia" "msg" "panel-toggle" "launcher"; }
    Mod+D           hotkey-overlay-title="备用启动器 (Fuzzel)" { spawn "fuzzel"; }
    Mod+N           hotkey-overlay-title="控制中心 (Noctalia)" { spawn "noctalia" "msg" "panel-toggle" "control-center"; }
    Mod+Shift+Comma hotkey-overlay-title="桌面壳设置 (Noctalia)" { spawn "noctalia" "msg" "settings-toggle"; }
    Mod+Shift+D     hotkey-overlay-title="隐藏/显示 Dock (Noctalia)" { spawn "noctalia" "msg" "dock-toggle"; }
    Mod+E           hotkey-overlay-title="文件管理器 (Thunar)" { spawn "thunar"; }
    Mod+B           hotkey-overlay-title="浏览器 (__BROWSER_BIN__)" { spawn "__BROWSER_BIN__"; }

    // Utilities: Clipboard, Annotate Screenshot, Screen Record, Power Menu, Lock, Switcher
    Mod+Shift+V   hotkey-overlay-title="剪贴板历史 (Noctalia)" { spawn "noctalia" "msg" "panel-toggle" "clipboard"; }
    Mod+Shift+S   hotkey-overlay-title="选区截图并标注 (swappy)" { spawn-sh "GEOM=\"$(slurp)\" && [ -n \"$GEOM\" ] && grim -g \"$GEOM\" - | swappy -f -"; }
    Mod+Shift+R   hotkey-overlay-title="开始/停止选区录屏 (wf-recorder)" { spawn "__HOME__/.local/bin/screen-record.sh"; }
    Mod+Escape    hotkey-overlay-title="电源菜单 (Noctalia)" { spawn "noctalia" "msg" "panel-toggle" "session"; }
    Super+Alt+L   hotkey-overlay-title="锁屏 (Noctalia)" { spawn "noctalia" "msg" "session" "lock"; }
    Alt+Tab       hotkey-overlay-title="缩略图切窗 (Noctalia)" { spawn "noctalia" "msg" "window-switcher" "hold"; }
    Alt+Shift+Tab hotkey-overlay-title="反向缩略图切窗 (Noctalia)" { spawn "noctalia" "msg" "window-switcher" "hold" "reverse"; }
SBEOF
)"
    SHELL_BINDS="${SHELL_BINDS//__BROWSER_BIN__/${BROWSER_BIN}}"
    SHELL_BINDS="${SHELL_BINDS//__HOME__/${HOME}}"
    SHELL_BRIGHTNESS_BINDS="$(cat << 'SBBEOF'
    // Monitor Brightness via Noctalia (DDC/CI or backlight, with OSD)
    XF86MonBrightnessUp   allow-when-locked=true { spawn "noctalia" "msg" "brightness-up"; }
    XF86MonBrightnessDown allow-when-locked=true { spawn "noctalia" "msg" "brightness-down"; }
    Super+Alt+Up          hotkey-overlay-title="调高显示器亮度" { spawn "noctalia" "msg" "brightness-up"; }
    Super+Alt+Down        hotkey-overlay-title="调低显示器亮度" { spawn "noctalia" "msg" "brightness-down"; }
SBBEOF
)"
    SHELL_AUDIO_BINDS="$(cat << 'SAEOF'
    // Audio & Media (Noctalia PipeWire + OSD + playerctl)
    XF86AudioRaiseVolume allow-when-locked=true { spawn "noctalia" "msg" "volume-up"; }
    XF86AudioLowerVolume allow-when-locked=true { spawn "noctalia" "msg" "volume-down"; }
    XF86AudioMute        allow-when-locked=true { spawn "noctalia" "msg" "volume-mute"; }
    XF86AudioMicMute     allow-when-locked=true { spawn-sh "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"; }
    XF86AudioPlay        allow-when-locked=true { spawn "playerctl" "play-pause"; }
    XF86AudioPause       allow-when-locked=true { spawn "playerctl" "play-pause"; }
    XF86AudioNext        allow-when-locked=true { spawn "playerctl" "next"; }
    XF86AudioPrev        allow-when-locked=true { spawn "playerctl" "previous"; }
SAEOF
)"
    SHELL_INCLUDES=""
fi

if [ "$HAS_NIRIUS" -eq 1 ]; then
    NIRIUS_STARTUP="spawn-at-startup \"${HOME}/.local/bin/niriusd\""
    NIRIUS_BINDS="$(cat << NBEOF
    Mod+Ctrl+S       hotkey-overlay-title="放入/移出 Scratchpad (nirius)" { spawn "${HOME}/.local/bin/nirius" "scratchpad-toggle"; }
    Mod+S            hotkey-overlay-title="呼出/隐藏 Scratchpad (nirius)" { spawn "${HOME}/.local/bin/nirius" "scratchpad-show"; }
    Mod+Y            hotkey-overlay-title="窗口跨工作区跟随 (nirius)" { spawn "${HOME}/.local/bin/nirius" "toggle-follow-mode"; }
    Mod+M            hotkey-overlay-title="标记/取消标记窗口 (nirius)" { spawn "${HOME}/.local/bin/nirius" "toggle-mark"; }
    Mod+Shift+M      hotkey-overlay-title="跳回已标记窗口 (nirius)" { spawn "${HOME}/.local/bin/nirius" "focus-marked"; }
NBEOF
)"
else
    NIRIUS_STARTUP="// 未检测到 niriusd，如需 Scratchpad/跨工作区跟随，安装 nirius 后取消注释：
// spawn-at-startup \"${HOME}/.local/bin/niriusd\""
    NIRIUS_BINDS="$(cat << NBEOF
    // 安装 nirius 后可取消以下注释启用 Scratchpad / 跟随 / 标记窗口快捷键：
    // Mod+Ctrl+S       hotkey-overlay-title="放入/移出 Scratchpad (nirius)" { spawn "${HOME}/.local/bin/nirius" "scratchpad-toggle"; }
    // Mod+S            hotkey-overlay-title="呼出/隐藏 Scratchpad (nirius)" { spawn "${HOME}/.local/bin/nirius" "scratchpad-show"; }
    // Mod+Y            hotkey-overlay-title="窗口跨工作区跟随 (nirius)" { spawn "${HOME}/.local/bin/nirius" "toggle-follow-mode"; }
    // Mod+M            hotkey-overlay-title="标记/取消标记窗口 (nirius)" { spawn "${HOME}/.local/bin/nirius" "toggle-mark"; }
    // Mod+Shift+M      hotkey-overlay-title="跳回已标记窗口 (nirius)" { spawn "${HOME}/.local/bin/nirius" "focus-marked"; }
NBEOF
)"
fi

echo "检测到环境：桌面壳=${SHELL_TYPE}, 字体=${MONO_FONT}, 图标=${ICON_THEME}, 光标=${CURSOR_THEME}, 浏览器=${BROWSER_BIN}, nirius=${HAS_NIRIUS}"

echo "=== [1/4] 写入 Niri 主配置 (~/.config/niri/config.kdl) ==="
cat > "$HOME/.config/niri/config.kdl" << EOF
// ${CONFIG_TITLE}

input {
    keyboard {
        xkb {
        }
        numlock
    }

    touchpad {
        tap
        natural-scroll
        dwt
    }

    mouse {
        accel-profile "flat"
    }
}

// 显示器配置默认全自动（自动识别所有接口并启用首选分辨率与刷新率）
// 如需为特定显示器单独指定分辨率或缩放，可运行 \`niri msg outputs\` 查看名称后取消注释：
// output "HDMI-A-1" {
//     mode "2560x1440"
//     scale 1.25
//     transform "normal"
// }

environment {
    XMODIFIERS "@im=fcitx"
    QT_IM_MODULE "fcitx"
    QT_QPA_PLATFORM "wayland;xcb"
    QT_QPA_PLATFORMTHEME "qt6ct"
    XCURSOR_THEME "${CURSOR_THEME}"
    XCURSOR_SIZE "24"
    ELECTRON_OZONE_PLATFORM_HINT "auto"
    FREETYPE_PROPERTIES "cff:no-stem-darkening=0 autofitter:no-stem-darkening=0"
}

cursor {
    xcursor-theme "${CURSOR_THEME}"
    xcursor-size 24
}

layout {
    gaps 10
${LAYOUT_BG}
    center-focused-column "never"

    preset-column-widths {
        proportion 0.33333
        proportion 0.5
        proportion 0.66667
        proportion 0.85
    }

    default-column-width { proportion 0.5; }

    focus-ring {
        width 2
        active-color "#88c0d0"
        inactive-color "#4c566a"
    }

    border {
        off
    }
}

prefer-no-csd

screenshot-path "~/Pictures/Screenshots/Screenshot-%Y-%m-%d-%H-%M-%S.png"

animations {
    // 干脆利落的窗口动画
    slowdown 0.6
}

hotkey-overlay {
    skip-at-startup
}

debug {
    // Allows notification actions and window activation from Noctalia
    honor-xdg-activation-with-invalid-serial
}

${SHELL_STARTUP}
spawn-at-startup "fcitx5" "-d"
${NIRIUS_STARTUP}

${SHELL_LAYER_RULES}

// Window rules
window-rule {
    geometry-corner-radius 10
    clip-to-geometry true
}

${SHELL_WINDOW_RULES}

window-rule {
    match app-id=r#"^org\.pulseaudio\.pavucontrol$"#
    match app-id=r#"^nm-connection-editor$"#
    match app-id=r#"^swappy$"#
    match app-id=r#"^imv$"#
    match app-id=r#"^org\.gnome\.FileRoller$"#
    match app-id=r#"^file-roller$"#
    open-floating true
}

window-rule {
    match app-id=r#"(firefox|chromium|google-chrome)$"# title="^Picture-in-Picture$"
    open-floating true
}

// 录屏/投屏隐私保护：隐藏密码管理器窗口内容
window-rule {
    match app-id=r#"^org\.keepassxc\.KeePassXC$"#
    match app-id=r#"^org\.gnome\.World\.Secrets$"#
    match app-id=r#"^Bitwarden$"#
    match app-id=r#"^1Password$"#
    block-out-from "screencast"
}

binds {
    Mod+Shift+Slash { show-hotkey-overlay; }

    // Apps & Shell Panels
    Mod+Return      hotkey-overlay-title="打开终端 (Alacritty)" { spawn "alacritty"; }
    Mod+T           hotkey-overlay-title="打开终端 (Alacritty)" { spawn "alacritty"; }
${SHELL_BINDS}

    // === 提效插件与高阶快捷键 ===
    Mod+G            hotkey-overlay-title="单列切换标签页模式" { toggle-column-tabbed-display; }
    Mod+Comma        hotkey-overlay-title="合并/拆出左侧窗口" { consume-or-expel-window-left; }
    Mod+Period       hotkey-overlay-title="合并/拆出右侧窗口" { consume-or-expel-window-right; }
    Mod+Grave        hotkey-overlay-title="秒切上一个窗口" { focus-window-previous; }
    Mod+Ctrl+F       hotkey-overlay-title="窗内假全屏" { toggle-windowed-fullscreen; }
    Mod+Shift+P      hotkey-overlay-title="将当前窗口设为共享画面" { set-dynamic-cast-window; }
    Mod+Ctrl+Shift+P hotkey-overlay-title="清除共享窗口目标" { clear-dynamic-cast-target; }
    Mod+Tab          hotkey-overlay-title="全局模糊切窗 (Fuzzel)" { spawn "${HOME}/.local/bin/niri-window-switcher.sh"; }
    Mod+Shift+C      hotkey-overlay-title="屏幕取色并复制 HEX" { spawn "${HOME}/.local/bin/niri-pick-color.sh"; }
    Mod+Semicolon    hotkey-overlay-title="快捷片段/Emoji 上屏" { spawn "${HOME}/.local/bin/niri-snippets.sh"; }
${NIRIUS_BINDS}

    // Overview & Window management
    Mod+O repeat=false { toggle-overview; }
    Mod+Q repeat=false { close-window; }

    // Focus navigation
    Mod+Left  { focus-column-left; }
    Mod+Down  { focus-window-down; }
    Mod+Up    { focus-window-up; }
    Mod+Right { focus-column-right; }
    Mod+H     { focus-column-left; }
    Mod+J     { focus-window-down; }
    Mod+K     { focus-window-up; }
    Mod+L     { focus-column-right; }

    // Move columns/windows
    Mod+Shift+Left  { move-column-left; }
    Mod+Shift+Down  { move-window-down; }
    Mod+Shift+Up    { move-window-up; }
    Mod+Shift+Right { move-column-right; }
    Mod+Shift+H     { move-column-left; }
    Mod+Shift+J     { move-window-down; }
    Mod+Shift+K     { move-window-up; }
    Mod+Shift+L     { move-column-right; }

    // Multi-monitor focus & move
    Mod+Ctrl+Left        { focus-monitor-left; }
    Mod+Ctrl+Down        { focus-monitor-down; }
    Mod+Ctrl+Up          { focus-monitor-up; }
    Mod+Ctrl+Right       { focus-monitor-right; }
    Mod+Ctrl+H           { focus-monitor-left; }
    Mod+Ctrl+J           { focus-monitor-down; }
    Mod+Ctrl+K           { focus-monitor-up; }
    Mod+Ctrl+L           { focus-monitor-right; }

    Mod+Shift+Ctrl+Left  { move-column-to-monitor-left; }
    Mod+Shift+Ctrl+Down  { move-column-to-monitor-down; }
    Mod+Shift+Ctrl+Up    { move-column-to-monitor-up; }
    Mod+Shift+Ctrl+Right { move-column-to-monitor-right; }
    Mod+Shift+Ctrl+H     { move-column-to-monitor-left; }
    Mod+Shift+Ctrl+J     { move-column-to-monitor-down; }
    Mod+Shift+Ctrl+K     { move-column-to-monitor-up; }
    Mod+Shift+Ctrl+L     { move-column-to-monitor-right; }

    Mod+Home { focus-column-first; }
    Mod+End  { focus-column-last; }

    // Workspaces
    Mod+Page_Down { focus-workspace-down; }
    Mod+Page_Up   { focus-workspace-up; }
    Mod+U         { focus-workspace-down; }
    Mod+I         { focus-workspace-up; }

    Mod+1 { focus-workspace 1; }
    Mod+2 { focus-workspace 2; }
    Mod+3 { focus-workspace 3; }
    Mod+4 { focus-workspace 4; }
    Mod+5 { focus-workspace 5; }
    Mod+6 { focus-workspace 6; }
    Mod+7 { focus-workspace 7; }
    Mod+8 { focus-workspace 8; }
    Mod+9 { focus-workspace 9; }

    Mod+Shift+1 { move-column-to-workspace 1; }
    Mod+Shift+2 { move-column-to-workspace 2; }
    Mod+Shift+3 { move-column-to-workspace 3; }
    Mod+Shift+4 { move-column-to-workspace 4; }
    Mod+Shift+5 { move-column-to-workspace 5; }
    Mod+Shift+6 { move-column-to-workspace 6; }
    Mod+Shift+7 { move-column-to-workspace 7; }
    Mod+Shift+8 { move-column-to-workspace 8; }
    Mod+Shift+9 { move-column-to-workspace 9; }

    // Mouse wheel scrolling
    Mod+WheelScrollDown      cooldown-ms=150 { focus-workspace-down; }
    Mod+WheelScrollUp        cooldown-ms=150 { focus-workspace-up; }
    Mod+Shift+WheelScrollDown                { focus-column-right; }
    Mod+Shift+WheelScrollUp                  { focus-column-left; }

    // Sizing & Floating (X 轴宽度 / Y 轴高度)
    Mod+R           hotkey-overlay-title="切换预设列宽 (X轴)" { switch-preset-column-width; }
    Mod+Ctrl+R      hotkey-overlay-title="切换预设窗高 (Y轴)" { switch-preset-window-height; }
    Mod+Alt+R       hotkey-overlay-title="重置窗口高度 (Y轴)" { reset-window-height; }
    Mod+F           { maximize-column; }
    Mod+Shift+F     { fullscreen-window; }
    Mod+C           { center-column; }
    Mod+V           { toggle-window-floating; }
    Mod+Minus       hotkey-overlay-title="减小列宽 -10% (X轴)" { set-column-width "-10%"; }
    Mod+Equal       hotkey-overlay-title="增大列宽 +10% (X轴)" { set-column-width "+10%"; }
    Mod+Shift+Minus hotkey-overlay-title="减小窗高 -10% (Y轴)" { set-window-height "-10%"; }
    Mod+Shift+Equal hotkey-overlay-title="增大窗高 +10% (Y轴)" { set-window-height "+10%"; }

    // Native Niri Screenshots
    Print      { screenshot; }
    Ctrl+Print { screenshot-screen; }
    Alt+Print  { screenshot-window; }

${SHELL_BRIGHTNESS_BINDS}

${SHELL_AUDIO_BINDS}

    Mod+Shift+E { quit; }
}
${SHELL_INCLUDES}
EOF

echo "=== [2/4] 写入 GTK3 / GTK4 / Qt6 / Fontconfig / Portal / FreeType 视觉统一配置 ==="
cat > "$HOME/.config/gtk-3.0/settings.ini" << EOF
[Settings]
gtk-application-prefer-dark-theme=true
gtk-theme-name=adw-gtk3-dark
gtk-icon-theme-name=${ICON_THEME}
gtk-cursor-theme-name=${CURSOR_THEME}
gtk-cursor-theme-size=24
gtk-font-name=Noto Sans CJK SC 10
gtk-button-images=true
gtk-menu-images=true
gtk-enable-animations=true
gtk-decoration-layout=icon:minimize,maximize,close
EOF

cat > "$HOME/.config/gtk-3.0/gtk.css" << 'EOF'
menu,
.menu,
.context-menu {
    background-color: #2e3440;
    color: #eceff4;
    border: 1px solid #4c566a;
    border-radius: 10px;
    padding: 6px;
}

menu menuitem,
.menu menuitem,
.context-menu menuitem {
    border-radius: 6px;
    padding: 5px 10px;
    color: #eceff4;
}

menu menuitem:hover,
.menu menuitem:hover,
.context-menu menuitem:hover {
    background-color: #434c5e;
    color: #88c0d0;
}

menu separator,
.menu separator {
    background-color: #434c5e;
    margin: 4px 6px;
}

tooltip,
tooltip.background {
    background-color: #2e3440;
    color: #eceff4;
    border: 1px solid #4c566a;
    border-radius: 8px;
}
EOF

cat > "$HOME/.config/gtk-4.0/settings.ini" << EOF
[Settings]
gtk-application-prefer-dark-theme=true
gtk-icon-theme-name=${ICON_THEME}
gtk-cursor-theme-name=${CURSOR_THEME}
gtk-cursor-theme-size=24
gtk-font-name=Noto Sans CJK SC 10
gtk-enable-animations=true
gtk-decoration-layout=icon:minimize,maximize,close
EOF

cat > "$HOME/.config/qt6ct/colors/nord.conf" << 'EOF'
[ColorScheme]
active_colors=#ffeceff4, #ff3b4252, #ff4c566a, #ff434c5e, #ff242933, #ff2e3440, #ffeceff4, #ffeceff4, #ffeceff4, #ff2e3440, #ff2e3440, #ff242933, #ff88c0d0, #ff2e3440, #ff88c0d0, #ffb48ead, #ff3b4252, #ff2e3440, #ff3b4252, #ffeceff4, #80d8dee9
disabled_colors=#ff616e88, #ff3b4252, #ff4c566a, #ff434c5e, #ff242933, #ff2e3440, #ff616e88, #ffeceff4, #ff616e88, #ff2e3440, #ff2e3440, #ff242933, #ff434c5e, #ff616e88, #ff81a1c1, #ffb48ead, #ff3b4252, #ff2e3440, #ff3b4252, #ffeceff4, #80616e88
inactive_colors=#ffd8dee9, #ff3b4252, #ff4c566a, #ff434c5e, #ff242933, #ff2e3440, #ffd8dee9, #ffeceff4, #ffd8dee9, #ff2e3440, #ff2e3440, #ff242933, #ff4c566a, #ffeceff4, #ff88c0d0, #ffb48ead, #ff3b4252, #ff2e3440, #ff3b4252, #ffeceff4, #80d8dee9
EOF

cat > "$HOME/.config/qt6ct/qt6ct.conf" << EOF
[Appearance]
color_scheme_path=${HOME}/.config/qt6ct/colors/nord.conf
custom_palette=true
icon_theme=${ICON_THEME}
standard_dialogs=xdgdesktopportal
style=Fusion

[Fonts]
fixed="${MONO_FONT},11,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"
general="Noto Sans CJK SC,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"
EOF

cat > "$HOME/.config/fontconfig/fonts.conf" << 'EOF'
<?xml version="1.0"?>
<!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd">
<fontconfig>
  <alias>
    <family>monospace</family>
    <prefer>
      <family>Maple Mono NF CN</family>
      <family>JetBrains Mono</family>
      <family>Noto Sans CJK SC</family>
    </prefer>
  </alias>
  <alias>
    <family>sans-serif</family>
    <prefer>
      <family>Noto Sans CJK SC</family>
      <family>Noto Color Emoji</family>
    </prefer>
  </alias>
  <match target="font">
    <edit name="antialias" mode="assign"><bool>true</bool></edit>
    <edit name="rgba" mode="assign"><const>none</const></edit>
    <edit name="hinting" mode="assign"><bool>true</bool></edit>
    <edit name="hintstyle" mode="assign"><const>hintmedium</const></edit>
    <edit name="lcdfilter" mode="assign"><const>lcdnone</const></edit>
  </match>
</fontconfig>
EOF

cat > "$HOME/.config/environment.d/60-freetype-stem-darkening.conf" << 'EOF'
FREETYPE_PROPERTIES=cff:no-stem-darkening=0 autofitter:no-stem-darkening=0
EOF

cat > "$HOME/.config/xdg-desktop-portal/niri-portals.conf" << 'EOF'
[preferred]
default=gnome;gtk
org.freedesktop.impl.portal.FileChooser=gtk
org.freedesktop.impl.portal.Secret=gnome-keyring
EOF

cat > "$HOME/.config/xfce4/helpers.rc" << 'EOF'
TerminalEmulator=alacritty
EOF

echo "=== [3/4] 写入 fcitx5 配置 (默认拼音 + Shift 切换 + Nord Dark 皮肤) ==="
cat > "$HOME/.local/share/fcitx5/themes/nord-dark/theme.conf" << 'EOF'
[Metadata]
Name=Nord Dark
Version=1.0
Author=Custom
Description=Clean Nord Dark theme matching Noctalia and Fuzzel

[InputPanel]
NormalColor=#eceff4
HighlightCandidateColor=#2e3440
HighlightColor=#88c0d0
HighlightBackgroundColor=#3b4252
Spacing=4

[InputPanel/TextMargin]
Left=8
Right=8
Top=5
Bottom=5

[InputPanel/ContentMargin]
Left=6
Right=6
Top=6
Bottom=6

[InputPanel/Background]
Color=#2e3440
BorderColor=#88c0d0
BorderWidth=2

[InputPanel/Background/Margin]
Left=2
Right=2
Top=2
Bottom=2

[InputPanel/Highlight]
Color=#88c0d0

[InputPanel/Highlight/Margin]
Left=6
Right=6
Top=4
Bottom=4

[Menu]
NormalColor=#eceff4
HighlightCandidateColor=#2e3440
Spacing=3

[Menu/Background]
Color=#2e3440
BorderColor=#4c566a
BorderWidth=1

[Menu/Background/Margin]
Left=4
Right=4
Top=4
Bottom=4

[Menu/ContentMargin]
Left=4
Right=4
Top=4
Bottom=4

[Menu/Highlight]
Color=#88c0d0

[Menu/Highlight/Margin]
Left=6
Right=6
Top=4
Bottom=4

[Menu/Separator]
Color=#434c5e

[Menu/TextMargin]
Left=8
Right=8
Top=4
Bottom=4
EOF

cat > "$HOME/.config/fcitx5/conf/classicui.conf" << EOF
Vertical Candidate List=False
WheelForPaging=True
Font="Noto Sans CJK SC 11"
MenuFont="Noto Sans CJK SC 10"
TrayFont="${MONO_FONT} 10"
PreferTextIcon=False
ShowLayoutNameInIcon=True
UseInputMethodLanguageToDisplayText=True
Theme=nord-dark
DarkTheme=nord-dark
UseDarkTheme=True
UseAccentColor=False
PerScreenDPI=True
EnableFractionalScale=True
EOF

cat > "$HOME/.config/fcitx5/config" << 'EOF'
[Hotkey]
EnumerateWithTriggerKeys=True
EnumerateSkipFirst=False
ModifierOnlyKeyTimeout=250

[Hotkey/TriggerKeys]
0=Shift_L
1=Control+space

[Hotkey/AltTriggerKeys]
0=Shift_R

[Behavior]
ActiveByDefault=False
ShareInputState=No
PreeditEnabledByDefault=True
ShowInputMethodInformation=True
showInputMethodInformationWhenFocusIn=False
CompactInputMethodInformation=True
ShowFirstInputMethodInformation=True
DefaultPageSize=5
EOF

cat > "$HOME/.config/fcitx5/profile" << 'EOF'
[Groups/0]
Name=Default
Default Layout=us
DefaultIM=pinyin

[Groups/0/Items/0]
Name=keyboard-us
Layout=

[Groups/0/Items/1]
Name=pinyin
Layout=

[GroupOrder]
0=Default
EOF

# Chromium / Electron 应用 Wayland 原生与中文输入法标志
for flags_file in chrome-flags.conf chromium-flags.conf electron-flags.conf; do
    cat > "$HOME/.config/${flags_file}" << 'EOF'
--enable-features=UseOzonePlatform
--ozone-platform-hint=auto
--enable-wayland-ime
--wayland-text-input-version=3
EOF
done

echo "=== [4/4] 更新用户目录、同步 gsettings / MIME 关联、刷新字体缓存并校验 Niri 配置 ==="
if command -v xdg-user-dirs-update >/dev/null 2>&1; then
    xdg-user-dirs-update 2>/dev/null || true
fi

if command -v gsettings >/dev/null 2>&1; then
    run_gsettings() {
        if [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then
            gsettings "$@" 2>/dev/null || true
        elif [ -S "/run/user/$(id -u)/bus" ]; then
            DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$(id -u)/bus" gsettings "$@" 2>/dev/null || true
        elif command -v dbus-run-session >/dev/null 2>&1; then
            dbus-run-session -- gsettings "$@" 2>/dev/null || true
        else
            gsettings "$@" 2>/dev/null || true
        fi
    }

    run_gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark'
    run_gsettings set org.gnome.desktop.interface gtk-theme 'adw-gtk3-dark'
    run_gsettings set org.gnome.desktop.interface icon-theme "$ICON_THEME"
    run_gsettings set org.gnome.desktop.interface cursor-theme "$CURSOR_THEME"
    run_gsettings set org.gnome.desktop.interface font-name 'Noto Sans CJK SC 10'
    run_gsettings set org.gnome.desktop.interface monospace-font-name "${MONO_FONT} 11"
fi

if command -v xdg-mime >/dev/null 2>&1; then
    xdg-mime default imv.desktop image/png image/jpeg image/webp image/gif image/bmp image/svg+xml 2>/dev/null || true
    if command -v mpv >/dev/null 2>&1; then
        xdg-mime default mpv.desktop video/mp4 video/x-matroska video/webm video/quicktime video/x-msvideo 2>/dev/null || true
    fi
    xdg-mime default thunar.desktop inode/directory 2>/dev/null || true
    xdg-mime default "$BROWSER_DESKTOP" x-scheme-handler/http x-scheme-handler/https text/html 2>/dev/null || true
fi

fc-cache -f 2>/dev/null || true
if command -v niri >/dev/null 2>&1; then
    niri validate -c "$HOME/.config/niri/config.kdl"
fi

echo ""
echo "第 4 部分（用户级配置）完成！重新登录 Niri 或热重载后即可完整生效。"
