// 生成律师对外展示 H5，并写入本地站点目录
import fs from 'fs';
import os from 'os';
import path from 'path';

const args = {};
for (let i = 2; i < process.argv.length; i += 2) {
  args[process.argv[i].replace(/^--/, '')] = process.argv[i + 1];
}

const title = args.title || '律师专业服务';
const subtitle = args.subtitle || '把复杂法律问题，变成可执行方案';
const name = args.name || '律师';
const firm = args.firm || '';
const areas = (args.areas || '公司商事、劳动用工、合同审查').split(/[、,，]/).filter(Boolean);
const phone = args.phone || '';
const email = args.email || '';
const outputDir = args.outDir || path.join(os.homedir(), 'Library/Application Support/OpenLawyer/site');
const escapeHTML = value => String(value ?? '')
  .replace(/&/g, '&amp;')
  .replace(/</g, '&lt;')
  .replace(/>/g, '&gt;')
  .replace(/"/g, '&quot;');
fs.mkdirSync(outputDir, { recursive: true });

const html = `<!doctype html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${escapeHTML(title)}</title>
<style>
  :root { --bg:#0c0d10; --panel:#15181e; --line:#242a34; --text:#e7eaf0; --muted:#8d95a5; --accent:#8b9dff; --green:#6fd39a; }
  * { box-sizing:border-box; }
  body { margin:0; background:radial-gradient(1200px 600px at 80% 0%, #1a2035 0%, var(--bg) 55%); color:var(--text); font-family:-apple-system,BlinkMacSystemFont,"PingFang SC","Hiragino Sans GB",sans-serif; line-height:1.7; }
  .wrap { max-width:960px; margin:0 auto; padding:56px 24px 80px; }
  .eyebrow { color:var(--accent); font-size:13px; letter-spacing:.14em; text-transform:uppercase; }
  h1 { font-size:40px; line-height:1.25; margin:14px 0 12px; letter-spacing:-.02em; }
  .sub { color:var(--muted); font-size:16px; max-width:640px; }
  .hero { padding:36px 0 40px; border-bottom:1px solid var(--line); }
  .identity { display:flex; align-items:center; gap:14px; margin-top:26px; }
  .avatar { width:46px; height:46px; border-radius:50%; background:linear-gradient(135deg,var(--accent),#5d6bd6); display:grid; place-items:center; font-weight:700; color:#0b0d12; }
  .identity strong { display:block; font-size:15px; }
  .identity span { color:var(--muted); font-size:12px; }
  .section { padding:30px 0; border-bottom:1px solid var(--line); }
  .section h2 { font-size:20px; margin:0 0 16px; }
  .grid { display:grid; grid-template-columns:repeat(auto-fit,minmax(210px,1fr)); gap:12px; }
  .card { background:var(--panel); border:1px solid var(--line); border-radius:14px; padding:18px; }
  .card b { display:block; font-size:14px; margin-bottom:6px; }
  .card p { color:var(--muted); font-size:13px; margin:0; }
  .steps { counter-reset:step; display:grid; gap:10px; }
  .step { display:flex; gap:12px; color:var(--muted); font-size:13.5px; }
  .step::before { counter-increment:step; content:counter(step); color:var(--accent); font-weight:700; min-width:22px; }
  .contact { display:flex; flex-wrap:wrap; gap:10px; margin-top:16px; }
  .pill { border:1px solid var(--line); background:var(--panel); padding:9px 13px; border-radius:999px; color:var(--muted); font-size:13px; }
  .cta { display:inline-block; margin-top:20px; background:var(--accent); color:#0b0d12; text-decoration:none; padding:12px 18px; border-radius:10px; font-weight:600; font-size:14px; }
  footer { color:#5c6474; font-size:11px; padding-top:28px; }
</style>
</head>
<body>
<div class="wrap">
  <header class="hero">
    <div class="eyebrow">Legal Counsel</div>
    <h1>${escapeHTML(title)}</h1>
    <p class="sub">${escapeHTML(subtitle)}</p>
    <div class="identity">
      <div class="avatar">${escapeHTML(name.slice(0,1))}</div>
      <div><strong>${escapeHTML(name)}</strong><span>${escapeHTML(firm || '执业律师')}</span></div>
    </div>
  </header>
  <section class="section">
    <h2>执业方向</h2>
    <div class="grid">${areas.map(area => `<div class="card"><b>${escapeHTML(area)}</b><p>围绕业务目标，给出可执行的法律方案。</p></div>`).join('')}</div>
  </section>
  <section class="section">
    <h2>服务方式</h2>
    <div class="steps">
      <div class="step">需求沟通：明确目标、时间与交付物</div>
      <div class="step">材料审阅：梳理事实、合同与证据</div>
      <div class="step">方案输出：风险分级、路径比较、行动清单</div>
      <div class="step">落地跟进：修改、谈判、执行与复盘</div>
    </div>
  </section>
  <section class="section">
    <h2>联系我</h2>
    <div class="contact">
      ${phone ? `<div class="pill">电话 ${escapeHTML(phone)}</div>` : ''}
      ${email ? `<div class="pill">邮箱 ${escapeHTML(email)}</div>` : ''}
      <div class="pill">微信 / 面谈请提前预约</div>
    </div>
    ${phone ? `<a class="cta" href="tel:${escapeHTML(phone)}">电话咨询</a>` : ''}
  </section>
  <footer>本页面用于律师个人专业介绍，不构成对具体案件结果承诺。</footer>
</div>
</body>
</html>`;

fs.writeFileSync(path.join(outputDir, 'index.html'), html);
console.log(outputDir);
