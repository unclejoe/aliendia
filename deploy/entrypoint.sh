#!/bin/sh
# 星垠容器入口：Xvfb 虚拟显示 + 轻量 WM + VNC(仅容器内) + noVNC 网页远程桌面(6080) + 主进程
set -e

Xvfb :99 -screen 0 1500x1000x24 -nolisten tcp &
fluxbox >/dev/null 2>&1 &
# VNC 只监听容器回环，由 websockify 转成网页接入
x11vnc -display :99 -rfbport 5900 -localhost -forever -shared -nopw >/dev/null 2>&1 &
websockify -D --web=/usr/share/novnc 0.0.0.0:6080 localhost:5900

sleep 1
exec "$@"
