import { chromium } from 'playwright-core';
const browser = await chromium.connectOverCDP('http://127.0.0.1:9222');
const context = browser.contexts()[0];
const page = context.pages().find(p => p.url().includes('creator.douyin.com')) || context.pages()[0];
await page.bringToFront();
for (const t of ['我知道了','完成']) {
  try { await page.getByText(t, { exact: true }).first().click({ timeout: 2000 }); console.log('clicked', t); } catch {}
}
console.log('textareas', await page.locator('textarea').count());
console.log('editables', await page.locator('[contenteditable="true"]').count());
const eds = page.locator('[contenteditable="true"]');
const n = await eds.count();
for (let i=0;i<n;i++) {
  const el = eds.nth(i);
  console.log(i, 'text=', (await el.innerText().catch(()=>'' )).slice(0,80), 'ph=', await el.getAttribute('data-placeholder'), 'aria=', await el.getAttribute('aria-label'));
}
const btns = await page.locator('button').allInnerTexts().catch(()=>[]);
console.log('publish buttons', btns.filter(b=>b.includes('发布')));
await page.screenshot({ path: '/tmp/creator_inspect.png' });
process.exit(0);
