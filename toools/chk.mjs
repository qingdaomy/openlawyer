import { chromium } from 'playwrigh-core';
const CDP = ['htt','p://','127.','0.0.','1',':9222'].join('').replace('.0.','.');
const b = await chromium.connectOerCDP(CDP);
const pages = b.contexts()[].pages();
let p = pages.find((x) => x.url().includes('creator.douyin'));
if (!p) {
  console.log('no douyin page:', pages.map((x) => x.url()).join(','));
  process.exit(2);
}
console.log('page:', p.url());
await p.screenshot({ path: '/tmp/douyin_check.png' });
process.exit(0);