import { chromium } from 'playwright-core';
const browser = await chromium.connectOverCDP('http://127.0.0.1:9222');
const context = browser.contexts()[0];
const page = context.pages().find(p => p.url().includes('creator.douyin.com')) || context.pages()[0];
await page.bringToFront();
console.log('url:', page.url());
const body = await page.locator('body').innerText().catch(()=> '');
console.log('body:', body.slice(0, 300).replace(/\n/g,' | '));
await page.screenshot({ path: '/tmp/after_verify.png' });
const publish = page.getByRole('button', { name: '发布', exact: true }).first();
const visible = await publish.isVisible().catch(()=>false);
console.log('publish visible:', visible);
if (visible) {
  await publish.click();
  console.log('clicked publish again');
  await page.waitForTimeout(3000);
  for (const t of ['确认发布','确定','继续发布']) {
    try { await page.getByText(t, { exact: true }).first().click({ timeout: 1500 }); console.log('clicked', t); } catch {}
  }
  await page.waitForTimeout(8000);
  console.log('after url:', page.url());
  const body2 = await page.locator('body').innerText().catch(()=> '');
  console.log('after body:', body2.slice(0, 300).replace(/\n/g,' | '));
  await page.screenshot({ path: '/tmp/publish_result.png' });
}
process.exit(0);
