# BiTing 进度与决策记录

> 每次任务结束（包括中途暂停）必须更新本文件。只写最新状态，历史细节看 git commit。

## 当前状态
- 最后更新：2026-12-26
- 当前阶段：阶段 1 已完成代码、测试、本地 Android 构建与本地 commit/tag；**GitHub 远程 CI、安卓真机安装运行、Windows 构建属于「待外部验收」**（当前云端环境无 GitHub 凭证与真机/Windows 设备）。**等待用户确认验收并答复文末「待用户确认项」后再进入阶段 2**。
- Git 基线：本地分支 `main`，tag `m1-skeleton`（尚未 push 到远程）。

## 各阶段进度
- [x] 阶段 0：需求冻结与文档（PRD / AGENTS / API / PROGRESS 已成稿，包名 BiTing）
- [x] 阶段 1：工程骨架 + CI（本地 `flutter analyze` 0 issue、`flutter test` 5/5 通过、`flutter build apk --debug` 与 `release --split-per-abi` 均构建成功（arm64 release 包实测 15MB，验签通过）；CI 云端运行与真机装机待外部验收）
- [ ] 阶段 2：B 站协议层 + 扫码登录（tag `m2-auth`）
- [ ] 阶段 3：最小可听闭环（tag `m3-playback`）
- [ ] 阶段 4：选集与播放队列
- [ ] 阶段 5：媒体库与设置
- [ ] 阶段 6：Figma UI 还原与 Windows 联调

## 阶段 1 已验证事实（实测，非估算）
- 工具链：Flutter 3.50.4 stable（Dart 3.14.4）/ JDK 17（Temurin）/ AGP 9.3.1 / Gradle 9.5.0 / compileSdk & targetSdk 36 / NDK 28.2.13676358 / build-tools 36.0.0。
- 代码质量：`flutter analyze` → `No issues found!`；`flutter test` → 5 个测试全部通过（骨架页计数器 widget 测试 + PlaybackService/音质契约单测 4 个）。
- Android APK 元数据（`aapt2 dump badging` 实测，arm64 release 包 15MB 且 `apksigner verify` 通过）：
  - `package: name='com.biting.app' versionCode='1' versionName='0.1.0'`
  - `application-label: 'BiTing'`，`targetSdkVersion: '36'`
  - 主清单已含 `android.permission.INTERNET`（release 包同样可联网）。
- 工程关键改动：
  - `namespace` / `applicationId` 为 `com.biting.app`，`MainActivity.kt` 移至 `android/app/src/main/kotlin/com/biting/app/`，Windows 窗口标题与 `Runner.rc` 改为 `BiTing`。
  - Flutter 3.50 模板中 `package:flutter/material.dart` 已废弃，官方改用 `package:material_ui/material_ui.dart`（pubspec 依赖 `material_ui: ^1.1.0`），全部代码已按新写法通过 lint。
  - 依赖仅引入 `flutter_riverpod`、`dio`、`crypto`（dev: `flutter_lints`），未提前安装播放与数据库插件。
  - `lib/src/player/playback_service.dart` 定义纯 Dart 播放契约（不依赖具体播放插件，符合 AGENTS 铁律 4）。
  - `.github/workflows/build.yml` 已配置 push/PR 触发 `pub get → analyze → test → build apk --debug` 并上传 APK 构件（保留 14 天）；**因仓库尚未 push 到 GitHub，云端 workflow 尚未真实运行过**。
  - 应用图标暂用 Flutter 默认图标，正式图标留待 Figma 品牌资产确定后替换。

## 已确认的关键决策
| 决策 | 结论 | 日期 |
|---|---|---|
| 应用名 / Dart 包 / Android 包名 | `BiTing` / `biting` / `com.biting.app`（对齐 BiliPod 风格） | 2026-12-26 |
| 技术栈 | Flutter + Dart；状态管理 Riverpod；网络 dio | 2026-12-26 |
| 播放源 | 仅 B 站**稿件 DASH 音频流**（bvid + cid）。au 号音频区接口已于 2026-11-15 停运，不做 au 号 | 2026-12-26 |
| 搜索双 Tab | 视频 / UP 主。`search_type` 合法值是 `video`、`bili_user`（`bilibili_user`/`user` 会被降级为 `-1200`） | 2026-12-26 |
| 未登录音质 | 实测 `dash.audio` 返回 `30216`（约 64K）、`30232`（约 132K）、`30280`（约 192K）三档，`mime_type=audio/mp4` | 2026-12-26 |
| 音质选项文案 | 自动最高（默认）/ 64K / 132K / 192K / FLAC / Hi-Res（PRD 原「128K」按实测改为 132K） | 2026-12-26 |
| 播放与网络隔离 | Android 倾向 `just_audio`，Windows 倾向 `media_kit`，UI 只依赖 `PlaybackService` | 2026-12-26 |
| 设计风格 | 唯一来源为用户提供的 Figma 设计稿（链接待补） | 2026-12-26 |
| 收藏与历史存储 | v0.1 本地存储（与 BiliPod 本地 Room 一致），不做 B 站写收藏接口同步 | 2026-12-26 |
| 时长过滤 | 不做 BiliPod 的「10 分钟以下过滤」 | 2026-12-26 |
| 二期范围 | SMTC、离线下载、云收藏夹同步、倍速、定时关闭、歌词均放 v0.1 之后 | 2026-12-26 |

## 已知风险与待验证项（阶段 2 重点）
1. **FLAC / Hi-Res 参数未验证**：未登录响应不含 FLAC/Hi-Res 字段；是否需 `fnval=4048`（`16|32|64` 等位组合）或指定 `qn`，必须在阶段 2 用**用户本人登录 Cookie** 实测后写入 `API.md`，禁止写死猜测值。
2. **`buvid3` 指纹激活风控**：自测确认 WBI 链路可用（首页 `Set-Cookie` 拿 `buvid3` → `nav` 取 key → 签名搜索/详情/playurl → CDN 桌面 UA 返回 `206`；移动端 UA 访问 CDN 返回 `403`）。但 Cloudflare/机房 IP 下长时间高频请求仍可能触发 `-412` 或搜索 `v_voucher`，协议层须实现 `API.md` 2.4 的风控重试与退避。
3. **Cookie 持久化安全**：`dio` 无内建 CookieJar，需自写拦截器处理 `Set-Cookie` 与过期时间（无 Expires 的会话 Cookie 不可当成已过期丢弃）；Cookie 必须加密存储（阶段 2 选型 `flutter_secure_storage` 时需确认 Windows 支持或加 DPAPI 方案）。
4. **本机无 GitHub 凭证 / Windows 构建链**：`m1-skeleton` 仅本地提交，GitHub Actions 与 Windows runner 编译需要用户建远程仓库并推送后验证。

## 下一阶段任务包预览（阶段 2：B 站协议层 + 扫码登录）
- 目标：扫码登录成功 → 加密保存 Cookie → 重启保持登录 → 带 WBI 搜索视频/UP 主并解析详情（CID、选集、封面、UP 主、时长）。不做播放器。
- 计划新增依赖（须先写进 PR/PROGRESS 说明理由）：`qr_flutter`（或自绘 `CustomPainter` 画二维码，零原生依赖更稳）、`flutter_secure_storage`（评估 Windows 支持）、`freezed_annotation`/`json_serializable` 或手写不可变模型（为控制构建时间与复杂度，建议手写模型 + 单测覆盖 fixture）。
- 协议实现严格对照 `docs/API.md` 与 `test/fixtures/*.json`；WBI 签名直接跑 `API.md` 0.6 节三组真实测试向量。
- 需用户提供：阶段 2 联调时提供本人 B 站扫码或临时 Cookie 用于测登录态音质（Cookie 只放本地、绝不入库）。

## 待用户确认项
1. 默认 Android 包名 `com.biting.app` 是否认可（对齐 BiliPod `com.bilipod.app` 风格）。
2. PRD 第 10 节 3 个按事实修正的默认处理是否认可：
   - 游客默认可用本地收藏/历史（与 BiliPod 一致）；
   - 搜索第二个 Tab「UP 主」的 v0.1 落地范围：**A** 跳网页 / **B** 一期只打通视频 Tab，UP 主 Tab 放二期 / **C** 做 UP 主投稿列表页（默认建议 **C 或 B**，需拍板）；
   - 歌词不作为 v0.1 必做项。
3. 是否已创建（或准备创建）BiTing 的 GitHub 空仓库？提供仓库地址后可在用户推送代码/配置凭证后触发 CI 验证。

## 变更日志
- 2026-12-26：完成阶段 0 文档（API.md 基于 BiliPod 真实源码 + B 站线上冒烟实测写成，附 5 份脱敏 fixture 和 WBI 测试向量）；完成阶段 1 Flutter 工程骨架、Android/Windows 标识定制、CI workflow；本地通过 analyze、5 项测试与 APK 构建，打 tag `m1-skeleton`。
