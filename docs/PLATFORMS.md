# 多平台接入与测试说明

## 已接入平台

| 平台 | 绑定方式 | 发布通道 | 当前状态 |
|---|---|---|---|
| 抖音 | 官方 OAuth + 浏览器接管 | Playwright / CDP | 已实际发布验证 |
| 视频号 | 浏览器扫码登录 | `tools/publisher/multi-publish.mjs` | 适配器完成，待账号登录验证 |
| 小红书 | 浏览器扫码登录 | `tools/publisher/multi-publish.mjs` | 适配器完成，待账号登录验证 |
| 快手 | 浏览器扫码登录 | `tools/publisher/multi-publish.mjs` | 适配器完成，待账号登录验证 |

三个新平台与抖音共用同一套 Edge + CDP 会话，不保存账号密码。

## 9 点激活流程

1. 打开 OpenLawyer → 设置 → 发布平台，依次点视频号 / 小红书 / 快手。
2. 点「打开创作者中心」，在 Edge 内由律师本人扫码登录。
3. 回到 OpenLawyer 点「检测浏览器」，确认已进入后台。
4. 点「我已在浏览器登录，标记绑定」。
5. 内容 → 多平台发布，选择成片和平台，先点「生成草稿」。
6. 检查各平台截图与字段，确认后点「确认发布」。

## 命令测试

```bash
cd tools/publisher

# 不连接浏览器，检查适配器配置
node multi-publish.mjs --platform xiaohongshu --dry-run
node multi-publish.mjs --platform wechat --dry-run
node multi-publish.mjs --platform kuaishou --dry-run

# 连接已登录的 Edge，检查当前页面
node multi-publish.mjs --platform xiaohongshu --check

# 填草稿（不发布）
node multi-publish.mjs --platform xiaohongshu \
  --video /path/to/video.mp4 \
  --title "标题" \
  --desc "简介 #律师普法"

# 确认发布
node multi-publish.mjs --platform xiaohongshu \
  --video /path/to/video.mp4 \
  --title "标题" \
  --desc "简介 #律师普法" \
  --confirm
```

## 边界

- 登录、扫码、刷脸必须由律师本人完成。
- 平台页面结构和风控会变化，首次真实发布后需要按页面实际 DOM 调整选择器。
- 评论读取与数据采集目前以抖音 Bridge 为完整实现；其他平台先完成发布链路，指标接口在账号登录后再校准。
- 所有发布动作默认只生成草稿并截图，必须人工确认后才执行最终发布。

## 数据展示规划

手机端「新媒体数据」已经预留四个平台入口，当前只有抖音有真实采集快照。

| 平台 | 计划指标 | 当前状态 |
|---|---|---|
| 抖音 | 播放、评论、点赞、收藏、分享 | 已采集 |
| 视频号 | 播放、推荐、评论、点赞、转发 | 待登录后校准 |
| 小红书 | 曝光、阅读、点赞、收藏、评论 | 待登录后校准 |
| 快手 | 播放、点赞、评论、分享、粉丝 | 待登录后校准 |

没有采集到数据时显示 `--`，不使用演示数字。Hub 的 `/api/metrics` 已预留
`byPlatform` 字段，后续每个平台采集到快照后按平台 key 返回，手机端无需改结构。

## 作品与指标采集

`tools/publisher/collect-social.mjs` 通过已登录的 Edge 会话读取：

- 小红书：笔记管理接口 `note/user/posted`
- 视频号：视频管理接口 `post/post_list`
- 快手：作品管理接口 `photo/list`

结果写入 `~/Library/Application Support/OpenLawyer/social-metrics.json`，
Hub 的 `/api/metrics` 通过 `byPlatform` 返回，Mac 和 iOS 共用。
