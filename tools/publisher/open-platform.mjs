// 在 OpenLawyer 专用浏览器会话中打开指定平台创作者中心。
// 用法：node open-platform.mjs --platform douyin [--browser edge]
import { connectPlatformBrowser } from './platform-browser.mjs';

const URLS = {
  douyin: 'https://creator.douyin.com/creator-micro/content/upload',
  wechat: 'https://channels.weixin.qq.com/platform/post/create',
  xiaohongshu: 'https://creator.xiaohongshu.com/publish/publish?source=official',
  kuaishou: 'https://cp.kuaishou.com/article/publish/video',
};
const NAMES = {
  douyin: '抖音',
  wechat: '视频号',
  xiaohongshu: '小红书',
  kuaishou: '快手',
};

const argv = process.argv.slice(2);
const args = {};
for (let i = 0; i < argv.length; i++) {
  if (!argv[i].startsWith('--')) continue;
  const key = argv[i].slice(2);
  const next = argv[i + 1];
  if (next && !next.startsWith('--')) {
    args[key] = next;
    i++;
  } else {
    args[key] = true;
  }
}

const url = args.url || URLS[args.platform];
if (!url) {
  console.log(JSON.stringify({ ok: false, error: 'unknown_platform', message: '未知平台，无法打开创作者中心' }));
  process.exit(2);
}

try {
  const session = await connectPlatformBrowser({ browser: args.browser, launch: true, url });
  const context = session.browser.contexts()[0];
  if (!context) throw new Error('无法读取浏览器会话');
  let host = '';
  try { host = new URL(url).host; } catch {}
  let page = context.pages().find((p) => host && p.url().includes(host));
  if (!page) {
    page = await context.newPage();
    await page.goto(url, { waitUntil: 'domcontentloaded', timeout: 60000 }).catch(() => {});
  }
  await page.bringToFront().catch(() => {});
  console.log(JSON.stringify({
    ok: true,
    browser: session.key,
    browserName: session.cfg.name,
    url,
    launched: session.launched,
    message: `已打开${NAMES[args.platform] || args.platform || ''}浏览器会话，请在窗口中完成登录`,
  }));
  process.exit(0);
} catch (error) {
  console.log(JSON.stringify({
    ok: false,
    error: error.code || 'BROWSER_OPEN_FAILED',
    message: error.message || '打开浏览器会话失败',
    detail: String(error),
  }));
  process.exit(1);
}
