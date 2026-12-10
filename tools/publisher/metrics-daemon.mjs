import { chromium } from 'playwright-core';
import { spawn } from 'child_process';
import fs from 'fs';
import os from 'os';
import path from 'path';

const CDP = 'http://127.0.0.1:9222';
const PROFILE = '/tmp/edge-full';
const EDGE = '/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge';
const OUT_DIR = path.join(os.homedir(), 'Library/Application Support/OpenLawyer');
const OUT_FILE = path.join(OUT_DIR, 'douyin-metrics.json');
const INTERVAL = 60 * 60 * 1000;
const MAX_SNAPSHOTS = 24 * 7;

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function connect() {
  try {
    return await chromium.connectOverCDP(CDP);
  } catch {
    spawn(EDGE, [`--remote-debugging-port=9222`, `--user-data-dir=${PROFILE}`], {
      detached: true,
      stdio: 'ignore',
    }).unref();
    await sleep(7000);
    return await chromium.connectOverCDP(CDP);
  }
}

async function fetchMetrics() {
  const browser = await connect();
  const context = browser.contexts()[0];
  const page = context.pages().find((p) => p.url().includes('creator.douyin.com')) || context.pages()[0] || await context.newPage();

  await page.goto('https://creator.douyin.com/creator-micro/content/manage', {
    waitUntil: 'domcontentloaded',
    timeout: 60000,
  });
  await page.waitForTimeout(4000);

  const data = await page.evaluate(async () => {
    const r = await fetch(
      'https://creator.douyin.com/janus/douyin/creator/pc/work_list?status=0&count=12&max_cursor=0&scene=star_atlas&device_platform=android&aid=1128',
      { credentials: 'include' }
    );
    return await r.json();
  });

  return (data.aweme_list || []).map((item) => ({
    aweme_id: item.aweme_id,
    desc: item.desc || '',
    create_time: item.create_time || 0,
    stats: item.statistics || {},
  }));
}

function save(items) {
  fs.mkdirSync(OUT_DIR, { recursive: true });
  let payload = { snapshots: [] };
  try { payload = JSON.parse(fs.readFileSync(OUT_FILE, 'utf8')); } catch {}
  payload.snapshots.push({ ts: Date.now(), items });
  payload.snapshots = payload.snapshots.slice(-MAX_SNAPSHOTS);
  fs.writeFileSync(OUT_FILE, JSON.stringify(payload));
}

async function tick() {
  try {
    const items = await fetchMetrics();
    save(items);
    const total = items.reduce((sum, i) => sum + (i.stats.play_count || 0), 0);
    console.log(`[${new Date().toISOString()}] ${items.length} videos, plays=${total}`);
  } catch (error) {
    console.error(`[${new Date().toISOString()}] metrics failed:`, error.message);
  }
}

await tick();
while (true) {
  await sleep(INTERVAL);
  await tick();
}
