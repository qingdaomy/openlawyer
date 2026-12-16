# 媒体生成

## 文生图（ComfyUI）

设置 → 媒体模型 → 远程文生图服务：

```
http://100.118.184.70:8189
```

点「检测」会读取服务端的 `system_stats` 与 `object_info`，显示在线状态、可用模型和
引擎类型（Z-Image / ERNIE-Image）。点「设为文生图」把文生图切到远程引擎；失败会
自动退回本地 CoreGraphics 封面，不会让任务卡住。

### 接口约定

- 提交任务走 `POST /api/prompt`，不是 `/prompt`。部分部署在 `/prompt` 前挂了
  按端口锁定模型的网关，会把 `unet_name` 改写成该端口指定的模型名，导致 400。
  `/api/prompt` 是 ComfyUI 原生路由，网关不拦截。
- Z-Image 官方工作流：`UnetLoaderGGUF` + `CLIPLoader(type=lumina2)` +
  `ModelSamplingAuraFlow(shift=3)` + `euler/simple`，8 步，cfg=1，负向用
  `ConditioningZeroOut`。
- ERNIE-Image 工作流：`UnetLoaderGGUF` + `CLIPLoader(ministral, flux2)` +
  `EmptyFlux2LatentImage`，4 步，cfg=1。
- 客户端会按服务端实际模型自动选择工作流。

### 提示词规则

图里不能出现文字。模型会把中文标题画成乱码，所以提示词只描述场景，
并显式要求「画面中不得出现任何文字、汉字、字母、数字、标志、水印」。
主题到场景的映射见 `VisualScene`（Swift）与 `SCENES`（`tools/video/make_video.py`）。

## 视频成片（律师专属墨金风格）

`tools/video/make_video.py --images auto|on|off`：

- 视觉系统：深墨蓝底 + 香槟金强调色，宋体大标题 + 黑体字幕，律政刊物质感；
- 片头：强钩子标题 + 律师名片（姓名/律所/执业方向）+ 期号；
- 正文：每句一景，配合法条索引胶囊、关键词金色高亮、章节编号与底部进度条；
- 片尾：默认生成律师专属关注页（可自定义片尾覆盖）；
- 动效：背景缓慢推近、场景交叉溶解、细网格/暗角/颗粒质感；
- 声音：神经网络配音 + 低音量氛围垫乐，支持 `--music off` 关闭；
- AI 配图提示词固定写入「律师行业专业视觉、律政大片质感」等律师风格描述，
  并显式禁止文字、水印、印章；`--image-budget` 控制最多生成几张（默认 4），
  超过时按位置复用；`--image-width/--image-height` 默认 768×1344；
- 单张失败或 ComfyUI 不可用时，自动退回程序化法律主题画面（天平/法槌/法典/
  立柱等），视频照常出片；
- `--lawyer`、`--firm`、`--areas` 注入真实律师信息；`--style gold|crimson|ink`
  可切换墨金/绛红/黛青三套律师配色。

单张 768×1344 约 50–60 秒，1080×1920 约 3 分钟，所以默认走小图放大。

## 目录约定

所有脚本、法规库、CLI 都装在：

```
~/Library/Application Support/OpenLawyer/tools/
```

App 只在首次缺少文件时从仓库复制一次，之后不再读 `~/Desktop`，
因此 macOS 不会再弹「访问桌面文件夹」的授权框。合同 PDF 也写在
`~/Library/Application Support/OpenLawyer/contracts/`。
