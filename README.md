# OpenLawyer

本地优先的律师 AI 工作台。六个可命名的助理，把重复劳动交出去，把判断留给自己。

> 状态：v0.1 · macOS / iOS / Android 三端原生应用已可构建运行。Hub 同步与自动化模块正在开发。
> 产品规划见 [docs/PRODUCT.md](docs/PRODUCT.md)。

## 现在已经能做什么

- **工作台**：今日简报、待审批、客户/文档/配方统计
- **六个助理**：总控、内容、客户、文书、日程、资讯
  - 可改名、可停用、可切换「协助 / 自动」信任级别
  - 通知与审计中保留 AI 标识
- **对话**：总控自动分派；发送、发布、交付类动作先进审批
- **客户**：新增、搜索、标签、来源、详情
- **知识**：导入文本范本；三个交付配方（律师函、合同审查、法律意见）
  - 点选字段 → 生成 → 校验清单 → 复制全文
- **设置**：OpenAI 兼容模型（律师自行填写接口地址、模型名称与 API Key，不预置模型地址）、本机存储 API Key、连接测试

未配置模型接口地址、模型名称或 API Key 时不会调用模型，也不会编造法律内容。

## 仓库结构

```
apps/macos        SwiftUI 原生 macOS 应用
apps/ios          SwiftUI 原生 iOS 应用
apps/android      Kotlin + Jetpack Compose 原生 Android 应用
packages/OpenLawyerCore
                  共享核心：模型、SQLite、助理预设、配方执行、简报
docs/PRODUCT.md   产品规划
```

## 三端状态

| 端 | 技术 | 状态 |
|---|---|---|
| macOS | SwiftUI + OpenLawyerCore | 可运行，数据落本地 SQLite |
| iOS | SwiftUI + OpenLawyerCore | 可运行，已接入 Hub 同步 |
| Android | Kotlin + Jetpack Compose | 可构建，已接入 Hub 连接 |

## 运行 macOS 端

需要 Xcode 15+、[xcodegen](https://github.com/yonaskolb/XcodeGen)。

```bash
cd apps/macos
xcodegen generate
open OpenLawyer.xcodeproj
```

或命令行构建：

```bash
cd apps/macos
xcodegen generate
xcodebuild -project OpenLawyer.xcodeproj -scheme OpenLawyer \
  -configuration Debug -destination 'platform=macOS' build
```

首次启动会创建本地数据库：

```
~/Library/Application Support/OpenLawyer/openlawyer.sqlite
```

并写入演示数据（3 位客户、2 份文档、3 个配方、3 条待审批）。

## 运行 iOS 端

```bash
cd apps/ios
xcodegen generate
open OpenLawyerIOS.xcodeproj
```

选择任意 iPhone 模拟器运行。

## 运行 Android 端

需要 JDK 17、Android SDK 35。

```bash
cd apps/android
echo "sdk.dir=$HOME/Library/Android/sdk" > local.properties
./gradlew :app:assembleDebug
```

APK 输出：`app/build/outputs/apk/debug/app-debug.apk`。

安装后：设置 → 连接 Hub，填入 Mac 上的地址与令牌。未连接时使用内置演示数据。

## 连接手机与 Mac

macOS 端启动后会自动开启 Hub 服务（端口 8787）：

1. Mac：设置 → Hub 服务，确认「运行中」
2. iOS：设置 → 连接 Hub，填入 Hub 地址与配对令牌，点「连接」
3. 连接成功后，手机读取的是 Mac 上的同一份数据；聊天、审批、新增客户都写回 Mac

配对令牌保存在系统钥匙串。Hub 只监听本机网络，不经过第三方服务器。
手机与 Mac 需在同一 Tailscale 网络或同一局域网。

## 配置模型

设置 → 模型：

- 接口地址：填写律师自有的 OpenAI 兼容接口地址；应用不预置任何模型地址
- 模型：填写该接口使用的模型名称
- API Key：仅保存在本机，不写入数据库，不进入日志

点击「测试连接」验证。三项配置均由律师自行填写；未填写时不会发起模型请求。

## 设计原则

1. **本地优先**：客户、文书、任务默认不出本机
2. **先审批后执行**：发送、发布、交付、删除永远需要人工确认
3. **一套引擎，多份预设**：六个助理共享同一套工具与权限模型
4. **责任边界**：出庭、签字、最终法律意见、利益冲突判断由律师本人完成

## 许可

Apache-2.0，见 [LICENSE](LICENSE)。
