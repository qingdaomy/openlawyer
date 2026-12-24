// 多平台发布适配器：抖音之外的视频号、小红书、快手。
// 使用与抖音相同的 Edge + CDP 会话，不保存账号密码。
//
// 用法：
//   node multi-publish.mjs --platform xiaohongshu --dry-run
//   node multi-publish.mjs --platform wechat --check
//   node multi-publish.mjs --platform kuaishou --video /path/a.mp4 --title "标题" --desc "描述"
//   加 --confirm 才会点击最终发布；默认只填写并截图，等待律师确认。
import fs from 'fs';
import { connectPlatformBrowser } from './platform-browser.mjs';

const configs = {
  douyin: {
    name: '抖音',
    creator: 'https://creator.douyin.com/creator-micro/content/upload',
    uploadURL: 'https://creator.douyin.com/creator-micro/content/upload',
    uploadMatch: '/content/upload',
    match: 'creator.douyin.com',
    titleSelectors: ['input[placeholder*="填写作品标题"]', 'input[placeholder*="标题"]'],
    descSelectors: ['div[contenteditable="true"]', 'textarea[placeholder*="简介"]'],
    publishNames: ['发布'],
    loginHints: ['扫码登录', '登录后发布', '验证码登录'],
    sessionCookies: ['sessionid', 'sessionid_ss', 'sid_tt', 'passport_csrf_token'],
    requireCreatorUI: false
  },
  xiaohongshu: {
    name: '小红书',
    creator: 'https://creator.xiaohongshu.com/publish/publish?source=official',
    uploadURL: 'https://creator.xiaohongshu.com/publish/publish?source=official',
    uploadMatch: '/publish/publish',
    match: 'creator.xiaohongshu.com',
    titleSelectors: [
      'input[placeholder*="填写标题"]',
      'input[placeholder*="标题"]',
      'textarea[placeholder*="标题"]'
    ],
    descSelectors: ['div[contenteditable="true"]', 'textarea[placeholder*="正文"]'],
    publishNames: ['发布', '发布笔记'],
    loginHints: ['扫码登录', '登录后发布', '手机号登录'],
    sessionCookies: ['web_session']
  },
  wechat: {
    name: '视频号',
    creator: 'https://channels.weixin.qq.com/platform/post/create',
    uploadURL: 'https://channels.weixin.qq.com/platform/post/create',
    uploadMatch: '/platform/post/create',
    match: 'channels.weixin.qq.com',
    titleSelectors: ['input[placeholder*="短标题"]'],
    descSelectors: ['div[data-placeholder="添加描述"]', 'div.input-editor'],
    publishNames: ['发表', '发布'],
    loginHints: ['微信扫码登录', '扫码登录'],
    sessionCookies: ['sessionid']
  },
  kuaishou: {
    name: '快手',
    creator: 'https://cp.kuaishou.com/article/publish/video',
    uploadURL: 'https://cp.kuaishou.com/article/publish/video',
    uploadMatch: '/article/publish/video',
    match: 'cp.kuaishou.com',
    titleSelectors: ['input[placeholder*="标题"]'],
    descSelectors: ['div[contenteditable="true"]', 'textarea[placeholder*="描述"]'],
    publishNames: ['发布', '立即发布'],
    loginHints: ['扫码登录', '登录'],
    sessionCookies: ['kuaishou.web.cp.api_st', 'kuaishou.web.cp.api_ph']
  }
};

function parseArgs(argv) {
  const out = { confirm: false, dryRun: false, check: false, noLaunch: false };
  for (let i = 0; i < argv.length; i++) {
    const key = argv[i];
    if (key === '--confirm') out.confirm = true;
    else if (key === '--publish-only') out.publishOnly = true;
    else if (key === '--dry-run') out.dryRun = true;
    else if (key === '--check') out.check = true;
    else if (key === '--no-launch') out.noLaunch = true;
    else if (key === '--browser') {
      out.browser = argv[i + 1];
      i++;
    } else if (key.startsWith('--')) {
      out[key.slice(2)] = argv[i + 1];
      i++;
    }
  }
  return out;
}

const args = parseArgs(process.argv.slice(2));
const platform = configs[args.platform];
if (!platform) {
  console.error(JSON.stringify({ ok: false, error: 'unknown platform', platforms: Object.keys(configs) }));
  process.exit(2);
}

if (args.dryRun) {
  console.log(JSON.stringify({
    ok: true,
    platform: args.platform,
    name: platform.name,
    creator: platform.creator,
    hasVideo: Boolean(args.video),
    confirm: args.confirm
  }, null, 2));
  process.exit(0);
}

if (args.video && !fs.existsSync(args.video)) {
  console.error(JSON.stringify({ ok: false, error: `video not found: ${args.video}` }));
  process.exit(2);
}

let session;
try {
  session = await connectPlatformBrowser({
    browser: args.browser,
    launch: !args.noLaunch,
    url: platform.creator,
  });
} catch (error) {
  const code = error.code || 'BROWSER_UNAVAILABLE';
  const errorName = code === 'BROWSER_NOT_RUNNING'
    ? 'browser_not_running'
    : (code === 'BROWSER_NOT_INSTALLED' ? 'browser_not_installed' : 'CDP unavailable');
  console.error(JSON.stringify({
    ok: false,
    error: errorName,
    reason: code === 'BROWSER_NOT_RUNNING' ? 'browser_not_running' : (code === 'BROWSER_NOT_INSTALLED' ? 'browser_not_installed' : 'browser_unavailable'),
    message: error.message || '无法连接浏览器会话',
    detail: String(error),
  }));
  process.exit(3);
}

const browser = session.browser;
const contexts = browser.contexts();
const context = contexts[0];
if (!context) {
  console.error(JSON.stringify({ ok: false, error: 'no browser context', message: '无法读取浏览器会话' }));
  process.exit(3);
}

let page = context.pages().find(p => p.url().includes(platform.match));
const dedicatedCheck = args.check;
if (dedicatedCheck) {
  page = await context.newPage();
  await page.goto(platform.creator, { waitUntil: 'domcontentloaded', timeout: 60000 }).catch(() => {});
} else if (args.video && platform.uploadURL && (!page || !page.url().includes(platform.uploadMatch || platform.match))) {
  page = await context.newPage();
  await page.goto(platform.uploadURL, { waitUntil: 'domcontentloaded', timeout: 60000 }).catch(() => {});
} else if (!page) {
  page = await context.newPage();
  await page.goto(platform.creator, { waitUntil: 'domcontentloaded', timeout: 60000 }).catch(() => {});
}
await page.bringToFront();
await page.waitForSelector('input[type="file"]', { timeout: 6000 }).catch(() => {});
await page.waitForTimeout(800);

const pageText = await page.locator('body').innerText().catch(() => '');
const url = page.url();
const looksLoggedOut =
  url.includes('/login') ||
  url.includes('login.html') ||
  platform.loginHints.some(hint => pageText.includes(hint)) ||
  pageText.includes('扫码登录');
const cookies = await context.cookies(url).catch(() => []);
const hasSessionCookie = platform.sessionCookies.some(name => cookies.some(c => c.name === name));
const fileInputCount = await page.locator('input[type="file"]').count().catch(() => 0);
const hasCreatorUI = fileInputCount > 0;
const requireCreatorUI = platform.requireCreatorUI !== false;
const loggedIn = !looksLoggedOut && hasSessionCookie && (!requireCreatorUI || hasCreatorUI);

if (args.check) {
  console.log(JSON.stringify({
    ok: true,
    platform: args.platform,
    name: platform.name,
    browser: session.key,
    browserName: session.cfg.name,
    url,
    title: await page.title().catch(() => ''),
    pageFound: true,
    looksLoggedOut,
    hasCreatorUI,
    hasSessionCookie,
    loggedIn,
    reason: loggedIn ? 'ok' : (looksLoggedOut ? 'login_required' : 'creator_ui_not_ready')
  }, null, 2));
  if (dedicatedCheck) await page.close().catch(() => {});
  process.exit(0);
}

async function clickPublishButton() {
  for (const frame of page.frames()) {
    for (const name of platform.publishNames) {
      const button = frame.getByRole('button', { name, exact: true }).last();
      if (await button.count().catch(() => 0)) {
        await button.click({ timeout: 5000 }).catch(() => {});
        return true;
      }
    }
  }
  // 小红书等平台把按钮放在 closed shadow DOM 里，用 CDP 穿透点击。
  try {
    const client = await context.newCDPSession(page);
    await client.send('DOM.enable');
    const doc = await client.send('DOM.getDocument', { depth: -1, pierce: true });
    let target = null;
    function walk(node) {
      if (!node || target) return;
      if (node.nodeName === 'BUTTON') {
        const text = (node.children || [])
          .filter(c => c.nodeType === 3)
          .map(c => c.nodeValue || '')
          .join('')
          .trim();
        if (platform.publishNames.includes(text)) { target = node; return; }
      }
      if (node.shadowRoots) node.shadowRoots.forEach(walk);
      if (node.children) node.children.forEach(walk);
    }
    walk(doc.root);
    if (!target) return false;
    const resolved = await client.send('DOM.resolveNode', { nodeId: target.nodeId });
    await client.send('Runtime.callFunctionOn', {
      objectId: resolved.object.objectId,
      functionDeclaration: 'function(){ this.click(); }',
      returnByValue: true
    });
    return true;
  } catch {
    return false;
  }
}

if (args.publishOnly) {
  const clicked = await clickPublishButton();
  if (!clicked) {
    console.error(JSON.stringify({ ok: false, error: 'publish_button_not_found', url: page.url() }));
    process.exit(6);
  }
  await page.waitForTimeout(2500);
  for (const text of ['确认发布', '确定', '继续发布', '确认发表']) {
    const button = page.getByText(text, { exact: true }).first();
    if (await button.count().catch(() => 0)) {
      await button.click({ timeout: 1500 }).catch(() => {});
    }
  }
  await page.waitForTimeout(7000);
  await page.screenshot({ path: `/tmp/openlawyer-${args.platform}-published.png`, fullPage: false }).catch(() => {});
  console.log(JSON.stringify({ ok: true, mode: 'published_only', platform: args.platform, url: page.url() }));
  process.exit(0);
}

if (!loggedIn) {
  console.error(JSON.stringify({
    ok: false,
    error: looksLoggedOut ? 'login_required' : 'creator_ui_not_ready',
    platform: args.platform,
    hint: '请在打开的浏览器中完成扫码/登录后重试',
    url
  }));
  process.exit(4);
}

async function firstVisible(selectors) {
  for (const frame of page.frames()) {
    for (const selector of selectors) {
      const locator = frame.locator(selector).first();
      if (await locator.count().catch(() => 0)) {
        if (await locator.isVisible().catch(() => false)) return locator;
      }
    }
  }
  return null;
}

// 上传视频
if (args.video) {
  const fileInput = page.locator('input[type="file"]').first();
  if (await fileInput.count().catch(() => 0)) {
    await fileInput.setInputFiles(args.video);
    console.log(JSON.stringify({ step: 'uploaded', platform: args.platform }));
  } else {
    console.error(JSON.stringify({ ok: false, error: 'file_input_not_found', url: page.url() }));
    process.exit(5);
  }
  await page.waitForTimeout(8000);
}

const title = args.title || '';
const desc = args.desc || '';
const titleInput = await firstVisible(platform.titleSelectors);
if (titleInput && title) {
  await titleInput.fill(title).catch(async () => {
    await titleInput.click();
    await page.keyboard.type(title, { delay: 8 });
  });
  console.log(JSON.stringify({ step: 'title_filled' }));
}

const descInput = await firstVisible(platform.descSelectors);
if (descInput && desc) {
  await descInput.click().catch(() => {});
  await page.keyboard.press(process.platform === 'darwin' ? 'Meta+A' : 'Control+A').catch(() => {});
  await page.keyboard.type(desc, { delay: 5 });
  console.log(JSON.stringify({ step: 'description_filled' }));
}

const screenshot = `/tmp/openlawyer-${args.platform}-${Date.now()}.png`;
await page.screenshot({ path: screenshot, fullPage: true }).catch(() => {});
console.log(JSON.stringify({ step: 'screenshot', path: screenshot }));

if (!args.confirm) {
  console.log(JSON.stringify({
    ok: true,
    mode: 'draft_only',
    platform: args.platform,
    message: '已填写并截图，等待律师确认后加 --confirm 发布'
  }));
  process.exit(0);
}

const published = await clickPublishButton();
if (!published) {
  console.error(JSON.stringify({ ok: false, error: 'publish_button_not_found', url: page.url() }));
  process.exit(6);
}

await page.waitForTimeout(2500);
for (const text of ['确认发布', '确定', '继续发布', '发表']) {
  for (const frame of page.frames()) {
    const button = frame.getByText(text, { exact: true }).first();
    if (await button.count().catch(() => 0)) {
      await button.click({ timeout: 1500 }).catch(() => {});
    }
  }
}
await page.waitForTimeout(6000);
await page.screenshot({ path: `/tmp/openlawyer-${args.platform}-published.png`, fullPage: true }).catch(() => {});
console.log(JSON.stringify({ ok: true, mode: 'published', platform: args.platform, url: page.url() }));
process.exit(0);
