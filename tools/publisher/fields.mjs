import { chromium } from 'playwright-core';
const browser = await chromium.connectOverCDP('http://127.0.0.1:9222');
const context = browser.contexts()[0];
const page = context.pages().find(p => p.url().includes('creator.douyin.com')) || context.pages()[0];
const inputs = page.locator('input');
const n = await inputs.count();
for (let i=0;i<n;i++) {
  const el=inputs.nth(i);
  console.log(i, 'type=',await el.getAttribute('type'),'ph=',await el.getAttribute('placeholder'),'aria=',await el.getAttribute('aria-label'),'visible=',await el.isVisible().catch(()=>false));
}
process.exit(0);
