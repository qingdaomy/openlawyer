// 采集视频号、小红书、快手的作品列表与指标，写入本地快照。
// 依赖 Edge 已登录，且通过 CDP 暴露 9222 端口。
import { chromium } from 'playwright-core';
import fs from 'fs';
import os from 'os';
import path from 'path';

const targets = {
  xiaohongshu: {
    url: 'https://creator.xiaohongshu.com/new/note-manager',
    match: '/api/galaxy/v2/creator/note/user/posted',
    parse(body) {
      const notes = body?.data?.notes ?? [];
      return notes.map(note => ({
        aweme_id: String(note.id ?? ''),
        desc: note.display_title ?? '',
        create_time: Number(note.visible_time ?? 0) * 1000,
        stats: {
          play_count: Number(note.view_count ?? 0),
          comment_count: Number(note.comments_count ?? 0),
          digg_count: Number(note.likes ?? 0),
          share_count: Number(note.shared_count ?? 0),
          collect_count: Number(note.collected_count ?? 0)
        }
      }));
    }
  },
  wechat: {
    url: 'https://channels.weixin.qq.com/platform/post/list',
    match: 'post/post_list',
    parse(body) {
      const list = body?.data?.list ?? [];
      return list.map(item => ({
        aweme_id: String(item.objectId ?? ''),
        desc: (item.desc?.description ?? item.desc?.shortTitle?.[0]?.shortTitle ?? '')
          .split('\n')[0]
          .trim(),
        create_time: Number(item.createTime ?? 0) * 1000,
        stats: {
          play_count: Number(item.readCount ?? 0),
          comment_count: Number(item.commentCount ?? 0),
          digg_count: Number(item.likeCount ?? 0),
          share_count: Number(item.forwardCount ?? 0),
          collect_count: Number(item.favCount ?? 0)
        }
      }));
    }
  },
  kuaishou: {
    url: 'https://cp.kuaishou.com/article/manage/video',
    match: '/photo/list',
    parse(body) {
      const list = body?.data?.list ?? body?.data?.photoList ?? [];
      return list.map(item => ({
        aweme_id: String(item.photoId ?? item.id ?? ''),
        desc: item.caption ?? item.desc ?? item.title ?? '',
        create_time: Number(item.createTime ?? item.timestamp ?? 0) * (String(item.createTime ?? '').length > 10 ? 1 : 1000),
        stats: {
          play_count: Number(item.viewCount ?? item.playCount ?? 0),
          comment_count: Number(item.commentCount ?? 0),
          digg_count: Number(item.likeCount ?? 0),
          share_count: Number(item.shareCount ?? 0),
          collect_count: Number(item.collectCount ?? 0)
        }
      }));
    }
  }
};

const outDir = path.join(os.homedir(), 'Library/Application Support/OpenLawyer');
const outFile = path.join(outDir, 'social-metrics.json');
let previous = { platforms: {} };
try {
  previous = JSON.parse(fs.readFileSync(outFile, 'utf8'));
} catch {}

const browser = await chromium.connectOverCDP('http://127.0.0.1:9222');
const context = browser.contexts()[0];
const result = { updatedAt: Date.now(), platforms: {} };

for (const [platform, config] of Object.entries(targets)) {
  const page = await context.newPage();
  let captured = null;
  page.on('response', async response => {
    if (!response.url().includes(config.match)) return;
    try {
      captured = JSON.parse(await response.text());
    } catch {}
  });

  try {
    await page.goto(config.url, { waitUntil: 'domcontentloaded', timeout: 45000 });
    await page.waitForTimeout(7000);
    const items = captured ? config.parse(captured) : [];
    if (!captured && previous.platforms?.[platform]?.items?.length) {
      result.platforms[platform] = previous.platforms[platform];
      console.log(`${platform}: kept previous ${result.platforms[platform].items.length} items`);
    } else {
      result.platforms[platform] = { ts: Date.now(), items };
      console.log(`${platform}: ${items.length} items`);
    }
  } catch (error) {
    if (previous.platforms?.[platform]?.items?.length) {
      result.platforms[platform] = previous.platforms[platform];
      console.log(`${platform}: failed, kept previous`);
    } else {
      result.platforms[platform] = { ts: Date.now(), items: [] };
      console.log(`${platform}: failed ${String(error).slice(0, 120)}`);
    }
  } finally {
    await page.close().catch(() => {});
  }
}

fs.mkdirSync(outDir, { recursive: true });
fs.writeFileSync(outFile, JSON.stringify(result, null, 2));
console.log(outFile);
process.exit(0);
