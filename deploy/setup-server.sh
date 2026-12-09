#!/usr/bin/env bash
# 星垠 · 服务器端部署编排（在云主机 root 执行一次，可重复运行）
#   源码应已 rsync 到 /opt/aliendia/src
# 自动识别 quadlet（podman ≥ 4.4，装到 /etc/containers/systemd）或经典 systemd 单元
set -euo pipefail

BASE=/opt/aliendia
SRC="$BASE/src"
cd "$SRC"

if [ "${1:-}" = "--from-tar" ] && [ -n "${2:-}" ]; then
    # 镜像 tar 模式（限速服务器用：镜像已在别处构建好传进来，跳过在线构建）
    echo "[deploy] 从 ${2} 导入镜像 ..."
    podman load -i "$2"
else
    TAG="localhost/aliendia:$(date +%Y%m%d-%H%M)"
    echo "[deploy] 构建镜像 $TAG ..."
    podman build -q -t "$TAG" -t localhost/aliendia:latest -f deploy/Containerfile .
fi

podman volume create aliendia_data >/dev/null 2>&1 || true
podman volume create aliendia_chrome >/dev/null 2>&1 || true

mkdir -p /srv/publish/bin /srv/publish/docs
# 容器内以 uid 1000（node）运行：共享目录与配置文件归它
chown -R 1000:1000 /srv/publish

if [ ! -f "$BASE/config.json" ]; then
    umask 077
    KEY=$(python3 -c "import secrets; print(secrets.token_hex(8))")
    cat > "$BASE/config.json" <<EOF
{
  "name": "星垠",
  "plugin": "local",
  "pluginDir": "extension",
  "bridge": "http://127.0.0.1:8765",
  "driver": "direct",
  "chromePort": 9333,
  "chromeProfile": "/app/chrome-profile",
  "rootPath": "/app/发布工程",
  "batches": [["bilibili", "douyin"], ["xhs", "channels"], ["zsz", "x"], ["youtube"], ["instagram"], ["kuaishou"]],
  "auto": ["zsz", "x", "youtube", "instagram"],
  "manual": ["bilibili", "douyin", "xhs", "channels", "kuaishou", "zhihu"],
  "keepAlive": ["channels"],
  "keepAliveMinutes": 60,
  "sampleHours": 6,
  "web": { "port": 8787, "host": "0.0.0.0", "key": "$KEY" }   // 容器里要绑 0.0.0.0，端口映射才够得着（新版默认只听 127.0.0.1）
}
EOF
    echo "[deploy] 已生成 $BASE/config.json（网页口令：$KEY）"
fi
chown 1000:1000 "$BASE/config.json" && chmod 600 "$BASE/config.json"

# OctoP 指挥通道用的包装脚本 + 技能手册（共享卷内）
install -m 755 deploy/bin/aliendia /srv/publish/bin/aliendia
cp -f skills/aliendia-publish/SKILL.md /srv/publish/docs/SKILL-aliendia-publish.md
# 再放一份进 OctoP 数据目录（若存在；宿主机路径各机不同，常见为 bind 目录）
for OCTOP_VOL in /data/alienvador/octop /data/containers/volumes/alienvador_data/_data; do
    [ -d "$OCTOP_VOL" ] && { mkdir -p "$OCTOP_VOL/skills/aliendia-publish"; install -m 644 skills/aliendia-publish/SKILL.md "$OCTOP_VOL/skills/aliendia-publish/SKILL.md"; }
done

# podman ≥ 4.4 用 quadlet，否则经典 systemd 单元
if podman systemdGEN 2>/dev/null || [ -d /etc/containers/systemd ]; then
    install -m 644 deploy/aliendia_data.volume deploy/aliendia_chrome.volume /etc/containers/systemd/
    install -m 644 deploy/aliendia.container /etc/containers/systemd/
    systemctl daemon-reload
    systemctl enable --now aliendia
else
    install -m 644 deploy/aliendia.service /etc/systemd/system/
    systemctl daemon-reload
    systemctl enable --now aliendia
fi

sleep 3
systemctl --no-pager --lines=3 status aliendia | head -6
echo "[deploy] 完成。容器：podman ps | grep aliendia-w；大屏：宿主机 127.0.0.1:8787"
