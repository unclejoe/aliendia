# 星垠 · 云上部署方案（Debian 13 + Podman + OctoP 集成）

> 目标：星垠跑在云主机容器里，由同机的 OctoP 智能体专家指挥（备素材、进计划、发起分发、盯状态），人只做两件事：首次登录各平台、国内四家的最后一下「发布」点击。

## 0. 架构总览

```
Debian 13 云主机（rootless Podman，普通用户 app）
┌─────────────────────────────────────────────────────────────┐
│  ┌──────────────────────┐        ┌───────────────────────┐  │
│  │ 容器 octop           │        │ 容器 aliendia-w       │  │
│  │ 智能体专家（AI 终端） │──指挥──▶│ Xvfb :99              │  │
│  │  · 挂 podman socket  │ exec   │  └ Chromium(CDP 9333) │  │
│  │  · 挂 aliendia skill │        │     └ 星垠发布助手插件 │  │
│  │  · 挂共享发布卷(写)   │        │ node hub.mjs daemon   │  │
│  └──────────┬───────────┘        │  ├ Web 大屏 :8787     │  │
│             │   共享卷            │  └ noVNC :6080(登录/点发布)│
│             ▼                    └──────────┬────────────┘  │
│  /srv/publish（每期工程：成片/封面/publish.json，双向可写）    │
└──────────────────────────┬──────────────────┬───────────────┘
                     反向代理(TLS)        建议仅私网(Tailscale/WireGuard)
                           ▼                   ▼
                    手机/电脑看大屏         人工位：扫码登录、点「发布」
```

三条通道：
1. **指挥通道**：OctoP 专家 → rootless podman socket → `podman exec aliendia-w node src/hub.mjs …`（用包装脚本 `aliendia`）
2. **素材通道**：共享卷 `/srv/publish`，专家写文案和 `publish.json`，星垠读
3. **知识通道**：`skills/aliendia-publish/SKILL.md` 挂进 OctoP，作为专家的操作手册

## 1. 上云前必须接受的三个现实

1. **IP 风控**：国内四家（B站/抖音/小红书/视频号）对数据中心 IP 的登录风控明显严于家宽。选**国内云地域（如腾讯云上海/广州）**；首次登录尽量挑常用时段，触发验证就 noVNC 里过验证码。账号本身有常用登录地的话，风险更低。
2. **海外平台连通**：国内云主机直连不了 X / YouTube / Instagram。需要给容器里的 Chromium 配代理（见 §7 可选补丁 `ALIENDIA_CHROME_PROXY`），或接受暂时只跑国内四家（`config.json` 里把海外平台从 batches/auto/manual 去掉）。
3. **人工位**：设计上国内四家「填好就停、最后一下你自己点」——云端化后这个动作发生在 noVNC 远程桌面里（大屏会飞书提醒你该点了）。这不是缺陷，是风控护栏。

## 2. aliendia 容器

### Containerfile

```dockerfile
FROM docker.io/library/node:22-slim

RUN apt-get update && apt-get install -y --no-install-recommends \
      chromium fonts-noto-cjk fonts-noto-color-emoji \
      xvfb fluxbox x11vnc novnc websockify \
      ca-certificates git curl tini \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY . /app
RUN mkdir -p /app/data /app/chrome-profile /app/发布工程 && chown -R node:node /app

USER node
ENV DISPLAY=:99 \
    HOME=/app \
    Chromium_ARGS=""   # 预留
EXPOSE 8787 6080

ENTRYPOINT ["/usr/bin/tini", "--", "/app/deploy/entrypoint.sh"]
CMD ["node", "src/hub.mjs", "daemon"]
```

### deploy/entrypoint.sh

```bash
#!/bin/sh
set -e
Xvfb :99 -screen 0 1500x1000x24 -nolisten tcp &
fluxbox >/dev/null 2>&1 &                # 轻量 WM，避免 Chromium 弹窗异常
x11vnc -display :99 -rfbport 5900 -localhost -forever -shared -nopw &   # 仅容器内
websockify --web=/usr/share/novnc 6080 localhost:5900 &                 # noVNC 网页远程桌面
exec "$@"
```

要点：
- Chromium **有头**跑在 Xvfb 上（不用 `--headless`）：扫码登录、点发布、风控表现都最接近真人环境；`chrome-shim.mjs` 已适配 `/usr/bin/chromium`，`--load-extension` 自动加载自带插件
- `noVNC`（6080）是唯一人工入口，**不要直接暴露公网**（见 §5）
- 时区：`podman run` 加 `-e TZ=Asia/Shanghai`（apt 装 `tzdata`）

### 卷与配置

| 卷 | 容器内路径 | 说明 |
|---|---|---|
| `aliendia-data` | `/app/data` | SQLite、日志、会话 |
| `aliendia-chrome` | `/app/chrome-profile` | **各平台登录态（命根子）**，定期备份 |
| bind `/srv/publish` | `/app/发布工程` | 与 OctoP 共享，双方可写 |
| bind `/srv/aliendia/config.json` | `/app/config.json` | `chmod 600`，含 web.key |

`config.json` 云端版差异：`chromeProfile` 用默认 `/app/chrome-profile`、`rootPath=/app/发布工程`、删 `nasUrl`、`web.login` 配飞书验证码（远程手机打开免带 key）、建议开 `widgetToken` 手机小组件。

## 3. 编排（Podman Quadlet，systemd 用户服务）

`~/.config/containers/systemd/aliendia.container`：

```ini
[Unit]
Description=aliendia (星垠)

[Container]
ContainerName=aliendia-w
Image=localhost/aliendia:latest
AutoUpdate=registry
Exec=node src/hub.mjs daemon
Environment=TZ=Asia/Shanghai
#Environment=ALIENDIA_CHROME_PROXY=http://代理:7890   # 需要海外平台时打开
PublishPort=127.0.0.1:8787:8787
# noVNC 只绑回环，经反代/Tailscale 访问：
PublishPort=127.0.0.1:6080:6080
Volume=aliendia-data.volume:/app/data
Volume=aliendia-chrome.volume:/app/chrome-profile
Volume=/srv/publish:/app/发布工程
Volume=/srv/aliendia/config.json:/app/config.json:Z
SecurityLabelType:none

[Service]
Restart=always

[Install]
WantedBy=default.target
```

（`aliendia-data.volume` / `aliendia-chrome.volume` 两个 `.volume` 单元同名声明；`systemctl --user daemon-reload && systemctl --user start aliendia`）

这样云主机重启 → systemd 用户服务自动拉起（linger：`loginctl enable-linger app`），等价于原 macOS 的 launchd。

## 4. OctoP 集成

### 4.1 指挥通道（专家怎么操作星垠）

推荐 **rootless podman socket**（两容器同属一个信任域）：

```bash
# 宿主机（用户 app）：常驻 podman REST 服务
systemctl --user enable --now podman.socket
```

OctoP 容器挂载 `/run/user/<UID>/podman/podman.sock`，专家侧预装 podman 远程客户端（OctoP 镜像若不便改，用派生镜像加一行 `apt/dnf install podman`），并设 `CONTAINER_HOST=unix:///run/podman/podman.sock`。

给专家一个**包装脚本**（放共享卷 `/srv/publish/bin/aliendia`，OctoP 容器内 PATH 可见），把所有操作收敛成一条命令：

```bash
#!/bin/sh
# 用法: aliendia <hub 子命令...>   如 aliendia plan /srv/publish/第5期
exec podman exec -w /app aliendia-w node src/hub.mjs "$@"
```

专家常用动作 → 命令对照：

| 动作 | 命令 |
|---|---|
| 写好素材后生成工程并校验 | `aliendia make /srv/publish/素材.md /srv/publish/第N期`（即 `tools/make-publish` + validate） |
| 进分发计划 | `aliendia plan /srv/publish/第N期` |
| 到点发起填写 | `aliendia run /srv/publish/第N期` |
| 看状态 / 取链接 | `aliendia status` / `aliendia sync <id>` |
| 体检 | `aliendia doctor` |

### 4.2 素材通道

`/srv/publish` 双容器可写。专家按 SKILL.md 规范写 `发布素材.md`，调用 wrapper 生成 `publish.json`（复用 `extension/lib/bundle.js` 的校验），成片/封面由你上传（scp / 对象存储中转脚本均可，大文件不经过 OctoP）。

### 4.3 知识通道

把 `skills/aliendia-publish/SKILL.md` 挂载进 OctoP（或粘进专家的知识库），并在专家的提示词里写明：

> 你是发布运营专家。操作星垠一律通过 `aliendia` 包装脚本，流程、字段规范、各平台禁忌见 aliendia-publish 技能文档；不确定时先 `aliendia status` 再动手。

### 4.4 备选：SSH 方式（更保守）

不给 socket，OctoP 容器里放一把仅限宿主机的 SSH key，专家 `ssh app@host podman exec …`。隔离更好，多一层配置；podman socket 方式足够时优先 socket。

## 5. 访问与安全清单

- **大屏 8787**：反代（Caddy/nginx）+ TLS；`web.login=feishu` 手机免 key；`web.key` 仍然保留兜底
- **noVNC 6080**：只绑 127.0.0.1，经 **Tailscale/WireGuard 私网**访问（强烈建议整台机进 Tailscale，8787/6080 全走私网，公网零暴露）
- **podman socket**：只给同 UID 的 OctoP 容器；OctoP 容器加 `--security-opt no-new-privileges`
- **chrome-profile 卷**：等于各平台登录态明文，备份加密（restic/borg 到对象存储）
- 云防火墙/安全组：默认只放 SSH（改端口+key）+ 反代 443

## 6. 首次上线 checklist

1. 宿主机建用户 `app`，`loginctl enable-linger app`
2. `podman build -t localhost/aliendia -f deploy/Containerfile .`
3. 建 `/srv/publish`、`/srv/aliendia/config.json`（rootPath=/app/发布工程，含 web.key）
4. `systemctl --user start aliendia`，看日志 `journalctl --user -u aliendia`
5. 浏览器开 `https://域名/`（或 Tailscale IP:8787）确认大屏
6. **noVNC 首次登录**：逐平台扫码（这步只有你能做）；`aliendia doctor` 全绿
7. 挂 podman socket + wrapper + SKILL.md 给 OctoP，专家说「`aliendia status`」验证指挥通道
8. 拿一期往期工程（或手写最小 publish.json）走一遍 `plan → run → sync`
9. 飞书机器人 webhook 填进 config.json（通知/远程验证码都靠它）
10. 备份 cron：data 卷 + chrome-profile 卷 + config

## 7. 需要的小补丁（仓库侧，可立即做）

1. **`ALIENDIA_CHROME_PROXY`**：`chrome-shim.mjs` 启动参数追加 `--proxy-server=$ALIENDIA_CHROME_PROXY`——国内云机上 X/YouTube/Instagram 的唯一通路
2. **X 长文工具的 Linux 兼容**（`x-article-quote.mjs` 里 `caffeinate` 仅 macOS，云端用不到可忽略；用到再改成 `systemd-run` 或直接 no-op）
3. daemon 里 NAS 自动挂载（osascript）在 Linux 自动跳过、rootPath 可读即视为正常——**已兼容，无需改**

## 8. 已知边界

- OctoP 侧需要能装/带 podman 客户端；若其镜像封闭不可派生，退到 §4.4 SSH 方式
- 云带宽上传视频按量计费，成片尽量本地剪好再传，容器内不做转码
- 单机单账号模型：星垠是单用户设计，不要多账号混跑同一个 chrome-profile
