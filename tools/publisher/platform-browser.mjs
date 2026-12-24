// 平台数据采集与发布共用的浏览器会话管理。
// 使用 OpenLawyer 专用配置目录启动本机 Chromium 浏览器并暴露本地 CDP，
// 律师在窗口中手动登录一次，登录态保存在本机，不保存账号密码。
import { chromium } from 'playwright-core';
import { spawn, execFileSync } from 'child_process';
import fs from 'fs';
import os from 'os';
import path from 'path';

const SUPPORT_DIR = path.join(os.homedir(), 'Library/Application Support/OpenLawyer');

export const BROWSERS = {
  edge: {
    name: 'Microsoft Edge',
    app: '/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge',
    profile: 'platform-edge',
    port: 9222,
    bundles: ['com.microsoft.edgemac'],
  },
  chrome: {
    name: 'Google Chrome',
    app: '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
    profile: 'platform-chrome',
    port: 9223,
    bundles: ['com.google.Chrome'],
  },
  brave: {
    name: 'Brave',
    app: '/Applications/Brave Browser.app/Contents/MacOS/Brave Browser',
    profile: 'platform-brave',
    port: 9224,
    bundles: ['com.brave.Browser'],
  },
  arc: {
    name: 'Arc',
    app: '/Applications/Arc.app/Contents/MacOS/Arc',
    profile: 'platform-arc',
    port: 9225,
    bundles: ['company.thebrowser.Browser'],
  },
  chromium: {
    name: 'Chromium',
    app: '/Applications/Chromium.app/Contents/MacOS/Chromium',
    profile: 'platform-chromium',
    port: 9226,
    bundles: ['org.chromium.Chromium'],
  },
  vivaldi: {
    name: 'Vivaldi',
    app: '/Applications/Vivaldi.app/Contents/MacOS/Vivaldi',
    profile: 'platform-vivaldi',
    port: 9227,
    bundles: ['com.vivaldi.Vivaldi'],
  },
  opera: {
    name: 'Opera',
    app: '/Applications/Opera.app/Contents/MacOS/Opera',
    profile: 'platform-opera',
    port: 9228,
    bundles: ['com.operasoftware.Opera'],
  },
};
const BROWSER_PRIORITY = ['edge', 'chrome', 'brave', 'arc', 'chromium', 'vivaldi', 'opera'];
const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

function browserAppPath(cfg) {
  if (fs.existsSync(cfg.app)) return cfg.app;
  const alt = cfg.app.replace('/Applications/', path.join(os.homedir(), 'Applications') + '/');
  return fs.existsSync(alt) ? alt : null;
}

export function browserInstalled(key) {
  const cfg = BROWSERS[key];
  return Boolean(cfg && browserAppPath(cfg));
}

function detectDefaultBrowserKey() {
  try {
    const out = execFileSync('/usr/bin/defaults', [
      'read',
      'com.apple.LaunchServices/com.apple.launchservices.secure',
      'LSHandlers',
    ], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] });
    const blocks = out.split(/\},\s*\{/);
    for (const block of blocks) {
      if (!/LSHandlerURLScheme\s*=\s*"?https"?;?/.test(block)) continue;
      const m = block.match(/LSHandlerRole(?:All|Viewer)\s*=\s*"?([^";\n]+)"?;/);
      if (!m) continue;
      const bundle = m[1].trim();
      for (const key of BROWSER_PRIORITY) {
        if ((BROWSERS[key].bundles || []).includes(bundle)) return key;
      }
    }
  } catch {}
  return null;
}

export function resolveBrowserKey(requested) {
  const value = String(requested || process.env.OPENLAWYER_PLATFORM_BROWSER || 'system').trim().toLowerCase();
  if (value && !['system', 'default', 'auto'].includes(value)) {
    if (!BROWSERS[value]) throw new Error(`不支持的浏览器：${value}`);
    if (!browserInstalled(value)) throw new Error(`未检测到 ${BROWSERS[value].name}，请安装后再试`);
    return value;
  }
  const defaultKey = detectDefaultBrowserKey();
  if (defaultKey && browserInstalled(defaultKey)) return defaultKey;
  for (const key of BROWSER_PRIORITY) {
    if (browserInstalled(key)) return key;
  }
  throw new Error('未检测到可用浏览器。请安装 Microsoft Edge、Google Chrome、Brave、Arc 或 Chromium 之一');
}

function errorWithCode(message, code) {
  const err = new Error(message);
  err.code = code;
  return err;
}

async function tryConnect(cdp) {
  try {
    return await chromium.connectOverCDP(cdp);
  } catch {
    return null;
  }
}

/**
 * 连接或启动 OpenLawyer 专用浏览器会话。
 * launch=false 时只连接已运行会话（用于后台自动检测/采集，不主动弹窗）。
 */
export async function connectPlatformBrowser({ browser = 'system', launch = true, url = '', timeoutMs = 15000 } = {}) {
  let key;
  try {
    key = resolveBrowserKey(browser);
  } catch (error) {
    throw errorWithCode(error.message, 'BROWSER_NOT_INSTALLED');
  }
  const cfg = BROWSERS[key];
  const appPath = browserAppPath(cfg);
  if (!appPath) throw errorWithCode(`未检测到 ${cfg.name}，请安装后再试`, 'BROWSER_NOT_INSTALLED');
  const profileDir = path.join(SUPPORT_DIR, cfg.profile);
  const cdp = `http://127.0.0.1:${cfg.port}`;

  let connection = await tryConnect(cdp);
  let launched = false;
  if (!connection) {
    if (!launch) {
      throw errorWithCode(`浏览器会话未启动（${cfg.name}）。请先点击「打开创作者中心」完成登录，OpenLawyer 会自动使用独立浏览器会话。`, 'BROWSER_NOT_RUNNING');
    }
    fs.mkdirSync(profileDir, { recursive: true });
    const browserArgs = [
      `--remote-debugging-port=${cfg.port}`,
      `--user-data-dir=${profileDir}`,
      '--no-first-run',
      '--no-default-browser-check',
      '--disable-features=msEdgeFirstRunExperience',
    ];
    if (url) browserArgs.push(url);
    spawn(appPath, browserArgs, { detached: true, stdio: 'ignore' }).unref();
    launched = true;
    const deadline = Date.now() + timeoutMs;
    while (Date.now() < deadline) {
      await sleep(600);
      connection = await tryConnect(cdp);
      if (connection) break;
    }
    if (!connection) {
      throw errorWithCode(`无法连接 ${cfg.name} 浏览器会话，请确认浏览器窗口已打开后重试`, 'BROWSER_LAUNCH_FAILED');
    }
  }
  return { key, cfg, appPath, profileDir, cdp, browser: connection, launched };
}

export { SUPPORT_DIR };
