import { chromium } from 'playwright-core';
const browser = await chromium.connectOverCDP('http://127.0.0.1:9222');
const context = browser.contexts()[0];
const pages = context.pages();
console.log('pages', pages.map(p => p.url()));
let page = pages.find(p => p.url().includes('creator.douyin.com')) || pages[0];
await page.bringToFront();
try { await page.getByText('刷新重试').click({ timeout: 5000 }); } catch (e) { console.log('no retry button'); }
await page.waitForTimeout(8000);
console.log('title:', await page.title());
console.log('url:', page.url());
await page.screenshot({ path: '/tmp/creator2.png' });
process.exit(0);
