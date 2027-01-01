#!/usr/bin/env bash
# ==============================================================================
# 02-install-dux-shell.sh
# 第 2 部分（替代方案）：卸载 Noctalia，从源码编译安装 Dux Modular Shell (dms)
#   - 默认使用 HTTPS 克隆 duxlabs-dev/dux-shell（兼容无 GitHub SSH 密钥的纯净系统）
#   - 若本机已配置 GitHub SSH 密钥，可覆盖：
#       DUX_SHELL_REPO=git@github.com:duxlabs-dev/dux-shell.git ./02-install-dux-shell.sh
# 用法：./02-install-dux-shell.sh（内部仅在安装/卸载系统包与写入系统目录时调用 sudo，也可直接 sudo 运行）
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
DUX_SHELL_REPO="${DUX_SHELL_REPO:-https://github.com/duxlabs-dev/dux-shell.git}"
BUILD_SRC="${DUX_SHELL_SRC:-${TARGET_HOME}/.cache/dux-shell-src}"

run_as_user() {
    if [ "${EUID:-$(id -u)}" -eq 0 ] && [ "$TARGET_USER" != "root" ]; then
        su -s /bin/bash "$TARGET_USER" -c "$1"
    else
        bash -c "$1"
    fi
}

echo "=== [1/5] 卸载 Noctalia（如已安装） ==="
pkill -x noctalia 2>/dev/null || true
if rpm -q noctalia >/dev/null 2>&1; then
    ${SUDO_CMD} dnf remove -y noctalia
    echo "已卸载 noctalia。"
else
    echo "未检测到 noctalia RPM 包，跳过卸载。"
fi

echo "=== [2/5] 安装 dux-shell 与 dux-qt-runtime 的运行及编译依赖 ==="
${SUDO_CMD} dnf install -y \
    accountsservice \
    qt6-qtwayland \
    qt6-qtsvg \
    qt6-qtmultimedia \
    qt6-qtdeclarative \
    git-core \
    make \
    cmake \
    gcc-c++ \
    ninja-build \
    pkgconf-pkg-config \
    golang \
    curl \
    tar \
    qt6-qtbase-devel \
    qt6-qtbase-private-devel \
    qt6-qtdeclarative-devel \
    qt6-qtwayland-devel \
    qt6-qtshadertools-devel \
    cli11-devel \
    spirv-tools \
    vulkan-headers \
    wayland-devel \
    wayland-protocols-devel \
    mesa-libEGL-devel \
    mesa-libgbm-devel \
    glib2-devel \
    libdrm-devel \
    pipewire-devel \
    pam-devel \
    polkit-devel \
    libxcb-devel \
    libxkbcommon-devel \
    libzstd-devel

# Qt 6.9+ / 6.12 若拆分了独立 private-devel 包则一并安装（非致命）
${SUDO_CMD} dnf install -y qt6-qtdeclarative-private-devel qt6-qtwayland-private-devel 2>/dev/null || true

# 安装 Papirus-Dark 图标主题（替代 DMS 默认的内置 fallback SVG 图标）
${SUDO_CMD} dnf install -y papirus-icon-theme papirus-icon-theme-dark 2>/dev/null || true

${SUDO_CMD} systemctl enable --now accounts-daemon.service 2>/dev/null || true

echo "=== [3/5] 克隆/更新 dux-shell 源码（含子模块） ==="
if [ -d "${BUILD_SRC}/.git" ]; then
    echo "检测到已有源码目录 ${BUILD_SRC}，正在更新..."
    run_as_user "git -C '${BUILD_SRC}' pull --ff-only && git -C '${BUILD_SRC}' submodule update --init --recursive --depth 1"
else
    mkdir -p "$(dirname "$BUILD_SRC")"
    if [ "${EUID:-$(id -u)}" -eq 0 ] && [ "$TARGET_USER" != "root" ]; then
        chown "${TARGET_USER}:${TARGET_USER}" "$(dirname "$BUILD_SRC")"
    fi
    run_as_user "git clone --recurse-submodules --depth 1 --shallow-submodules '${DUX_SHELL_REPO}' '${BUILD_SRC}'"
fi

echo "=== [4/5] 编译并安装 dms（内嵌 QML UI + libdux-qt-runtime.so.0） ==="
run_as_user "GOTOOLCHAIN=auto make -C '${BUILD_SRC}/core' QTRUNTIME=1 QTRUNTIME_CRASH=OFF PREFIX=/usr/local build"

${SUDO_CMD} make -C "${BUILD_SRC}/core" PREFIX=/usr/local install

# 安装 systemd user service 并修正 ExecStart 路径为 /usr/local/bin/dms
if [ -f "${BUILD_SRC}/assets/systemd/dms.service" ]; then
    ${SUDO_CMD} install -Dm644 "${BUILD_SRC}/assets/systemd/dms.service" /usr/lib/systemd/user/dms.service
    ${SUDO_CMD} sed -i 's|^ExecStart=/usr/bin/dms|ExecStart=/usr/local/bin/dms|' /usr/lib/systemd/user/dms.service
fi

# 安装 desktop 文件与图标
${SUDO_CMD} install -d /usr/local/share/applications /usr/local/share/icons/hicolor/scalable/apps
for df in dms-open.desktop dev.duxlabs.shell.desktop dev.duxlabs.shell.notepad.desktop; do
    if [ -f "${BUILD_SRC}/assets/${df}" ]; then
        ${SUDO_CMD} install -Dm644 "${BUILD_SRC}/assets/${df}" "/usr/local/share/applications/${df}"
    fi
done
if [ -f "${BUILD_SRC}/assets/dev.duxlabs.shell.svg" ]; then
    ${SUDO_CMD} install -Dm644 "${BUILD_SRC}/assets/dev.duxlabs.shell.svg" /usr/local/share/icons/hicolor/scalable/apps/dev.duxlabs.shell.svg
fi

# 安装 Polkit 规则（自动时区等）
if [ -f "${BUILD_SRC}/assets/polkit/dev.duxlabs.shell.rules" ]; then
    ${SUDO_CMD} install -Dm644 "${BUILD_SRC}/assets/polkit/dev.duxlabs.shell.rules" /usr/share/polkit-1/rules.d/dev.duxlabs.shell.rules
fi

# 生成 Shell 自动补全（非致命）
${SUDO_CMD} install -d /usr/share/bash-completion/completions /usr/share/zsh/site-functions /usr/share/fish/vendor_completions.d
/usr/local/bin/dms completion bash 2>/dev/null | ${SUDO_CMD} tee /usr/share/bash-completion/completions/dms >/dev/null || true
/usr/local/bin/dms completion zsh 2>/dev/null | ${SUDO_CMD} tee /usr/share/zsh/site-functions/_dms >/dev/null || true
/usr/local/bin/dms completion fish 2>/dev/null | ${SUDO_CMD} tee /usr/share/fish/vendor_completions.d/dms.fish >/dev/null || true

echo "=== [5/5] 启用 Niri 随会话启动 dms.service、配置 Papirus-Dark 图标映射并同步壁纸 ==="
mkdir -p \
    "${TARGET_HOME}/.local/share/wallpapers" \
    "${TARGET_HOME}/.config/systemd/user/niri.service.wants" \
    "${TARGET_HOME}/.config/dms"

for wp in "${SCRIPT_DIR}"/wallpaper*.{jpg,jpeg,png,webp}; do
    if [ -f "$wp" ]; then
        cp -f "$wp" "${TARGET_HOME}/.local/share/wallpapers/$(basename "$wp")"
    fi
done

if [ -f /usr/lib/systemd/user/dms.service ]; then
    ln -sfn /usr/lib/systemd/user/dms.service "${TARGET_HOME}/.config/systemd/user/niri.service.wants/dms.service"
fi

# 将 DMS 5 个内置应用图标（设置/系统进程/记事本/取色器/二维码）映射到 Papirus-Dark
PAPIRUS_SRC="/usr/share/icons/Papirus-Dark/64x64/apps"
PAPIRUS_DST="${TARGET_HOME}/.local/share/icons/Papirus-Dark/64x64/apps"
if [ -d "$PAPIRUS_SRC" ]; then
    mkdir -p "$PAPIRUS_DST"
    [ -e "$PAPIRUS_SRC/utilities-system-monitor.svg" ] && ln -sfn "$(readlink -f "$PAPIRUS_SRC/utilities-system-monitor.svg")" "$PAPIRUS_DST/dev.duxlabs.shell.sysmon.svg"
    [ -e "$PAPIRUS_SRC/preferences-system.svg" ] && ln -sfn "$(readlink -f "$PAPIRUS_SRC/preferences-system.svg")" "$PAPIRUS_DST/dev.duxlabs.shell.settings.svg"
    [ -e "$PAPIRUS_SRC/accessories-text-editor.svg" ] && ln -sfn "$(readlink -f "$PAPIRUS_SRC/accessories-text-editor.svg")" "$PAPIRUS_DST/dev.duxlabs.shell.notepad.svg"
    for c in kcolorchooser gcolor3 color-picker preferences-desktop-color; do
        if [ -e "$PAPIRUS_SRC/${c}.svg" ]; then
            ln -sfn "$(readlink -f "$PAPIRUS_SRC/${c}.svg")" "$PAPIRUS_DST/dev.duxlabs.shell.colorpicker.svg"
            break
        fi
    done
    for c in qrca qr-code preferences-system-network-share applications-internet; do
        if [ -e "$PAPIRUS_SRC/${c}.svg" ]; then
            ln -sfn "$(readlink -f "$PAPIRUS_SRC/${c}.svg")" "$PAPIRUS_DST/dev.duxlabs.shell.qr.svg"
            break
        fi
    done

    python3 - "${TARGET_HOME}/.config/dms/settings.json" << 'PYEOF'
import json
import sys
from pathlib import Path

p = Path(sys.argv[1])
p.parent.mkdir(parents=True, exist_ok=True)
data = json.loads(p.read_text(encoding="utf-8")) if p.exists() else {}
data["iconThemeDark"] = "Papirus-Dark"
if "iconThemeLight" in data:
    data["iconThemeLight"] = "Papirus"
p.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
PYEOF
fi

if [ "${EUID:-$(id -u)}" -eq 0 ] && [ "$TARGET_USER" != "root" ]; then
    chown "${TARGET_USER}:${TARGET_USER}" "${TARGET_HOME}/.config" "${TARGET_HOME}/.local" "${TARGET_HOME}/.local/share"
    chown -R "${TARGET_USER}:${TARGET_USER}" \
        "${TARGET_HOME}/.config/systemd" \
        "${TARGET_HOME}/.config/dms" \
        "${TARGET_HOME}/.local/share/wallpapers" \
        "${TARGET_HOME}/.local/share/icons" \
        "${BUILD_SRC}"
fi

if [ "${EUID:-$(id -u)}" -ne 0 ] && [ -S "/run/user/$(id -u)/bus" ]; then
    systemctl --user daemon-reload 2>/dev/null || true
fi

echo ""
echo "第 2 部分（编译安装 Dux Modular Shell / dms）完成！"
echo -n "dms 版本："; /usr/local/bin/dms --version 2>/dev/null || command -v dms
echo "下一步请运行：./03-install-plugins.sh（若已安装过则直接运行 ./04-configure-other.sh）"
