#!/usr/bin/env bash
# ==============================================================================
# 00-setup-mirrors-proxy.sh
# 第 0 部分（可选）：配置 DNF 下载调优、国内镜像源（pip/uv/npm/bun/cargo/go/docker）
#                   与智能代理辅助函数（bash/zsh/fish/git/docker）
# 用法：
#   ./00-setup-mirrors-proxy.sh                         # 默认 127.0.0.1:17890
#   ./00-setup-mirrors-proxy.sh --host 192.168.189.1 --port 17890
#   ./00-setup-mirrors-proxy.sh --no-proxy              # 仅配国内镜像，不启用代理
#   （内部仅在修改 /etc 配置时调用 sudo，也可直接 sudo 运行）
# ==============================================================================
set -euo pipefail

PROXY_HOST="${PROXY_HOST:-127.0.0.1}"
PROXY_PORT="${PROXY_PORT:-17890}"
PROXY_SOCKS_PORT="${PROXY_SOCKS_PORT:-$PROXY_PORT}"
ENABLE_PROXY="${ENABLE_PROXY:-1}"

usage() {
    cat << 'EOF'
用法: 00-setup-mirrors-proxy.sh [选项]

选项:
  --host <ip/主机名>     代理服务器地址（默认: 127.0.0.1，环境变量: PROXY_HOST）
  --port <端口>          HTTP/HTTPS 代理端口（默认: 17890，环境变量: PROXY_PORT）
  --socks-port <端口>    SOCKS5 代理端口（默认同 --port，环境变量: PROXY_SOCKS_PORT）
  --no-proxy             仅配置 DNF 调优与国内镜像源，跳过代理配置
  -h, --help             显示此帮助信息
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        --host)
            [ $# -ge 2 ] || { echo "错误：--host 缺少参数"; exit 1; }
            PROXY_HOST="$2"
            shift 2
            ;;
        --port)
            [ $# -ge 2 ] || { echo "错误：--port 缺少参数"; exit 1; }
            PROXY_PORT="$2"
            shift 2
            ;;
        --socks-port)
            [ $# -ge 2 ] || { echo "错误：--socks-port 缺少参数"; exit 1; }
            PROXY_SOCKS_PORT="$2"
            shift 2
            ;;
        --no-proxy)
            ENABLE_PROXY=0
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "错误：未知参数 $1"
            usage
            exit 1
            ;;
    esac
done

if [ "${EUID:-$(id -u)}" -eq 0 ]; then
    TARGET_USER="${SUDO_USER:-root}"
    TARGET_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6)"
    SUDO_CMD=""
else
    TARGET_USER="$USER"
    TARGET_HOME="$HOME"
    SUDO_CMD="sudo"
fi

PROXY_HTTP="http://${PROXY_HOST}:${PROXY_PORT}"
PROXY_SOCKS="socks5://${PROXY_HOST}:${PROXY_SOCKS_PORT}"
NO_PROXY_LIST="localhost,127.0.0.1,::1,10.0.0.0/8,172.16.0.0/12,192.168.0.0/16,*.local,mirrors.tuna.tsinghua.edu.cn,mirrors.ustc.edu.cn,mirrors.aliyun.com,pypi.tuna.tsinghua.edu.cn,registry.npmmirror.com,rsproxy.cn,goproxy.cn,sum.golang.google.cn,docker.1ms.run,docker.xuanyuan.me,hub.rat.dev,docker.m.daocloud.io"

run_as_user() {
    if [ "${EUID:-$(id -u)}" -eq 0 ] && [ "$TARGET_USER" != "root" ]; then
        su -s /bin/bash "$TARGET_USER" -c "$1"
    else
        bash -c "$1"
    fi
}

proxy_reachable() {
    if [ "$PROXY_HOST" = "127.0.0.1" ] || [ "$PROXY_HOST" = "localhost" ]; then
        ss -tln 2>/dev/null | grep -q ":${PROXY_PORT} "
    else
        timeout 0.6 bash -c "exec 3<>/dev/tcp/${PROXY_HOST}/${PROXY_PORT}" 2>/dev/null
    fi
}

echo "=== [1/6] 配置 DNF 并行下载与超时调优 (/etc/dnf/dnf.conf) ==="
${SUDO_CMD} python3 - << 'PYEOF'
from pathlib import Path

p = Path("/etc/dnf/dnf.conf")
lines = p.read_text(encoding="utf-8").splitlines() if p.exists() else ["[main]"]
if not any(line.strip().lower() == "[main]" for line in lines):
    lines.insert(0, "[main]")

desired = {
    "fastestmirror": "True",
    "max_parallel_downloads": "10",
    "defaultyes": "True",
    "minrate": "50k",
    "timeout": "15",
}
seen = set()
out = []
for line in lines:
    s = line.strip()
    if "=" in s and not s.startswith("#"):
        k = s.split("=", 1)[0].strip()
        if k in desired:
            out.append(f"{k}={desired[k]}")
            seen.add(k)
            continue
    out.append(line)
for k, v in desired.items():
    if k not in seen:
        out.append(f"{k}={v}")
p.write_text("\n".join(out) + "\n", encoding="utf-8")
PYEOF

echo "=== [2/6] 配置开发语言国内镜像源 (pip / uv / npm / bun / cargo / go) ==="
mkdir -p \
    "${TARGET_HOME}/.config/pip" \
    "${TARGET_HOME}/.config/uv" \
    "${TARGET_HOME}/.npm-global" \
    "${TARGET_HOME}/.cargo"

cat > "${TARGET_HOME}/.config/pip/pip.conf" << 'EOF'
[global]
index-url = https://pypi.tuna.tsinghua.edu.cn/simple
extra-index-url = https://mirrors.aliyun.com/pypi/simple/
timeout = 30

[install]
trusted-host =
    pypi.tuna.tsinghua.edu.cn
    mirrors.aliyun.com
EOF

cat > "${TARGET_HOME}/.config/uv/uv.toml" << 'EOF'
[[index]]
url = "https://pypi.tuna.tsinghua.edu.cn/simple"
default = true
EOF

cat > "${TARGET_HOME}/.npmrc" << EOF
registry=https://registry.npmmirror.com
prefix=${TARGET_HOME}/.npm-global
EOF

cat > "${TARGET_HOME}/.bunfig.toml" << 'EOF'
[install]
registry = "https://registry.npmmirror.com"
EOF

cat > "${TARGET_HOME}/.cargo/config.toml" << 'EOF'
[source.crates-io]
replace-with = 'rsproxy-sparse'

[source.rsproxy-sparse]
registry = "sparse+https://rsproxy.cn/index/"

[registries.rsproxy]
index = "sparse+https://rsproxy.cn/index/"

[net]
git-fetch-with-cli = true
EOF

if command -v go >/dev/null 2>&1; then
    run_as_user "go env -w GOPROXY=https://goproxy.cn,direct GOSUMDB=sum.golang.google.cn" 2>/dev/null || true
fi

echo "=== [3/6] 写入 Shell 镜像环境变量与智能代理函数 (Bash / Zsh / Fish) ==="
mkdir -p "${TARGET_HOME}/.config/fish/conf.d"

if [ "$ENABLE_PROXY" -eq 1 ]; then
    cat > "${TARGET_HOME}/proxy.sh" << EOF
# 启用代理 (${PROXY_HTTP})，国内镜像与局域网保持直连
export http_proxy="${PROXY_HTTP}"
export https_proxy="${PROXY_HTTP}"
export all_proxy="${PROXY_SOCKS}"
export HTTP_PROXY="${PROXY_HTTP}"
export HTTPS_PROXY="${PROXY_HTTP}"
export ALL_PROXY="${PROXY_SOCKS}"
export no_proxy="${NO_PROXY_LIST}"
export NO_PROXY="${NO_PROXY_LIST}"

if command -v git >/dev/null 2>&1; then
    git config --global http.proxy "${PROXY_HTTP}"
    git config --global https.proxy "${PROXY_HTTP}"
fi
EOF

    cat > "${TARGET_HOME}/proxy_unset.sh" << 'EOF'
unset http_proxy https_proxy all_proxy HTTP_PROXY HTTPS_PROXY ALL_PROXY
if command -v git >/dev/null 2>&1; then
    git config --global --unset http.proxy 2>/dev/null || true
    git config --global --unset https.proxy 2>/dev/null || true
fi
EOF

    cat > "${TARGET_HOME}/.shell_mirrors_proxy.sh" << EOF
# Fedora China mirrors & smart proxy
export PATH="\$HOME/.local/bin:\$HOME/.npm-global/bin:\$HOME/.cargo/bin:\$HOME/.bun/bin:\$HOME/.deno/bin:\$HOME/go/bin:\$PATH"
export RUSTUP_DIST_SERVER="https://rsproxy.cn"
export RUSTUP_UPDATE_ROOT="https://rsproxy.cn/rustup"
export GOPROXY="https://goproxy.cn,direct"
export GOSUMDB="sum.golang.google.cn"
export no_proxy="${NO_PROXY_LIST}"
export NO_PROXY="${NO_PROXY_LIST}"

proxy_on() {
    source "\$HOME/proxy.sh"
    echo "代理已开启: ${PROXY_HTTP}"
}

proxy_off() {
    source "\$HOME/proxy_unset.sh"
    echo "代理已关闭"
}

proxy_status() {
    if [ -n "\${http_proxy:-}" ]; then
        echo "Shell 代理: \${http_proxy}"
    else
        echo "Shell 代理: 未开启"
    fi
    if command -v git >/dev/null 2>&1; then
        echo "Git 代理  : \$(git config --global --get http.proxy 2>/dev/null || echo '未设置')"
    fi
}

_proxy_reachable() {
    if [ "${PROXY_HOST}" = "127.0.0.1" ] || [ "${PROXY_HOST}" = "localhost" ]; then
        ss -tln 2>/dev/null | grep -q ":${PROXY_PORT} "
    else
        timeout 0.5 bash -c "exec 3<>/dev/tcp/${PROXY_HOST}/${PROXY_PORT}" 2>/dev/null
    fi
}

# 仅在代理端口可达时自动启用，避免无代理客户端时影响终端联网
if _proxy_reachable; then
    export http_proxy="${PROXY_HTTP}"
    export https_proxy="${PROXY_HTTP}"
    export all_proxy="${PROXY_SOCKS}"
    export HTTP_PROXY="${PROXY_HTTP}"
    export HTTPS_PROXY="${PROXY_HTTP}"
    export ALL_PROXY="${PROXY_SOCKS}"
fi
EOF

    cat > "${TARGET_HOME}/.config/fish/conf.d/proxy_mirrors.fish" << EOF
# Fedora China mirrors & smart proxy
set -gx RUSTUP_DIST_SERVER "https://rsproxy.cn"
set -gx RUSTUP_UPDATE_ROOT "https://rsproxy.cn/rustup"
set -gx GOPROXY "https://goproxy.cn,direct"
set -gx GOSUMDB "sum.golang.google.cn"
set -gx no_proxy "${NO_PROXY_LIST}"
set -gx NO_PROXY "${NO_PROXY_LIST}"

function proxy_on --description "Enable proxy (${PROXY_HTTP})"
    set -gx http_proxy "${PROXY_HTTP}"
    set -gx https_proxy "${PROXY_HTTP}"
    set -gx all_proxy "${PROXY_SOCKS}"
    set -gx HTTP_PROXY "${PROXY_HTTP}"
    set -gx HTTPS_PROXY "${PROXY_HTTP}"
    set -gx ALL_PROXY "${PROXY_SOCKS}"
    if type -q git
        git config --global http.proxy "${PROXY_HTTP}"
        git config --global https.proxy "${PROXY_HTTP}"
    end
    echo "代理已开启: ${PROXY_HTTP}"
end

function proxy_off --description "Disable proxy"
    set -e http_proxy https_proxy all_proxy HTTP_PROXY HTTPS_PROXY ALL_PROXY
    if type -q git
        git config --global --unset http.proxy 2>/dev/null; or true
        git config --global --unset https.proxy 2>/dev/null; or true
    end
    echo "代理已关闭"
end

function proxy_status --description "Show proxy status"
    if set -q http_proxy
        echo "Shell 代理: \$http_proxy"
    else
        echo "Shell 代理: 未开启"
    end
    if type -q git
        set -l gp (git config --global --get http.proxy 2>/dev/null)
        if test -n "\$gp"
            echo "Git 代理  : \$gp"
        else
            echo "Git 代理  : 未设置"
        end
    end
end

if test "${PROXY_HOST}" = "127.0.0.1" -o "${PROXY_HOST}" = "localhost"
    if ss -tln 2>/dev/null | string match -q "*:${PROXY_PORT} *"
        set -gx http_proxy "${PROXY_HTTP}"
        set -gx https_proxy "${PROXY_HTTP}"
        set -gx all_proxy "${PROXY_SOCKS}"
        set -gx HTTP_PROXY "${PROXY_HTTP}"
        set -gx HTTPS_PROXY "${PROXY_HTTP}"
        set -gx ALL_PROXY "${PROXY_SOCKS}"
    end
else if timeout 0.5 bash -c "exec 3<>/dev/tcp/${PROXY_HOST}/${PROXY_PORT}" 2>/dev/null
    set -gx http_proxy "${PROXY_HTTP}"
    set -gx https_proxy "${PROXY_HTTP}"
    set -gx all_proxy "${PROXY_SOCKS}"
    set -gx HTTP_PROXY "${PROXY_HTTP}"
    set -gx HTTPS_PROXY "${PROXY_HTTP}"
    set -gx ALL_PROXY "${PROXY_SOCKS}"
end
EOF
else
    cat > "${TARGET_HOME}/.shell_mirrors_proxy.sh" << EOF
# Fedora China mirrors (proxy disabled)
export PATH="\$HOME/.local/bin:\$HOME/.npm-global/bin:\$HOME/.cargo/bin:\$HOME/.bun/bin:\$HOME/.deno/bin:\$HOME/go/bin:\$PATH"
export RUSTUP_DIST_SERVER="https://rsproxy.cn"
export RUSTUP_UPDATE_ROOT="https://rsproxy.cn/rustup"
export GOPROXY="https://goproxy.cn,direct"
export GOSUMDB="sum.golang.google.cn"
export no_proxy="${NO_PROXY_LIST}"
export NO_PROXY="${NO_PROXY_LIST}"
EOF

    cat > "${TARGET_HOME}/.config/fish/conf.d/proxy_mirrors.fish" << EOF
# Fedora China mirrors (proxy disabled)
set -gx RUSTUP_DIST_SERVER "https://rsproxy.cn"
set -gx RUSTUP_UPDATE_ROOT "https://rsproxy.cn/rustup"
set -gx GOPROXY "https://goproxy.cn,direct"
set -gx GOSUMDB "sum.golang.google.cn"
set -gx no_proxy "${NO_PROXY_LIST}"
set -gx NO_PROXY "${NO_PROXY_LIST}"
EOF
fi

for rc in "${TARGET_HOME}/.bashrc" "${TARGET_HOME}/.zshrc"; do
    touch "$rc"
    if ! grep -qF '.shell_mirrors_proxy.sh' "$rc"; then
        printf '\n# Fedora China mirrors & smart proxy\n[ -f "$HOME/.shell_mirrors_proxy.sh" ] && source "$HOME/.shell_mirrors_proxy.sh"\n' >> "$rc"
    fi
done

echo "=== [4/6] 配置 Git 缓冲区与按可达性设置代理 ==="
GIT_PROXY_STATE="已跳过（--no-proxy）"
if command -v git >/dev/null 2>&1; then
    run_as_user "git config --global http.postBuffer 524288000"
    if [ "$ENABLE_PROXY" -eq 1 ]; then
        if proxy_reachable; then
            run_as_user "git config --global http.proxy '${PROXY_HTTP}' && git config --global https.proxy '${PROXY_HTTP}'"
            GIT_PROXY_STATE="已启用 (${PROXY_HTTP})"
        else
            GIT_PROXY_STATE="未自动设置（当前 ${PROXY_HOST}:${PROXY_PORT} 不可达，稍后可用 proxy_on 开启）"
        fi
    fi
else
    GIT_PROXY_STATE="未安装 git，已跳过"
fi

echo "=== [5/6] 配置 Docker 镜像与代理（仅在已安装 Docker 时生效） ==="
DOCKER_STATE="未安装 Docker，已跳过"
if command -v docker >/dev/null 2>&1 || systemctl list-unit-files docker.service >/dev/null 2>&1; then
    ${SUDO_CMD} mkdir -p /etc/docker
    ${SUDO_CMD} tee /etc/docker/daemon.json >/dev/null << 'EOF'
{
  "registry-mirrors": [
    "https://docker.1ms.run",
    "https://docker.xuanyuan.me",
    "https://hub.rat.dev",
    "https://docker.m.daocloud.io"
  ],
  "log-driver": "json-file",
  "log-opts": {
    "max-size": "50m",
    "max-file": "3"
  }
}
EOF
    if [ "$ENABLE_PROXY" -eq 1 ]; then
        ${SUDO_CMD} mkdir -p /etc/systemd/system/docker.service.d
        ${SUDO_CMD} tee /etc/systemd/system/docker.service.d/http-proxy.conf >/dev/null << EOF
[Service]
Environment="HTTP_PROXY=${PROXY_HTTP}"
Environment="HTTPS_PROXY=${PROXY_HTTP}"
Environment="NO_PROXY=${NO_PROXY_LIST}"
EOF
        DOCKER_STATE="已配置镜像与代理 (${PROXY_HTTP})"
    else
        DOCKER_STATE="已配置镜像（未配置代理）"
    fi
    ${SUDO_CMD} systemctl daemon-reload
    if systemctl is-active --quiet docker.service 2>/dev/null; then
        ${SUDO_CMD} systemctl restart docker.service 2>/dev/null || true
    fi
fi

echo "=== [6/6] 归还用户文件属主并输出配置摘要 ==="
if [ "${EUID:-$(id -u)}" -eq 0 ] && [ "$TARGET_USER" != "root" ]; then
    chown "${TARGET_USER}:${TARGET_USER}" \
        "${TARGET_HOME}/.config" \
        "${TARGET_HOME}/.shell_mirrors_proxy.sh" \
        "${TARGET_HOME}/.bashrc" \
        "${TARGET_HOME}/.zshrc" \
        "${TARGET_HOME}/.npmrc" \
        "${TARGET_HOME}/.bunfig.toml"
    chown -R "${TARGET_USER}:${TARGET_USER}" \
        "${TARGET_HOME}/.config/pip" \
        "${TARGET_HOME}/.config/uv" \
        "${TARGET_HOME}/.config/fish" \
        "${TARGET_HOME}/.cargo" \
        "${TARGET_HOME}/.npm-global"
    for f in "${TARGET_HOME}/proxy.sh" "${TARGET_HOME}/proxy_unset.sh"; do
        [ -f "$f" ] && chown "${TARGET_USER}:${TARGET_USER}" "$f"
    done
fi

echo ""
echo "第 0 部分（国内镜像源与智能代理）完成！"
echo "  DNF / pip / uv / npm / bun / cargo / go : 已配置国内镜像源与下载调优"
if [ "$ENABLE_PROXY" -eq 1 ]; then
    echo "  代理地址     : ${PROXY_HTTP} (SOCKS5: ${PROXY_SOCKS})"
    echo "  Git 代理     : ${GIT_PROXY_STATE}"
    echo "  常用命令     : proxy_on / proxy_off / proxy_status（重开终端后生效）"
else
    echo "  代理模式     : 已禁用（--no-proxy）"
fi
echo "  Docker       : ${DOCKER_STATE}"
echo "下一步请运行：sudo ./01-install-niri.sh"
