// 通过律师本人已登录的浏览器会话（Edge/Chrome/Brave/Arc/Chromium 等）检索中国裁判文书网。
// 不保存账号密码，不绕过登录/验证码，仅在用户发起查询时读取当前检索结果页。
import { chromium } from 'playwright-core';
import { spawn, execFileSync } from 'child_process';
import fs from 'fs';
import os from 'os';
import path from 'path';
import { fileURLToPath } from 'url';

const SEARCH_URL = 'https://wenshu.court.gov.cn/website/wenshu/181217BMTKHNT2W0/index.html';
const SUPPORT_DIR = path.join(os.homedir(), 'Library/Application Support/OpenLawyer');

// 支持的浏览器均为 Chromium 内核，通过 CDP 复用同一套登录/检索脚本。
// 每个浏览器使用独立配置目录和独立调试端口，切换浏览器不会互相干扰或丢失登录态。
const BROWSERS = {
  edge: {
    name: 'Microsoft Edge',
    app: '/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge',
    profile: 'wenshu-edge',
    port: 9334,
    bundles: ['com.microsoft.edgemac'],
  },
  chrome: {
    name: 'Google Chrome',
    app: '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
    profile: 'wenshu-chrome',
    port: 9335,
    bundles: ['com.google.Chrome'],
  },
  brave: {
    name: 'Brave',
    app: '/Applications/Brave Browser.app/Contents/MacOS/Brave Browser',
    profile: 'wenshu-brave',
    port: 9336,
    bundles: ['com.brave.Browser'],
  },
  arc: {
    name: 'Arc',
    app: '/Applications/Arc.app/Contents/MacOS/Arc',
    profile: 'wenshu-arc',
    port: 9337,
    bundles: ['company.thebrowser.Browser'],
  },
  chromium: {
    name: 'Chromium',
    app: '/Applications/Chromium.app/Contents/MacOS/Chromium',
    profile: 'wenshu-chromium',
    port: 9338,
    bundles: ['org.chromium.Chromium'],
  },
  vivaldi: {
    name: 'Vivaldi',
    app: '/Applications/Vivaldi.app/Contents/MacOS/Vivaldi',
    profile: 'wenshu-vivaldi',
    port: 9339,
    bundles: ['com.vivaldi.Vivaldi'],
  },
  opera: {
    name: 'Opera',
    app: '/Applications/Opera.app/Contents/MacOS/Opera',
    profile: 'wenshu-opera',
    port: 9340,
    bundles: ['com.operasoftware.Opera'],
  },
};
const BROWSER_PRIORITY = ['edge', 'chrome', 'brave', 'arc', 'chromium', 'vivaldi', 'opera'];

const argv = process.argv.slice(2);
const args = {};
for (let i = 0; i < argv.length; i++) {
  if (argv[i].startsWith('--')) {
    const key = argv[i].slice(2);
    const next = argv[i + 1];
    if (next && !next.startsWith('--')) {
      args[key] = next;
      i++;
    } else {
      args[key] = true;
    }
  }
}
const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

// 清洗模型/自然语言带入的口语指令，避免把整句对话当成全文关键词。
const QUERY_STOP_PHRASES = [
  '帮我查一下', '帮我查询', '帮我检索', '帮我搜索', '帮我找一下', '帮我找', '请你帮我', '请帮我', '帮我',
  '我想知道', '我想查', '想查一下', '想了解', '告诉我', '请问', '问一下', '想问一下',
  '查一下', '查一查', '查查', '找一下', '找一找', '找找', '搜一下', '搜一搜', '检索一下', '检索', '搜索', '查找', '查询',
  '有没有类似', '有没有', '是否有', '是否为', '像这样的', '类似这种情况', '类似这种', '类似情况', '类似于', '类似的', '类似',
  '这样的', '这种情况', '这种情形', '这种', '相关案例', '相关判决', '相关判例', '相关', '有关', '关于',
  '判决案例', '裁判案例', '法院案例', '案例', '判例', '裁判文书网', '裁判文书', '法院判决', '判决书', '判决', '裁定书', '裁定',
  '裁判口径', '口径', '怎么判', '如何判', '判几年', '量刑几年', '量刑', '可能构成', '构成什么罪', '是否构成', '构成',
  '找几篇', '找几个', '找一些', '几篇', '几个', '一些', '一下', '请把', '请给出', '可以吗', '行吗', '好吗'
];
const QUERY_STOP_TOKENS = new Set([
  '帮我', '请问', '一下', '有没有', '类似', '案例', '判例', '判决', '裁定', '情况', '这种', '相关', '有关',
  '的', '了', '吗', '呢', '吧', '啊', '在', '里', '中', '里面', '和', '与', '及', '或', '或者',
  '请', '找', '查', '看', '搜索', '检索', '查询', '告诉我'
]);
function sanitizeQuery(raw, cause) {
  let text = String(raw || '').trim();
  if (!text) return '';
  if (cause) text = text.split(String(cause)).join(' ');
  text = text.replace(/[，,。；;、：:？?！!（）()【】[\]{}<>《》"'“”‘’\n\t]/g, ' ');
  for (const phrase of QUERY_STOP_PHRASES) {
    if (text.includes(phrase)) text = text.split(phrase).join(' ');
  }
  const seen = new Set();
  const tokens = [];
  for (let piece of text.split(/\s+/)) {
    piece = piece.replace(/^[\p{P}]+|[\p{P}]+$/gu, '').trim();
    if (!piece) continue;
    for (const tail of ['的', '了', '吗', '呢', '吧', '啊']) {
      if (piece.length > tail.length && piece.endsWith(tail)) piece = piece.slice(0, -tail.length);
    }
    if (!piece || QUERY_STOP_TOKENS.has(piece)) continue;
    if (!seen.has(piece)) { seen.add(piece); tokens.push(piece); }
  }
  return tokens.join(' ');
}

const PAGES_TO_CLOSE = [];
function print(value) {
  process.stdout.write(JSON.stringify(value) + '\n', () => {
    const finish = () => process.exit(0);
    if (PAGES_TO_CLOSE.length) {
      Promise.allSettled(PAGES_TO_CLOSE.map((p) => p.close().catch(() => {}))).finally(finish);
      const guard = setTimeout(finish, 1500);
      if (guard.unref) guard.unref();
    } else {
      finish();
    }
  });
}

let ACTIVE_KEY = null;
let ACTIVE = null;
let PROFILE_DIR = null;

function browserInstalled(cfg) {
  if (fs.existsSync(cfg.app)) return true;
  const userApp = path.join(os.homedir(), 'Applications', path.basename(path.dirname(path.dirname(cfg.app))) + '.app');
  if (fs.existsSync(userApp)) return true;
  const alt = cfg.app.replace('/Applications/', path.join(os.homedir(), 'Applications') + '/');
  return fs.existsSync(alt);
}

function detectDefaultBrowserKey() {
  try {
    const out = execFileSync('/usr/bin/defaults', [
      'read',
      'com.apple.LaunchServices/com.apple.launchservices.secure',
      'LSHandlers',
    ], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] });
    const blocks = out.split(/\},\s*\{/);
    for (const block of blocks) {
      if (!/LSHandlerURLScheme\s*=\s*"?https"?;?/.test(block)) continue;
      const m = block.match(/LSHandlerRole(?:All|Viewer)\s*=\s*"?([^";\n]+)"?;/);
      if (!m) continue;
      const bundle = m[1].trim();
      for (const key of BROWSER_PRIORITY) {
        if ((BROWSERS[key].bundles || []).includes(bundle)) return key;
      }
    }
  } catch {}
  return null;
}

function resolveBrowserKey() {
  const requested = String(args.browser || process.env.OPENLAWYER_WENSHU_BROWSER || 'system').trim().toLowerCase();
  if (requested && !['system', 'default', 'auto'].includes(requested)) {
    const cfg = BROWSERS[requested];
    if (!cfg) throw new Error(`不支持的浏览器：${requested}`);
    if (!browserInstalled(cfg)) throw new Error(`未检测到 ${cfg.name}，请安装后再试或在 设置 → 案例检索 中切换浏览器`);
    return requested;
  }
  const defaultKey = detectDefaultBrowserKey();
  if (defaultKey && browserInstalled(BROWSERS[defaultKey])) return defaultKey;
  for (const key of BROWSER_PRIORITY) {
    if (browserInstalled(BROWSERS[key])) return key;
  }
  throw new Error('未检测到可用浏览器。请安装 Microsoft Edge、Google Chrome、Brave、Arc 或 Chromium 之一');
}

function activeBrowser() {
  if (ACTIVE) return ACTIVE;
  ACTIVE_KEY = resolveBrowserKey();
  const base = BROWSERS[ACTIVE_KEY];
  const profileDir = path.join(SUPPORT_DIR, base.profile);
  const altApp = base.app.replace('/Applications/', path.join(os.homedir(), 'Applications') + '/');
  const appPath = fs.existsSync(base.app) ? base.app : altApp;
  PROFILE_DIR = profileDir;
  ACTIVE = {
    ...base,
    key: ACTIVE_KEY,
    app: appPath,
    profileDir,
    cdp: `http://127.0.0.1:${base.port}`,
  };
  return ACTIVE;
}

const watchdog = setTimeout(() => {
  let name = '所选浏览器';
  try { name = activeBrowser().name; } catch {}
  print({ ok: false, count: 0, items: [], needLogin: true, message: `中国裁判文书网响应超时，请确认已在 ${name} 中登录后重试` });
}, 45000);

async function launchBrowser(cfg) {
  fs.mkdirSync(cfg.profileDir, { recursive: true });
  spawn(cfg.app, [
    `--remote-debugging-port=${cfg.port}`,
    `--user-data-dir=${cfg.profileDir}`,
    '--no-first-run',
    '--no-default-browser-check',
    SEARCH_URL,
  ], { detached: true, stdio: 'ignore' }).unref();
}

async function connect() {
  const cfg = activeBrowser();
  try {
    return await chromium.connectOverCDP(cfg.cdp);
  } catch {
    await launchBrowser(cfg);
  }
  for (let i = 0; i < 20; i++) {
    await sleep(600);
    try {
      return await chromium.connectOverCDP(cfg.cdp);
    } catch {}
  }
  throw new Error(`无法连接 ${cfg.name} 浏览器，请确认已安装并允许启动本机调试端口`);
}

async function getPage(browser) {
  const context = browser.contexts()[0];
  if (!context) throw new Error('无法读取浏览器会话');
  let page = context.pages().find((p) => p.url().includes('wenshu.court.gov.cn'));
  if (!page) page = await context.newPage();
  return page;
}

async function openSearchPage(page) {
  page.setDefaultTimeout(5000);
  page.setDefaultNavigationTimeout(30000);
  try {
    await page.goto(SEARCH_URL, { waitUntil: 'domcontentloaded', timeout: 30000 });
  } catch {}
  await sleep(2000);
  if (await page.locator('.search-inp').count().catch(() => 0) === 0) {
    await sleep(1500);
  }
}

function isLoginPage(page) {
  const url = page.url();
  return url.includes('181010CARHS5BS3C') || url.includes('open=login') || url.includes('open=reg');
}

// 把本次已登录会话的站点 Cookie 转为持久 Cookie，避免关闭浏览器后再次要求登录。
// 只延长浏览器自己签发的 Cookie 有效期，不保存账号密码，也不绕过登录/验证码。
async function persistCookies(browser) {
  try {
    const context = browser.contexts()[0];
    if (!context) return;
    const cookies = await context.cookies('https://wenshu.court.gov.cn');
    if (!cookies.length) return;
    const expires = Math.floor(Date.now() / 1000) + 30 * 24 * 3600;
    const updated = cookies.map((c) => ({
      name: c.name,
      value: c.value,
      domain: c.domain,
      path: c.path,
      httpOnly: c.httpOnly,
      secure: c.secure,
      sameSite: c.sameSite,
      expires: c.expires > 0 ? Math.max(c.expires, expires) : expires,
    }));
    await context.addCookies(updated);
  } catch {}
}

function isLoggedInBody(text) {
  const head = String(text || '').slice(0, 600);
  if (/返回首页\s*注册/.test(head)) return false;
  if (/扫码登录|用户登录|请登录/.test(head) && !/退出/.test(head)) return false;
  return head.includes('退出') || head.includes('欢迎您') || head.includes('检索到');
}

async function bodyText(page) {
  return await page.locator('body').innerText({ timeout: 3000 }).catch(() => '');
}

// 裁判文书网会把上一次检索条件缓存在 localStorage；条件变更时必须先清空，
// 避免旧条件（案由/法院/日期等）叠加到新检索里导致结果错误。
const WENSHU_SEARCH_STORAGE_KEYS = [
  '$listPageSearchItem', '$listparams', 'wenshuListInfo', '$isRefreshPage', '$refreshPageTime', 'params'
];
async function installSearchStateReset(page) {
  await page.addInitScript((keys) => {
    try { keys.forEach((k) => localStorage.removeItem(k)); } catch {}
  }, WENSHU_SEARCH_STORAGE_KEYS).catch(() => {});
}
async function clearSearchState(page) {
  await page.evaluate((keys) => {
    try { keys.forEach((k) => localStorage.removeItem(k)); } catch {}
  }, WENSHU_SEARCH_STORAGE_KEYS).catch(() => {});
}

async function main() {
  if (args.help) {
    print({ ok: true, usage: 'wenshu-case.mjs --browser <system|edge|chrome|brave|arc|chromium|vivaldi|opera> --query 关键词 [--limit 5] | --open' });
    return;
  }
  const browser = await connect();
  const cfg = activeBrowser();
  const page = await getPage(browser);
  await installSearchStateReset(page);

  if (args.open) {
    await openSearchPage(page);
    await page.bringToFront().catch(() => {});
    if (!isLoginPage(page)) await persistCookies(browser);
    try {
      fs.mkdirSync(cfg.profileDir, { recursive: true });
      const lock = path.join(cfg.profileDir, 'session-watch.lock');
      let stale = false;
      try {
        const stat = fs.statSync(lock);
        stale = Date.now() - stat.mtimeMs > 12 * 60 * 1000;
      } catch {}
      if (!fs.existsSync(lock) || stale) {
        spawn(process.execPath, [fileURLToPath(import.meta.url), '--browser', cfg.key, '--watch-session'], {
          detached: true, stdio: 'ignore',
        }).unref();
      }
    } catch {}
    print({
      ok: true,
      needLogin: false,
      message: `已通过 ${cfg.name} 打开中国裁判文书网，请完成登录；登录后回到对话里检索案例。`,
      browser: cfg.key,
      url: page.url(),
    });
    return;
  }

  if (args['watch-session']) {
    const lock = path.join(cfg.profileDir, 'session-watch.lock');
    try {
      fs.writeFileSync(lock, String(process.pid));
      const context = browser.contexts()[0];
      const deadline = Date.now() + 10 * 60 * 1000;
      while (Date.now() < deadline) {
        const pages = context ? context.pages().filter((p) => p.url().includes('wenshu.court.gov.cn')) : [];
        const active = pages.find((p) => !isLoginPage(p));
        if (active) {
          const text = await bodyText(active);
          if (isLoggedInBody(text)) {
            await persistCookies(browser);
            break;
          }
        }
        await sleep(2000);
      }
    } catch {} finally {
      try { fs.unlinkSync(lock); } catch {}
    }
    process.exit(0);
  }

  if (args.article) {
    const target = String(args.article || '').trim();
    const context = browser.contexts()[0];
    if (!target || !context) {
      print({ ok: false, message: '缺少原文地址' });
      return;
    }
    const detailPage = await context.newPage();
    PAGES_TO_CLOSE.push(detailPage);
    try {
      detailPage.setDefaultTimeout(5000);
      detailPage.setDefaultNavigationTimeout(30000);
      await detailPage.goto(target, { waitUntil: 'domcontentloaded', timeout: 30000 });
      await sleep(2500);
      if (isLoginPage(detailPage)) {
        await detailPage.bringToFront().catch(() => {});
        print({ ok: false, message: `登录状态已失效，请在 ${cfg.name} 中重新登录（设置 → 案例检索 → 打开登录）` });
        await detailPage.close().catch(() => {});
        return;
      }
      // 检测该文书是否属于依法不公开/已下架内容。
      const detectRestricted = () => detailPage.evaluate(() => {
        const body = document.body?.innerText || '';
        const pox = document.querySelector('.PDF_pox')?.innerText || '';
        if (/不公开理由/.test(pox)) return true;
        if (/该文书.*不公开|该文书.*不予公开|文书已下架|文书已撤回|该文书不存在|您访问的页面不存在|页面不存在/.test(body)) return true;
        // 只有“不公开理由”标题、没有正文的情况
        if (/不公开理由/.test(body.slice(0, 3000)) && pox.trim().length < 80) return true;
        return false;
      }).catch(() => false);

      // 只取裁判文书正文容器（.PDF_pox / .qwContent），去掉网站导航、案由/案号元信息、公告等非原文内容。
      // 表格结构会转换为 [[TABLE]] 标记保留，前端按表格渲染。
      const extractArticle = () => detailPage.evaluate(() => {
        const cleanLine = (s) => String(s || '').replace(/\u00a0/g, ' ').replace(/[ \t]+/g, ' ').trim();
        const clean = (root) => {
          if (!root) return '';
          const clone = root.cloneNode(true);
          clone.querySelectorAll('script,style,noscript,.PDF_gg,.detail_guanlian,.yjjyPop,.yjjyPop4,#dfay01,#dfah01,.dftable,.PDF_cut,#aydiv,#ahdiv,#wenshuid').forEach((el) => el.remove());
          const chunks = [];
          const walk = (node) => {
            if (!node) return;
            if (node.nodeType === 3) {
              const value = node.nodeValue || '';
              if (value) chunks.push(value);
              return;
            }
            if (node.nodeType !== 1) return;
            const tag = node.tagName.toLowerCase();
            if (['script', 'style', 'noscript', 'iframe'].includes(tag)) return;
            if (tag === 'table') {
              const rows = [];
              for (const tr of Array.from(node.querySelectorAll('tr'))) {
                const cells = Array.from(tr.querySelectorAll('th,td'))
                  .map((td) => cleanLine(td.innerText || td.textContent || '').replace(/\|/g, '／'));
                if (cells.some((cell) => cell.length > 0)) rows.push(cells);
              }
              if (rows.length) {
                const cols = Math.max(...rows.map((r) => r.length));
                const normalized = rows.map((r) => {
                  const copy = r.slice();
                  while (copy.length < cols) copy.push('');
                  return copy;
                });
                chunks.push('\n[[TABLE]]\n' + normalized.map((r) => '| ' + r.join(' | ') + ' |').join('\n') + '\n[[/TABLE]]\n');
              }
              return;
            }
            if (tag === 'br') {
              chunks.push('\n');
              return;
            }
            const isBlock = ['p', 'div', 'section', 'article', 'h1', 'h2', 'h3', 'h4', 'li', 'ul', 'ol', 'tr'].includes(tag);
            if (isBlock) chunks.push('\n');
            node.childNodes.forEach(walk);
            if (isBlock) chunks.push('\n');
          };
          walk(clone);
          const raw = chunks.join('');
          const lines = raw.split('\n').map((line) => cleanLine(line));
          const kept = [];
          for (const line of lines) {
            if (line === '' && kept.length && kept[kept.length - 1] === '') continue;
            kept.push(line);
          }
          return kept.join('\n').trim();
        };
        const selectors = ['.PDF_pox', '.qwContent', '#fullText', '.PDF_box .PDF_pox'];
        for (const sel of selectors) {
          const el = document.querySelector(sel);
          if (!el) continue;
          const text = clean(el);
          if (text && text.trim().length > 30) return text;
        }
        return '';
      }).catch(() => '');
      let rawText = '';
      let restricted = false;
      for (let i = 0; i < 24; i++) {
        restricted = await detectRestricted();
        if (restricted) break;
        rawText = await extractArticle();
        if (rawText && rawText.trim().length > 60) break;
        await sleep(500);
      }
      if (restricted) {
        print({
          ok: false,
          restricted: true,
          message: '该文书属于依法不公开内容，中国裁判文书网不提供原文查看。',
        });
      } else if (!rawText || !rawText.trim()) {
        print({ ok: false, message: '原文内容为空，请稍后重试或确认登录状态有效' });
      } else {
        const cleaned = rawText
          .replace(/\r\n?/g, '\n')
          .replace(/\u00a0/g, ' ')
          .replace(/[\u200b\u200c\u200d\ufeff]/g, '')
          .split('\n')
          .map((line) => line.replace(/[ \t]+$/g, '').trim())
          .join('\n')
          .replace(/\n{3,}/g, '\n\n')
          .trim();
        if (!cleaned) {
          print({ ok: false, message: '原文内容为空' });
        } else {
          await persistCookies(browser);
          print({ ok: true, text: cleaned, message: '已加载裁判文书原文' });
        }
      }
    } catch (error) {
      print({ ok: false, message: '原文加载失败：' + (error?.message || String(error)) });
    } finally {
      await detailPage.close().catch(() => {});
    }
    return;
  }

  const rawParams = (() => {
    if (args.params) {
      try { return JSON.parse(String(args.params)); } catch { return {}; }
    }
    return {};
  })();
  const rawQuery = String(rawParams.query || args.query || '').trim();
  const causeForSanitize = String(rawParams.cause || '').trim();
  let query = sanitizeQuery(rawQuery, causeForSanitize);
  const limit = Math.max(1, Math.min(Number(rawParams.limit || args.limit || 10), 100));
  const scopeMap = {
    '全文': 's21', 'full': 's21',
    '首部': 's22', 'head': 's22',
    '当事人段': 's53', 'party': 's53',
    '诉讼记录': 's23', 'record': 's23',
    '事实': 's25', 'facts': 's25',
    '理由': 's26', 'reasoning': 's26',
    '判决结果': 's27', 'result': 's27',
    '尾部': 's28', 'tail': 's28',
    '其他': 's54', 'other': 's54',
  };
  const scopeKey = scopeMap[String(rawParams.keywordScope || '全文')] || 's21';
  const advancedFields = ['cause', 'caseName', 'caseNo', 'courtName', 'province', 'city', 'region',
    'courtLevel', 'caseType', 'procedureType', 'documentType', 'dateFrom', 'dateTo', 'caseLevel',
    'publicType', 'judge', 'party', 'lawFirm', 'lawyer', 'legalBasis'];
  const hasAdvanced = advancedFields.some((key) => String(rawParams[key] || '').trim().length > 0);
  if (!query && !hasAdvanced) {
    print({ ok: false, count: 0, items: [], message: '请至少填写一个检索条件' });
    return;
  }

  page.setDefaultTimeout(5000);
  page.setDefaultNavigationTimeout(30000);

  const buildQueryString = (causeResolved, regionResolved) => {
    const parts = [];
    const add = (key, value) => {
      const text = String(value ?? '').trim();
      if (text) parts.push(encodeURIComponent(key) + '=' + encodeURIComponent(text));
    };
    if (query) add(scopeKey, query);
    if (String(rawParams.cause || '').trim() && causeResolved) {
      add('s16', rawParams.cause);
      add(causeResolved.key, causeResolved.id);
    }
    add('s1', rawParams.caseName);
    add('s7', rawParams.caseNo);
    if (regionResolved?.s33) add('s33', regionResolved.s33);
    if (regionResolved?.s39) add('s39', regionResolved.s39);
    if (!regionResolved?.s39 && regionResolved?.s2) add('s2', regionResolved.s2);
    add('s2', rawParams.courtName);
    add('s4', rawParams.courtLevel);
    add('s8', rawParams.caseType);
    add('s9', rawParams.procedureType || rawParams.procedure);
    add('s6', rawParams.documentType);
    add('cprqStart', rawParams.dateFrom);
    add('cprqEnd', rawParams.dateTo);
    add('s44', rawParams.caseLevel);
    add('s43', rawParams.publicType);
    add('s18', rawParams.judge);
    add('s17', rawParams.party);
    add('s20', rawParams.lawFirm);
    add('s19', rawParams.lawyer);
    add('flyj', rawParams.legalBasis);
    return parts.join('&');
  };

  const causeName = String(rawParams.cause || '').trim();
  let regionName = String(rawParams.region || '').trim();
  let provinceName = String(rawParams.province || '').trim();
  let cityName = String(rawParams.city || '').trim();
  if (regionName) {
    if (!provinceName && !cityName) {
      if (/(省|自治区|特别行政区)$/.test(regionName) || ['北京市', '天津市', '上海市', '重庆市'].includes(regionName)) {
        provinceName = regionName;
      } else if (regionName.endsWith('市')) {
        cityName = regionName;
      }
    }
  }
  let causeResolved = null;
  let regionResolved = null;
  if (causeName || provinceName || cityName) {
    await clearSearchState(page);
    try {
      await page.goto(SEARCH_URL, { waitUntil: 'domcontentloaded', timeout: 30000 });
    } catch {}
    await sleep(1800);
    if (isLoginPage(page)) {
      await page.bringToFront().catch(() => {});
      print({
        ok: false, count: 0, items: [], needLogin: true,
        message: `登录状态已失效，请在 ${cfg.name} 中完成中国裁判文书网登录后重试（登录一次后会保存在本机浏览器配置中）`,
        url: page.url(),
      });
      return;
    }
    if (causeName) {
      causeResolved = await page.evaluate((name) => {
        const dic = window.wenshulist?.dic;
        if (!dic) return null;
        const map = dic.ayNameKeyMap || {};
        let item = map[name];
        if (!item) {
          const all = Object.values(dic.ayValueMap || {});
          item = all.find((v) => v && v.text === name) || all.find((v) => v && v.text && (v.text.includes(name) || name.includes(v.text)));
        }
        if (!item || !item.id || item.id === '-1') return null;
        let depth = 0;
        let parent = item.parent;
        while (parent && dic.ayValueMap && dic.ayValueMap[parent]) {
          depth += 1;
          parent = dic.ayValueMap[parent].parent;
        }
        return { key: 's' + (11 + depth), id: String(item.id), text: item.text || name };
      }, causeName).catch(() => null);
      if (!causeResolved) {
        // 案由字典里没有完全匹配的写法时，不直接报错：把律师给的关键词清洗后走全文关键词检索。
        const fallbackKeyword = String(causeName)
          .replace(/(?:类)?犯罪$/g, '')
          .replace(/类案件$/g, '')
          .replace(/类案$/g, '')
          .replace(/罪$/g, '')
          .trim();
        if (fallbackKeyword) {
          query = sanitizeQuery([query, fallbackKeyword].filter(Boolean).join(' '), '');
        }
      }
    }
    if (provinceName || cityName) {
      regionResolved = await page.evaluate(({ provinceName, cityName }) => {
        const areas = window.wenshulist?.areas || [];
        const norm = (v) => String(v || '').replace(/[省市]$/g, '');
        const findArea = (name) => areas.find((a) => a.dataValue === name || a.title === name || norm(a.dataValue) === norm(name) || norm(a.title) === norm(name));
        let area = provinceName ? findArea(provinceName) : null;
        if (!area && cityName) {
          // 仅给出地级市时，先从已知省份辖区里尝试匹配（由裁判文书网法院字典实时查询）。
          const getFy = (parentCode) => {
            let list = [];
            try {
              $.WebSite.getData({
                cfg: 'com.lawyee.judge.dc.parse.dto.LoadDicDsoDTO@loadFyByCode',
                param: { parentCode },
                async: false,
                rollback: (data) => { list = (data && data.fy) || []; },
              });
            } catch {}
            return list;
          };
          for (const candidate of areas) {
            const fy = getFy(candidate.fyCode);
            const hit = fy.find((f) => (f.name || '').includes(norm(cityName)));
            if (hit) {
              return { s33: candidate.dataValue, s39: String(hit.code || ''), s2: hit.name || cityName };
            }
          }
          return { s2: cityName };
        }
        if (!area) return null;
        const out = { s33: area.dataValue };
        if (cityName) {
          let fyList = [];
          try {
            $.WebSite.getData({
              cfg: 'com.lawyee.judge.dc.parse.dto.LoadDicDsoDTO@loadFyByCode',
              param: { parentCode: area.fyCode },
              async: false,
              rollback: (data) => { fyList = (data && data.fy) || []; },
            });
          } catch {}
          const hit = fyList.find((f) => (f.name || '').includes(cityName) || (f.name || '').includes(norm(cityName)));
          if (hit && hit.code) out.s39 = String(hit.code);
          else out.s2 = cityName;
        }
        return out;
      }, { provinceName, cityName }).catch(() => null);
      if (!regionResolved) {
        print({
          ok: false, count: 0, items: [], needLogin: false,
          message: `未能解析地区「${provinceName || cityName}」，请填写标准省级或地市名称，例如：山东省、青岛市、威海市`,
        });
        return;
      }
    }
  }

  const qs = buildQueryString(causeResolved, regionResolved);
  const pageId = 'ol' + Date.now() + Math.floor(Math.random() * 100000);
  const targetURL = qs ? `${SEARCH_URL}?pageId=${pageId}&${qs}` : `${SEARCH_URL}?pageId=${pageId}`;
  page.setDefaultNavigationTimeout(30000);
  await clearSearchState(page);
  try {
    await page.goto(targetURL, { waitUntil: 'domcontentloaded', timeout: 30000 });
  } catch {}
  await sleep(2000);
  if (isLoginPage(page)) {
    await page.bringToFront().catch(() => {});
    print({
      ok: false, count: 0, items: [], needLogin: true,
      message: `登录状态已失效，请在 ${cfg.name} 中完成中国裁判文书网登录后重试（登录一次后会保存在本机浏览器配置中）`,
      url: page.url(),
    });
    return;
  }

  let sawResults = false;
  let sawEmpty = false;
  for (let i = 0; i < 12; i++) {
    await sleep(800);
    const count = await page.locator('.LM_list').count().catch(() => 0);
    if (count > 0) {
      sawResults = true;
      break;
    }
    const body = await bodyText(page);
    if (body.includes('暂无数据')) {
      sawEmpty = true;
      break;
    }
    const lower = body.toLowerCase();
    if (lower.includes('请登录') || lower.includes('扫码登录') || lower.includes('用户登录') || lower.includes('验证码')) {
      print({
        ok: true, count: 0, items: [], needLogin: true,
        message: `中国裁判文书网需要登录或人工验证，请在 ${cfg.name} 窗口完成登录/验证后重试。`,
        url: page.url(),
      });
      return;
    }
  }

  if (!sawResults) {
    const body = await bodyText(page);
    const excerpts = body.replace(/\s+/g, ' ').slice(0, 500);
    const needLogin = !sawEmpty && (excerpts.includes('登录') || excerpts.includes('验证'));
    print({
      ok: sawEmpty,
      count: 0,
      items: [],
      needLogin,
      message: sawEmpty
        ? '中国裁判文书网未检索到相关文书'
        : (needLogin
          ? `中国裁判文书网需要登录或人工验证，请在 ${cfg.name} 窗口中完成登录后重试。`
          : `暂未获取到检索结果（页面状态：${excerpts.slice(0, 160)}）`),
      url: page.url(),
    });
    return;
  }

  const extractItems = async (max) => page.locator('.LM_list').evaluateAll((nodes, cap) => {
    return nodes.slice(0, cap).map((node) => {
      const link = node.querySelector('.list_title h4 a.caseName') || node.querySelector('.list_title h4 a');
      let href = link?.getAttribute('href') || '';
      if (href && !href.startsWith('http')) href = new URL(href, 'https://wenshu.court.gov.cn/website/wenshu/181217BMTKHNT2W0/index.html').toString();
      const title = (link?.textContent || '').trim();
      const court = (node.querySelector('.list_subtitle .slfyName')?.textContent || '').trim();
      const caseNo = (node.querySelector('.list_subtitle .ah')?.textContent || '').trim();
      const judgmentDate = (node.querySelector('.list_subtitle .cprq')?.textContent || '').trim();
      const procedure = (node.querySelector('.labelTwo')?.textContent || '').trim();
      const reason = (node.querySelector('.list_reason p')?.textContent || '').trim();
      const tags = Array.from(node.querySelectorAll('.List_label span'))
        .map((el) => (el.textContent || '').trim()).filter(Boolean);
      let rowkey = '';
      try { rowkey = new URL(href).searchParams.get('docId') || ''; } catch {}
      if (!rowkey) rowkey = node.querySelector('.ListSelect')?.getAttribute('data-value') || '';
      return {
        id: rowkey || href || title,
        title, court, caseNo, judgmentDate, procedure, reason, tags, url: href,
        source: '中国裁判文书网',
      };
    });
  }, max);

  const totalText = await page.locator('.con_right').innerText().catch(() => '');
  const m = totalText.match(/共检索到\s*(\d+)\s*篇/);
  const total = m ? (Number(m[1]) || 0) : 0;
  const targetCount = Math.min(limit, total > 0 ? total : limit);
  const collected = [];
  const seen = new Set();
  const appendItems = (list) => {
    for (const item of list) {
      if (seen.has(item.id)) continue;
      seen.add(item.id);
      collected.push(item);
      if (collected.length >= targetCount) break;
    }
  };
  appendItems(await extractItems(targetCount));

  let guardPages = 0;
  while (collected.length < targetCount && guardPages < 40) {
    guardPages += 1;
    const nextBtn = page.locator('.pageButton').filter({ hasText: '下一页' }).first();
    if (await nextBtn.count() === 0) break;
    const cls = (await nextBtn.getAttribute('class').catch(() => '')) || '';
    if (cls.includes('disabled')) break;
    const firstBefore = await page.locator('.LM_list .ListSelect').first().getAttribute('data-value').catch(() => '');
    await nextBtn.click({ timeout: 5000 }).catch(() => {});
    let changed = false;
    for (let i = 0; i < 20; i++) {
      await sleep(350);
      const firstAfter = await page.locator('.LM_list .ListSelect').first().getAttribute('data-value').catch(() => '');
      if (firstAfter && firstAfter !== firstBefore) { changed = true; break; }
    }
    if (!changed) break;
    const remaining = targetCount - collected.length;
    appendItems(await extractItems(remaining));
  }
  const items = collected;
  const finalTotal = total || items.length;
  await persistCookies(browser);

  print({
    ok: true,
    count: finalTotal,
    items,
    needLogin: false,
    message: `已从中国裁判文书网检索到 ${finalTotal} 篇文书`,
    query: (() => {
      const bits = [];
      if (query) bits.push(query);
      if (causeName) bits.push(causeName);
      if (provinceName) bits.push(provinceName);
      if (cityName) bits.push(cityName);
      if (rawParams.dateFrom || rawParams.dateTo) bits.push(`${rawParams.dateFrom || '不限'} 至 ${rawParams.dateTo || '不限'}`);
      return bits.length ? bits.join(' · ') : (hasAdvanced ? '高级检索' : '');
    })(),
    url: page.url(),
  });
}

main().catch((error) => {
  print({ ok: false, count: 0, items: [], message: error?.message || String(error) });
});
