import { chromium } from 'playwright-core';
const browser = await chromium.connectOverCDP('http://127.0.0.1:9222');
const context = browser.contexts()[0];
const page = context.pages().find(p => p.url().includes('creator.douyin.com')) || context.pages()[0];
await page.bringToFront();

const title = '什么是 Transformer？30 秒看懂注意力机制';
const desc = '不再逐字阅读，而是让每个词同时看整句话。#Transformer #AI #大模型 #科普';
await page.locator('input[placeholder*="填写作品标题"]').first().fill(title);
const editor = page.locator('[contenteditable="true"]').first();
await editor.click();
await page.keyboard.press('Meta+A');
await page.keyboard.type(desc, { delay: 10 });
console.log('filled title and description');
await page.screenshot({ path: '/tmp/creator_filled.png' });

const publish = page.getByRole('button', { name: '发布', exact: true }).first();
await publish.click();
console.log('clicked publish');
await page.waitForTimeout(2500);
for (const t of ['确认发布','确定','继续发布']) {
  try { await page.getByText(t, { exact: true }).first().click({ timeout: 1500 }); console.log('clicked', t); } catch {}
}
await page.waitForTimeout(8000);
console.log('url:', page.url());
console.log('title:', await page.title());
await page.screenshot({ path: '/tmp/creator_published.png' });
process.exit(0);
