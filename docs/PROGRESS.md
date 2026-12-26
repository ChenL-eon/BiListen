# BiTing 进度与决策记录

> 每次任务结束（包括中途暂停）必须更新本文件。只写最新状态，历史细节看 git commit。

## 当前状态
- 最后更新：2026-12-27
- 当前阶段：阶段 2 **已通过用户真机验收**（tag `m2-auth`），正式进入**阶段 3（最小可听闭环）**；**GitHub 远程 CI、Windows 桌面编译属于「待外部验收」**（用户尚未创建 GitHub 仓库，当前云端无真机/Windows 设备）。
- Git 基线：本地分支 `main`，本阶段提交已打 tag `m2-auth`（未 push 远程，用户尚未创建 GitHub 仓库）。

## 各阶段进度
- [x] 阶段 0：需求冻结与文档（PRD / AGENTS / API / PROGRESS，包名 BiTing）
- [x] 阶段 1：工程骨架 + CI（tag `m1-skeleton`，本地已交付并获用户回复）
- [x] 阶段 2：B 站协议层 + 扫码登录（tag `m2-auth`；`flutter analyze lib test tool` 0 issue、`flutter test` 47/47 通过、真实 B 站联网冒烟 8/8 PASS、arm64 release APK 构建验签通过）
- [ ] 阶段 3：最小可听闭环（tag `m3-playback`，待阶段 2 用户验收后进入）
- [ ] 阶段 4：选集与播放队列
- [ ] 阶段 5：媒体库与设置
- [ ] 阶段 6：Figma UI 还原与 Windows 联调

## 阶段 2 已完成实现明细（实测，非估算）

### 1. 纯 Dart 协议层（零 Flutter 插件耦合，可用 `dart run` 直接联网测试）
- **`BiliClient`**：统一网络出口。`responseType: plain` 自行 `jsonDecode`；`validateStatus` 放行至 `<600` 确保非 200 响应的 `Set-Cookie` 不漏收；业务层统一处理 HTTP `412` 与 JSON `code`；WBI 接口返回 `-403` 时自动 `invalidate` WBI key 并重试 1 次（最多 2 次业务请求）。
- **三个 Dio 拦截器**：
  - `BiliHeaderInterceptor`：默认移动端 UA + Referer；`Origin: https://www.bilibili.com` **仅**发给 `api.bilibili.com`，`passport.bilibili.com` 严格不带 Origin。
  - `BiliCookieInterceptor`：每次请求 `await cookieJar.ready`（避免启动时 Cookie 异步恢复尚未完成导致请求裸奔竞态）；支持 `skipBuvid3` 临时跳过（仅跳 `buvid3`，其余 Cookie 正常带）。
  - `WbiSignInterceptor`：仅对 host 为 `api.bilibili.com`、path 含 `/wbi/` 且未带 `w_rid` 的请求签名；签名后的完整 query 写入 `options.path` 并置空 `queryParameters`，杜绝 `%` 被二次编码为 `%25`。
- **`CookieJar` + `CookieStore` 抽象**：支持 `Domain`/`hostOnly`/`Path`/`Secure`/`Expires`（带逗号日期格式）/`Max-Age` 解析与过期剔除；**无 Expires 的会话 Cookie 绝不被当过期丢弃**；手动导入 Cookie 给 1 年 TTL；`Max-Age` 与过期判断统一使用注入时钟 `_clock`（修复单测抓出的时钟源不一致问题）；写盘走串行 Future 链避免并发覆盖；持久化默认走 `SecureCookieStore`（`flutter_secure_storage`，支持 Android 与 Windows），测试注入 `InMemoryCookieStore`。
- **WBI 签名与 Key 缓存**：`WbiSigner` 三组线上测试向量（V0/V1/V2）100% 通过；`WbiKeyStore` 缓存 12h、并发请求共享同一个 `_inFlight` Future 只拉一次 `nav`（未登录 `code=-101` 也正常提取 `data.wbi_img`）。
- **CookieJar / AuthRepository**：
  - `ensureBuvid`：已有 `buvid3` 不重复暖机；缺 `buvid3` 请求首页收 `Set-Cookie`；缺 `buvid4` 用 `/x/frontend/finger/spi` 的 `data.b_4` 补（绝不改 `b_3`）；并发共享同一 Future。
  - 扫码登录：`generateQr` 只取 `data.url` 和 `data.qrcode_key` 返回 `QrCodeInfo`；`QrLoginSession` 纯 Dart 轮询器（2s 间隔、180s 上限、并发度严格为 1），正确区分 `86101` 未扫码 / `86090` 已扫码待确认 / `86038` 已过期 / `0` 成功；成功 Cookie（`SESSDATA` 等）由拦截器自动从 `Set-Cookie` 收取并落盘；**绝不请求 `data.url`**。
  - **退出零孤儿 Timer（双保险 + 防重入）**：`QrLoginSession` 用自持 `Timer` + `Completer` 实现可立即打断的 sleep；`QrLoginPage` 通过 `PopScope` 把所有退出路径（取消按钮、AppBar 返回、系统返回键/手势、登录成功自动返回）收口到 `_closePage`——先同步 `cancelSession()` 再 pop；`QrLoginController` 同时挂 `ref.onCancel` 与 `ref.onDispose` 双钩子，并用 `_generation` 代数令牌丢弃快速刷新时的旧慢响应，防止旧会话覆盖新会话。
- **ContentRepository（视频搜索 / 详情 / 取流）**：
  - 搜索固定 `search_type=video`、不传 `page_size`；`v_voucher` 非空时延迟后临时 `skipBuvid3=true` 重试一次（`finally` 恢复 false），再中抛 `-1001`，UI 明确区分「风控拦截」与「正常空结果」；**不做 10 分钟以下过滤**。
  - `videoDetail` 内存缓存 + 并发 in-flight 合并；选集优先 `ugc_season` 合集否则分 P `pages`；时长超 59 分钟不取模（如 `440:34` 解析为 26434 秒）；封面 `http://` 自动补 `https://`；标题 HTML 高亮标签剥离；`rights` 付费标记正确识别（仅展示不绕过）。
  - `playUrl`（纯协议，供阶段 3 直接复用）：固定 `fnval=16, fnver=0, fourk=1, platform=pc` 且**不传 `qn`**；`cid<=0` 直接拒绝不发请求；`pickDashAudio` 按 `AudioQuality` 档位选择，FLAC/Hi-Res 未验证字段或目标档缺失时安全降级到最高 `bandwidth`；`buildStreamInfo` 输出桌面 `MEDIA_UA` + `Referer` + `Origin` + 登录态可选 `Cookie: SESSDATA=...` 与直链过期时间（解析 url `deadline` 参数，否则默认 now+2h）。

### 2. 状态管理与功能验收壳 UI（阶段 6 按 Figma 替换正式视觉）
- `authStateProvider`：启动自动从加密存储恢复 Cookie 并拉 `nav` 验证登录态（同时用 `nav.wbi_img` 预热 WBI key），管理昵称头像展示与本地登出（登出清空 CookieJar 与本地持久化，不伪造已退出状态）。
- `qrLoginProvider`（autoDispose）：扫码页二维码展示、过期蒙层点击刷新、倒计时、登录状态文案提示。
- `searchProvider`：搜索关键词、分页加载与防重入锁、下拉刷新。
- `Stage2HomePage`（已替换阶段 1 骨架页）：账号状态卡（游客 / 已登录昵称头像 / 扫码登录入口 / 退出按钮）+ 视频搜索框 + 结果列表（封面、标题、UP 主、时长、播放量）+ 点击弹出详情 bottom sheet（简介、分 P / 合集选集列表、时长、付费标记）。图片加载均带 `errorBuilder` 兜底，支持暗黑主题跟随系统。

### 3. 新增依赖及理由（已写入 `pubspec.yaml` 并 `pub get`）
- `flutter_secure_storage: ^11.2.0`：Cookie 加密落盘（AGENTS 安全要求），官方支持 Android 与 Windows；`pub get` 已自动生成 `windows/flutter/generated_plugin_registrant.cc` 中的 `flutter_secure_storage_windows` 注册与 CMake 列表（Windows 编译仍需外部 Windows 环境实测）。
- `qr_flutter: ^4.1.0`：纯 Dart 二维码绘制组件（内部依赖 `qr 3.0.3`），**零原生代码**，不增加 NDK/CMake 编译负担。

## 阶段 2 验证结果（真实命令输出，不估算）
- **离线单元/Widget 测试**：`flutter test` → **47/47 全部通过**（`All tests passed!`）。
  - 覆盖：WBI 三组测试向量、拦截器签名域名/Origin/query 无 `%25` 二次编码且最终发出参数重算 MD5 与 `w_rid` 完全一致、CookieJar 各类过期与持久化、扫码成功收取 Set-Cookie、串行轮询并发度=1、cancel 立即终止且绝不请求 `data.url`、v_voucher 去 buvid3 重试与 `-1001` 防死循环、详情并发缓存合并、ugc_season 优先、playurl 参数与音质降级、StreamInfo 请求头与过期时间、PlaybackService 契约模型、首页搜索/详情/扫码/登录/登出全流程 Widget 测试、**扫码页关闭后推进 10s 断言轮询次数零增长**。
- **真实 B 站联网冒烟**（新增 `tool/smoke_guest.dart`，命令 `dart run tool/smoke_guest.dart`，内置 2s 间隔、共 8 项检查）→ **8/8 全部 PASS（`SMOKE_RESULT: ALL_PASSED`）**：
  1. `buvid3` / `b_nut` / `buvid4` 真实暖机与 spi 补齐成功。
  2. WBI 线上搜索中文关键词返回 `code=0`、20 条结果。
  3. 含 `~`、`&` 特殊字符关键词线上 WBI 验签通过（**证明 `Uri` 将 `%7E` 规范化为 `~` 后服务端先 decode 再重算 MD5，验签不受影响**）。
  4. `view` 详情解析正常（实测一条 15 分 P 稿件含 `ugc_season` 时优先返回合集 4 首，符合契约）。
  5. `playurl` 返回真实三档 `30216 / 30232 / 30280`（带宽约 64K/100K/204K），直链 `expiresAt` 解析正常。
  6. **音频直链带桌面 UA + Referer + Origin 发 `Range: bytes=0-1023` 实测返回 HTTP `206`，实收 1024 字节音频数据**（证明防盗链请求头真实有效，阶段 3 播放器取流链路已打通协议基础）。
  7. `passport` 扫码二维码生成接口正常返回 `account.bilibili.com` 二维码链接与 `qrcode_key`。
- **静态分析**：
  - `dart analyze tool lib test` → `No issues found!`。
  - 官方 `flutter analyze lib test tool` → **`No issues found! (ran in 25.6s)`，退出码 0**（本地 SDK 装在项目内 `.toolchains` 下，若不带目录参数 `flutter analyze` 会把整个项目根目录交给分析器扫描工具链缓存文件导致卡死，详见 README 排错备忘第 8 条；CI 环境不带 `.toolchains`，`.github/workflows/build.yml` 中直接跑 `flutter analyze` 不受影响）。
- **Android release 构建与包检查**：
  - 命令：`flutter build apk --release --target-platform android-arm64` → 成功（退出码 0，耗时 228.9s；产物 `build/app/outputs/flutter-apk/app-release.apk`）。
  - 最终交付用户的正确安装包为 **`dist/BiTing-0.1.0-m2-auth-fix1-arm64.apk`**（MD5 `dc16a3a8481803bb4f083161fa739cb2`，`libapp.so` 5632KB，含阶段 2 特征字符串 `biting_bili_cookies_v1`、`qrcode/generate`、`qrcode/poll` 与 `FlutterSecureStorage`）。
  - **事故与防呆记录（诚实记录）**：不带 `--split-per-abi` 的 `flutter build apk --release --target-platform android-arm64` 输出文件名是 `app-release.apk`，而初次复制脚本误写为复制阶段 1 残留的 `app-arm64-v8a-release.apk`，导致首发的 m2 安装包实际 MD5 与 m1 旧包完全相同（只验包名/版本/签名未能发现）。**防呆铁律：以后交付 APK 必须同时核对 ① 交付文件 MD5 与本轮最新构建产物完全一致；② 解包 `libapp.so`/`dex` 确认含本阶段新增的特征字符串或类名。**
  - 仅构建 arm64 单 ABI 的原因：首次引入 `flutter_secure_storage` 传递的原生钩子包后，多 ABI（arm/arm64/x64）并发构建会在 `.dart_tool/hooks_runner/` 的 `.lock` 文件锁上自我并发死锁（在 FUSE 网络云盘上卡 10 分钟零进展）；改为单 ABI 后钩子瞬间通过。
  - `aapt2 dump badging` 实测：`name='com.biting.app'`、`versionCode='2001'`（arm64 ABI 偏移正常）、`versionName='0.1.0'`、`application-label:'BiTing'`、`targetSdkVersion:'36'`、`INTERNET` 权限在列。
  - `apksigner verify` 验签通过，证书 SHA-256 `bc17aba4bc1a236b8e597c0c0176fc3bc1fb7095c354045ed769aeb376ed0df8`，**与阶段 1 安装包完全一致（可直接覆盖安装，无需卸载）**。

## 已确认的关键决策
| 决策 | 结论 | 日期 |
|---|---|---|
| 应用名 / Dart 包 / Android 包名 | `BiTing` / `biting` / `com.biting.app`（用户确认固定不改） | 2026-12-26 / 27 确认 |
| 技术栈 | Flutter + Dart；状态管理 Riverpod；网络 dio | 2026-12-26 |
| 播放源 | 仅 B 站**稿件 DASH 音频流**（bvid + cid）。au 号音频区接口已停运，不做 au 号 | 2026-12-26 |
| 搜索范围 | v0.1 仅视频稿件 `search_type=video` 单列表，**暂不开发 UP 主搜索**（用户拍板） | 2026-12-27 |
| 歌词 | v0.1 **不做歌词**，二期再评估（用户拍板） | 2026-12-27 |
| 未登录音质 | 实测 `30216`（64K）、`30232`（132K）、`30280`（192K）三档，`mime_type=audio/mp4` | 2026-12-26 / 27 复测 |
| 音质选项文案 | 自动最高（默认）/ 64K / 132K / 192K / FLAC / Hi-Res（未验证项缺字段时安全降级最高档） | 2026-12-26 / 27 |
| 登录方式 | v0.1 仅扫码登录（不做极验密码/短信登录），Cookie 加密本地存储 | 2026-12-26 |
| 收藏与历史存储 | 游客默认可用本地收藏/历史；v0.1 本地存储，不调 B 站写收藏接口同步（用户认可） | 2026-12-26 / 27 确认 |
| 时长过滤 | 不做 BiliPod 的「10 分钟以下过滤」，协议层亦不过滤（有单测断言） | 2026-12-26 |
| 播放与网络隔离 | Android 计划 `just_audio`（阶段 3），Windows 计划 `media_kit`，UI 只依赖 `PlaybackService` | 2026-12-26 |
| 设计风格 | 唯一来源为用户提供的 Figma 设计稿（链接待补，阶段 6 前给到即可）；阶段 2–5 用干净功能壳推进 | 2026-12-26 / 27 |
| 二期范围 | SMTC、离线下载、云收藏夹同步、倍速、定时关闭、歌词、UP 主搜索均放 v0.1 之后 | 2026-12-26 / 27 |

## 已知风险与待外部验收项（诚实清单）
1. **安卓真机扫码登录体验【已于 2026-12-27 验收通过】**：用户安装 `BiTing-0.1.0-m2-auth-fix1-arm64.apk` 实测 5 项全部通过（游客搜索与详情选集展示、扫码登录成功显示昵称头像、杀进程重启保持登录态、退出登录回游客且搜索可用、进扫码页立即取消顺畅关闭不卡死）。
2. **登录态 FLAC / Hi-Res 参数【待登录后实测】**：离线游客冒烟只返回 `30216/30232/30280` 三档；FLAC/Hi-Res 是否需要调整 `fnval` 位组合（如 `4048`），仍需**用户登录态下的请求**实测后写入 `API.md`。当前代码在拿不到对应字段时会自动降级最高可用带宽，不会崩溃；协议层绝不伪造或绕过会员付费校验。
3. **Windows 桌面编译【待 Windows 环境验收】**：`flutter_secure_storage_windows` 已自动注册进 `windows/flutter/generated_plugin_registrant.cc` 和 `generated_plugins.cmake`，但当前 Linux 云机无 Visual Studio C++ 工具链，未执行 `flutter build windows`。
4. **GitHub Actions CI【待远程仓库验收】**：用户尚未创建 GitHub 仓库，`.github/workflows/build.yml` 保留但未在云端 runner 真实跑过。`main` 与 `m2-auth` 均为本地 git 提交/tag。
5. **风控频率**：协议层已实现 `-412` 与 `v_voucher` 退避重试；机房/共享 IP 若高频搜索仍可能触发 `-412`，日常低频使用不受影响。

## 下一阶段任务包预览（阶段 3：最小可听闭环，tag `m3-playback`）
- 目标：详情页选集/「播放全部」→ 调 `playUrl` 拿 DASH 音频 → `just_audio` + `audio_service` 播放（带桌面 UA/Referer/Origin 请求头与防盗链、过期自动重取直链）→ 全屏/迷你播放条控制播放暂停、进度拖动、音质切换。
- 计划新增依赖（届时再引入）：`just_audio`、`audio_service`（Android 前台服务与媒体通知；Android 13+ 通知权限申请、`FOREGROUND_SERVICE_MEDIA_PLAYBACK` 权限声明）、`audio_session`（音频焦点处理）。
- 需用户配合：真机安装测试播放流畅度、后台锁屏播放与通知栏控制。

## 变更日志
- 2026-12-26：完成阶段 0 文档（API.md 基于 BiliPod 真实源码 + B 站线上冒烟实测写成，附 5 份脱敏 fixture 和 WBI 测试向量）；完成阶段 1 Flutter 工程骨架、Android/Windows 标识定制、CI workflow；本地通过 analyze、5 项测试与 APK 构建，打 tag `m1-skeleton`。
- 2026-12-27：用户拍板阶段 1 遗留项（包名 `com.biting.app` 固定；游客默认可用本地收藏/历史；暂不开发 UP 主搜索；歌词先不做；暂未创建 GitHub 仓库），同步修订 `PRD.md`、`AGENTS.md`、`API.md`。完成阶段 2 纯 Dart 协议层（CookieJar + 加密存储 + WBI 签名/Key 缓存 + 扫码登录会话 + 视频搜索/详情/DASH 取流）、Riverpod 状态层与可装机验收 UI；修复单测抓出的 `Max-Age` 时钟源不一致与扫码退出依赖 autoDispose 时序问题；离线测试 47/47 通过，真实 B 站联网冒烟 8/8 通过。
