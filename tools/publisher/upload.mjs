import { chromium } from 'playwright-core';
const browser = await chromium.connectOverCDP('http://127.0.0.1:9222');
const context = browser.contexts()[0];
const page = context.pages().find(p => p.url().includes('creator.douyin.com')) || context.pages()[0];
await page.bringToFront();
const inputs = await page.locator('input[type=file]').count();
console.log('file inputs:', inputs);
if (inputs === 0) { console.log('no file input'); process.exit(1); }
await page.locator('input[type=file]').first().setInputFiles('/Users/Apple/Desktop/Transformer-30s.mp4');
console.log('file set, waiting...');
await page.waitForTimeout(20000);
console.log('title:', await page.title());
console.log('url:', page.url());
const buttons = await page.locator('button').allInnerTexts().catch(() => []);
console.log('buttons:', buttons.slice(0, 30));
await page.screenshot({ path: '/tmp/creator_edit.png', fullPage: false });
process.exit(0);
