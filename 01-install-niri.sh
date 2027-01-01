#!/usr/bin/env bash
# ==============================================================================
# 01-install-niri.sh
# 第 1 部分：补齐无桌面纯净系统的图形/音频/网络/蓝牙/电源/密钥环基础、
#           安装 Niri 核心与 Portal，配置纯 Wayland 登录器 (greetd + gtkgreet)
# 用法：sudo ./01-install-niri.sh
# ==============================================================================
set -euo pipefail

if [ "${EUID:-$(id -u)}" -ne 0 ]; then
    echo "请使用 sudo 运行此脚本：sudo $0"
    exit 1
fi

TARGET_USER="${SUDO_USER:-$USER}"
TARGET_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6)"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "=== [1/5] 安装图形驱动、PipeWire 音频、网络/蓝牙、电源与密钥环基础 ==="
dnf install -y \
    mesa-dri-drivers \
    mesa-vulkan-drivers \
    vulkan-loader \
    pipewire \
    pipewire-pulseaudio \
    pipewire-alsa \
    wireplumber \
    polkit \
    dbus-broker \
    udisks2 \
    upower \
    NetworkManager \
    NetworkManager-wifi \
    bluez \
    gnome-keyring \
    gnome-keyring-pam \
    libnotify \
    xdg-utils \
    xdg-user-dirs \
    gsettings-desktop-schemas \
    dconf \
    fontconfig \
    brightnessctl \
    ddcutil

# 部分新版本 Mesa 或特定架构已将 VA 驱动并入 mesa-dri-drivers，此处非致命安装
dnf install -y mesa-va-drivers 2>/dev/null || true

# Fedora 41+ 默认使用 tuned-ppd；旧版或自定义环境回退到 power-profiles-daemon
dnf install -y tuned-ppd || dnf install -y power-profiles-daemon || true

systemctl enable --now NetworkManager.service 2>/dev/null || true
systemctl enable --now bluetooth.service 2>/dev/null || true
systemctl enable --now udisks2.service upower.service 2>/dev/null || true
if systemctl list-unit-files tuned-ppd.service >/dev/null 2>&1; then
    systemctl enable --now tuned.service tuned-ppd.service 2>/dev/null || true
elif systemctl list-unit-files power-profiles-daemon.service >/dev/null 2>&1; then
    systemctl enable --now power-profiles-daemon.service 2>/dev/null || true
fi

echo "=== [2/5] 安装 Niri 核心、XWayland 与 XDG 桌面门户 ==="
dnf install -y \
    niri \
    xwayland-satellite \
    xdg-desktop-portal \
    xdg-desktop-portal-gnome \
    xdg-desktop-portal-gtk

mkdir -p /etc/xdg/xdg-desktop-portal
cat > /etc/xdg/xdg-desktop-portal/niri-portals.conf << 'EOF'
[preferred]
default=gnome;gtk
org.freedesktop.impl.portal.FileChooser=gtk
org.freedesktop.impl.portal.Secret=gnome-keyring
EOF
chmod 0644 /etc/xdg/xdg-desktop-portal/niri-portals.conf

echo "=== [3/5] 配置纯 Wayland 图形登录器 (greetd + cage + gtkgreet) 与 PAM 自动解锁 ==="
dnf install -y greetd cage gtkgreet adw-gtk3-theme google-noto-sans-sc-fonts
dnf install -y greetd-selinux 2>/dev/null || true
mkdir -p /etc/greetd "${TARGET_HOME}/.local/share/wallpapers"

for wp in "${SCRIPT_DIR}"/wallpaper*.{jpg,jpeg,png,webp}; do
    if [ -f "$wp" ]; then
        install -m 0644 "$wp" "${TARGET_HOME}/.local/share/wallpapers/$(basename "$wp")"
    fi
done

WALLPAPER_USER="${TARGET_HOME}/.local/share/wallpapers/niri-wallpaper.png"
if [ -f "${SCRIPT_DIR}/wallpaper1.jpg" ]; then
    GREETD_WALLPAPER="/etc/greetd/wallpaper.jpg"
    install -m 0644 "${SCRIPT_DIR}/wallpaper1.jpg" "$GREETD_WALLPAPER"
elif [ -f "${TARGET_HOME}/.local/share/wallpapers/wallpaper1.jpg" ]; then
    GREETD_WALLPAPER="/etc/greetd/wallpaper.jpg"
    install -m 0644 "${TARGET_HOME}/.local/share/wallpapers/wallpaper1.jpg" "$GREETD_WALLPAPER"
elif [ -f "$WALLPAPER_USER" ]; then
    GREETD_WALLPAPER="/etc/greetd/wallpaper.png"
    install -m 0644 "$WALLPAPER_USER" "$GREETD_WALLPAPER"
else
    GREETD_WALLPAPER="/etc/greetd/wallpaper.png"
    # 纯标准库生成 1920x1080 Nord 深色渐变壁纸（无 Pillow 依赖）
    python3 - << 'PYEOF'
import struct
import zlib

WIDTH, HEIGHT = 1920, 1080
TOP = (0x2e, 0x34, 0x40)      # Nord0
BOTTOM = (0x3b, 0x42, 0x52)   # Nord1
GLOW = (0x43, 0x4c, 0x5e)     # Nord2

cx, cy = WIDTH * 0.62, HEIGHT * 0.36
inv_r2 = 1.0 / ((WIDTH * 0.48) ** 2 + (HEIGHT * 0.48) ** 2)

rows = bytearray()
for y in range(HEIGHT):
    t = y / (HEIGHT - 1)
    br = TOP[0] + (BOTTOM[0] - TOP[0]) * t
    bg = TOP[1] + (BOTTOM[1] - TOP[1]) * t
    bb = TOP[2] + (BOTTOM[2] - TOP[2]) * t
    dy2 = (y - cy) ** 2
    row = bytearray(WIDTH * 3)
    for x in range(WIDTH):
        d2 = ((x - cx) ** 2 + dy2) * inv_r2
        g = max(0.0, 1.0 - d2) ** 2 * 0.55
        idx = x * 3
        row[idx] = min(255, int(br + (GLOW[0] - br) * g + 0.5))
        row[idx + 1] = min(255, int(bg + (GLOW[1] - bg) * g + 0.5))
        row[idx + 2] = min(255, int(bb + (GLOW[2] - bb) * g + 0.5))
    rows.append(0)  # PNG filter type None
    rows.extend(row)

def chunk(tag, data):
    return (
        struct.pack(">I", len(data))
        + tag
        + data
        + struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff)
    )

ihdr = struct.pack(">IIBBBBB", WIDTH, HEIGHT, 8, 2, 0, 0, 0)
png = (
    b"\x89PNG\r\n\x1a\n"
    + chunk(b"IHDR", ihdr)
    + chunk(b"IDAT", zlib.compress(bytes(rows), level=6))
    + chunk(b"IEND", b"")
)
with open("/etc/greetd/wallpaper.png", "wb") as f:
    f.write(png)
PYEOF
    chmod 0644 "$GREETD_WALLPAPER"
    cp -f "$GREETD_WALLPAPER" "$WALLPAPER_USER"
fi

if [ "$TARGET_USER" != "root" ]; then
    chown "${TARGET_USER}:${TARGET_USER}" "${TARGET_HOME}/.local" "${TARGET_HOME}/.local/share"
    chown -R "${TARGET_USER}:${TARGET_USER}" "${TARGET_HOME}/.local/share/wallpapers"
fi

cat > /etc/greetd/environments << 'EOF'
niri-session
EOF
chmod 0644 /etc/greetd/environments

cat > /etc/greetd/gtkgreet.css << EOF
window {
    background-color: #2e3440;
    background-image: url("file://${GREETD_WALLPAPER}");
    background-size: cover;
    background-position: center;
    background-repeat: no-repeat;
    font-family: "Noto Sans CJK SC", "Maple Mono NF CN", "JetBrains Mono", sans-serif;
    font-size: 15px;
    color: #eceff4;
}

box#body {
    background-color: rgba(46, 52, 64, 0.88);
    border: 2px solid #88c0d0;
    border-radius: 14px;
    padding: 32px 40px;
    box-shadow: 0 12px 36px rgba(0, 0, 0, 0.55);
}

label#clock {
    font-size: 28px;
    font-weight: bold;
    color: #88c0d0;
    margin-bottom: 12px;
}

entry {
    background-color: #3b4252;
    color: #eceff4;
    border: 1px solid #4c566a;
    border-radius: 8px;
    padding: 8px 12px;
    min-width: 260px;
}

entry:focus {
    border-color: #88c0d0;
}

button,
combobox button {
    background-color: #434c5e;
    color: #eceff4;
    border: 1px solid #4c566a;
    border-radius: 8px;
    padding: 8px 16px;
}

button:hover,
combobox button:hover {
    background-color: #4c566a;
    border-color: #88c0d0;
}

button.suggested-action {
    background-color: #88c0d0;
    color: #2e3440;
    font-weight: bold;
    border-color: #88c0d0;
}

button.suggested-action:hover {
    background-color: #8fbcbb;
}

menu {
    background-color: #2e3440;
    color: #eceff4;
    border: 1px solid #4c566a;
    border-radius: 8px;
}

menuitem:hover {
    background-color: #434c5e;
    color: #88c0d0;
}
EOF
chmod 0644 /etc/greetd/gtkgreet.css

GREETD_USER="greetd"
if id -u greeter >/dev/null 2>&1; then
    GREETD_USER="greeter"
elif id -u _greetd >/dev/null 2>&1; then
    GREETD_USER="_greetd"
fi

cat > /etc/greetd/config.toml << EOF
[terminal]
vt = 7

[default_session]
command = "env GTK_THEME=adw-gtk3-dark cage -s -- gtkgreet -s /etc/greetd/gtkgreet.css"
user = "${GREETD_USER}"
EOF
chmod 0644 /etc/greetd/config.toml

# 幂等配置 greetd PAM 以支持 GNOME Keyring 登录自动解锁（优先复用 Fedora 自带的 /usr/lib/pam.d/greetd）
PAM_GREETD="/etc/pam.d/greetd"
PAM_VENDOR="/usr/lib/pam.d/greetd"
PAM_ACTIVE="$PAM_GREETD"

inject_pam_keyring() {
    python3 - "$1" << 'PYEOF'
import sys
from pathlib import Path

p = Path(sys.argv[1])
lines = p.read_text(encoding="utf-8").splitlines()
additions = [
    ("auth", "-auth       optional    pam_gnome_keyring.so"),
    ("password", "-password   optional    pam_gnome_keyring.so use_authtok"),
    ("session", "-session    optional    pam_gnome_keyring.so auto_start"),
]

for kind, entry in additions:
    last_idx = None
    for idx, line in enumerate(lines):
        stripped = line.lstrip().lstrip("-")
        if stripped.startswith(kind + " ") or stripped.startswith(kind + "\t"):
            last_idx = idx
    if last_idx is not None:
        lines.insert(last_idx + 1, entry)
    else:
        lines.append(entry)

p.write_text("\n".join(lines) + "\n", encoding="utf-8")
PYEOF
}

if [ ! -f "$PAM_GREETD" ] && [ -f "$PAM_VENDOR" ]; then
    if grep -q "pam_gnome_keyring.so" "$PAM_VENDOR"; then
        PAM_ACTIVE="$PAM_VENDOR"
    else
        cp -a "$PAM_VENDOR" "$PAM_GREETD"
        inject_pam_keyring "$PAM_GREETD"
        PAM_ACTIVE="$PAM_GREETD"
    fi
elif [ ! -f "$PAM_GREETD" ]; then
    cat > "$PAM_GREETD" << 'EOF'
#%PAM-1.0
auth       substack    system-auth
-auth       optional    pam_gnome_keyring.so
auth       include     postlogin

account    required    pam_sepermit.so
account    required    pam_nologin.so
account    include     system-auth

password   include     system-auth
-password   optional    pam_gnome_keyring.so use_authtok

session    required    pam_selinux.so close
session    required    pam_loginuid.so
session    required    pam_selinux.so open
session    optional    pam_keyinit.so force revoke
session    required    pam_namespace.so
session    include     system-auth
-session    optional    pam_gnome_keyring.so auto_start
session    include     postlogin
EOF
    PAM_ACTIVE="$PAM_GREETD"
elif ! grep -q "pam_gnome_keyring.so" "$PAM_GREETD"; then
    inject_pam_keyring "$PAM_GREETD"
fi

restorecon -Rv /etc/greetd 2>/dev/null || true
systemctl enable --force greetd.service
systemctl set-default graphical.target

echo "=== [4/5] 配置静默启动参数与亮度权限 (i2c-dev + video) ==="
grubby --update-kernel=ALL --args="quiet loglevel=3" 2>/dev/null || true

modprobe i2c-dev 2>/dev/null || true
echo "i2c-dev" > /etc/modules-load.d/i2c-dev.conf
groupadd -f i2c
usermod -aG i2c "$TARGET_USER" || true
if getent group video >/dev/null 2>&1; then
    usermod -aG video "$TARGET_USER" || true
fi
udevadm control --reload-rules 2>/dev/null || true
udevadm trigger --subsystem-match=i2c-dev 2>/dev/null || true

echo "=== [5/5] 安装检查 ==="
echo -n "niri           : "; command -v niri
echo -n "greetd.service : "; systemctl is-enabled greetd.service
echo -n "default target : "; systemctl get-default
echo -n "pipewire       : "; command -v pipewire || echo "未找到"
echo -n "pam keyring    : "; grep -q "pam_gnome_keyring.so" "$PAM_ACTIVE" && echo "已配置 (${PAM_ACTIVE})" || echo "未配置 (${PAM_ACTIVE})"
echo -n "user groups    : "; id -nG "$TARGET_USER"
echo ""
echo "第 1 部分（基础环境与 Niri）完成！下一步请运行：./02-install-noctalia.sh"
