// 星垠发布助手（各平台填写引擎）在哪：
//   默认用本仓库自带的 extension/（plugin = 'local'）：专用 Chrome 启动时用 --load-extension 加载（见 chrome-shim.mjs），星垠直接读它的引擎。
//   config.plugin = 'store' 时改用专用 Chrome 里从 Chrome 应用商店装的那份（上游发布、Chrome 自动更新）。
import fs from 'node:fs'; import path from 'node:path'; import { fileURLToPath } from 'node:url';
import { config } from './feishu.mjs';
import { PROFILE } from './chrome-shim.mjs';

export const STORE_ID = 'eaaipbilkhibicihiollecmbpneikpnj';
export const STORE_URL = `https://chromewebstore.google.com/detail/${STORE_ID}`;

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
// 本地插件目录：config.pluginDir 没配就用自带的 extension/；相对路径一律相对仓库根目录
export function localDir() {
  const d = config.pluginDir || 'extension';
  return path.isAbsolute(d) ? d : path.join(ROOT, d);
}

const ver = (s) => s.split(/[._]/).map(Number);
const newer = (a, b) => { const x = ver(a), y = ver(b); for (let i = 0; i < Math.max(x.length, y.length); i++) if ((x[i] || 0) !== (x[i] || 0)) return (x[i] || 0) - (y[i] || 0); return 0; };
const usable = (d) => d && fs.existsSync(path.join(d, 'lib', 'publish.js'));

// 专用 Chrome 资料目录里商店版的最新版本目录（形如 Extensions/<id>/0.4.0_0）
export function storeDir() {
  const base = path.join(PROFILE, 'Default', 'Extensions', STORE_ID);
  let dirs = []; try { dirs = fs.readdirSync(base).filter(n => /^\d+(\.\d+)*_\d+$/.test(n)); } catch { return null; }
  const best = dirs.sort(newer).reverse().map(n => path.join(base, n)).find(usable);
  return best || null;
}

function versionOf(dir) { try { return JSON.parse(fs.readFileSync(path.join(dir, 'manifest.json'), 'utf8')).version; } catch { return null; } }

// 返回 { source: 'local' | 'store' | null, dir, version }
export function pluginInfo() {
  const local = usable(localDir()) ? localDir() : null;
  const store = storeDir();
  if (config.plugin === 'store') {
    if (store) return { source: 'store', dir: store, version: versionOf(store) };
    return local ? { source: 'local', dir: local, version: versionOf(local) } : { source: null };
  }
  if (local) return { source: 'local', dir: local, version: versionOf(local) };
  return store ? { source: 'store', dir: store, version: versionOf(store) } : { source: null };   // extension/ 没了但装过商店版：先接着用
}

export function pluginDir() {
  const p = pluginInfo();
  if (!p.dir) throw new Error(`找不到星垠发布助手：本仓库应带 extension/ 目录（config.plugin = "local"）；或把 config.plugin 设为 "store" 用应用商店版（${STORE_URL}）`);
  return p.dir;
}
