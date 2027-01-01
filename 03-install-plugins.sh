#!/usr/bin/env bash
# ==============================================================================
# 03-install-plugins.sh
# 第 3 部分：安装配套应用、Thunar 完整后端、字体/主题、fcitx5、可选 RPM Fusion 媒体包、
#           可选 nirius 插件与零常驻内存 Niri IPC 提效脚本
# 用法：./03-install-plugins.sh（内部仅在安装系统包时调用 sudo，也可直接 sudo 运行）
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

echo "=== [1/4] 安装官方源桌面应用、Thunar 后端生态、字体/主题与 fcitx5 输入法 ==="
${SUDO_CMD} dnf install -y \
    fuzzel \
    wl-clipboard \
    grim \
    slurp \
    swappy \
    wtype \
    playerctl \
    jq \
    alacritty \
    firefox \
    Thunar \
    gvfs \
    gvfs-fuse \
    gvfs-smb \
    gvfs-mtp \
    thunar-volman \
    thunar-archive-plugin \
    file-roller \
    unzip \
    tumbler \
    gnome-disk-utility \
    imv \
    pavucontrol \
    google-noto-sans-sc-fonts \
    google-noto-color-emoji-fonts \
    jetbrains-mono-fonts \
    adw-gtk3-theme \
    adwaita-icon-theme \
    papirus-icon-theme \
    papirus-icon-theme-dark \
    breeze-cursor-theme \
    qt6ct \
    qt6-qtwayland \
    fcitx5 \
    fcitx5-chinese-addons \
    fcitx5-gtk \
    fcitx5-gtk3 \
    fcitx5-gtk4 \
    fcitx5-qt \
    fcitx5-configtool

# 补充 7z 解压后端（兼容不同 Fedora 版本的包名）
${SUDO_CMD} dnf install -y 7zip 2>/dev/null || ${SUDO_CMD} dnf install -y p7zip p7zip-plugins 2>/dev/null || true

echo "=== [2/4] 可选：启用 RPM Fusion Free 并安装 mpv / wf-recorder / ffmpegthumbnailer ==="
if ! rpm -q rpmfusion-free-release >/dev/null 2>&1; then
    FEDORA_VER="$(rpm -E %fedora)"
    ${SUDO_CMD} dnf install -y \
        "https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-${FEDORA_VER}.noarch.rpm" \
        || echo "提示：未能自动启用 RPM Fusion Free（可稍后手动启用）。"
fi

if rpm -q rpmfusion-free-release >/dev/null 2>&1; then
    ${SUDO_CMD} dnf install -y mpv wf-recorder ffmpegthumbnailer \
        || echo "提示：部分 RPM Fusion 媒体包安装失败，已跳过。"
else
    echo "提示：未启用 RPM Fusion Free，已跳过 mpv、wf-recorder 与 ffmpegthumbnailer。"
    echo "      如需视频播放、选区录屏与视频缩略图，可稍后启用 RPM Fusion Free 后运行："
    echo "      sudo dnf install -y mpv wf-recorder ffmpegthumbnailer"
fi

echo "=== [3/4] 检查并安装可选 nirius 插件 (Scratchpad / 跨工作区跟随 / 窗口书签) ==="
mkdir -p "${TARGET_HOME}/.local/bin" "${TARGET_HOME}/.config/niri"
if [ -x "${TARGET_HOME}/.local/bin/nirius" ] && [ -x "${TARGET_HOME}/.local/bin/niriusd" ]; then
    echo "nirius / niriusd 已安装在 ${TARGET_HOME}/.local/bin，跳过编译。"
elif command -v cargo >/dev/null 2>&1; then
    echo "检测到 cargo，正在编译安装 nirius 到 ${TARGET_HOME}/.local/bin ..."
    if [ "${EUID:-$(id -u)}" -eq 0 ] && [ "$TARGET_USER" != "root" ]; then
        su - "$TARGET_USER" -c 'cargo install --locked --root "$HOME/.local" nirius'
    else
        cargo install --locked --root "$TARGET_HOME/.local" nirius
    fi
else
    echo "提示：未检测到 cargo，跳过 nirius 编译（如需 Scratchpad/跟随/书签，安装 rust/cargo 后运行 cargo install --locked --root ~/.local nirius）。"
fi

echo "=== [4/4] 写入 Niri IPC 提效脚本与配套工具配置 (Fuzzel / Swappy / mpv) ==="
# 1) 全局模糊切窗 (Super+Tab)
cat > "${TARGET_HOME}/.local/bin/niri-window-switcher.sh" << 'EOF'
#!/usr/bin/env bash
# Global fuzzy window switcher across all Niri workspaces (Super+Tab)
set -euo pipefail

CHOICE="$(
  niri msg -j windows | jq -r '
    sort_by(.workspace_id, .id)[] |
    "\(.id)\t[\(.app_id // "app")] \(.title // "untitled")"
  ' | fuzzel --dmenu --prompt='切窗 ❯ ' --width=56 --lines=14
)" || exit 0

[ -z "$CHOICE" ] && exit 0
WIN_ID="${CHOICE%%$'\t'*}"
[ -n "$WIN_ID" ] && niri msg action focus-window --id "$WIN_ID"
EOF

# 2) 屏幕取色并复制 HEX (Super+Shift+C)
cat > "${TARGET_HOME}/.local/bin/niri-pick-color.sh" << 'EOF'
#!/usr/bin/env bash
# Built-in Niri screen color picker -> copy #RRGGBB to clipboard + notify (Super+Shift+C)
set -euo pipefail

OUT="$(niri msg pick-color 2>/dev/null)" || exit 0
HEX="$(printf '%s\n' "$OUT" | grep -oE '#[0-9a-fA-F]{6}' | head -n 1)"
if [ -n "$HEX" ]; then
    printf '%s' "$HEX" | wl-copy
    notify-send -t 3000 "取色已复制" "$HEX"
fi
EOF

# 3) 快捷片段 / Emoji 上屏 (Super+;)
cat > "${TARGET_HOME}/.local/bin/niri-snippets.sh" << 'EOF'
#!/usr/bin/env bash
# Quick Emoji / Symbol / Snippet picker -> copy & auto-type via wtype (Super+;)
set -euo pipefail

SNIP_FILE="$HOME/.config/niri/snippets.txt"
[ -f "$SNIP_FILE" ] || exit 0

LINE="$(grep -vE '^\s*(#|$)' "$SNIP_FILE" | fuzzel --dmenu --prompt='片段/表情 ❯ ' --width=42 --lines=14)" || exit 0
[ -z "$LINE" ] && exit 0

VAL="${LINE#*$'\t'}"
case "$VAL" in
    __DATE__)     VAL="$(date +%Y-%m-%d)" ;;
    __DATETIME__) VAL="$(date '+%Y-%m-%d %H:%M:%S')" ;;
esac

printf '%s' "$VAL" | wl-copy
if command -v wtype >/dev/null 2>&1; then
    sleep 0.08
    wtype -- "$VAL" 2>/dev/null || true
else
    notify-send -t 2000 "已复制到剪贴板" "$VAL"
fi
EOF

cat > "${TARGET_HOME}/.config/niri/snippets.txt" << 'EOF'
# 每行格式：标签<Tab>要插入的内容（可自由增删）
✅ 完成	✅
❌ 失败	❌
⚠️ 注意	⚠️
🔥 重点	🔥
🚀 启动	🚀
💡 想法	💡
📌 置顶	📌
🎉 庆祝	🎉
👍 赞	👍
→ 右箭头	→
← 左箭头	←
≠ 不等于	≠
≤ 小于等于	≤
≥ 大于等于	≥
℃ 摄氏度	℃
分隔线	────────────────────────────────────────
今日日期	__DATE__
当前时间	__DATETIME__
EOF

# 4) 选区录屏开关脚本 (Super+Shift+R)
cat > "${TARGET_HOME}/.local/bin/screen-record.sh" << 'EOF'
#!/usr/bin/env bash
set -u

if ! command -v wf-recorder >/dev/null 2>&1; then
    notify-send -t 3000 "未安装 wf-recorder" "请先启用 RPM Fusion Free 并安装 wf-recorder"
    exit 1
fi

OUT_DIR="$HOME/Videos/Recordings"
mkdir -p "$OUT_DIR"

if pgrep -x wf-recorder >/dev/null 2>&1; then
    pkill -INT -x wf-recorder
    notify-send -t 3000 "录屏已停止" "视频已保存至 ~/Videos/Recordings"
    exit 0
fi

GEOM="$(slurp 2>/dev/null)" || exit 0
[ -z "$GEOM" ] && exit 0

FILE="$OUT_DIR/rec-$(date +%Y%m%d-%H%M%S).mp4"
notify-send -t 2500 "开始录屏" "再次按 Super+Shift+R 停止录制"
exec wf-recorder -g "$GEOM" -f "$FILE"
EOF

chmod +x \
    "${TARGET_HOME}/.local/bin/niri-window-switcher.sh" \
    "${TARGET_HOME}/.local/bin/niri-pick-color.sh" \
    "${TARGET_HOME}/.local/bin/niri-snippets.sh" \
    "${TARGET_HOME}/.local/bin/screen-record.sh"

mkdir -p \
    "${TARGET_HOME}/.config/fuzzel" \
    "${TARGET_HOME}/.config/swappy" \
    "${TARGET_HOME}/.config/mpv" \
    "${TARGET_HOME}/Pictures/Screenshots" \
    "${TARGET_HOME}/Videos/Recordings"

MONO_FONT="JetBrains Mono"
if command -v fc-list >/dev/null 2>&1 && fc-list : family 2>/dev/null | grep -qx "Maple Mono NF CN"; then
    MONO_FONT="Maple Mono NF CN"
fi

cat > "${TARGET_HOME}/.config/fuzzel/fuzzel.ini" << EOF
[main]
font=${MONO_FONT}:size=12
prompt="❯ "
icons-enabled=yes
width=36
lines=12
horizontal-pad=16
vertical-pad=12
inner-pad=8
layer=overlay

[colors]
background=2e3440f0
text=eceff4ff
match=88c0d0ff
selection=434c5eff
selection-text=eceff4ff
selection-match=88c0d0ff
border=88c0d0ff

[border]
width=2
radius=8
EOF

cat > "${TARGET_HOME}/.config/swappy/config" << EOF
[Default]
save_dir=${TARGET_HOME}/Pictures/Screenshots
save_filename_format=swappy-%Y%m%d-%H%M%S.png
show_panel=true
line_size=4
text_size=20
text_font=Noto Sans CJK SC
paint_mode=brush
early_exit=false
fill_shape=false
EOF

cat > "${TARGET_HOME}/.config/mpv/mpv.conf" << 'EOF'
vo=gpu
gpu-context=wayland
hwdec=auto-safe
EOF

if [ "${EUID:-$(id -u)}" -eq 0 ] && [ "$TARGET_USER" != "root" ]; then
    chown "${TARGET_USER}:${TARGET_USER}" "${TARGET_HOME}/.config" "${TARGET_HOME}/.local" "${TARGET_HOME}/Pictures" "${TARGET_HOME}/Videos"
    chown -R "${TARGET_USER}:${TARGET_USER}" \
        "${TARGET_HOME}/.local/bin" \
        "${TARGET_HOME}/.config/niri" \
        "${TARGET_HOME}/.config/fuzzel" \
        "${TARGET_HOME}/.config/swappy" \
        "${TARGET_HOME}/.config/mpv" \
        "${TARGET_HOME}/Pictures/Screenshots" \
        "${TARGET_HOME}/Videos/Recordings"
fi

echo ""
echo "第 3 部分（配套应用与提效工具）完成！下一步请运行：./04-configure-other.sh"
