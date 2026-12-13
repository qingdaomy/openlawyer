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

## 视频配图

`tools/video/make_video.py --images auto|on|off`：

- 每句口播配一张 AI 画面当背景，字幕压在画面上；
- `--image-budget` 控制最多生成几张（默认 4），超过时按位置复用；
- `--image-width/--image-height` 默认 768×1344，生成后由 ffmpeg 放大到 1080×1920；
- 单张失败只影响那一张，自动退回渐变文字卡，视频照常出片。

单张 768×1344 约 50–60 秒，1080×1920 约 3 分钟，所以默认走小图放大。

## 目录约定

所有脚本、法规库、CLI 都装在：

```
~/Library/Application Support/OpenLawyer/tools/
```

App 只在首次缺少文件时从仓库复制一次，之后不再读 `~/Desktop`，
因此 macOS 不会再弹「访问桌面文件夹」的授权框。合同 PDF 也写在
`~/Library/Application Support/OpenLawyer/contracts/`。
