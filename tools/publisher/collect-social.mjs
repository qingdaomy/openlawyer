// 通过浏览器会话采集抖音、视频号、小红书、快手的作品列表与指标，写入本地快照。
// 使用 OpenLawyer 专用浏览器配置目录，律师手动登录一次后即可复用登录态。
// 用法：node collect-social.mjs [--browser edge|chrome|...] [--no-launch]
import fs from 'fs';
import os from 'os';
import path from 'path';
import { connectPlatformBrowser } from './platform-browser.mjs';
import {
  parseXiaohongshu,
  parseWechat,
  parseKuaishou,
  parseDouyinWorkList,
  mergeDouyinMetrics,
  mergeSocialMetrics,
} from './social-parsers.mjs';

function parseArgs(argv) {
  const out = {};
  for (let i = 0; i < argv.length; i++) {
    const key = argv[i];
    if (!key.startsWith('--')) continue;
    if (key === '--no-launch') out.noLaunch = true;
    else if (key === '--browser') {
      out.browser = argv[i + 1];
      i++;
    } else {
      out[key.slice(2)] = argv[i + 1];
      i++;
    }
  }
  return out;
}

const args = parseArgs(process.argv.slice(2));
const outDir = path.join(os.homedir(), 'Library/Application Support/OpenLawyer');
const socialFile = path.join(outDir, 'social-metrics.json');
const douyinFile = path.join(outDir, 'douyin-metrics.json');

function readJSON(file, fallback) {
  try {
    return JSON.parse(fs.readFileSync(file, 'utf8'));
  } catch {
    return fallback;
  }
}

const previousSocial = readJSON(socialFile, { updatedAt: null, platforms: {} });
const previousDouyin = readJSON(douyinFile, { snapshots: [] });

let session;
try {
  session = await connectPlatformBrowser({
    browser: args.browser,
    launch: !args.noLaunch,
  });
} catch (error) {
  const code = error.code || 'BROWSER_UNAVAILABLE';
  const errorName = code === 'BROWSER_NOT_RUNNING'
    ? 'browser_not_running'
    : (code === 'BROWSER_NOT_INSTALLED' ? 'browser_not_installed' : 'CDP unavailable');
  console.log(JSON.stringify({
    ok: false,
    error: errorName,
    message: error.message || '无法连接浏览器会话',
    detail: String(error),
  }));
  process.exit(code === 'BROWSER_NOT_RUNNING' ? 4 : 3);
}

const context = session.browser.contexts()[0];
if (!context) {
  console.log(JSON.stringify({ ok: false, error: 'no_browser_context', message: '无法读取浏览器会话' }));
  process.exit(3);
}

const responseTargets = {
  xiaohongshu: {
    name: '小红书',
    url: 'https://creator.xiaohongshu.com/new/note-manager',
    match: '/api/galaxy/v2/creator/note/user/posted',
    parse: parseXiaohongshu,
    loginHints: ['扫码登录', '登录后发布', '手机号登录'],
  },
  wechat: {
    name: '视频号',
    url: 'https://channels.weixin.qq.com/platform/post/list',
    match: 'post/post_list',
    parse: parseWechat,
    loginHints: ['微信扫码登录', '扫码登录', '微信登录'],
  },
  kuaishou: {
    name: '快手',
    url: 'https://cp.kuaishou.com/article/manage/video',
    match: '/photo/list',
    parse: parseKuaishou,
    loginHints: ['扫码登录', '手机号登录', '验证码登录', '立即登录', '登录后查看'],
  },
};

async function looksLoggedOut(page, hints) {
  const url = page.url();
  if (/\/login\b|login\.html|passport\./i.test(url)) return true;
  const text = await page.locator('body').innerText({ timeout: 2500 }).catch(() => '');
  return hints.some((hint) => text.includes(hint));
}

async function collectByResponse(config) {
  const page = await context.newPage();
  page.setDefaultTimeout(6000);
  let captured = null;
  let responseError = '';
  page.on('response', async (response) => {
    if (!response.url().includes(config.match)) return;
    try {
      const body = await response.json();
      if (body && typeof body === 'object') captured = body;
    } catch (error) {
      responseError = String(error?.message || error).slice(0, 120);
    }
  });
  try {
    await page.goto(config.url, { waitUntil: 'domcontentloaded', timeout: 45000 });
    const started = Date.now();
    let checkedLogout = false;
    while (Date.now() - started < 7000 && !captured) {
      await page.waitForTimeout(500);
      if (!checkedLogout && Date.now() - started >= 1500) {
        checkedLogout = true;
        if (await looksLoggedOut(page, config.loginHints)) {
          return { items: null, error: '需要先登录' };
        }
      }
    }
    if (!captured) {
      if (await looksLoggedOut(page, config.loginHints)) return { items: null, error: '需要先登录' };
      return { items: null, error: responseError || '未获取到作品接口数据（可能需要登录或平台页面结构变化）' };
    }
    const items = config.parse(captured);
    if (items === null) return { items: null, error: '作品接口返回结构无法识别' };
    return { items };
  } catch (error) {
    return { items: null, error: `页面读取失败：${String(error?.message || error).slice(0, 100)}` };
  } finally {
    await page.close().catch(() => {});
  }
}

async function collectDouyin() {
  const page = await context.newPage();
  page.setDefaultTimeout(6000);
  try {
    await page.goto('https://creator.douyin.com/creator-micro/content/manage', {
      waitUntil: 'domcontentloaded',
      timeout: 60000,
    });
    await page.waitForTimeout(2200);
    if (await looksLoggedOut(page, ['扫码登录', '验证码登录', '手机号登录', '登录后发布'])) {
      return { items: null, error: '需要先登录' };
    }
    const result = await page.evaluate(async () => {
      try {
        const response = await fetch(
          'https://creator.douyin.com/janus/douyin/creator/pc/work_list?status=0&count=12&max_cursor=0&scene=star_atlas&device_platform=android&aid=1128',
          { credentials: 'include' }
        );
        const text = await response.text();
        let body = null;
        try { body = JSON.parse(text); } catch {}
        return { ok: response.ok, status: response.status, body, preview: body ? '' : text.slice(0, 80) };
      } catch (error) {
        return { ok: false, status: 0, body: null, preview: String(error?.message || error).slice(0, 100) };
      }
    });
    if (!result.ok || !result.body) {
      if (await looksLoggedOut(page, ['扫码登录', '验证码登录', '手机号登录'])) {
        return { items: null, error: '需要先登录' };
      }
      return { items: null, error: `作品接口返回异常（${result.status || '网络错误'}）${result.preview ? '：' + result.preview : ''}` };
    }
    if (result.body.status_code && result.body.status_code !== 0) {
      return { items: null, error: `抖音接口错误 ${result.body.status_code}` };
    }
    const items = parseDouyinWorkList(result.body);
    if (items === null) return { items: null, error: '抖音作品接口结构无法识别' };
    return { items };
  } catch (error) {
    return { items: null, error: `页面读取失败：${String(error?.message || error).slice(0, 100)}` };
  } finally {
    await page.close().catch(() => {});
  }
}

const now = Date.now();
const details = {};
const updated = [];
const failed = [];
const socialUpdates = {};
let douyinSuccess = false;

for (const [key, config] of Object.entries(responseTargets)) {
  const result = await collectByResponse(config);
  if (result.items !== null) {
    socialUpdates[key] = result.items;
    updated.push(`${config.name} ${result.items.length} 条`);
    details[key] = { ok: true, count: result.items.length };
  } else {
    const oldCount = previousSocial?.platforms?.[key]?.items?.length || 0;
    failed.push(`${config.name}（${result.error}）`);
    details[key] = { ok: false, error: result.error, keptPrevious: oldCount > 0, previousCount: oldCount };
  }
}

const douyinResult = await collectDouyin();
if (douyinResult.items !== null) {
  douyinSuccess = true;
  updated.push(`抖音 ${douyinResult.items.length} 条`);
  details.douyin = { ok: true, count: douyinResult.items.length };
} else {
  const prev = previousDouyin?.snapshots?.at?.(-1);
  const oldCount = prev?.items?.length || 0;
  failed.push(`抖音（${douyinResult.error}）`);
  details.douyin = { ok: false, error: douyinResult.error, keptPrevious: oldCount > 0, previousCount: oldCount };
}

try {
  if (Object.keys(socialUpdates).length > 0) {
    fs.mkdirSync(outDir, { recursive: true });
    const merged = mergeSocialMetrics(previousSocial, socialUpdates, now);
    fs.writeFileSync(socialFile, JSON.stringify(merged, null, 2));
  }
  if (douyinSuccess) {
    fs.mkdirSync(outDir, { recursive: true });
    const merged = mergeDouyinMetrics(previousDouyin, douyinResult.items, now);
    fs.writeFileSync(douyinFile, JSON.stringify(merged));
  }
} catch (error) {
  console.log(JSON.stringify({
    ok: false,
    error: 'write_failed',
    message: `写入本地快照失败：${String(error?.message || error)}`,
    details,
  }));
  process.exit(5);
}

const anyUpdated = updated.length > 0;
let message;
if (anyUpdated) {
  message = `采集完成：${updated.join('、')}`;
  if (failed.length) message += `；未更新：${failed.join('、')}（已保留旧数据）`;
} else {
  const hasPrevious = Object.values(details).some((d) => d.previousCount > 0);
  message = `未读取到新数据：${failed.join('、')}${hasPrevious ? '（已保留之前采集的数据）' : ''}。请先在浏览器窗口登录对应平台创作者中心后重试。`;
}

console.log(JSON.stringify({
  ok: true,
  anyUpdated,
  browser: session.key,
  browserName: session.cfg.name,
  updatedAt: now,
  message,
  details,
}));
process.exit(0);
