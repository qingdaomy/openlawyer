import { chromium } from 'playwright-core';
const browser = await chromium.connectOverCDP('http://127.0.0.1:9222');
const context = browser.contexts()[0];
const page = context.pages().find(p => p.url().includes('creator.douyin.com')) || context.pages()[0];
await page.goto('https://creator.douyin.com/creator-micro/content/manage', { waitUntil: 'domcontentloaded', timeout: 60000 });
await page.waitForTimeout(4000);
const data = await page.evaluate(async () => {
  const r = await fetch('https://creator.douyin.com/janus/douyin/creator/pc/work_list?status=0&count=12&max_cursor=0&scene=star_atlas&device_platform=android&aid=1128', { credentials: 'include' });
  return await r.json();
});
for (const item of (data.aweme_list || [])) {
  console.log(JSON.stringify({ aweme_id: item.aweme_id, desc: item.desc, create_time: item.create_time, stats: item.statistics }, null, 0));
}
process.exit(0);
