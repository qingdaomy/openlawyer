import { chromium } from 'playwright-core'
const browser = await chromium.connectOverCDP('http://127.0.0.1:9222');
const ctx = browser.contexts()[[0]];
const p = ctx.pages().find(x=>x.url().includes('creator.douyin')&&x.url().includes('content/manage'));
if(!p){console.log('no manage page');process.exit(2);}
await p.bringToFront();
await p.reload({waitUntil:'domcontentloaded',timeout:60000});
await p.waitForTimeout(6000);
await p.screenshot({path:'/tmp/douyin_manage.png'});
const t = await p.evaluate(()=>document.body.innerText.slice(0,2500));
console.log(t);
process.exit(0);