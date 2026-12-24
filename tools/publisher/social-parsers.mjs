// 各平台作品列表归一化解析（纯函数，便于单元测试）。
function num(value) {
  const n = Number(value ?? 0);
  return Number.isFinite(n) ? Math.trunc(n) : 0;
}

function stats({ play = 0, comment = 0, digg = 0, share = 0, collect = 0 } = {}) {
  return {
    play_count: num(play),
    comment_count: num(comment),
    digg_count: num(digg),
    share_count: num(share),
    collect_count: num(collect),
  };
}

export function parseXiaohongshu(body) {
  const notes = body?.data?.notes;
  if (!Array.isArray(notes)) return null;
  return notes.map((note) => ({
    aweme_id: String(note.id ?? ''),
    desc: String(note.display_title ?? ''),
    create_time: num(note.visible_time) * 1000,
    stats: stats({
      play: note.view_count,
      comment: note.comments_count,
      digg: note.likes,
      share: note.shared_count,
      collect: note.collected_count,
    }),
  }));
}

export function parseWechat(body) {
  const list = body?.data?.list;
  if (!Array.isArray(list)) return null;
  return list.map((item) => {
    const shortTitle = Array.isArray(item.desc?.shortTitle) ? item.desc.shortTitle[0]?.shortTitle : undefined;
    const description = item.desc?.description ?? shortTitle ?? '';
    return {
      aweme_id: String(item.objectId ?? ''),
      desc: String(description).split('\n')[0].trim(),
      create_time: num(item.createTime) * 1000,
      stats: stats({
        play: item.readCount,
        comment: item.commentCount,
        digg: item.likeCount,
        share: item.forwardCount,
        collect: item.favCount,
      }),
    };
  });
}

export function parseKuaishou(body) {
  const list = body?.data?.list ?? body?.data?.photoList;
  if (!Array.isArray(list)) return null;
  return list.map((item) => {
    const rawTime = item.createTime ?? item.timestamp ?? 0;
    const createTime = String(rawTime).length > 10 ? num(rawTime) : num(rawTime) * 1000;
    return {
      aweme_id: String(item.photoId ?? item.id ?? ''),
      desc: String(item.caption ?? item.desc ?? item.title ?? ''),
      create_time: createTime,
      stats: stats({
        play: item.viewCount ?? item.playCount,
        comment: item.commentCount,
        digg: item.likeCount,
        share: item.shareCount,
        collect: item.collectCount,
      }),
    };
  });
}

export function parseDouyinWorkList(body) {
  const list = body?.aweme_list;
  if (!Array.isArray(list)) return null;
  return list.map((item) => {
    const rawTime = item.create_time ?? 0;
    return {
      aweme_id: String(item.aweme_id ?? ''),
      desc: String(item.desc ?? ''),
      create_time: Number(rawTime || 0),
      stats: stats({
        play: item.statistics?.play_count,
        comment: item.statistics?.comment_count,
        digg: item.statistics?.digg_count,
        share: item.statistics?.forward_count ?? item.statistics?.share_count,
        collect: item.statistics?.collect_count,
      }),
    };
  });
}

export function mergeDouyinMetrics(previous, items, now, maxSnapshots = 24 * 7) {
  const snapshots = Array.isArray(previous?.snapshots) ? previous.snapshots.slice() : [];
  snapshots.push({ ts: now, items });
  return { snapshots: snapshots.slice(-maxSnapshots) };
}

export function mergeSocialMetrics(previous, updates, now) {
  const platforms = { ...(previous?.platforms || {}) };
  for (const [key, items] of Object.entries(updates || {})) {
    platforms[key] = { ts: now, items };
  }
  return { updatedAt: now, platforms };
}
