# 星垠发布助手（extension/）

星垠（aliendia）的发布引擎：Chrome 插件（Manifest V3）。把一期视频的标题、正文、封面和定时一次填进各平台上传页——**只填写、不发布**，国内平台最后一下由你自己点。

- 平台适配器在 `lib/platforms/`（B站 / 小红书 / 抖音 / 视频号 / YouTube / X / Instagram）
- 侧边栏（`sidepanel.html`）：视频分发（选工程 → 校验 → 一键填写）+ X 长文（Obsidian 笔记插入长文草稿）
- 中控（本仓库 `src/`）通过 `lib/publish.js` / `lib/bundle.js` 直接复用这里的引擎做校验和调度

## 怎么装进专用 Chrome

不用手动装。`config.json` 里 `"plugin": "local"`、`"pluginDir": "extension"`（默认），星垠启动专用 Chrome 时会带上 `--load-extension` 自动加载本目录。

手动调试：`chrome --load-extension=<本目录>`，或 Chrome「扩展程序 → 开发者模式 → 加载已解压」选本目录。

## 目录

```
manifest.json     MV3 清单
background.js     service worker：填写任务调度
sidepanel.*       侧边栏界面（video.js = 视频分发页，sidepanel.js = X 长文页）
lib/              引擎：publish.js（任务）/ bundle.js（校验）/ platforms/（各平台适配器）
tools/            开发与桥接脚本（bridge-server.mjs 由中控调用）
tests/            单元测试（node --test）
```

## 与上游的差异

本目录源自上游项目（见 NOTICE），做了白标改名，并移除了「AI 写文案」侧边栏入口（依赖上游作者的付费知识站服务）；写文案请用仓库根目录的发布 skill（`skills/aliendia-publish`）。
