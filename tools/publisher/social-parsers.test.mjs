import test from 'node:test';
import assert from 'node:assert/strict';
import {
  parseXiaohongshu,
  parseWechat,
  parseKuaishou,
  parseDouyinWorkList,
  mergeDouyinMetrics,
  mergeSocialMetrics,
} from './social-parsers.mjs';

test('小红书作品解析', () => {
  const items = parseXiaohongshu({ data: { notes: [{
    id: 'n1', display_title: '标题', visible_time: 1700000000,
    view_count: 96, comments_count: 2, likes: 3, shared_count: 4, collected_count: 5,
  }] } });
  assert.equal(items.length, 1);
  assert.deepEqual(items[0], {
    aweme_id: 'n1', desc: '标题', create_time: 1700000000000,
    stats: { play_count: 96, comment_count: 2, digg_count: 3, share_count: 4, collect_count: 5 },
  });
  assert.equal(parseXiaohongshu({ data: {} }), null);
});

test('视频号作品解析', () => {
  const items = parseWechat({ data: { list: [{
    objectId: 'w1', createTime: 1700000000,
    desc: { description: '第一行\n第二行' },
    readCount: 124, commentCount: 1, likeCount: 2, forwardCount: 3, favCount: 4,
  }] } });
  assert.equal(items[0].aweme_id, 'w1');
  assert.equal(items[0].desc, '第一行');
  assert.equal(items[0].stats.play_count, 124);
  assert.equal(items[0].stats.share_count, 3);
});

test('快手作品解析（毫秒/秒时间兼容）', () => {
  const items = parseKuaishou({ data: { list: [
    { photoId: 'k1', caption: '秒', createTime: 1700000000, viewCount: 10, likeCount: 1 },
    { photoId: 'k2', caption: '毫秒', createTime: 1700000000000, viewCount: 20, likeCount: 2 },
  ] } });
  assert.equal(items[0].create_time, 1700000000000);
  assert.equal(items[1].create_time, 1700000000000);
  assert.equal(items[1].stats.play_count, 20);
});

test('抖音作品解析与快照合并', () => {
  const items = parseDouyinWorkList({ aweme_list: [{
    aweme_id: 123, desc: '作品', create_time: 1700000000,
    statistics: { play_count: 101, comment_count: 2, digg_count: 3, forward_count: 4, collect_count: 5 },
  }] });
  assert.equal(items[0].aweme_id, '123');
  assert.deepEqual(items[0].stats, {
    play_count: 101, comment_count: 2, digg_count: 3, share_count: 4, collect_count: 5,
  });
  const merged = mergeDouyinMetrics({ snapshots: [{ ts: 1, items: [] }] }, items, 2, 1);
  assert.equal(merged.snapshots.length, 1);
  assert.equal(merged.snapshots[0].ts, 2);
});

test('社交快照合并且不丢旧平台', () => {
  const previous = { platforms: { douyin: { ts: 1, items: [{ aweme_id: 'd' }] }, xiaohongshu: { ts: 1, items: [{ aweme_id: 'old' }] } } };
  const merged = mergeSocialMetrics(previous, { xiaohongshu: [{ aweme_id: 'new' }] }, 99);
  assert.equal(merged.updatedAt, 99);
  assert.equal(merged.platforms.douyin.items[0].aweme_id, 'd');
  assert.equal(merged.platforms.xiaohongshu.items[0].aweme_id, 'new');
  assert.equal(merged.platforms.xiaohongshu.ts, 99);
});
