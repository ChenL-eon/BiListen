# AGENTS.md — AI 开发协作约定

> 本文件是这个项目的最高规则。任何 AI 在动手前必须先读完本文件 + `docs/PRD.md` + `docs/PROGRESS.md`，再开始工作。
> 本文件只能由项目所有者（或经用户明确授权的变更）修改，AI 不得擅自变更。

## 1. 项目是什么

跨端音乐播放器 **BiListen**（Android + Windows），**播放源来自哔哩哔哩**（稿件视频的音频流，音频区 au 接口已停运）。
技术栈：**Flutter + Dart**。一个工程同时产出 Android APK 与 Windows 桌面程序。

固定标识（原 `BiTing` / `biting` / `com.biting.app` 已于 2026-12-30 经项目所有者拍板更名为以下值，之后不得擅自更改）：

- Dart 包名：`bilisten`
- Android `namespace` / `applicationId`：`com.bilisten.app`
- 应用显示名：`BiListen`
- 参考实现：BiliPod（`https://github.com/ChenL-eon/BiliPod`）——**只参考接口字段与风控经验，不照搬其播客内容过滤规则**（密码/短信登录的极验验证必须走官方 `gt.js` 滑块，不逆向滑块加密算法）。

## 2. 技术栈（固定，不得替换）

| 用途 | 选型 | 引入阶段 |
|---|---|---|
| UI / 框架 | Flutter Material 3（**`package:material_ui/material_ui.dart`**，见下方注意） | 已有 |
| 状态管理 | **flutter_riverpod**（只允许这一种，禁止 Provider / Bloc / GetX 混用） | 已有 |
| 网络 | **dio**，统一封装在协议层 `BiliClient`（Cookie 拦截器自写） | 已有 |
| 哈希/加密 | **crypto**（WBI MD5） | 已有 |
| 凭证/Cookie 加密落盘 | flutter_secure_storage | 阶段 2（已授权引入） |
| 本地数据库 | drift（+ sqlite3_flutter_libs 等配套由 pub.dev 解析） | 阶段 5（任务包授权后引入） |
| 轻量设置 | shared_preferences | 阶段 5 |
| 二维码展示 | qr_flutter | 阶段 2（已授权提前引入，纯 Dart 画二维码） |
| Android 播放 | just_audio + audio_service（底层 Media3） | 阶段 3 |
| Windows 播放 | media_kit + media_kit_libs_windows_audio | 阶段 4 |
| Windows 窗口/托盘/热键 | window_manager / tray_manager / hotkey_manager | 阶段 7 |
| Windows 媒体会话（SMTC）与桌面悬浮歌词 | **自研 Windows 原生小 DLL（C++/WinRT，经 CMake 编译进 Release bundle，Dart 用 `dart:ffi` 调用）**；禁止引入第三方多窗口插件，禁止魔改第三方包 `cnativeapi` 源码 | 阶段 9B / 9C（2026-12-29 用户拍板授权） |
| Android 内嵌极验滑块 | **webview_flutter**（仅 Android 分支引用与实例化；Windows 严禁直接调用防 `MissingPluginException`） | 阶段 9D（已授权） |
| Windows 内嵌极验滑块 | **webview_win_floating**（仅 Windows 分支引用与实例化 `WinWebViewController`，承载 `127.0.0.1` 回环页但不开外部浏览器；初始化/加载失败自动回退原回环浏览器方案；传递依赖 `fullscreen_window` 不单独直接使用） | 9D 内嵌增补（2026-12-30 用户授权） |
| RSA 密码加密 | **encrypt**（纯 Dart；仅用于密码登录 `hash + password` 的 PKCS1 公钥加密） | 阶段 9D（已授权） |
| 外部歌词文本请求 | 复用 **dio** 独立实例（不挂 B 站 Cookie 拦截器），零新增依赖 | 阶段 9C（已授权） |

**重要：Flutter 3.50 的 Material 包变更**
- 项目基于 Flutter 3.50 模板，`package:flutter/material.dart` 已被官方标记为 `@Deprecated`。
- 所有 Material widget 统一 `import 'package:material_ui/material_ui.dart';`（riverpod 测试与 widget test 同样用它），**禁止再 import `package:flutter/material.dart`**（会产生 deprecation 告警）。
- 写代码前可用 `flutter analyze` 确认无弃用警告。

**版本与依赖规则**：
- 不得凭记忆写版本号：必须先在 pub.dev 查当前稳定版并写入 `pubspec.yaml`，提交 `pubspec.lock`。
- **只在对应阶段引入该阶段允许的依赖**：上表标了「引入阶段」的包，在阶段 1–2 即使表里有也不许提前安装，必须等对应阶段任务包明确授权。dev 工具（如代码生成）同样需授权。
- Riverpod 状态写法优先 `NotifierProvider` / `AsyncNotifierProvider` / `StreamProvider`（Riverpod 3.x 主库导出），不使用已移入 legacy 的写法。

## 3. 目录结构（约定，不得随意变动）

```
lib/
  main.dart                         # 只负责 ProviderScope + 启动 BiListenApp
  src/
    app/                            # 根组件、主题；stage2_home_page 为阶段 2–5 功能验收壳首页（阶段 6 按 Figma 替换）
    core/
      theme/tokens.dart             # Figma design tokens 唯一来源
      constants/                    # 应用常量
      error/                        # 统一错误类型
      utils/                        # 通用工具（时长解析、URL 规范化等）
    data/
      bili/                         # B 站协议层：WBI、Cookie 拦截器、登录、搜索、详情、playurl
      db/                           # drift 表与 DAO（阶段 5）
      settings/                     # 设置读写（阶段 5）
    player/
      playback_service.dart         # PlaybackService 抽象 + TrackRef / StreamInfo / PlaybackState（纯 Dart）
      android/                      # just_audio + audio_service 实现（阶段 3）
      windows/                      # media_kit 实现（阶段 4）
    features/                       # login / home / search / detail / player / library / settings
    widgets/                        # 共享组件
test/                               # 单元测试、widget test
test/fixtures/                      # 脱敏真实响应 fixture（已就绪，勿删改字段结构）
docs/                               # PRD.md / PROGRESS.md / API.md
```

## 4. 铁律（违反即返工）

1. **播放只经 `PlaybackService` 接口**：UI 与 `features/`、`data/` 禁止 import `just_audio` / `media_kit` / `audio_service`。
2. **B 站请求只经协议层 `BiliClient`**：业务层不得直接发 HTTP；每个接口的字段、参数、响应结构、请求头以 `docs/API.md` 为准，**禁止编造接口字段**。
3. **先计划后代码**：接到任务先输出「改动计划 + 涉及文件清单 + 验收方式」，等用户确认后再写代码（除非用户明确说「直接开始」）。
4. **一次只做一个阶段/模块**：单次改动超过 5 个文件先拆分说明；不顺手重构无关代码；不碰 `.toolchains/`、`.refs/`（本地构建环境与参考源码，已 gitignore）。
5. **不擅自加依赖**：要加新包先说明理由并等确认。
6. **每轮必须自检**：`flutter analyze` 0 issue、`flutter test` 全部通过，并把真实输出贴进回复（不准编造）。
7. **报错处理**：先给根因和最小复现，再给修复；禁止连环盲改。
8. **平台差异显式分支**：Android 实现与 Windows 实现分开，共享代码不得无条件调用平台插件，防止另一端 `MissingPluginException`。`windows/` 目录代码不能在 Linux 上编译测试时，须保证条件导入或仅被桌面入口引用。
9. **安全与合规**：Cookie、token 不得写入日志或明文 prefs；**账号密码与短信验证码绝不落盘、绝不写日志或 prefs，密码明文仅在内存中即时 RSA 加密（`hash + password`）后丢弃，极验只走官方 `gt.js` 滑块、绝不逆向或绕过**；只播放当前登录账号本身有权限的内容，**不做任何付费/充电/会员内容绕过**；`rights.pay / arc_pay / ugc_pay` 为 1 的稿件在 UI 标注「付费/充电专属」。
10. **每阶段结束更新 `docs/PROGRESS.md`**：当前阶段、已完成、关键决策、已知问题、验收结果。
11. **UI 以实现 Figma 设计稿为准**：颜色、字体、圆角、间距必须取自 `lib/src/core/theme/tokens.dart` 的 design tokens 或 Theme，禁止页面里散落硬编码色值；未出 Figma 稿的页面先按 Material 3 默认样式实现。
12. **协议层不做 BiliPod 的播客过滤**：不在协议层过滤「10 分钟以下」或特定分区/标题关键词；协议层返回完整解析结果，业务开关（若有）必须默认全放行并显式命名。

## 5. 协议与播放层约定（核心）

- 完整细则、WBI 测试向量与 fixture 清单一律看 **`docs/API.md`**，下面仅列最关键红线：
  - **双 UA**：普通接口用移动端 UA；**音频流 CDN 必须用桌面 `MEDIA_UA` + `Referer` + `Origin`（已登录带 `SESSDATA`）**，否则实测 CDN 403。`passport` 接口禁止带 `Origin`。
  - **Cookie**：dio 无内建 CookieJar，必须实现 Cookie 拦截器（Set-Cookie 解析、domain 匹配、无 Expires 会话 Cookie 不当过期删除、加密持久化）。
  - **buvid3**：首次无 buvid3 时访问网页首页拿服务端下发的 buvid3；已有则绝不刷首页覆盖；禁止拿 spi 的 `b_3` 冒充 buvid3。
  - **WBI**：只对 `api.bilibili.com` 含 `/wbi/` 的路径签名；`nav` 返回 `code=-101` 也要取 `wbi_img`；key 缓存 12h，`-403/-352` 强制刷新后最多重试 1 次。
  - **扫码登录**：状态看 `data.code`（0 成功 / 86101 未扫 / 86090 已扫待确认 / 86038 过期），间隔 2s 串行轮询，成功 Cookie 直接来自 `poll` 的 `Set-Cookie`（不要再请求 `data.url`）。
  - **风控包**：搜索 `code=0` 也要检查 `data.v_voucher`，命中则延迟 600ms 并临时去掉 `buvid3` 重试一次，区分空结果与风控。
  - **搜索范围**：只调 `search_type=video`（用户始终未授权 UP 主搜索，仍不做）。
  - **本地与云端收藏/历史**：本地收藏与本地历史始终只存本地 SQLite、不写 B 站；阶段 9A 起支持**只读**拉取 B 站云端收藏夹与云端播放历史（需登录，不写本地 SQLite、不调 B 站收藏写接口），协议层完整解析不做时长/分区过滤。
  - **歌词（阶段 9C 起）**：只拉歌词文本（优先 B 站 CC 字幕 `x/player/wbi/v2`，无 CC 字幕时按拍板用网易云公开 LRC 文本兜底，支持手动改关键词重搜）；歌词请求绝不携带 B 站 Cookie，**音频流仍 100% 只来自 B 站 `playurl`**。
  - **密码/短信登录（阶段 9D 起）**：扫码登录保持默认主入口；密码加密公钥 `web/key`（`hash+password`）与极验 `captcha` 参数（`token/gt/challenge`）有时效，**必须每次点击前现取现用、禁止跨次缓存**；成功 Cookie 由现有 `CookieJar` 收集并加密持久化。
  - **Windows SMTC（阶段 9B 起）**：SMTC 开启期间**停用物理媒体键的全局 `RegisterHotKey`（保留 `Ctrl+Alt` 备用组合键热键）**，防止 Windows 把媒体键同时发给 SMTC 和全局热键造成一次按键连跳两首；SMTC 停用或退出 App 时恢复原行为并释放原生会话。
  - **播放条目**：`TrackRef` 基于 `bvid` + `cid`（无 au 号），`cid` 未知时通过详情补一次并缓存；只接受无视频画面的纯音频播放。
  - **直链与续播**：直链只内存缓存；过期或 403/410 自动重解析并从原 position 续播；预取下一首最多 1 首且失败静默放弃，不高频打 `playurl`。
  - **音质**：以 `playurl` 返回的 `dash.audio` 为准，先按已验证档位 `id` 匹配，再按 `bandwidth` 降级；`FLAC/Hi-Res` 的 id 未实测验证前匹配不到就降级，禁止写死猜测值。

## 6. 常用命令

```bash
flutter pub get
flutter analyze
flutter test
dart format lib test
flutter build apk --release          # 或 --debug，Linux 也可执行
flutter build windows --release      # 仅 Windows 本机可执行（需 VS C++ 工作负载）
```

## 7. 给 AI 的任务指令模板

```text
先读：AGENTS.md、docs/PRD.md、docs/PROGRESS.md、docs/API.md（涉及协议时）
本阶段目标：<一句话>
允许改动目录：<限定范围>
约束：不新增依赖（或明确列出允许新增的依赖名）/ 不改公共接口
要求：先给改动计划 + 文件清单，确认后再写代码
完成后：跑 dart format、flutter analyze、flutter test，贴真实输出，更新 docs/PROGRESS.md
```

## 8. 完成定义（DoD）

- **验收诚信铁律**：本机无法执行的验证项（如缺 GitHub 凭证导致 CI 未真实跑过、Linux 环境无法编译 Windows 包、无安卓真机），必须在 `PROGRESS.md` 和验收报告中如实标为「未执行 / 待外部验收」，**严禁写成已通过**。
- 本地构建遇到 NDK 解压报错、Maven 超时、JDK 证书、`HTTP_PROXY` 为空等环境问题，先查 `README.md` 的「本地环境排错备忘」，不要盲改工程源码。
- `flutter analyze` 0 issue、`flutter test` 全绿；
- 协议层有离线单测（使用 `test/fixtures/` 与 0.6 WBI 测试向量 + 假 HttpClientAdapter）；
- 对照 `docs/PRD.md` 验收项逐条可验证；
- `docs/PROGRESS.md` 已更新；
- git commit 记录本阶段改动并打 tag。
