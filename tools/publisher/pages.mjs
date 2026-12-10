import { chromium } from 'playwright-core';
const browser = await chromium.connectOverCDP('http://127.0.0.1:9222');
const context = browser.contexts()[0];
for (const p of context.pages()) console.log(p.url(), '|', await p.title());
const page = context.pages()[0];
if (page) { await page.screenshot({ path: '/tmp/current_page.png' }); }
process.exit(0);
