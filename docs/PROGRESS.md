# BiListen 进度与决策记录

> 每次任务结束（包括中途暂停）必须更新本文件。只写最新状态，历史细节看 git commit。

## 当前状态
- 最后更新：2026-12-30
- 当前阶段：**二期正式版 `BiListen v0.2.0`（`0.2.0+2`）已正式发布至 GitHub Releases**（经用户明确授权 push 并发版）：<https://github.com/ChenL-eon/BiListen/releases/tag/v0.2.0>。
  - **出包与 CI 事实（已实测核验，非草稿非预发布）**：正式 tag `v0.2.0`（annotated tag 对象 `6a52a91`）解引用指向出包 commit **`9fc74d7`**（含 `0.2.0+2` 版本号、修正后的发版说明以及 Android CI JDK 21 修复）。`release.yml` run `52768836690` **四个 job 全部 `success`**：`Release Gate (analyze + test)`、`Android Signed Release (arm64 + universal)`、`Windows x64 Release Package`、`Create GitHub Release and Upload Verified Assets`。同时 push `main` 触发的 `CI`（run `52768802478`）与 `Build Windows`（run `52768802528`）亦均 **`success`**。
  - **Release 线上资产（已通过 `gh release view` 核验存在与大小）**：`BiListen-0.2.0-android-arm64.apk`（23,974,040 B）、`BiListen-0.2.0-android-universal.apk`（66,778,063 B）、`BiListen-0.2.0-windows-x64.zip`（22,532,231 B）、`SHA256SUMS.txt`（299 B），正式签名证书指纹仍为 `bc17aba4...`（未换证书）。历史 tag `v0.1.0` 仍指向 `709d672` 不动。
  - **发版前本地/云机预检（防 CI 返工提前拦截了一个必败坑）**：① 在云机 Linux（Flutter 3.50.4）预跑 `pub get` + `analyze lib test tool`（0 issue）+ `flutter test`（263/263 全绿），提前确认新依赖 `webview_win_floating` 不影响 Ubuntu `quality` 门禁；② 在本机预编 Android arm64 Release 时发现 **AGP 9.3.1 内置 Lint `JavaDocParser` 在 JDK 17 下解析 `webview_flutter_android` Javadoc 调用 JDK 21 的 `List.removeLast()` 抛 `NoSuchMethodError`**（`lintVitalAnalyzeRelease` 崩溃；v0.1.0 无该插件故未触发，若直接推 tag 会导致 CI `android` job 必败）。已用本机 Microsoft OpenJDK 21 实测 arm64 + universal 双包 Release 编译与 `verify-apk` / `verify-apk-signing`（证书 `bc17aba4...` 匹配）全绿，并将 `release.yml`、`build.yml` 的 `android` job `setup-java` 升级为 `'21'`（`quality` job 保持 17），写入 `README.md` 排错备忘第 18 条（提交 `9fc74d7`）。③ 本地预验的 arm64（23.97 MB）与 universal（66.78 MB）正式签名 APK 已留在 gitignored 的 `dist/*-local-precheck.apk` 供随时插机安装预验（正式分发仍以 GitHub Release 资产为准；本机直连 GitHub CDN 下载线上 APK 因公网慢超时未完成下载端哈希复算，CI `make-sums` 已在 runner 内对正式产物计算并写入 `SHA256SUMS.txt`）。
  - **如实保留的待亲手验收项（未执行，绝不写成已通过）**：Windows 软件内嵌极验真实滑块/点选拖动与无感登录实测、`status=2` 风控分支与真实密码/真实短信验证码登录、更名后窗口侧边栏新 Logo/托盘新图标视觉确认（当前本机正在运行的 `bilisten.exe` 为更名后编出的 `0.1.0+1` 本地预览版，可从 Release 下载正式 `0.2.0` zip 解压核对）、SMTC 物理媒体键手感与桌面歌词「后开启立即同步」实机复验、**Android 新包名 `com.bilisten.app` 正式包真机安装与功能验收**（注意：与旧 `BiTing` `com.biting.app` 包名不同，**不可覆盖安装、两图标并存、新包本地收藏与登录态不会自动从旧包继承，需重新登录，确认无误后再手动卸载旧 `BiTing`**；Windows 端则已做自动复制迁移）。
- Git 基线：本地与远端 `main` 已同步至 `9fc74d7`（本次 docs 后记 commit 紧随其后并 push 对齐 `origin/main`）。提交链：`bdd6991`（原 `origin/main`）← `a71bf06`（9A）← `ea1f197`（9B）← `1390019`（9C）← `90202d4`（9D）← `4d2f164`（审计修复）← `35e7d1f`（Windows 内嵌极验）← `f0b8aff`（更名 BiListen）← `d94da5d`（`v0.2.0` 版本 `0.2.0+2` 与发版说明）← **`9fc74d7`（Android CI JDK 21 修复，`v0.2.0` tag 指向此处）**。

### 软件更名 BiListen、全套图标替换与 Windows 数据迁移（2026-12-30 用户拍板）

- **更名口径（用户拍板只用英文名 BiListen，不设中文名）**：
  - 显示名统一为 `BiListen`（`AppInfo.appName`、MaterialApp `title`、桌面侧边栏、托盘 tooltip 与「退出 BiListen」菜单、窗口标题、极验页提示、歌词悬浮窗占位文案、Android `android:label="BiListen"`）。
  - Dart 包名 `biting` → `bilisten`（`pubspec.yaml` `name: bilisten` 并重新 `flutter pub get`，全部 `package:biting/` import 与相对文件引用同步改）；Android `namespace` / `applicationId` `com.biting.app` → `com.bilisten.app`，`MainActivity.kt` 挪至 `kotlin/com/bilisten/app/`，通知频道 ID 改为 `com.bilisten.app.audio.playback`；Windows `BINARY_NAME` 改为 `bilisten`（`bilisten.exe`），`Runner.rc` 的 `CompanyName=com.bilisten.app`、`ProductName=FileDescription=BiListen`、`OriginalFilename=bilisten.exe`。
  - 类名/文件名同步：`BiTingApp`→`BiListenApp`（`bilisten_app.dart`）、`BitingPlaybackService`→`BiListenPlaybackService`（`bilisten_playback_service.dart` 及测试文件改名）、`BitingAudioHandler`→`BiListenAudioHandler`、极验 JS channel `BiTingGeetest`→`BiListenGeetest`。
  - Windows 自研原生 DLL 物理更名：`windows/biting_smtc`→`windows/bilisten_smtc`（`bilisten_smtc.dll`）、`windows/biting_lyrics`→`windows/bilisten_lyrics`（`bilisten_lyrics.dll`），导出函数 `biting_smtc_*` / `biting_lyrics_*` 与 `dart:ffi` `lookupFunction`、`tryOpen` 默认库名、CI/脚本校验列表、单测字符串全部同步改。
  - **刻意保持不变**：① 持久化 prefs/secure_storage 内部 key 前缀（`biting.settings.*`、`biting.desktop.*`、`biting_bili_cookies_v1` 等），确保迁移文件后直接读出原数据；② 签名密钥库文件名与 alias（`biting-release.jks`、`keyAlias=biting`、`biting-signing` 目录），证书指纹 `bc17aba4...` 不变、GitHub Secrets 无需改。
- **图标替换（源图 `G:\Logo\BiListen\BiListen.png`，1024×1024 满幅绿渐变方底白音符，零新增依赖，用 .NET System.Drawing HighQualityBicubic 生成）**：替换 Android 5 档 `mipmap-*\ic_launcher.png`（48/72/96/144/192px）；重生成 `windows/runner/resources/app_icon.ico`（16/24/32/48/64/128/256 共 7 个 PNG-in-ICO 尺寸项，一处替换覆盖 exe 图标、窗口/任务栏图标、托盘图标及 asset 引用）；另生成 `assets/brand/bilisten_logo.png`（512px）声明进 `pubspec.yaml`，将 `app_navigation.dart` 侧边栏左上角原写死的绿色 `music_note` 占位图标替换为真 Logo 圆角图。`.cdr` 源文件未入库。
- **Windows 旧数据一次性迁移（`lib/src/core/utils/windows_legacy_migration.dart`）**：在 `main()` 中 `WidgetsFlutterBinding.ensureInitialized()` 之后、`prepareDesktopStartup()`（内部会加载 `SharedPreferences` 缓存）之前调用；仅 `Platform.isWindows && FLUTTER_TEST != 'true'` 执行，带 3s 超时保护。仅在新文件不存在时把旧 `%APPDATA%\com.biting.app\BiTing\` 下的 `shared_preferences.json`、`flutter_secure_storage.dat` 复制到 `%APPDATA%\com.bilisten.app\BiListen\`，并把 `Documents\biting_local.sqlite`（含残留 `-wal`/`-shm`）复制为 `Documents\bilisten_local.sqlite`（drift 库名同步改为 `bilisten_local`）；**只复制、绝不删旧文件、绝不覆盖新文件**。实机启动已验证：604B prefs、822B secure_storage、24576B SQLite 三文件全部复制且字节一致，旧文件完好保留。
- **发版脚本/CI/文档同步**：`release.yml` / `windows.yml` / `build.yml` 产物名改为 `BiListen-*`、Release 标题 `BiListen $TAG`、文件校验列表改为 `bilisten.exe`/`bilisten_smtc.dll`/`bilisten_lyrics.dll`；`tool/release_tool.py` 校验项、`release_notes.md`、`windows_package_note.txt` 同步；`AGENTS.md` 第 1 节固定标识（项目所有者本人授权变更）、`README.md`、`docs/PRD.md`、`docs/API.md` 已同步（本文件下方历史阶段验收记录保留当时旧名不改写历史事实）。
- **验收与影响提醒**：Android 因 `applicationId` 变更，`com.bilisten.app` 被视为独立新应用，不能覆盖安装旧 `BiTing`（安装后两图标并存），其私有目录全新需重新登录且本地收藏从空开始，验收后可手动卸载旧 `BiTing`。Windows 端已做无缝迁移。全部改动本地 commit，未 push、未打 tag。

### Windows 极验改为软件内嵌优先（2026-12-30 9D 增补，已本地 commit `35e7d1f`）

- **背景与原则**：极验是 B 站服务端强制参数（缺失/错误返回 `-105`），绝不逆向或绕过。用户诉求是不跳系统浏览器、在 BiTing 软件内完成验证。因此保留密码/短信登录与官方 `gt.0.4.9.js` 滑块，把 Windows 极验页从「系统浏览器打开」改为「内嵌 WebView2 加载同一 `127.0.0.1` 回环 URL」，内嵌不可用时自动回退原浏览器方案。扫码登录保持默认主入口。
- **依赖与隔离**：用户明确授权新增 `webview_win_floating: ^3.0.4`（锁定 3.0.4；传递依赖 `fullscreen_window 1.2.2` 不单独使用），已同步 `AGENTS.md` 依赖表一行与 `docs/API.md` 11.6 节。弃用停更且 Dart 3 解析失败的 `webview_windows 0.4.0`；`webview_flutter` 仍仅 Android 引用与实例化（Windows 弹窗只从 `webview_flutter_platform_interface` 取纯 Dart 枚举，不触发 `MissingPluginException`）。已核实传递依赖 `fullscreen_window` 无 `android/` 原生目录（Android 仅纯 Dart 注册），不影响 APK 原生构建。
- **实现要点**：`WindowsGeetestService.start` 新增可选 `openUrlOverride`（默认不传与原行为完全一致）；新增纯 Dart `WindowsInlineGeetestSession`（初始化 12s 超时/异常、内嵌 `loadRequest` 失败自动先释放内嵌回环端口再回退系统浏览器；用户取消/「暂不验证」/超时/成功原样返回绝不二次弹浏览器；取消幂等）；新增 `WindowsGeetestDialog`（因原生 WebView2 是 HWND 盖在 Flutter 上层，「关闭滑块」「暂不验证」按钮分别放在顶部与底部 WebView 矩形之外保证不被遮挡；WebView 就绪前仅显示普通 Flutter Loading；销毁时先隐藏再 `controller.dispose()` 并带 `webviewMap` 强制销毁兜底防孤儿原生窗口）。`FLUTTER_TEST=true` 走原 `windowsGeetestServiceProvider` 分支不实例化插件。
- **自检真实输出**：`dart format` 0 changed；`analyze` No issues found（0 issue）；`flutter test` All tests passed（+258）；Windows Release 构建 √ Built（`app.so` 时间 `2026-12-30 20:42:21`），新包已在本机拉起（PID 20488）供用户实机验收。

## 各阶段进度
- [x] 阶段 0：需求冻结与文档（PRD / AGENTS / API / PROGRESS，包名 BiTing）
- [x] 阶段 1：工程骨架 + CI（tag `m1-skeleton`，本地已交付并获用户回复）
- [x] 阶段 2：B 站协议层 + 扫码登录（tag `m2-auth`；`flutter analyze lib test tool` 0 issue、`flutter test` 47/47 通过、真实 B 站联网冒烟 8/8 PASS、arm64 release APK 构建验签通过）
- [x] 阶段 3：最小可听闭环（tag `m3-playback`，2026-12-27 用户真机 6 项验收反馈「全部正常」）
- [x] 阶段 4a：完整队列管理（tag `m4a-queue`，2026-12-27 用户反馈「验收全部正常」）
- [x] 阶段 4b：Windows `media_kit` 播放与 GitHub Actions Windows 云端构建（tag `m4b-windows-playback`；**Windows 本地实机播放已补验通过**：真实 `libmpv` 起播补 cid、暂停/恢复、播放态 seek、列表自然连播、单曲循环自然重播、切音质原位置续播、队列增删移动清空全部通过）
- [x] 阶段 5：媒体库与设置（tag `m5-library-settings`，Android 真机验收通过；**Windows 本地实机已补验通过**：drift 文件 SQLite 落盘与跨冷启动读取、断点续播误差 0.00s、`shared_preferences` 音质/循环设置重启保留与恢复默认全部通过）
- [x] 阶段 6：参考稿视觉高还原与 Windows 宽屏适配（本地 tag `m6-figma-ui`；方案 A + 焦点修复 commit `4e5a6fa` / 本地 tag `m6-planA-fix`，Android 真机复验全过；**Windows 1280×800 宽屏桌面实机补验通过**：左侧边栏、发现页横卡与最近播放黑胶、双列搜索网格、全宽播放条（封面/分集名/进度推进/收藏红心联动）、双栏播放页（大黑胶右露/6 档音质胶囊/正弦波浪进度/五键）、个人中心三渐变卡、设置页、宽屏居中详情弹窗（含「当前稿件」与「已收藏」联动）均截图核验通过；commit 与 tag 均未 push）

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

## 阶段 3 已完成实现明细（最小可听闭环）

### 1. 播放契约与纯 Dart 播放核心（UI 与业务层零插件依赖，遵守 AGENTS 铁律 1/8）
- `lib/src/player/playback_service.dart`：保留原有契约兼容，新增 `LoopMode { list, single, shuffle }`（列表循环/单曲循环/随机播放，默认 `list`）与 `PlaybackState.loopMode`，接口补充幂等 `play()`/`pause()`（供通知栏/锁屏系统回调使用，绝不误翻转状态）、`setLoopMode()`、`playFromQueue(int)`。
- `lib/src/player/audio_engine.dart`：定义纯 Dart `AudioEngine` 抽象与 `EngineEvent` 事件流（position / duration / playingChanged / buffering / completed / error），约定 `load` 不自动播放、`play` 立即返回不阻塞，将 `just_audio` 完全隔离在 Android 子目录。
- `lib/src/player/biting_playback_service.dart`：跨平台共享的 `BitingPlaybackService` 播放核心：
  - **起播与补 cid**：传 `TrackRef`（bvid+cid），若 `cid` 未知先经 `ContentRepository.videoDetail` 补第一集 `cid` 与元数据（利用 view 缓存与 in-flight 合并，不重复打 view），再实时调 `playUrl` + `buildStreamInfo` 获取直链与桌面 UA/Referer/Origin（含登录态 SESSDATA）请求头传给引擎；直链仅存内存，不落库不持久化。
  - **非重入有界恢复循环**：内层同一首最多「首次 + 2 次」重解析尝试，外层失败切下一首最多遍历队列一轮且不超过 `maxAutoSkipTracks`（默认 8），**数学上严格有界，绝不死循环或高频打 playurl**；配合会话代数令牌 `_epoch` 防止切歌慢响应覆盖快请求（异步竞态防护）。
  - **403/410 与直链过期自动续播**：播放中遇 403/410/网络类错误自动重新拉取新直链并从原出错进度（`position`）续播；暂停恢复或 seek 前若检测到直链临期（5 分钟安全余量）自动重解析续播。
  - **切音质原位置续播**：`setQuality` 保留当前播放进度与播放/暂停状态重新解析对应档位并 load，指定无损等不可用档位失败时自动回退「自动最高」兜底。
  - **预取下一首至多 1 首**：进入稳定播放后延迟 5s 对队列顺序下一首预取一次 `playurl`（仅针对已知 cid 项，不为预取额外打 view），命中缓存秒切；去重集合防重复预取，随机循环模式跳过预取，失败静默放弃。
- `lib/src/player/noop_playback_service.dart`：非 Android 平台（Linux CI / 测试 / 未接入的 Windows）安全占位，绝不触发 `MissingPluginException`。

### 2. Android 平台层（just_audio 0.10.6 + audio_service 0.18.19）
- 依赖白名单合规：`pubspec.yaml` 仅新增直接依赖 `just_audio: ^0.10.6`、`audio_service: ^0.18.19`（`audio_session` 保留为 `just_audio` 传递依赖，未额外引表外直接依赖；未引 `permission_handler`，改用原生 API）。`pub get` 后 `windows/flutter/generated_plugin_registrant.cc` 与 `generated_plugins.cmake` **零改动**（这两个插件不声明 Windows 平台，Windows 阶段 4 由 `media_kit` 负责）。
- `lib/src/player/android/just_audio_engine.dart`：`AudioEngine` 的 `just_audio` 实现，`setUrl(url, headers: headers, initialPosition: ...)` 传防盗链头（已核对插件 Java 源码 `ProgressiveMediaSource.Factory` 将 headers 写入 `DefaultHttpDataSource` 默认请求属性）；`play()` 内部非阻塞触发并捕获异步播放异常转 `EngineEvent.error`；自然播完统一只派发 `completed` 事件不闪 `paused`；`dispose()` 取消全部订阅并释放播放器。
- `lib/src/player/android/audio_handler.dart`：`BitingAudioHandler extends BaseAudioHandler` 桥接通知栏/锁屏/蓝牙按键（play/pause/skipToNext/skipToPrevious/seek/skipToQueueItem/playMediaItem/setRepeatMode/stop/onTaskRemoved）。`updatePosition` 只在切歌、状态切换或 seek 跳变 >2s 时更新（遵循官方规范，进度推进由系统媒体会话处理），`androidCompactActionIndices: [0,1,2]` 长度合规，`speed` 固定 `1.0`；用户划掉最近任务卡片时 `onTaskRemoved` 停止播放并调用 `super.stop()` 结束后台服务，不留孤儿进程。
- `lib/src/player/android/android_audio_service_initializer.dart` + `playback_providers.dart`：缓存静态单例 Future 确保 `AudioService.init` 全局只调一次；`playbackServiceProvider` 按 `Platform.isAndroid` 显式分支注入，媒体会话初始化经 `audioHandlerInitProvider` 在根组件预热（测试可 override 完全不碰原生插件）。
- 原生配置：`android/app/src/main/AndroidManifest.xml` 声明 `WAKE_LOCK`、`FOREGROUND_SERVICE`、`FOREGROUND_SERVICE_MEDIA_PLAYBACK`、`POST_NOTIFICATIONS` 权限以及 `com.ryanheise.audioservice.AudioService`（`foregroundServiceType="mediaPlayback"`）和 `MediaButtonReceiver`；`MainActivity.kt` 改为继承 `AudioServiceActivity`，并在 `onCreate` 用 Android 原生 API 申请 Android 13+ 通知权限。

### 3. Riverpod 与功能验收壳 UI（走 Theme/AppTokens，无歌词、无视频画面、无倍速/定时按钮）
- `lib/src/widgets/mini_player_bar.dart`：常驻底部迷你播放条（播放中出现，idle 时高度为 0 不占位），展示封面、标题、UP 主、播放/暂停、下一首、线性进度条，点击上滑进入全屏播放页。
- `lib/src/features/player/player_page.dart`：全屏播放骨架——封面高斯模糊背景（`AppTokens.coverBlurSigma` 叠半透明 `scheme.surface`）、大号圆角封面、标题/UP 主、拖动进度条与当前/总时长、列表循环↔单曲循环↔随机三态切换、上一首/播放暂停（loading 转圈）/下一首、6 档音质 ChoiceChip 切换、音量与错误提示重试、当前队列查看与点击跳播。
- `lib/src/app/stage2_home_page.dart`：标题改为 **`BiTing · 阶段 3`**（一眼区分旧包）；`bottomNavigationBar` 常驻 `MiniPlayerBar`；搜索卡右侧新增 ▶ 快捷起播按钮（自动补第一集 cid 起播）；详情 bottom sheet 新增**「播放全部（N 集）」**按钮，点击任意分集**立即起播该集**并将整份选集作为播放队列（当前播放集显示均衡器图标高亮），移除了「阶段 3 开放」占位提示。

### 4. 离线测试、静态分析与真实联网冒烟结果（本机实测）
- `flutter analyze lib test tool` → **`No issues found! (ran in 23.3s)`，退出码 0**。
- `flutter test` → **62/62 全部通过**（阶段 1–2 原有 47 项 + 阶段 3 新增 15 项，`All tests passed!`，退出码 0）。
  - 新增 `test/player/biting_playback_service_test.dart`（12 项核心逻辑测试 + 1 项 stop/dispose 测试 + 防回归共 13 项）：用 FakeAudioEngine + 真 `ContentRepository` + Fake HTTP Adapter 离线验证防盗链请求头注入、cid 缺失自动补全、列表/单曲/随机循环模式、切音质原位置续播、直链临期重解析、**播放中 403 自动重解析续播成功**、**全队列持续 403 严格 ≤9 次请求后停在 error 且后续零增长（防死循环）**、-404 自动跳下一首、预取下一首至多 1 首且命中缓存不重复打 playurl、慢响应不覆盖快切歌竞态。
  - 新增 `test/player/player_ui_test.dart`（2 项 Widget 测试）：验证快捷起播→底部迷你播放条出现→进入全屏播放页→切 64K 音质与循环模式→页面**不含歌词/倍速/定时文案**→返回首页迷你条仍在；详情弹窗播放全部/点击第 2 集起播并传完整队列。
- `dart run tool/smoke_guest.dart`（2026-12-27 真实 B 站线上冒烟）→ **ALL_PASSED**：WBI 搜索/详情/playurl 三档正常，`buildStreamInfo` 防盗链头有效期正常（约 2 小时），音频直链带桌面 UA/Referer/Origin `Range: bytes=0-1023` 实测返回 **HTTP 206、实收 1024 字节**。
- 调试过程踩坑修正（如实记录）：
  1. 起初把播放核心测试写成 `testWidgets` 并在内部直接 `await service.playTrack(...)`，导致 FakeAsync 虚拟时钟不推进、dio 内部超时 Timer 无法调度而死等；改为普通 `test`（真实事件循环）+ 单用例 `Timeout(10s)` 后 1 秒内跑完。
  2. 单曲循环测试发现引擎自然播完若先派发 `playing=false` 再派发 `completed` 会产生中间暂停态且同步流重入风险；修正 `JustAudioEngine` 对 `completed` 状态只发单一 `completed` 事件，Fake 改用与真实插件一致的非同步广播流，全部通过。

### 5. Android arm64 release 构建与防呆校验（实测）
- **构建命令**：`flutter build apk --release --target-platform android-arm64`（单 ABI，产物 `build/app/outputs/flutter-apk/app-release.apk`），最终版耗时 289.8s。
- **交付安装包**：`dist/BiTing-0.1.0-m3-playback-arm64.apk`（19,378,534 字节 ≈ 19.4MB）。
- **防呆铁律三重实测核对结果（全部通过）**：
  1. **MD5 一致性**：`dist/BiTing-0.1.0-m3-playback-arm64.apk` 的 MD5 为 **`a2a092f04c7bbe698455812afc73264c`**，与本轮最新构建产物 `app-release.apk` 的 MD5 **完全一致**；与阶段 2 安装包（`dc16a3a8...`）和首版未加 ProGuard 构建（`76a3ec19...`）均不相同，杜绝发旧包。
  2. **包内特征校验**：解包实测 `lib/arm64-v8a/libapp.so`（6,489,048 字节）包含本阶段新增特征字符串 `com.biting.app.audio.playback`（通知渠道 ID）、`audio_service`、`just_audio`；`classes*.dex` 包含 `com/ryanheise/audioservice/AudioService`、`com/ryanheise/audioservice/MediaButtonReceiver`、`com/ryanheise/audioservice/AudioServiceActivity` 和 `provideFlutterEngine`，并包含 `androidx/media3` 类（ExoPlayer 内核已打入）。
  3. **合并后 Manifest 与签名校验**：`aapt2 dump badging` 显示 `name='com.biting.app'`、`versionCode='1'`、`versionName='0.1.0'`、`application-label:'BiTing'`，权限含 `INTERNET`、`WAKE_LOCK`、`FOREGROUND_SERVICE`、`FOREGROUND_SERVICE_MEDIA_PLAYBACK`、`POST_NOTIFICATIONS`；`aapt2 dump xmltree` 确认合并后存在 `com.ryanheise.audioservice.AudioService`（`foregroundServiceType` 0x2 即 mediaPlayback，含 `MediaBrowserService` intent-filter）与 `MediaButtonReceiver`（含 `MEDIA_BUTTON`）。`apksigner verify` 签名证书 SHA-256 为 **`bc17aba4bc1a236b8e597c0c0176fc3bc1fb7095c354045ed769aeb376ed0df8`**，**与阶段 1/2 安装包完全一致，可直接覆盖安装且保留已登录 Cookie，无需卸载**。
- **构建过程中抓出并修复的两个隐蔽大坑（诚实记录）**：
  1. **4GB 无 swap 机器内存 thrashing**：首次未限 worker 编译时，Gradle daemon（1.3G）+ `frontend_server`（1.27G）+ Kotlin worker（0.56G）并发把物理内存吃到仅剩 24MB 可用（Swap=0），三个进程 RSS 60 秒零变化、CPU 近 0 陷入 page fault 抖动。解法：清理本次构建树进程，在 `android/gradle.properties` 将 `org.gradle.jvmargs` 下调为 `-Xmx1024m -XX:MaxMetaspaceSize=512m -XX:ReservedCodeCacheSize=128m` 并新增 `org.gradle.workers.max=1` 单 worker 串行编译，之后可用内存稳定在 1.5~2.6GB、CPU 40~76% 正常推进，顺利完成。
  2. **R8 垂直类合并删除 `AudioServiceActivity`（极关键隐患）**：首版构建后核对 `mapping.txt` 发现 `com.ryanheise.audioservice.AudioServiceActivity` 被 R8 标记为 `R8$$REMOVED$$CLASS$$120`，`MainActivity` 下 `provideFlutterEngine` 方法一并消失（被 R8 垂直合并内联）——这会导致 Activity 不再走 `AudioServicePlugin.getFlutterEngine(context)` 共享引擎方法。已新增 `android/app/proguard-rules.pro`（`-keep class com.ryanheise.audioservice.** { *; }` 及子类成员 keep），并在 `android/app/build.gradle.kts` release 块显式配置 `proguardFiles` 重新构建。最终包实测 `mapping.txt` 保留 `AudioServiceActivity -> AudioServiceActivity` 原名与 `provideFlutterEngine` 方法映射，彻底排除共享引擎异常风险。

## 已确认的关键决策
| 决策 | 结论 | 日期 |
|---|---|---|
| 应用名 / Dart 包 / Android 包名 | `BiListen` / `bilisten` / `com.bilisten.app`（2026-12-30 用户拍板由 `BiTing` / `biting` / `com.biting.app` 更名，仅英文名不设中文名） | 2026-12-30 更名确认 |
| 技术栈 | Flutter + Dart；状态管理 Riverpod；网络 dio | 2026-12-26 |
| 播放源 | 仅 B 站**稿件 DASH 音频流**（bvid + cid）。au 号音频区接口已停运，不做 au 号 | 2026-12-26 |
| 搜索范围 | v0.1 仅视频稿件 `search_type=video` 单列表，**暂不开发 UP 主搜索**（用户拍板） | 2026-12-27 |
| 歌词 | v0.1 **不做歌词**，二期再评估（用户拍板） | 2026-12-27 |
| 未登录音质 | 实测 `30216`（64K）、`30232`（132K）、`30280`（192K）三档，`mime_type=audio/mp4` | 2026-12-26 / 27 复测 |
| 音质选项文案 | 自动最高（默认）/ 64K / 132K / 192K / FLAC / Hi-Res（未验证项缺字段时安全降级最高档） | 2026-12-26 / 27 |
| 登录方式 | v0.1 仅扫码登录（当时不做极验密码/短信登录），Cookie 加密本地存储；**二期 9D 起经用户 2026-12-29 明确授权新增账号密码与短信验证码登录（扫码仍默认）** | 2026-12-26；2026-12-29 修订 |
| 收藏与历史存储 | 游客默认可用本地收藏/历史；v0.1 本地存储，不调 B 站写收藏接口同步（用户认可） | 2026-12-26 / 27 确认 |
| 时长过滤 | 不做 BiliPod 的「10 分钟以下过滤」，协议层亦不过滤（有单测断言） | 2026-12-26 |
| 播放与网络隔离 | Android 计划 `just_audio`（阶段 3），Windows 计划 `media_kit`，UI 只依赖 `PlaybackService` | 2026-12-26 |
| 设计风格 | 唯一来源为用户提供的 Figma 设计稿（链接待补，阶段 6 前给到即可）；阶段 2–5 用干净功能壳推进 | 2026-12-26 / 27 |
| 二期范围 | SMTC、离线下载、云收藏夹同步、倍速、定时关闭、歌词、UP 主搜索均放 v0.1 之后 | 2026-12-26 / 27 |

## 阶段 4a 已完成实现明细（完整队列管理，tag `m4a-queue`）

> 2026-12-27 用户拍板阶段 4 拆分与 Windows 出包路径：① Windows 安装包走 **GitHub 私有仓库 + Actions `windows-latest` 云端编译**（用户本地 Windows 无需装 Flutter/VS 环境；Linux 云机不能交叉编译 Windows `.exe`）；② 阶段 4 拆两步，先做 4a 队列管理出 Android 包验收，再做 4b Windows `media_kit` 播放。

### 1. 契约与纯 Dart 状态机（`PlaybackService` 扩展，零新增依赖）
- 新增 5 个双端统一队列接口（`playback_service.dart`）：
  - `appendToQueue(List<TrackRef>)`：追加到队尾，**不打断当前播放与进度**（队列内允许重复曲目）；若当前 idle 无活跃播放，直接以新列表起播第一首。
  - `playNextInQueue(TrackRef)`：「下一首播放」插到当前曲目正后方；若当前首本身或紧邻下一首已是该曲目则不重复插入；idle 时直接起播。
  - `removeQueueItem(int)`：删非当前项自动修正 `queueIndex` 不断播；删当前项时自动切播补位曲目（原下一首顺延到当前位置，删最后一项落到新末尾）；删唯一剩余项时停止回 idle 并清空队列。
  - `moveQueueItem(int oldIndex, int newIndex)`：对齐 Flutter 3.50 `ReorderableListView.onReorderItem` 新接口语义（`newIndex` 已是移除位移后的最终下标，**不可再减 1**；旧 `onReorder` 已废弃弃用）。移动任何项（包括当前正在播的那首）**绝不调用引擎 load/play/seek**，只更新队列与 `queueIndex`；用对象引用 `identical` 追踪当前项新位置，队列有重复同 `key` 曲目也绝不指错。
  - `clearQueue({bool keepCurrent = true})`：默认保留当前正在播放曲目作为唯一队列项继续播（UI「清空待播」），`keepCurrent: false` 则停止并清空全部回 idle。
- **加载中改队列并发合并防覆盖**：新增队列版本号 `_queueRev` 与 `_runSession` 落地合并逻辑。歌曲正在联网解析（loading）时用户执行 `appendToQueue`/`moveQueueItem`/删非当前项，`_state.queue` 立即更新；等网络解析返回时不直接套用会话启动时的旧队列快照，而是合并到最新 `_state.queue` 并重新定位当前曲目实际下标（彻底解决「解析慢导致刚追加的歌被冲掉」的并发 bug）；对加载中被移除等极端重定向设有硬上限，数学上必终止。
- **预取同步**：队列顺序/长度改变时（`_onQueueOrderChanged`）作废旧预取 Timer 和缓存，若当前正在播放则按新的顺序下一首重新排期预取。
- `NoopPlaybackService` 同步实现全部新接口保证非 Android 平台测试安全；`BitingAudioHandler` 在队列顺序或 `queueIndex` 变化时同步推送 `playbackState` 与 `queue`，使通知栏媒体会话里的当前下标在拖拽排序后保持正确。

### 2. 界面与入口（Material 3 功能壳，阶段 6 按 Figma 重定视觉，零新增依赖）
- 新增独立队列管理页 `lib/src/features/player/queue_page.dart`（`QueuePage`）：
  - 顶部显示队列总数与当前播放位置、操作提示文案，右侧「清空待播」按钮（带二次确认弹窗 `queue_clear_confirm`）；
  - 列表使用 `ReorderableListView`（`onReorderItem` + `buildDefaultDragHandles: false`），行右侧放删除按钮（`queue_remove_$i`）与拖拽手柄 `ReorderableDragStartListener`（`queue_drag_$i`）；
  - 每行 widget key 使用「曲目 key + 第几次出现」保证稳定且不重复，内层 `ListTile` 保留位置 key `queue_item_$i` 便于测试定位；点击非当前项跳播（`playFromQueue`），点当前项不重复加载打断自己；正在播放项显示高亮与均衡器图标。
- **三个入口全部打通**：
  1. 全屏播放页右上角 `player_queue_button` 改为跳转 `QueuePage`（替代阶段 3 的简单 bottom sheet）；
  2. 底部迷你播放条右侧新增 `mini_queue_button`（队列图标），一键直达队列管理页；
  3. 首页详情选集弹窗：顶部新增「追加到队列」按钮（`append_all_button`，追加整个合集/分 P 列表到队尾并提示；若原本未播放则直接起播第一首），每个选集行右侧新增「下一首播放」按钮（`episode_play_next_$i`，调 `playNextInQueue` 并提示）。
- 首页标题改为 **`BiTing · 阶段 4a`**（真机即 `BiTing · 阶段 4a`，一眼区分阶段 3 的 `BiTing · 阶段 3` 旧包）。
- 队列数据仅存内存（进程生命周期内有效，退出 App 重开不保留）；队列持久化/默认队列偏好归阶段 5 `shared_preferences` 设置项，本阶段不提前引依赖。

### 3. 验证结果（真实命令输出）
- `flutter analyze lib test tool` → **No issues found!**（0 issue）。
- `flutter test` → **76/76 全部通过**（原 62 项全绿 + 新增 12 项核心队列测试 `test/player/queue_management_test.dart` + 2 项队列 UI 测试；涵盖拖拽手柄真实手势触发不断播、加载慢响应期间改队列并发合并不丢失、重复 key 引用定位、删当前项补位、清空待播、详情下一首插播后切下一首等）。
- 联网冒烟 `dart run tool/smoke_guest.dart` → **SMOKE_RESULT: ALL_PASSED**（搜索 WBI、view 选集、playurl 三档、Range 防盗链 HTTP 206、二维码生成全通过）。
- 测试踩坑记录：快捷起播后迷你播放条与搜索卡片同时显示同名标题，测试里 `find.text('测试歌曲 纯享版')` 会匹配到 2 个 widget 导致 `tap` 歧义报错，改用 `.first` 锁定搜索卡片解决。

### 4. Android arm64 release 构建与防呆校验（实测）
- **构建命令**：`flutter build apk --release --target-platform android-arm64`（单 ABI，产物 `build/app/outputs/flutter-apk/app-release.apk`），耗时 207.5s。
- **交付安装包**：`dist/BiTing-0.1.0-m4a-queue-arm64.apk`（19,640,726 字节 ≈ 19.6MB）。
- **防呆铁律三重实测核对结果（全部通过）**：
  1. **MD5 一致性**：交付文件 `dist/BiTing-0.1.0-m4a-queue-arm64.apk` 的 MD5 为 **`8e82bb7ab57ed52a7dc56f0d3d72fa4d`**，与本轮构建原始产物 `build/app/outputs/flutter-apk/app-release.apk` 的 MD5 **完全一致**；与阶段 3 包（`a2a092f0...`）和阶段 2 包（`dc16a3a8...`）均不同。
  2. **包内本阶段特征校验**：`libapp.so` 内 UTF-16LE 检索新标题字符串 **`'阶段 4a'` 存在（True）**，旧阶段标题 **`'阶段 3'` 已不存在（False）**；UTF-8 检索本阶段 5 个新增控件 Key（`queue_clear_confirm`、`queue_drag_`、`append_all_button`、`episode_play_next_`、`mini_queue_button`）全部为 **True**（注：Flutter AOT snapshot 中文按 UTF-16LE 存储，纯英文 Key 按 UTF-8 存储，检索时须按对应编码）。dex 内 `AudioServiceActivity` 与 `provideFlutterEngine` 均保留为 True。
  3. **包信息签名一致性**：`com.biting.app`、`versionCode=1`、`versionName=0.1.0`、label `BiTing`；签名证书 SHA-256 为 **`bc17aba4bc1a236b8e597c0c0176fc3bc1fb7095c354045ed769aeb376ed0df8`**（与阶段 1/2/3 完全一致），可直接覆盖安装并保留原登录态。

## 已知风险与待外部验收项（诚实清单）
1. **安卓真机扫码登录体验【已于 2026-12-27 验收通过】**：用户安装 `BiTing-0.1.0-m2-auth-fix1-arm64.apk` 实测 5 项全部通过（游客搜索与详情选集展示、扫码登录成功显示昵称头像、杀进程重启保持登录态、退出登录回游客且搜索可用、进扫码页立即取消顺畅关闭不卡死）。
2. **登录态 FLAC / Hi-Res 参数【待登录后实测】**：离线游客冒烟只返回 `30216/30232/30280` 三档；FLAC/Hi-Res 是否需要调整 `fnval` 位组合（如 `4048`），仍需**用户登录态下的请求**实测后写入 `API.md`。当前代码在拿不到对应字段时会自动降级最高可用带宽，不会崩溃；协议层绝不伪造或绕过会员付费校验。
3. **Windows 桌面编译【已于 2026-12-27 通过 GitHub Actions 云端编译验证】；Windows 实机运行与播放【待用户 Windows 实机验收】**：`flutter_secure_storage_windows` 与 `media_kit_libs_windows_audio` 均已注册进 `windows/flutter/generated_plugin_registrant.cc` 和 `generated_plugins.cmake` 并纳入 git；GitHub Actions `windows-latest` 已成功编译出完整绿色包（含 `biting.exe`、`libmpv-2.dll` 等，MD5 `351916fd...`），本机无 Windows 运行环境，实际起播、音质、循环、403 重解析表现待用户 Windows 实机验收。
4. **GitHub Actions CI【已建仓库并推送触发】**：用户已创建 GitHub 仓库 `https://github.com/ChenL-eon/BiListen`（公开仓库，默认分支 `main`）；复用云主机现有 `git-credential-gh` 凭据（GitHub 账号 `ChenL-eon`，scopes 含 `repo` 与 `workflow`）可直接 HTTPS push 分支/tag 和调用 Actions API，无需用户提供新 token。
5. **风控频率**：协议层已实现 `-412` 与 `v_voucher` 退避重试；机房/共享 IP 若高频搜索仍可能触发 `-412`，日常低频使用不受影响。
6. **阶段 3 真机播放、后台锁屏与通知栏控制【已于 2026-12-27 真机验收通过】**：用户安装 `BiTing-0.1.0-m3-playback-arm64.apk`（MD5 `a2a092f0...`）实测后明确反馈「验收完毕，全部正常」，覆盖起播与详情选集、迷你条与全屏控制（进度/上下曲/队列跳播）、音质切换原位置续播与三态循环、退后台与锁屏持续播放、通知栏/锁屏媒体卡片控制与划卡停止、无歌词/倍速/定时/视频画面红线检查。
7. **Windows 端播放分支**：`playbackServiceProvider` 现已在 `Platform.isAndroid` 注入 `JustAudioEngine`、在 `Platform.isWindows` 注入 `MediaKitAudioEngine`（均包装统一的 `BitingPlaybackService` 业务核心），其余平台（如 Linux 测试环境）返回 `NoopPlaybackService`；`audioHandlerInitProvider` 只在 Android 初始化 `audio_service`，Windows 绝不触碰 SMTC。
8. **阶段 4a 队列管理真机体验【已于 2026-12-27 真机验收通过】**：用户安装 `BiTing-0.1.0-m4a-queue-arm64.apk` 实测后明确反馈「验收全部正常」。

## 阶段 4b 已完成实现明细（Windows `media_kit` 播放 + Actions 云端编译，tag `m4b-windows-playback`）

> 仓库状态更新：用户实际创建的是 **公开仓库** `https://github.com/ChenL-eon/BiListen`（非私有仓库；公开仓库同样满足 Actions 编译需求且 Actions 免费不限分钟数，已核实代码与 git 历史中无任何 API 密钥、个人 Token、Cookie 或自定义 keystore——Android release 使用的是标准 `signingConfigs.getByName("debug")` 调试签名，`local.properties` / `.toolchains` / `dist` 均已被 `.gitignore` 忽略）。无需用户重建仓库。

### 1. 依赖与插件注册
- `pubspec.yaml` 新增直接依赖（按 pub.dev 最新 stable 精确写入）：`media_kit: 1.2.6`、`media_kit_libs_windows_audio: 1.0.9`（**只装纯音频库，不装 `media_kit_video`**，符合不做视频画面红线）。
- `flutter pub get` 自动更新 `windows/flutter/generated_plugin_registrant.cc` 与 `windows/flutter/generated_plugins.cmake`，已纳入 git 跟踪（若漏提交这两个生成文件，CI 编 Windows 会缺插件链接）。
- Windows CMake 工程名 `biting`，Release 可执行文件为 `biting.exe`（窗口标题栏由 Flutter 应用 AppBar 与 Runner 配置决定，包内 `FileDescription`/`ProductName` 为 `BiTing`）；CMake 会从 `media-kit/libmpv-win32-audio-build` GitHub Release 自动下载纯音频 `mpv-dev-x86_64-...7z`（MD5 校验）并打包 `libmpv-2.dll` 进产物目录。

### 2. 播放引擎适配架构（严格满足铁律 1/8 与测试隔离）
- 分层文件（`lib/src/player/windows/`）：
  - `media_kit_player_port.dart`：纯 Dart 端口接口（不 import `package:media_kit/*`），定义 `openUrl` / `play` / `pause` / `seek` / `setVolume(0~100)` / `stop` / `dispose` 与 6 路事件流。
  - `media_kit_audio_engine.dart`：纯 Dart `MediaKitAudioEngine implements AudioEngine`，逻辑全部可在任意平台离线单测：
    - `load` 调 `port.openUrl(..., play: false)`（遵守 `load` 不自动播放契约，起始进度经 `Media.start` 原生生效，无需手动再 seek），失败直接 `throw` 交上层重试；
    - `play` 非阻塞立即返回（`unawaited` + `catchError` 转发 `EngineEvent.error`）；
    - `setVolume(v)` 把业务 `0.0~1.0` 换算为 mpv `0.0~100.0`；
    - 播完去抖：收到 `playing(false)` 起 120ms 去抖 Timer，若窗口内收到 `completed(true)` 则吞掉 `playing(false)`，保证自然播完只发单一 `EngineEvent.completed()`、不闪 `paused`；用户手动暂停无 `completed` 则 120ms 后正常发 `playingChanged(false)`；
    - `_loading` 窗口内忽略 `completed(true)`，防止手动切歌瞬间旧流 EOF 事件触发连跳两首；
    - `dispose` 取消全部订阅、关闭控制器并释放底层端口，幂等安全。
  - `real_media_kit_player_port.dart`：唯一 import `package:media_kit/media_kit.dart` 的文件。内部懒初始化 `MediaKit.ensureInitialized()` 与 `Player(PlayerConfiguration(title: 'BiTing', vo: 'null', osc: false, libass: false))`，初始化完成后显式 `setPlaylistMode(PlaylistMode.none)`（`loop-file=no`/`loop-playlist=no`，引擎层绝不自行循环，循环统一由 `BitingPlaybackService` 管）；`Media(url, httpHeaders: headers, start: start)` 原生透传桌面 UA/Referer/Origin/Cookie 防盗链头与起始秒数；原生事件流转发到内部广播 `StreamController`（getter 同步返回 Stream，规避异步初始化与同步流 getter 的时序矛盾），`dispose` 等待 `_initFuture` 完成后安全销毁 Player。
  - `media_kit_port_factory.dart` + `_io` / `_stub`：条件导入（`dart.library.io`）隔离非 IO 平台编译。
- `lib/src/player/playback_providers.dart`：`Platform.isWindows` 显式分支注入 `BitingPlaybackService(playerEngine: MediaKitAudioEngine(port: createMediaKitPlayerPort()), contentRepository: ...)`；与 Android 共用全部业务核心与 Riverpod/UI 状态逻辑。
- 403/网络恢复补强：`BitingPlaybackService._isLinkOrNetworkError` 在原 `403`/`410`/Socket/timeout 关键词基础上，增加 libmpv/ffmpeg http demuxer 典型报错文本（`Server returned 4`/`Server returned 5`、`HTTP error`、`Failed to open`、`Failed to recognize file format`、`Network error`），使 Windows 直链过期也能走「原曲原地重解析续播」而不是误切下一首（仍受每首 `maxStreamRetriesPerTrack=2` 有界保护）。

### 3. 首页标题与本地质量门禁
- 首页标题改为 **`BiTing · 阶段 4b`**，`player_ui_test.dart` 标题断言同步更新（方便用户在 Windows 窗口左上角确认运行的是 4b 包）。
- 本地实测（Linux 云机）：
  - `flutter analyze lib test tool` → **No issues found!**（0 issue）；
  - `flutter test` → **88/88 全部通过**（原 76 项 + 新增 12 项：`test/player/media_kit_audio_engine_test.dart` 含 10 项 `MediaKitAudioEngine` 单测 + 2 项 `BitingPlaybackService` + `MediaKitAudioEngine` + `FakeMediaKitPlayerPort` 端到端集成测试，覆盖起播防盗链头透传、自然播完去抖切下一首、mpv 403 报错原地重解析续播不切集）；
  - `dart run tool/smoke_guest.dart` → **SMOKE_RESULT: ALL_PASSED**。

### 4. GitHub Actions 工作流配置
- `.github/workflows/build.yml`（CI）：拆为 `quality`（`flutter analyze lib test tool` + `flutter test`）与 `android`（`needs: quality`，单 ABI `flutter build apk --release --target-platform android-arm64` 上传 `biting-android-ci-release-apk`）；均锁定 JDK `17` 与 Flutter `3.50.4`；云端临时放宽 Gradle `-Xmx3072m` / `workers.max=2`（只改 runner 上工作区文件，不污染仓库低内存配置）。
- `.github/workflows/windows.yml`（Build Windows）：`windows-latest` + Flutter `3.50.4`，执行 `flutter build windows --release`；PowerShell 脚本强校验 `biting.exe`、`flutter_windows.dll`、`libmpv-2.dll`、`media_kit_libs_windows_audio_plugin.dll`、`data/app.so` 五个关键文件均存在，写入「使用说明.txt」，用 `Compress-Archive` 打包 `BiTing-0.1.0-m4b-windows-x64.zip` 并输出 MD5 清单文件，上传 artifact `BiTing-0.1.0-m4b-windows-x64`（保留 14 天）。
- **云端实测运行结果与交付包防呆校验（2026-12-27 实测）**：
  - **远程 CI（`.github/workflows/build.yml`）**：run `51997639685`（commit `320c50c`，后续提交仅改 `windows.yml`）→ **conclusion = `success`**：`quality` job（`flutter analyze lib test tool` 0 issue + `flutter test` 88/88 全过）`success`；`android` job（`flutter build apk --release --target-platform android-arm64` R8 release 云端编译）`success`，artifact `biting-android-ci-release-apk` 已上传（云端 debug 签名，仅作编译验证，正式装机仍用本地交付签名包）。
  - **Windows 构建工作流（`.github/workflows/windows.yml`）**：成功 run **`51999405799`**，commit **`abd12b5`**，构建分支 `main`，`conclusion = success`，运行页 `https://github.com/ChenL-eon/BiListen/actions/runs/51999405799`；里程碑 tag **`m4b-windows-playback`** 精确指向出包代码提交 **`abd12b5`**（与上一提交 `f47b566` 业务代码零差异，仅 CI 打包压缩 API 调整）。Flutter 在 runner 上精确使用 `3.50.4`。
  - **交付 Windows 绿色包**：`dist/BiTing-0.1.0-m4b-windows-x64.zip`（由 GitHub Actions 原始产出的内层 zip **原样下载未做任何本地重打包**），**字节数 `19,638,068`**，**MD5 `351916fd67b13a8096251a702f326065`**（与 CI 生成的 `windows-zip-md5.txt` 清单记录**完全一致**）。对应的 Actions Artifact 外层 zip 大小为 `19,620,990` 字节（Artifact ID `17931228763`，内含 `BiTing-0.1.0-m4b-windows-x64.zip` 与 `windows-zip-md5.txt`）。
  - **防呆与内容三重核验结果（本地全过）**：
    1. **MD5 一致性**：本地文件 MD5 == CI 清单 MD5（`351916fd67b13a8096251a702f326065`），且区别于 m3/m4a Android 包；
    2. **Windows 目录树完整性（模拟 Windows 分隔符语义完整解压实测）**：根目录完整还原出 `biting.exe`（91,648 B，`MZ` PE 头有效）、`flutter_windows.dll`（21,333,504 B）、**`libmpv-2.dll`（15,525,902 B，纯音频 mpv 原生库）**、`media_kit_libs_windows_audio_plugin.dll`（12,288 B）、`flutter_secure_storage_windows_plugin.dll`（161,280 B）、`dartjni.dll`、`README.txt`（中文运行与验收说明）以及完整的 **`data/` 目录**（含 `app.so`、`icudtl.dat`、`flutter_assets/`）。必须整目录一起使用，单独拷出 `biting.exe` 会因缺 dll 无法运行。
    3. **包内 AOT 代码版本核验**：`data/app.so`（7,144,408 B，SHA-256 `a588768fc7c88d5850d3502554504feec49ea6718f3c16e677d7fae46720d0c9`）按 UTF-16LE 检索新标题 **`'阶段 4b'` 为 True**，旧标题 `'阶段 4a'` 与 `'阶段 3'` **均为 False**；UTF-8 检索 `MediaKitAudioEngine` 与 `media_kit` **均为 True**，确认包内为 4b 真实新代码非缓存旧包。
  - **Windows 出包云端踩坑记录（两次失败后第三次成功，均已根治并写入 README 第 11 条）**：
    1. 首次 run `51997534853`：PowerShell `@"..."@` 正文顶格截断 YAML `run: |` 块 → YAML 解析错误，job 未创建即失败（run 名显示为 `.github/workflows/windows.yml` 路径）。解法：说明文字移至 `tool/windows_package_note.txt`，CI 用 `Copy-Item` 拷贝。
    2. 第二次 run `51997639790`：`flutter build windows --release` **已成功编出 `biting.exe`**（81.1s），但打包 `run` 脚本内写了中文字符串，Windows PowerShell 5.1 按 ANSI 读无 BOM `.ps1` 把汉字后续引号/括号吞掉报 `Missing closing '}'`。解法：PowerShell `run` 正文改为 **100% 纯 ASCII** 并本地断言 `.isascii()`，中文说明存为 `README.txt` 由 `Copy-Item` 拷入（第三次 run `51998714337` 即编译+打包全绿，随后顺手把压缩 API 规范为 `ZipFile.CreateFromDirectory` 得最终交付 run `51999405799`）。

## 阶段 5：本地资料库与设置持久化（tag `m5-library-settings`）

> 状态：代码与本地测试已完成，本地 APK 已构建核验；已推送公开仓库 `ChenL-eon/BiListen` 触发远程 CI 与 Windows 构建（含 4b+5 备用包）。用户已明确 Windows 端暂时无法实机验证，阶段 4b 的 Windows 实机播放项保持「待补验」不阻塞推进；阶段 5 主交付 Android arm64 正式签名包供真机验收。

### 1. 依赖与范围（均先经用户授权后引入）
- 新增运行依赖：`drift: 2.36.0`、`drift_flutter: 0.3.1`、`shared_preferences: 2.5.6`；新增 dev 依赖：`drift_dev: 2.36.0`、`build_runner: 2.17.2`。`pubspec.lock` 已同步提交，`test_api` 保持 `0.7.14` 无冲突。
- **未引入** `package_info_plus`（关于页直接使用现有 `AppInfo` 常量）；**未手动引入** `sqlite3_flutter_libs`（其 `0.6.0+eol` 已官方停更，原生 SQLite 库由 `sqlite3 3.9.4` 构建期原生资产钩子自动捆绑，实测 `flutter test` 环境原生加载 SQLite `3.55.0` 成功）。
- 纯本地存储红线：**收藏与历史仅存本机 SQLite，游客默认可用，不调 B 站收藏写接口同步，Cookie 绝不写入本库**。未做 UP 主搜索、歌词、视频画面、离线下载、倍速、定时关闭、云同步、SMTC、10 分钟过滤；付费稿件仍仅标「付费/充电专属」不绕过。`AGENTS.md` 未修改。

### 2. 数据层与播放断点架构
- **drift 表结构（`lib/src/data/db/tables.dart`、`app_database.dart`，schemaVersion = 1，生成文件 `app_database.g.dart` 已入库供 CI/Windows Actions 免 codegen 直接编译）**：
  - `favorite_items`：主键 `bvid`（按稿件去重，避免多 P 刷爆收藏），字段 `cid`（可空，收藏时所在选集；为空时播放核心自动补第一集）、`title`、`partTitle`、`upName`、`coverUrl`、`durationSec`、`createdAtMs`（按此倒序）。upsert 采用主键冲突更新，取消收藏按 `bvid` 幂等删除。
  - `history_items`：自增 `id` 主键 + `uniqueKeys` 约束 `{bvid, cid}` 联合唯一（保证同一集只保留最新一条，同时不同分 P 各自成条），字段 `title`、`upName`、`coverUrl`、`durationSec`、`positionSec`（断点秒数）、`playedAtMs`。写入使用 `DoUpdate(..., target: [historyItems.bvid, historyItems.cid])` 事务内 upsert 并自动裁剪超出 500 条的最旧记录（裁剪不改变前端读取稳定性，按 `playedAtMs DESC, id DESC` 排序）。
- **仓储抽象隔离**：纯 Dart 模型 `FavoriteRecord`/`HistoryRecord`（`toTrackRef()`）+ 接口 `LibraryService` + `DriftLibraryService`（映射 drift 行到纯 Dart 模型）+ `InMemoryLibraryService`。
  - **测试隔离关键设计**：`libraryServiceProvider` 在 `FLUTTER_TEST=true` 时默认返回 `InMemoryLibraryService`（不订阅 drift 查询流），杜绝旧 `testWidgets` 在 FakeAsync 销毁树时因 drift `markAsClosed` 零时长 Timer 未推进而报 `timersPending`；真实 SQLite 行为由新增普通 `test()` 专项测试（`NativeDatabase.memory()` 内存真库 + 临时 `.sqlite` 文件 close 后重开模拟杀进程）完整覆盖。生产环境（`FLUTTER_TEST` 非 true）走 `driftDatabase(name: 'biting_local')` 文件库。
- **播放断点接口扩展**：`PlaybackService.playTrack` 新增可选参数 `Duration initialPosition = Duration.zero`（`BitingPlaybackService` 透传给 `_runSession` 的 `initialPosition` 负值归一 0；`NoopPlaybackService`、测试 `FakePlaybackService` 同步签名）。Android `JustAudioEngine`（`setUrl(initialPosition:)`）与 Windows `MediaKitAudioEngine`（`Media.start`）原生支持，无需改引擎层；`initialPosition > 0` 时不使用从头预取的直链缓存（原有逻辑已按 `pos == Duration.zero` 保护）。

### 3. 历史记录器与设置持久化
- **历史记录器 `PlaybackHistoryRecorder`（`lib/src/features/library/history_recorder.dart`）**：
  - 挂在播放核心外部订阅 `PlaybackService.stateStream`（不污染 `BitingPlaybackService` 纯 Dart 可测性），在 `BiTingApp` 根组件 `ref.watch(historyRecorderProvider)` 激活，容器销毁 `ref.onDispose` 取消订阅与 Timer 无孤儿定时器。
  - 起播（进入 `playing` 或切曲目）立即 upsert 一条历史（含断点起播时的初始秒数）；播放中每 **10 秒** 周期 Timer 节流回写一次 `positionSec`；**暂停立即回写**；**切歌时先把上一首最后进度落盘**再写入新曲历史。
  - 防脏数据与容错：`cid` 为 null 或 `<=0` 时不记录；本会话未 upsert 过的曲目首次写进度走完整 upsert；所有落库 Future 均 `try/catch` 静默兜底，写库失败绝不抛出影响播放；`dispose` 幂等。
- **设置持久化（`lib/src/data/settings/app_settings.dart`、`settings_providers.dart`）**：
  - `SharedPreferencesAppSettingsStore` 持久化键 `biting.settings.default_quality` 与 `biting.settings.loop_mode`（存 `enum.name`，未知脏字符串安全回退 `auto`/`list`）。
  - `AppSettingsController extends AsyncNotifier<AppSettingsData>`（Riverpod 3 规范）：启动读 `SharedPreferences.getInstance()`，在平台插件不可用（如未 mock 旧测试）时降级 `InMemoryAppSettingsStore` 不崩溃；读取完成后把默认音质/循环同步一次到播放核心（若用户在这短暂异步窗口内已手动改过非默认项则不覆盖）。
  - 设置页修改默认音质/循环、以及**全屏播放页**点击音质 Chip（`quality_chip_*`）或循环按钮（`player_loop_button`），均同时更新播放核心与持久化存储（“无论在哪改都记住”）。

### 4. UI 入口与交互（骨架验收壳，正式视觉留阶段 6 Figma）
- 首页标题改为 **`BiTing · 阶段 5`**；AppBar 右侧新增三个入口按钮：本地收藏（`home_favorites_button`）、播放历史（`home_history_button`，直接落在历史 Tab）、设置（`home_settings_button`）。
- **资料库页 `LibraryPage`（`lib/src/features/library/library_page.dart`）**：
  - 两个子 Tab「本地收藏」「播放历史」（`initialTab` 参数支持首页两个入口分别直达对应 Tab），底部常驻 `MiniPlayerBar`。
  - 收藏 Tab：按收藏时间倒序、显示封面（带 `errorBuilder` 占位）/标题/UP 主/时长；**点击条目直接起播**（有 `cid` 播该集，无 `cid` 由播放核心自动补第一集），并把当前收藏列表作为队列传入（切下一首可继续播）；行尾红心按钮（`fav_remove_<bvid>`）取消收藏。
  - 历史 Tab：显示「已播至 mm:ss」；**点击条目从上次进度断点续播**（把当前历史列表作为队列传入；若进度距总时长不足 3 秒视为已基本听完自动从头播，避免起播立即跳下一集）；行尾 X 按钮（`history_delete_<id>`）按自增 id 精准单删；顶部「清空历史」（`clear_history_button`）弹确认框（取消 `cancel_clear_history_button` / 确认 `confirm_clear_history_button`），只清历史不影响收藏。空态给出明确引导文案。
- **收藏触发点**：
  - 首页详情弹窗：`play_all_button`/`append_all_button` 下方新增整宽 `detail_favorite_button`（当前正在播本稿件时收藏当前选集 `cid`，否则取第一集 `cid`；按 `bvid` 去重切换收藏/取消，文案实时变为「已收藏本稿件（点击取消）」）。
  - 全屏播放页：AppBar 新增 `player_favorite_button`（红心填充/描边随收藏态切换，点击切换本地收藏并 SnackBar 轻提示）。
- **设置页 `SettingsPage`（`lib/src/features/settings/settings_page.dart`）**：默认音质 `settings_quality_<name>`（ChoiceChip）、默认循环模式 `settings_loop_<name>`（ChoiceChip，复用已验证零弃用的 Chip 方案）；队列与缓存说明（队列仅存内存杀进程清空、直链仅内存缓存不做离线下载/磁盘音频缓存）；关于信息（版本 `AppInfo.fullVersion`、包名 `com.biting.app`、音源 B 站 BV 稿件说明、参考开源项目 BiliPod 声明与链接、项目地址 `https://github.com/ChenL-eon/BiListen` 长按可复制）。

### 5. 测试与本地质量门禁
- `dart format lib test`：通过。
- `flutter analyze lib test tool`：**No issues found!**（0 issue，UI 统一 `material_ui`，无 `package:flutter/material.dart`）。
- `flutter test`：**110/110 全部通过**（原 88 项全绿零回归 + 阶段 5 新增 **22 项**）：
  - `test/library/drift_library_service_test.dart`（**9 项**，真 SQLite）：初始空快照、收藏按 bvid 去重与倒序、cid 可空透传、取消收藏幂等、历史 `(bvid,cid)` upsert 去重、节流回写不打乱排序、超上限裁剪（含 maxCount=500 实测与直查表行数核对）、按 id 单删与清空不影响收藏、**临时磁盘文件关闭重开持久化（模拟杀进程后收藏与断点秒数完整保留）**。
  - `test/library/history_recorder_test.dart`（**5 项**）：起播立即写与节流回写、暂停/切歌立即落盘、写库异常吞掉与 dispose 幂等停写、无 cid 脏轨迹不误记、`BitingPlaybackService` + `FakeAudioEngine` 真实 `playTrack(initialPosition:)` 下传引擎 `load`（88s 生效、默认仍为 0）。
  - `test/library/settings_persistence_test.dart`（**4 项**）：默认值与持久化键值读写恢复、未知脏字符串回退、`AppSettingsController` 跨新容器重启恢复并应用到播放核心、用户已手动修改项不被启动恢复覆盖。
  - `test/library/library_settings_ui_test.dart`（**4 项**，Widget）：首页标题与三入口 + 详情弹窗收藏/取消收藏闭环、资料库收藏列表点击带队列起播与取消收藏、资料库历史断点秒数传入 `playTrack` + 单删 + 清空取消/确认全流程、设置页音质/循环持久化写入 SharedPreferences 与同步播放核心 + 无倍速/歌词/定时关闭/UP 主搜索等红线入口。
- `dart run tool/smoke_guest.dart`：**SMOKE_RESULT: ALL_PASSED**（真实 B 站接口与音频直链 200/206 防盗链验证通过）。

### 6. 构建与出包核验
- **本地正式装机 APK（Android arm64，可覆盖安装保留登录）**：`dist/BiTing-0.1.0-m5-library-settings-arm64.apk`（产物固定取自本轮新生成的 `build/app/outputs/flutter-apk/app-release.apk`）。
  - 大小 **22,637,160 B**；MD5 **`88cf76d256af3cc97cbf8be22bdf2189`**（源文件与 `dist/` 拷贝逐字节一致）。
  - 包名 `com.biting.app`，版本 `0.1.0`（versionCode 1），应用显示名 `BiTing`。
  - 签名证书 SHA-256 **`bc17aba4bc1a236b8e597c0c0176fc3bc1fb7095c354045ed769aeb376ed0df8`**（与 m3/m4a 本地正式包一致，可直接覆盖安装不清 Cookie）。
  - 原生库：`lib/arm64-v8a/libapp.so`（7,406,552 B）、**`lib/arm64-v8a/libsqlite3.so`（1,762,768 B，已验证 ELF 魔数与 `e_machine=183` EM_AARCH64）**、`libflutter.so` 及 `shared_preferences` 的 `libdatastore_shared_counter.so` 均正常打入。
  - 包内特征核验（防发旧包）：`libapp.so` 中 UTF-16LE `阶段 5` = True、旧 `阶段 4b` = False；UTF-8 Key `player_favorite_button` / `home_favorites_button` / `home_history_button` / `home_settings_button` / `detail_favorite_button` / `settings_quality_` / `clear_history_button` 全部 = True；dex 中 `com/ryanheise/audioservice/AudioServiceActivity` 保留 = True（R8 keep 生效，后台通知栏可用）。
  - 本地构建内存排错：首次构建因 4GB 无 swap 下旧堆参数触发 swapless 活锁，清进程后按 `README.md` 排错备忘第 13 条临时低内存参数一次构建成功（原 `android/gradle.properties` 已恢复未改）。

- **Windows 绿色备用包（含 4b `media_kit` 播放 + 5 本地收藏/历史/设置，供后续一次补验）**：GitHub Actions `Build Windows`（`.github/workflows/windows.yml`，job `Windows x64 Release Build (m5 + media_kit)`）云端编译并整目录打包，产物 **`dist/BiTing-0.1.0-m5-windows-x64.zip`**（20,907,463 B）。
  - Actions 运行：run [`52072351645`](https://github.com/ChenL-eon/BiListen/actions/runs/52072351645) **completed / success**（job `161009835969` success，artifact `17960309120` `BiTing-0.1.0-m5-windows-x64`）。
  - **MD5 双重核对一致**：CI 随包生成的 `windows-zip-md5.txt` 记录 `a9a915c9644ce6e62a79a5cd36b5000f`；本地从 artifact 下载提取的内层 zip 实测 MD5 **`a9a915c9644ce6e62a79a5cd36b5000f`**（逐字节一致）。
  - 包内特征与原生库核验（已解压核验，兼容 PowerShell zip 反斜杠条目名）：根目录 `biting.exe`（91,648 B）存在；`data/app.so`（7,914,456 B）UTF-16LE `阶段 5` = True、旧 `阶段 4b` = False，UTF-8 Key `player_favorite_button`/`home_favorites_button`/`detail_favorite_button`/`settings_quality_`/`clear_history_button` 全 True。
  - **Windows 原生库完整闭环**：根目录 **`sqlite3.dll`（1,746,432 B）** 已打包，且 `data/flutter_assets/NativeAssetsManifest.json` 映射 `"package:sqlite3/src/ffi/libsqlite3.g.dart": ["absolute", "sqlite3.dll"]`（相对可执行文件目录解析至根目录 `sqlite3.dll`，路径闭环）；`libmpv-2.dll`（15,525,902 B）、`media_kit_libs_windows_audio_plugin.dll`、`flutter_secure_storage_windows_plugin.dll`、`dartjni.dll` 均在根目录（Windows runner 自动刷新插件注册，无需手改 `generated_plugin_registrant.cc`）。
  - **实机验收状态声明**：**4b 与阶段 5 的 Windows 实机均未验收**（用户当前暂无 Windows 验证环境）；本包仅作云端编译通过与包内完整性核验后的备用包，待用户具备 Windows 环境时按 `tool/windows_package_note.txt` 一次补验「4b 播放 + 5 本地库/设置」。
- **远程 CI（`build.yml`）**：run [`52072351605`](https://github.com/ChenL-eon/BiListen/actions/runs/52072351605)（触发 commit `f41a31b`）：`静态分析与全量测试 (analyze + test)` **success**（云端 analyze 0 issue + 110/110 测试全绿，证明 `app_database.g.dart` 入库与 SQLite 原生钩子在云端可复现）；`Android Release 云端编译验证` 当前状态：`completed / conclusion=success（job id `161010320444`）`（CI APK 仅作编译验证，不发给用户覆盖装机）。

### 7. 阶段 5 验收结论与阶段 6 交接状态（2026-12-27）
- **阶段 5 Android 真机验收**：用户已回复「验收完毕」，判定通过（本地 arm64 正式包 MD5 `88cf76d256af3cc97cbf8be22bdf2189`）。
- **Windows 实机验收**：4b 与阶段 5 的 Windows 实机均未验（用户暂无 Windows 环境），继续挂起，备用包 `BiTing-0.1.0-m5-windows-x64.zip`（MD5 `a9a915c9644ce6e62a79a5cd36b5000f`）已交付。
- **阶段 6 交接与暂停指令（用户拍板）**：阶段 6（Figma 高还原 UI）用户计划转到**自己的本地电脑开发**；**当前任务立即暂停，不开展任何阶段 6 开发，等待用户通知后再启动**。
- **本地电脑接手准备要点（恢复任务时执行）**：从 `https://github.com/ChenL-eon/BiListen.git` 拉取最新 `main`（tag `m5-library-settings` 指向出包提交 `f41a31b`）；本地工具链需 **Flutter 3.50.4 / Dart 3.14.4 + JDK 17 + Android SDK（targetSdk 36）**，需稳定网络访问 pub.dev / Gradle / B 站接口；UI 开发前必须先向用户索取 **Figma 链接或截图**，严格以 Figma 为唯一视觉权威。

## 阶段 6：参考稿视觉高还原与 Windows 宽屏桌面适配（tag `m6-figma-ui`）

### 1. 视觉权威与还原边界
- **用户拍板**：「参照这个风格，拿到 Figma 直接写，然后你自己适配一下 windows 端」。视觉权威为用户 2026-12-27 提供的两张音乐 App 参考截图（共 6 个手机页面，本地备份在已 gitignore 的 `.refs/design/`，不入库）；用户同时明确豁免 AGENTS 铁律 3 的计划二次确认，授权直接写码与自行做 Windows 端适配。
- **还原的视觉语言**（集中收敛在 `lib/src/core/theme/tokens.dart` 的 `AppTokens` 与 `lightTheme()`）：
  - 顶部极光弥散渐变（薄荷绿 `#BFF6DC` 系 → 薰衣草紫 → 浅青蓝 `#DFF2FB` 系四径向光斑）向下渐隐融入米白画布 `#F6F8F4`；白色大圆角卡片 + 细浅灰边 `#E7ECE6` + 极轻阴影。
  - 深翡翠绿主色 `#0E6B4F`（四枚圆图标实底白线性图标、播放小圆钮、选中胶囊）+ 荧光薄荷光环 `#3DF2A8`（底栏中央黑胶圆钮光环）+ 珊瑚红 `#F65D61`（收藏爱心）+ 墨黑 `#222624`（黑胶盘与大播放圆钮）。
  - 标志性造型：封面右露黑胶唱片组合（CustomPaint 绘制沟槽、斜向高光、中心标签，封面占左、黑胶右露）、全屏播放页正弦波浪进度条（已播深色、未播浅灰、白边黑圆手柄，拖拽 seek 行为对齐 Slider）、参考稿同构「我的」资料卡 + 可关胶囊横幅 + 三渐变叠图入口卡 + 收藏黑胶横卡。
- **只借风格、拒绝照搬参考稿装饰**：不做假分类 Tab（歌单/播客/说唱/现场，搜索严格 `search_type=video` 单列表无 Tab、不做 UP 主搜索）；不放假海报 DRUAM KITS、假社区「热门圈子」帖、假会员 LV.6/粉丝数、假评论/分享/下载/定时/歌词/倍速入口；不拉 B 站热门榜接口。Banner 与黑胶横卡只取**本地真实历史/收藏**（空态显示品牌引导卡与黑胶装饰「你的黑胶唱片墙虚位以待」）。协议层、播放核心、drift 数据库、Cookie/WBI 等业务逻辑**零改动**；**零新增 pub 依赖**（`pubspec.yaml`/`pubspec.lock` 零 diff）。

### 2. 新增共享视觉组件与页面结构
- 新增组件（全部 `import 'package:material_ui/material_ui.dart';`，全 `lib/` 零 `material.dart` 引用）：
  - `widgets/aurora_backdrop.dart`：`AuroraBackdrop` 极光背景。
  - `widgets/bili_cover_image.dart`：`BiliCoverImage`（自动 `normalizeImageUrl`、Referer+UA 防盗链头、浅绿音符占位）与 `BiliAvatar`。
  - `widgets/vinyl_artwork.dart`：`VinylDisc`（黑胶 CustomPaint）、`VinylCoverCard`（封面右露黑胶横滑小卡）、`VinylHeroArtwork`（播放页大封面+右露黑胶）。
  - `widgets/wave_seek_bar.dart`：`WaveSeekBar`（正弦波浪进度条 CustomPaint + 手势拖拽 seek）。
  - `widgets/app_navigation.dart`：`MobileNavBar`（窄屏 5 槽：首页/收藏/中央薄荷光环黑胶钮（展开全屏播放）/队列/我的）与 `DesktopNavSidebar`（桌面宽 220 左侧白栏：BiTing Logo、首页/收藏/播放队列/我的、「纯音频·纯净听」说明卡、「偏好设置」）。
- 页面视觉与交互重排（保留全部已验收业务回调与原测试 Key）：
  - `Stage2HomePage`：按宽度断点自适应。窄屏：极光背景 + 「发现」+ 薄荷绿 `'阶段 6'` 胶囊 + 右上收藏/历史/设置三图标 + 白胶囊搜索行 + 登录状态横条 + 未搜索态发现区（四绿圆钮「本地收藏/最近播放/播放队列/个人中心」、极光品牌 PageView 横幅与指示点、「最近播放」黑胶横卡、「我的收藏」行）或搜索态单列结果列表（宽 ≥820 才双列网格，保持 800px 测试视口单列）+ 底部悬浮迷你条与 `MobileNavBar`。宽屏（≥900）：左侧 `DesktopNavSidebar` + 右侧限宽（`contentMaxWidth=1120`）内容 + 底部全宽桌面控制台。主壳首页/「我的」用本地 `_showProfile` **互斥挂载**（保证全树同一时刻只有一个搜索 `TextField`，不重复 `'当前：游客模式'`/`'扫码登录'`）。
  - 新增 `features/profile/profile_view.dart`（`ProfileView`）：真实登录头像昵称/游客态、三渐变叠图入口卡（本地收藏/播放历史/播放队列或设置）、收藏精选黑胶横卡与最近常听列表；跳转复用已验收页面。
  - `PlayerPage`：封面高斯模糊 + 浅极光遮罩背景；顶部白色圆形 `BackButton`（`tooltip` 保持测试可找）与音质快捷胶囊；窄屏顺序为「大封面右露黑胶 → 标题+红心/UP 主 → 三格工具（稿件详情/音量滑块弹窗/滚动至音质）→ 6 档紧凑 `ChoiceChip`（3+3 两行）→ `WaveSeekBar` 波浪进度与时间 → 五键主控（循环/上一首/大黑圆播放暂停/下一首/队列）」，6 档 `quality_chip_` 常显且不遮挡五键，窄屏不放重复底部导航；宽屏（≥900）为左大封面黑胶 + 右控制区双栏。循环按钮同时同步播放核心与 `appSettingsControllerProvider` 持久化。全页无「歌词/倍速/定时」文案（测试断言 `findsNothing`）。
  - `QueuePage`、`LibraryPage`（胶囊 TabBar，`initialTab` 生效）、`SettingsPage`（白卡分区 + Wrap ChoiceChip）、`QrLoginPage`（白圆卡 216×216 二维码，紧凑卡片保证 800×600 测试视口「取消」直接可点，`PopScope` 退出先 `cancelSession()` 防孤儿轮询逻辑原样保留）、`VideoDetailSheet`（窄屏 0.84 高 BottomSheet、宽屏 ≥900 居中 Dialog，选集行、付费/充电专属标识、`play_all_button`/`append_all_button`/`detail_favorite_button` 原逻辑全保留）。

### 3. Windows 宽屏适配策略
- 窗口初始尺寸改为 **1280×800**（`windows/runner/main.cpp`：`origin(80, 50)`、`size(1280, 800)`），不提前引入阶段 7 才授权的 `window_manager`。
- 断点 `AppTokens.desktopBreakpoint = 900`：
  - 首页壳：左侧固定 220px 白边栏 + 内容限宽居中 + 底部 86px 全宽桌面播放控制台（封面/标题/上下曲播放暂停/进度/音质与循环/队列）。
  - 全屏播放页：左右双栏（左大黑胶封面、右标题收藏/三格工具/音质胶囊/波浪进度/五键）。
  - 详情选集：居中 `Dialog`（最大宽 720），窄屏仍 BottomSheet。
  - 个人中心：三渐变卡在桌面宽度改为固定 128px 高横向排布（避免 `AspectRatio` 在宽屏拉成大方砖），窄屏保持方卡比例。

### 4. 调试与排错记录（实测）
1. **Flutter 3.50 `ListTile` 背景断言导致路由跳转失效**：`Container(decoration: BoxDecoration(color: ...))` 直接包 `ListTile` 会抛 `ListTile background color or ink splashes may be invisible` 断言，且在路由 build 中抛出会中断路由状态机更新（表现为跳转后底层页面未 offstage、文本重名）。**根治**：所有圆角带底列表行统一用 `Material(color: ..., shape: RoundedRectangleBorder(borderRadius: ..., side: ...), clipBehavior: Clip.antiAlias, child: ListTile(...))`（外边距由外层 `Padding` 承担），全树排查清零。
2. **M3 默认路由转场 450ms 与测试 `pump(450ms)` 临界**：Flutter 3.50 M3 默认 `FadeForwardsPageTransitionsBuilder.transitionDuration = 450ms`，测试中只推进一次 450ms 时转场尚未 completed，Overlay 不隐藏底层首页，导致 `find.text` 把底层 `'资料库'` 等匹配重名。在 `AppTokens.lightTheme()` 配置统一 `_SmoothPageTransitionsBuilder`（保持 M3 FadeForwards 视觉，时长收敛为前进 260ms / 返回 220ms），桌面操作更跟手且路由状态及时落定。
3. **桌面/窄屏渲染截图自查修复**：写临时截图测试（`tester.view.physicalSize` + `FontLoader` + `runAsync` 取 `RenderRepaintBoundary` PNG，测完脚本已删除、不入库）逐页核对并修掉三处几何问题：① 窄宽桌面侧栏 Logo Row 中 `'BiTing'` 溢出 → 改 `Expanded` + 省略号；② 桌面宽屏下三渐变卡被 `AspectRatio` 拉成大方砖 → 宽屏固定高 128px；③ 播放页音质胶囊在紧凑宽下折成 3+2+1 参差行 → 收紧 `labelPadding` 稳定为 3+3。
4. **本机 APK 构建三连坑（已写入 README 排错第 14 条）**：
   - **Kotlin `caches-jvm` 增量缓存关闭失败**：`:audio_session:compileReleaseKotlin` 报 `Could not close incremental caches ... class-fq-name-to-source.tab`；`--stacktrace` 最小复现确认根因是 `IncrementalCompilerRunner` 回退 `compileNonIncrementally` 时 `FilePageCache.registerPagedFileStorage` 抛 `IllegalStateException: Storage ... is already registered`（停 daemon、删 `build/audio_session` 后全新构建仍复现，属 Kotlin 编译器 bug）。解法：临时在 `android/gradle.properties` 末尾加 `kotlin.incremental=false`，出包后在 `finally` 中恢复备份文件，`git diff -- android/gradle.properties` 实测退出码 0（零改动入库）。
   - **PowerShell 拆断 Gradle `-P` 参数**：`gradlew` 直传未加引号的 `-Pkotlin.incremental=false` 会被 PowerShell 从 `.` 拆断报 `Task '.incremental=false' not found`；须写成 `'-Pkotlin.incremental=false'`。而 `ORG_GRADLE_PROJECT_kotlin.incremental` 环境变量映射对该带点 key 实测不生效。
   - **GitHub Releases 下载 SQLite so 直连超时**：`sqlite3` 原生资产 hook 下载 `libsqlite3.<abi>.android.so` 直连 GitHub 超时（`curl` exit 28），本机 `127.0.0.1:7897` 代理可用（`curl -x` 返回 200 OK）。解法：仅在当前构建 PowerShell 会话临时设置 `HTTP_PROXY`/`HTTPS_PROXY`/`http_proxy`/`https_proxy`（不修改系统代理开关），随后标准命令 `flutter build apk --release --target-platform android-arm64` 96.8s 一次成功（`√ Built ... app-release.apk (21.8MB)`，`flutter exit=0`）。

### 5. 本地质量门禁真实输出（最终交付代码实测）
- `dart format lib test`：通过。
- `flutter analyze lib test tool` → **`No issues found!`，退出码 0**。
- `flutter test` → **`All tests passed!`（110/110 全绿，退出码 0）**。
  - 原有测试 Key、精确文案与行为断言全部保留；仅两处版本胶囊断言由 `'BiTing · 阶段 5'` 更新为新首页胶囊 `'阶段 6'`（`test/player/player_ui_test.dart`、`test/library/library_settings_ui_test.dart`）。测试中对「歌词」「倍速」「定时」的 `findsNothing` 红线断言继续全部通过。
  - `windows/flutter/generated_plugin_registrant.*` / `generated_plugins.cmake` 在本机测试后出现纯 CRLF 行尾差异（`git diff --ignore-cr-at-eol` 为空），**按约定不入库、精确 `git add` 排除**。
- 铁律静态自查：`lib/` 内 `package:flutter/material.dart` import 数 = **0**；硬编码 `Color(0x...)` **100% 仅出现在 `tokens.dart`**（业务页面/组件散落色值 0 处）；协议层 / 播放核心 / drift / Cookie 逻辑零改动；`AGENTS.md` 未修改。

### 6. 双端 release 构建与防旧包核验
- **Android 本地 release 包（arm64）**：`dist/BiTing-0.1.0-m6-figma-ui-arm64.apk`。
  - 大小 **22,836,260 B**；MD5 **`fcc9cde8066211ec75b04999719edf7d`**（与本轮 `build/app/outputs/flutter-apk/app-release.apk` 完全一致；构建前已先删旧 `app-release.apk` 防拿残留）。包名 `com.biting.app`、`versionName 0.1.0`、label `BiTing`、targetSdk 36。
  - 签名证书 SHA-256 **`c21795bbb2c1e16c3189c9c9d4fa33541814f12ed82c64b74370d77f7fd4be25`**：**⚠️ 这是用户本机 `~/.android/debug.keystore` 的证书，与云机构建的历史本地包（`bc17aba4...`）及 GitHub CI 包均不同！** 若手机当前装的是云机包，直接覆盖会报签名冲突；需先卸载旧包再安装（卸载会清空手机端本地 Cookie、drift 收藏与断点历史，B 站账号可重新扫码登录），已在交付说明中明确告知用户。
  - 包内特征核验（解 zip 实测）：`lib/arm64-v8a/libapp.so`（7,603,160 B）UTF-16LE `'阶段 6'` = **True**、旧 `'阶段 5'` = **False**；UTF-8 `WaveSeekBar` / `VinylHeroArtwork` / `DesktopNavSidebar` / `AuroraBackdrop` / `player_loop_button` / `quality_chip_` 全 **True**；`lib/arm64-v8a/libsqlite3.so`（1,762,768 B）在；R8 压缩后 dex 内 `com/ryanheise/audioservice/AudioServiceActivity` 保留 = **True**（后台通知栏播放不受影响）。
- **Windows x64 绿色包（本地 release 构建）**：`dist/BiTing-0.1.0-m6-figma-ui-windows-x64.zip`。
  - 大小 **21,491,212 B**；MD5 **`4a52ad04d4d1e44b47320776c690fe75`**。`flutter build windows --release` 本机实测成功（`biting.exe` 已实际在本机拉起运行并截全屏图确认：左侧边栏、极光顶栏、胶囊搜索、四绿圆图标、极光黑胶横幅、黑胶空态卡均正常渲染无溢出）。
  - 逐文件核验：`build/windows/x64/runner/Release/` 共 18 个文件（`biting.exe`、`flutter_windows.dll`、`libmpv-2.dll`、`sqlite3.dll`、`media_kit_libs_windows_audio_plugin.dll`、`flutter_secure_storage_windows_plugin.dll`、`dartjni.dll`、`data/app.so`、`data/icudtl.dat` 及全部 `flutter_assets`）与 zip 内条目路径/大小 100% 一致零缺失，外加阶段 6 专属 `README.txt`；`data/app.so` UTF-16LE `'阶段 6'` = **True**、`'阶段 5'` = **False**。

### 7. 验收状态声明（诚实标注）
- **已完成验证**：代码静态分析 0 issue、110/110 自动化测试全绿、Windows release 编译成功且真实窗口启动渲染核验通过、Android/Windows release 包签名/哈希/特征核验通过。
- **待用户验收（不写成已通过）**：
  1. 阶段 6 新 UI 在 Android 真机与 Windows 桌面的实际观感、交互是否符合预期；
  2. 4b（Windows `media_kit` 出声/切音质/循环/拖动）与阶段 5（Windows 收藏/历史落盘与重启断点续播、默认设置持久化）在本地 Windows 实机的功能补验；
  3. 本地 commit `9e47704` 与阶段 6 提交/tag `m6-figma-ui` **尚未 push 到 GitHub**（等用户确认）。

## 阶段 6 真机验收与方案 A 修复回归（2026-12-27）

### 1. 首轮 Android 真机验收结论（真机 serial `19d39f12`，小米 2410DPN6CC，逻辑宽 384dp）
- 已通过项：极光渐变与翡翠绿风格还原、个人中心三渐变卡、音质切换（64K）暂停保持与重新播放、循环模式持久化、后台播放与灵动岛/通知栏媒体控制（切歌、进度同步正常）、历史断点续播、无 10 分钟过滤与无红线功能入口、Windows 宽屏侧栏（本地桌面窗口渲染核验）。
- 首轮暴露问题（用户选定「方案 A」统一修复）：
  - **P0**：① 跨稿件合集（`ugc_season`，如《宅男》挂载的 373 集老猫合集）补 cid 时错拿合集第 1 集别的 BV 的 cid 配当前 `track.bvid` 请求 playurl，必报 `ERROR(7)`；② 慢响应灌流覆盖（慢长视频 A 解析晚到 `setUrl` 打断已起播的快歌 B）；③ Android 暂停态 seek 后永久卡 `loading`，需连点两次播放钮才恢复。
  - **P1**：④ 起播失败具体原因被吞成通用兜底文案；⑤ 首页「最近播放」横卡绿播放钮悬空、第 2 张卡播放钮被屏幕右边缘切半；⑥ 多 P/合集队列与播放页标题同质化（拼接主标题截断后全是同一前缀）；⑦ 「我的」页账号卡昵称被挤成「南极...」、副标题截断。
  - **代码审查顺手修（方案 A 内）**：审查 #1（loading 中暂停再点播放直接播旧引擎流串旧歌）、审查 #3（波浪进度条松手读旧 `widget.value`、系统抢占 `PointerCancel` 可能卡 `_dragging` 或误 seek）、审查 #4（搜索 `loadMore` 旧词分页污染新词、loading 中提交新词被 `isLoading` 拦截吞掉），以及 P2 中首页硬编码「阶段 6」调试角标去除。

### 2. 根因与关键修复决策（不动协议接口、不改 DB schema、零新增依赖）
- **P0-1 bvid/cid 配对**：`VideoDetail.firstCid` 改为优先取本稿件 `pages` 中首个有效 cid（找不到再匹配 `episodes` 中 `bvid == 当前 bvid` 的项），`_resolveTrackStream` 的 `!track.hasCid` 分支以 `detail.firstCid` 配 `track.bvid` 请求 `playurl`，并补 `partTitle` 与分集时长；`firstCid` 无效时抛 `BiliApiException`。
- **P0-2 防灌流 + 审查 #1 防串歌**：`BitingPlaybackService` 引入 `_engineLoadQueue` 串行 Future 链与 `_enqueueEngineLoad`（底层 `_engine.load` 执行前再次校验 `sessionId != _epoch || _disposed`）；底层 load 成功被会话采纳后记录 `_loadedTrackKey`（`stop()` 清空）；`play()` 的 `needReload` 增加 `_loadedTrackKey == null || _state.currentTrack?.key != _loadedTrackKey`；`pause()` 打断 `loading` 会话时同时 `++_epoch` 并置 `_loadedTrackKey = null`，确保「切新歌 loading → 暂停 → 再点播放」重新 load 目标新歌而非直接 `_engine.play()` 播旧引擎流。
- **P0-3 暂停 seek 状态保持**：`just_audio` 的 `setUrl` 在暂停态 seek 重缓冲时会短暂发出 `playing=false` 与 `processingState=buffering`，修复前被误改写业务状态。现双处配合：核心层 `_onEngineEvent` 直接忽略 `buffering` 事件对业务 `PlaybackStatus` 的改写（兼顾 Windows mpv `buffering` 只发不收导致卡 loading 的隐患），`just_audio_engine.dart` 仅在 `ps.playing || !buffering` 时发出 `playingChanged`（缓冲期不误发 `playingChanged(false)` 触发历史回写/暂停态误判）。
- **P1-4 错误原因透传**：`_formatFailureMessage` 在单首/单曲落 error 分支识别 `BiliApiException` 并直接展示 `failure.message.trim()`（如「未获取到可播放音频地址（请尝试登录或检查稿件权限）」或具体错误码说明），其它异常回落原兜底句；「连续多首均失败」专用文案保留。
- **P1-6 分集标题与封面**：`TrackRef` 新增可选 `partTitle` 与 `displayTitle`（优先非空分集名、回落主标题）；`EpisodeItem` 新增可选 `coverUrl`（解析合集 `arc.pic`）；详情 `_buildTracks` 的 `title` 存干净主标题、`partTitle` 存各集分集名；队列页、全屏播放页、迷你播放条、通知栏 `MediaItem.title`、收藏与历史记录（复用已有 `part_title` 列，`toTrackRef` 透传，`PlaybackHistoryRecorder` 写入）及资料库/个人中心列表统一使用 `displayTitle`。旧版写入历史的 `title` 列本身为拼接串，重播后自动刷新为干净标题，未重播的旧历史保留原文不做强制迁移。
- **P1-5 / P1-7 / 角标 / 详情自动定位 / 审查 #3 / 审查 #4**：
  - `VinylCoverCard` 改为白底细边圆角卡，宽 164dp、内边距 8dp、播放钮收在卡内右下（384dp 宽屏首屏完整放下两张卡，第 3 张露边缘引导横滑）；删掉首页「阶段 6」调试胶囊。
  - 「我的」页账号卡退出/登录按钮移到头像行下方独立右对齐行，昵称行不再被挤压；副标题精简为 `UID xxx · 本机加密`（保留 `Text('退出登录')` 兼容既有测试）。
  - 详情弹窗 `_scheduleScrollToCurrent`：优先定位正在播放项，否则定位 `widget.bvid` 所在集并标绿字及「当前稿件 · 时长」（正在播放项以绿底律动图标标识）。
  - `WaveSeekBar` 改 StatefulWidget：松手 `onChangeEnd` 传实时 `_activeDragValue`；外层 `Listener` 在指针路由层监听 `onPointerCancel`（配合幂等 `_cancelled` 标记触发一次 `onChangeCancel` 并让后续 `onHorizontalDragEnd` 直接清理不 seek），同时保留 `onHorizontalDragCancel` 处理未 accept 时竞技场落败；`player_page.dart` 通过 `onChangeCancel` 复位 `_dragging=false`。依据：Flutter `monodrag.dart` 中进入 `_DragState.accepted` 后 `PointerCancelEvent` 走 `_checkEnd`（`onDragEnd`）而非 `_checkCancel`。
  - `SearchController` 加 `_searchGeneration` 代数保护：`search` 允许 loading 中提交新词并自增代数使旧响应失效，`loadMore` 捕获 `gen` 与 `keyword` 快照并在返回/catch 前双重校验。

### 3. 自检真实输出（本地 Windows，Flutter 3.50.4）
- `dart format`（全部改动文件已格式化）：无残留未格式化文件（最后一次单文件复跑 `Formatted 1 file (0 changed)`）。
- `flutter analyze`：`No issues found! (ran in 5.5s)`（0 issue）。
- `flutter test`：`00:09 +122: All tests passed!`（基线 110 项 + 新增 12 项回归测试，覆盖合集 firstCid 配对、迟到响应防灌流、loading 中暂停再播放不串旧歌、暂停态 buffering 不改状态、错误原因透传、partTitle 透传与历史记录、详情自动定位 widget、WaveSeekBar 松手实时值与 cancel 不误 seek、搜索竞态 2 项）。
- 测试基建踩坑备忘（已解决并记录）：`testWidgets` 末尾须先 `await tester.pumpWidget(const SizedBox.shrink())` 卸载组件树取消 `StreamProvider` 订阅，再 `await fakePlayer.dispose()`，否则 `close()` Future 永久挂起且 FakeAsync 超时无法触发。

### 4. 新 APK 构建、重签与装机核验
- 构建：`android/gradle.properties` 临时追加 `kotlin.incremental=false`（`try/finally` 出包后强制还原，git 零污染），删除旧 `app-release.apk` 后执行 `flutter build apk --release --target-platform android-arm64`，88s 构建成功（libsqlite3 命中本地 hook 缓存 `.dart_tool/hooks_runner/shared/sqlite3` 无需联网下载）。
- 重签：用云机 keystore `E:\DevTools\cloud-debug.keystore`（alias `androiddebugkey`）重签，`apksigner verify --print-certs` 核证书 SHA-256 = **`bc17aba4bc1a236b8e597c0c0176fc3bc1fb7095c354045ed769aeb376ed0df8`**（与手机原装机包一致，支持 `install -r` 免卸载覆盖保 Cookie/收藏/历史）。
- 产物：`dist/BiTing-0.1.0-m6-fixA-arm64-signed.apk`（未签名备份 `dist/BiTing-0.1.0-m6-fixA-arm64.apk`）；大小 **22,936,091 B**；MD5 **`e2dded9143f57c0e4af4b3a794f66522`**。包内 `lib/arm64-v8a/libapp.so` 字节序列核验：UTF-16LE `'当前稿件'` = **True**，UTF-8/UTF-16LE `'阶段 6'` 均为 **False**。
- 装机：`adb -s 19d39f12 install -r` 覆盖成功（`lastUpdateTime` 从 `19:55:11` 更新为 `20:56:00`），未卸载，登录态「南极冰墙之主 / UID 351562667」、Cookie、本地收藏（1 条）与历史完整保留。

### 5. 真机复验结果（逐项实测，证据截图在 `.refs/m6_acceptance/fix_*.jpg`）
- **P0-1 跨稿件合集快捷起播（PASS）**：搜索 `miku` 点《【老猫说】那个娶了初音未来的日本宅男…》（08:32）卡片「立即播放首集」（修复前必报 `ERROR(7)`），实测 `state=PLAYING(3)`、`error=null`、AudioTrack `state:started` 出声，总时长显示 `08:31`（约 511s，证实配的是该稿件自身第一集 cid 而非合集第 1 集《女尻评选》的 610s）；详情弹窗点第 55 集也正常以 `PLAYING(3)` 起播。
- **P0-2 慢响应灌流防护（PASS）**：对第 1 条 1:45:28 合集 A 与第 3 条 04:30 短曲 B2 以 120ms 间隔交错连点 3 轮，随后 11 秒内多次读取 BiTing MediaSession，标题始终锁定 B2（`…勇士视角 把大家都给mikumiku掉`），`position` 按 `206 → 3245 → 6246 → 9446` 每 3s 稳定增长，未被迟到的 A 覆盖或打断。（注：复验中曾因测试脚本在桌面/软键盘遮挡下盲点固定坐标出现无效点击，改用显式 `am start` 与实时 XML bounds 点击后干净复测通过。）
- **P0-3 暂停态 seek 后单次恢复（PASS）**：播放中点暂停 → `state=PAUSED(2)` 且 position 两次不增长；暂停态点击波浪进度条 x=990（约 71%）→ 2s 后 `position=192533` 且保持 `state=PAUSED(2)`，再过 2s 仍 `PAUSED(2), position=192533` 不卡 loading，UI 中央为纯黑底白色播放三角无转圈弧、时间显示 `03:13`；**只点一次**中央播放钮 → 1.5s 后 `PLAYING(3), position=192533`，3.5s 后 `position=195542` 持续增长。
- **审查 #1 loading 中暂停再播不串旧歌（PASS）**：旧歌播放中点新歌 C《【4K珍藏】TOP10》后 100ms 点迷你播放条暂停 → 状态变 `PAUSED(2)`（metadata 已指向 C）；再点一次播放 → 5s/8s 均为 `PLAYING(3)` 且播放标题是 C 而非旧歌，position 从 `5072` 增至 `8073`（后续持续播至 02:58 以上）。
- **P1-5 首页横卡与角标（PASS）**：冷启动首页「阶段 6」角标消失（XML 与截图均无）；「最近播放」横卡宽精确 `164dp`（物理宽 615px），第 1、2 张白底圆角卡完整在屏内（第 2 张右边界 `x=1320 < 1440`），绿播放钮完整收在卡内右下，第 3 张仅露边缘。
- **P1-6 队列/播放页/历史分集名与分集封面（PASS）**：从详情选集后队列页各集标题各不相同（如《游戏史上20位最强“…》《GTAOL迟到11年的…》《最玉足的一集…》等），且每集各自封面缩略图独立显示；播放页/通知栏显示对应分集名；历史列表新写入的第 55 集标题直接显示分集名《日本宅男的新晋圣地…》（未重播的旧版拼接 title 记录保留原文）。测试后已将临时 373 首待播队列清空至仅剩当前 1 首。
- **P1-7 「我的」页账号卡（PASS）**：完整显示昵称「南极冰墙之主」+「B站账号」胶囊，副标题 `UID 351562667 · 本机加密` 完整，「退出登录」独立行右对齐无挤压。
- **详情自动定位与「当前稿件」标识（PASS）**：打开 373 集跨稿件合集弹窗自动滚到第 52–58 集而非第 1 集；播放其它 BV 时打开该详情，第 54 行精确显示绿字标题与 `当前稿件 · 08:32`。
- **稳定性与孤儿检查（PASS）**：安装修复包后 `logcat` 检查无 `FATAL EXCEPTION`、`ANR in com.biting.app` 或异常退出；测试后 PC 端 `flutter_tester.exe` 计数为 **0**、`dart.exe`/`dartaotruntime.exe` 残留进程为 **0**（仅 1 个正常 Gradle daemon），手机 `/sdcard` 测试临时 XML 已清理；手机息屏超时原值即 `600000`ms，无净修改。当前手机正在正常播放《【4K珍藏】一口气听初音未来TOP10神曲！！！》。
- **未在真机主动造错验证（如实标注）**：P1-4 起播失败原因文案透传已通过离线单测与代码审查验证，但真机复验时未主动开启飞行模式断网或构造付费/充电失败，标为**真机未造错实测**；审查 #3 的「真实来电/系统手势抢占 `PointerCancel` 不误 seek」已由离线 widget 测试模拟验证，真机未模拟系统来电打断，标为**真机未模拟来电实测**。

### 6. 未纳入方案 A 的遗留项与本轮新观察（均未改动代码）
- 审查 #7（Windows mpv 自然播完可能连跳）、审查 #8（收藏 toggle 无 try/catch）、P2 的 `audio_handler` loading 映射闪通知栏、封面偶发占位无重试：**本轮未修，未扩大范围**。
- **搜索提交后返回首页自动弹键盘（原新发现 P2，已于 fixA2 修复）**：首页点击「搜索」按钮发起搜索后，子页面返回首页时搜索框恢复焦点导致软键盘自动弹出遮挡部分结果。用户拍板顺手修掉，已在 fixA2 中修复并通过单测与真机复验（详见下方「### 7. 方案 A 追加修复」）。
- Windows 桌面端 4b（`media_kit` 播放/切音质/循环）、5（收藏/历史/设置落盘）与 6（宽屏布局实机交互）在本地 Windows 的完整功能验收**仍待补验**。
- **Git 状态**：方案 A 全部 lib/test 改动与本次 `docs/PROGRESS.md` 更新均为**未提交工作区改动**；本地 commit `9e47704`、`ae3c7d5`（tag `m6-figma-ui`）均未 push，`origin/main` 仍在 `b8ec04e`；`windows/flutter/generated_plugin_registrant.cc/.h` 与 `generated_plugins.cmake` 仍仅为原有 CRLF 差异未提交未还原。**未经用户明确确认不 commit、不 push。**

### 7. 方案 A 追加修复：搜索提交后释放焦点防返回弹键盘（fixA2，用户拍板顺手修）
- **根因（查 Flutter 3.50.4 `focus_manager.dart` 源码确认，非简单漏写 unfocus）**：
  1. 原 `_submitSearch` 第 181 行写的是 `FocusScope.of(context).unfocus()`。而 `FocusScope.of(context)` 返回的是 `FocusScopeNode`（自身继承 `FocusNode`），对它调 `unfocus()`（`focus_manager.dart:925-945`）内部取的是它的 `enclosingScope`（**外层**作用域）并清空外层的 `_focusedChildren`，**当前路由 `FocusScopeNode` 自己记录的 `_focusedChildren`（含搜索框）并未清空**。子路由 push/pop 返回时路由 scope 恢复焦点，又从 `_focusedChildren` 找回搜索框，软键盘随之弹出。
  2. 点击 `FilledButton`「搜索」按钮时，按钮自身会先抢走焦点。若只对输入框调 `unfocus()`，因输入框已 `!hasFocus` 会在 `focus_manager.dart:922` 直接早退，不会清理当前 scope 的焦点历史。
- **最小复现（先写测试、改码前跑出红）**：新增 `test/regression/search_focus_regression_test.dart`（2 个 widget 测试：点「搜索」按钮、键盘 `onSubmitted` 两条提交路径后进入设置子路由再 `pageBack` 返回，断言搜索框不重新持有焦点且能再次手动聚焦、关键词保留）。改码前运行：点「搜索」按钮路径**失败**，实测点击后当刻 `focused=false`（焦点被按钮抢走），但从子路由返回后 `searchFieldHasFocus` 变为 **`true`**（`Expected: false / Actual: <true>`），精确复现线上问题。
- **修复内容（仅改 1 个 lib 文件，不动业务/协议/播放/DB）**：
  - `lib/src/app/stage2_home_page.dart`：`_HomeDiscoverContentState` 持有 `_searchFocusNode`（传给 `TextField.focusNode` 并在 `dispose` 释放）；`_submitSearch` 中当 `_searchFocusNode.hasFocus` 为真时调用 `_searchFocusNode.unfocus()`，否则调用 `FocusManager.instance.primaryFocus?.unfocus()`（处理按钮已抢焦点的情形）。两种情况都会清空输入框/按钮所在**当前页面 scope** 的 `_focusedChildren` 并把焦点落在该 scope 自身（非 `EditableText`，不弹键盘）。
- **自检真实输出**：
  - `dart format`：已格式化全部改动与新增测试文件。
  - `flutter analyze`：`No issues found! (ran in 5.2s)`（0 issue）。
  - `flutter test`（最终代码全量复跑）：`00:12 +124: All tests passed!`（原 122 项 + 新增 2 项焦点回归测试，共 124/124 全绿）。
- **出包、重签与免卸载装机核验**：
  - 按 README 排错 14 备份 `android/gradle.properties`、临时追加 `kotlin.incremental=false` 后执行 `flutter build apk --release --target-platform android-arm64`，67.3s 构建成功，`try/finally` 已还原 `gradle.properties`（`git status --short android/gradle.properties` 为空）。
  - 云机 keystore 重签：`apksigner verify --print-certs` 证书 SHA-256 = **`bc17aba4bc1a236b8e597c0c0176fc3bc1fb7095c354045ed769aeb376ed0df8`**；新签名包 `dist/BiTing-0.1.0-m6-fixA2-arm64-signed.apk`（未签名备份 `dist/BiTing-0.1.0-m6-fixA2-arm64.apk`），大小 **22,936,091 B**，MD5 **`d65511398f44e4783fd900f798f4a00a`**（区别于旧 fixA 包 `e2dded91...`）。**以此 fixA2 包为当前最新有效包，旧 fixA 包不再代表手机现状。**
  - `adb -s 19d39f12 install -r` 覆盖成功（`lastUpdateTime` 变为 `2026-12-27 21:19:02`），未卸载，Cookie 登录态与本地数据保留。
- **真机复验结果（全部 PASS，截图 `fix_21_after_search_btn.jpg`、`fix_22_focus_fixed_final.jpg`、`fix_23_ime_search_non_empty.jpg`）**：
  - 手动点搜索框：`mInputShown=true`（键盘正常弹出），输入 `miku` 正常显示。
  - 点「搜索」按钮：搜索正常执行出列表，收起键盘 `mInputShown=false`，EditText `text='miku'`、`focused=false`。
  - 设置子路由 push 再 BACK 返回：`mInputShown=false`、`focused=false`、`text='miku'`（不再自动弹键盘）；切「我的」Tab 再切回「首页」：同样 `mInputShown=false`、`focused=false`。
  - 打开搜索结果详情 BottomSheet 再点「关闭」：`mInputShown=false`、`focused=false`。
  - 键盘 `onSubmitted`（非空关键词 `luka`）：一次回车提交搜索并收起键盘，`text='luka'`、`focused=false`；进设置子页再返回仍 `text='luka'`、`focused=false`、`mInputShown=false`（注：测试中若 `miku` 处于拼音输入法未上屏 composing 态，直接回车会先触发输入法清词/上屏，属输入法自身行为，已用 `luka` 确认非空提交链路无问题）。
  - 稳定性：logcat `FATAL EXCEPTION` / `ANR in com.biting.app` 计数 **0**；PC `flutter_tester` = **0**、`dart`/`dartaotruntime` = **0**；手机 `/sdcard/h_ui.xml` 已清理。所有改动继续保留在本地工作区**未 commit、未 push**。

## 阶段 4b / 5 / 6 Windows 本地桌面实机补验（2026-12-27 晚，本机 Windows 10/11 x64 实测）

### 1. 验收方式与约束（不干扰用户前台游戏）
- 使用 `flutter run -d windows --debug` 启动真实桌面 runner（`biting.exe`，1280×800，真实 `MediaKitAudioEngine` + `libmpv`、真实 B 站 CDN 流、真实文件 SQLite 与 `shared_preferences`），通过 Dart VM Service `evaluate` 在目标 library 上下文直接调用真实 `PlaybackService` 接口、写入真实持久化层，并驱动 UI `State` 的公开导航回调读取真实 `widget` 树。
- 全程遵守用户硬约束：不 `SetForegroundWindow`、不发全局鼠标键盘事件、播放测试期间 `volume = 0.0` 静音，只使用 `PrintWindow` 后台无感抓图（验证时前台窗口句柄始终保持用户游戏窗口 `5507732` 未被抢占）。截图与脚本均在已 gitignore 的 `.refs/win_acceptance/`。
- **未改任何 `lib/` 业务代码、未加依赖、未改 `pubspec.yaml`**。收尾时已将 UI 切回首页、`pause()` 暂停播放、音量值设回 `0.5`（暂停态不发声）。

### 2. 阶段 4b（Windows `media_kit` 播放）：实测通过
- **T1 播放核心**：真实搜索返回 20 条；`cid` 传 `null` 起播自动补当前稿件真实 `cid` 与元数据（曲名、分集名、UP 主、封面）；播放 4s 进度从 0 推进到 3164ms；`pause()` 后 1.5s 位置零漂移；暂停态 `seekTo(45s)` 后保持 `paused @ 45000ms`、单次 `play()` 即恢复推进；`next` / `previous` 与 `appendToQueue`、`playNextInQueue`、`removeQueueItem`、`moveQueueItem`、`clearQueue(keepCurrent: true)` 队列语义全部符合契约。
- **切音质原位置续播**：`auto → k64 → k132` 均保留原播放位置恢复 `playing`（实测重载起点 1040ms，2s 后推进到 2320ms）；`setLoopMode` 即时生效。
- **审查 #7「Windows mpv 自然播完是否连跳两首」——实测证伪（不存在该 bug）**：
  - 固定队列 `[BV11PHf6cEdf(~6s) → BV12t41137WT(~5s) → BV18a411c7pM(~15s)]`（`LoopMode.list`）**不 seek 纯自然播完**：状态轨迹 `idx=0` →（5.7s）`idx=1` →（11.7s）`idx=2`，每次精确只切一首、切后 position 立即连续推进，无连跳、无回 0、无卡暂停；另一次完整轨迹亦观测到 `0 → 1 → 2 → 0` 正常回绕。
  - 临末自然播完（长曲 `BV1Gq486CEsG` 确认正常播放后 seek 到结尾前 3s）：position 推进到 `158907ms` 后于 2.8s 处精准只切一次到 `idx=1`（`BV1GsUUzcEfA`）并继续正常播放。
  - 单曲循环 `LoopMode.single` 自然播完：连续观察 24s 共 4 个周期，每次约 5.4s 自然播完原地归零重播，`queueIndex` 恒为 0、`status` 恒为 `playing`、零 `loading` 闪烁。
  - 代码层原因：`MediaKitAudioEngine` 的 `_loading` 窗口屏蔽与 `playing(false)` 120ms 延迟合并去抖，配合业务层 `_sessionLoopRunning` 互斥有效拦截了 mpv 结束时的重复信号。**原审查 #7 关闭，不需要改码。**

### 3. 阶段 5（本地库、断点续播、设置持久化）：磁盘级证据通过
- `libraryServiceProvider` 实测为 `DriftLibraryService`，数据库文件落盘于 `C:\Users\Chen\Documents\biting_local.sqlite`（非测试内存库）。用 Python 标准库 `sqlite3` 只读模式独立打开磁盘 `.sqlite` 交叉验证：
  - 收藏 upsert / 取消 / 恢复去重正确，`watchFavorites()` 实时从 2→1→2 条变化；分集标题 `partTitle` 落库并在 UI `displayTitle` 优先展示。
  - 播放历史由 `PlaybackHistoryRecorder` 自动写入并节流更新进度，独立 Python 读出 `position_sec=12`、`cid` 自动补全为真实值 `43360388700`、`part_title` 为真实分集名。
  - 新建干净 `ProviderContainer`（等价冷启动重开 SQLite 文件）读回 2 条收藏与历史，用 `HistoryRecord.toTrackRef()` + `initialPosition` 起播后实测起始位置 `12000ms`（**断点偏差 0.00s**），1.5s 后推进到 `12670ms`。
- 设置持久化：`appSettingsControllerProvider.notifier` 修改默认音质 `k192` 与循环 `single` 后，`SharedPreferences.getInstance()` 读到 `biting.settings.default_quality=k192`、`biting.settings.loop_mode=single`（落盘文件 `%APPDATA%\com.biting.app\BiTing\shared_preferences.json`）；全新容器 `build` 重新加载仍为 `k192`/`single`，随后恢复默认 `auto`/`list` 并落盘确认。
- 说明：测试脚本额外 `ProviderContainer` 各自创建了独立 `AppDatabase` 实例写同一个 SQLite 文件，曾导致跨实例 drift `.watch()` 流不广播更新与短暂多连接写锁排队（UI 侧旧流值延迟刷新），**属测试侧多容器现象，生产单例 `appDatabaseProvider` 不受影响**。

### 4. 阶段 6 Windows 宽屏桌面 UI：截图逐页核验通过（1280×800，断点 900 宽屏形态）
- 截图 `u01` / `u06`：左侧 `DesktopNavSidebar`（当前页绿色胶囊高亮）+ 极光渐变 + 搜索白胶囊 + 游客模式行 + 四枚深绿圆图标 +「最近常听」右露黑胶极光横卡 +「最近播放」多张右露黑胶横卡（真实封面）+ 底部全宽 `MiniPlayerBar`。
- 截图 `u02`：搜索「洛天依」提交后渲染**双列白卡片网格**（封面全加载、标题/UP 主/时长播放量完整、深绿圆播放键），底部全宽播放条显示真实封面、自动补全的真实分集标题与 UP 主、播放中 `⏸` 图标、进度推进至 `00:44 / 02:48`。
- 截图 `u04` / `u07`：资料库「播放历史」（共 N 条 · 点击断点续播、封面、分集名、`已播至 xx:xx` 进度、清空历史）与「本地收藏」（「共 2 个稿件（按稿件去重）」白卡、珊瑚红爱心）显示正常；底部播放条心形与收藏库实时联动变红。
- 截图 `u05`：播放队列页高亮当前播放项（「共 3 首 · 正在播放第 2 首」、封面、当前分集名与绿音浪标、右侧移除/拖拽柄、「清空待播」）正常。
- 截图 `u08`：全屏播放页 `PlayerPage` 桌面双栏——左侧大圆角封面 + 右露大黑胶盘（绿芯），右侧标题/UP 主/红心、三圆入口、6 档音质胶囊（`自动最高` 选中态）、正弦波浪进度（含播放位置圆环与 `00:36 / 02:48` 时间）与五键控制（循环/上一首/大黑圆暂停/下一首/队列），比例协调无溢出。
- 截图 `u09`：个人中心宽屏——顶部游客大卡含实时三列统计（`本地收藏 2 / 播放历史 3 / 队列曲目 3`）+ 绿/紫/蓝三渐变横排卡（收藏/最近/队列）+「收藏精选」右露黑胶横卡。
- 截图 `u10`：设置页默认音质/循环胶囊、队列与缓存说明、版本与包名信息排版清晰（设置落盘已在上节验证）。
- 截图 `u11`：宽屏详情走 `showDialog` **居中弹窗**（非底部半屏 sheet），遮罩正常，自动补全真实稿件标题、UP 主、作词作曲、播放全部/追加队列胶囊、粉心「已收藏本稿件（点击取消）」、分集行「当前稿件 · 02:40」标注全部正常。

### 5. 本轮 Windows 新观察到的边界与未登录限制（诚实记录，未改代码）
- **未登录态高码率**：Windows 本轮为游客态，已实测 `auto` / `k64` / `k132` 与码率降级匹配；登录后 `192K / FLAC / Hi-Res` 高码率及扫码登录弹窗在 Windows 未测（手机端已验过扫码登录与音质逻辑）。另外播放页「无损 FLAC / Hi-Res」胶囊在游客态点击后的降级行为仅验证了协议层 `pickDashAudio` 按 bandwidth 安全降级。
- **极早期未出 duration 窗口 seek 会被 mpv 丢弃**：`load(play:false)` + `play()` 后仅 11ms（mpv 尚未回调 `duration`）立即 `seek(155s)` 时，该次 seek 被 mpv 丢弃、位置随后从 ~22ms 往后走（裸 port 复现确认是 libmpv 底层早期 seek 特性）。一旦确认 `playing` 且 `position` 正常递增后，播放态 seek 100% 精确生效（R3 实测通过）。用户正常手动点进度条时基本已出 duration，但若起播瞬间立即拖进度条可能无响应。
- **弱网/首包慢容错重试边界**：某测试曲（`BV119AreZEVA`）一次冷启动首包拉流慢，前 ~5.2s position 停在 0 后触发 `_recoverMidPlayError` 原地重试重载，随后正常起播。源码中 `_recoverMidPlayError`（`biting_playback_service.dart` 约 1018 行）写死 `allowSkipOnFail: true` 且非链接错误时跳过当前曲内层重试，理论上在 `LoopMode.single` 下单曲循环遇非链接错误重试耗尽时仍可能切到下一首（自然播完单曲循环本身实测 100% 正常）。
- **未纳入修复的既往审查项**：审查 #8（收藏 toggle 无 try/catch）、P2 `audio_handler` loading 映射通知栏可能闪烁、封面偶发占位无重试，仍保持原状未改。
- **测试自身计时脆弱点（未改代码）**：本轮自检 `flutter analyze` 为 `No issues found! (ran in 6.2s)`（0 issue）；全量 `flutter test` 首跑在游戏与 debug runner 同时高负载运行下，出现 `test/library/history_recorder_test.dart:117` 一次 `Expected: <0> Actual: <1>`。查源码确认该测试使用**真实时钟** `tickInterval: Duration(milliseconds: 90)` 并依赖 `Future.delayed(20ms + 30ms)` 在 90ms 内恢复执行；高负载调度延迟跨过 90ms 会提前触发 1 次周期 tick。单独连跑该文件 5 次（25/25）与随后全量复跑（`00:10 +124: All tests passed!`）均全绿，`flutter_tester` 测试进程跑完零残留。若需彻底消除抖动可将测试节流窗口放宽或改用 `fakeAsync`（1~2 行测试改动，不涉及业务代码，待用户拍板）。

## 阶段 7：Windows 桌面壳（窗口记忆 / 托盘 / 全局快捷键）

> 状态：**已完成并推送 `origin/main`，本机实机验收与远程 CI / Build Windows 全部通过**；里程碑 tag **`m7-desktop-shell`** 精确指向出包全绿 commit **`0f0cfa2a6934fdcda84a9f84ad98648742edd545`**（远端 CI 与绿色包三重核验记录见变更日志 2026-12-27 全绿补记条）。用户三项拍板：① 点最小化默认普通最小化（`minimizeToTray=false`，托盘最小化做成可选开关）；② 托盘右键菜单用默认 4 项（显示主窗口 / 播放-暂停 / 下一首 + 退出 BiTing）；③ 同意不做 Authenticode 代码签名并在 README 写明 SmartScreen 首次运行提示原因与处理方法。

### 1. 依赖与原生模块裁剪
- `pubspec.yaml` 精确锁定 `window_manager: 0.7.2`、`tray_manager: 0.9.2`、`hotkey_manager: 0.4.1`（三包统一走新 API 入口 `wm` / `tm` / `hk`；`hk` 为 `package:hotkey_manager/native.dart`）。`pubspec.lock` 仅新增 8 个包与 `sdks.flutter` 下限变为 `>=3.50.0`，既有依赖零漂移（`material_ui` 保持 `1.14.0`）。
- `hooks.user_defines.cnativeapi`：`skip_platforms: [android, ios, linux, macos]`（非 Windows 平台一律不编译、不打包桌面 C++ 核心，保证 Android 包零桌面库且 Linux CI 不触发 GTK3/X11 原生编译）；`include_modules` 只保留 12 个桌面必需模块（`window_manager` / `window` / `window_close` / `tray_manager` / `tray_icon` / `menu` / `image` / `shortcut_manager` / `display` / `display_manager` / `application` / `canvas_view`），自动闭包带入依赖（如 `shortcut`），砍掉屏幕录制、音视频采集等无关模块；`canvas_view` 必须包含否则链接报 `FlushPendingWin32Canvases` LNK2019。
- 托盘图标资产 `windows/runner/resources/app_icon.ico` 已登记到 `flutter.assets`；CI `.github/workflows/windows.yml`（保持 100% 纯 ASCII）在 `$required` 强校验中新增 `cnativeapi.dll` 与 `app_icon.ico`，绿色 zip 与 Artifact 名称升级为 `BiTing-0.1.0-m7-desktop-windows-x64`（防误下旧 m5 包），包内 `README.txt`（`tool/windows_package_note.txt`）已同步重写。

### 2. 实现结构（`lib/src/desktop/`）
- `desktop_models.dart`：纯 Dart 模型与纯函数（`DesktopMediaAction`、`WindowBoundsData`、`WindowStartupPlacement`、`resolveWindowStartupPlacement`），最小尺寸常量 `kDesktopMinWindowWidth=960`、`kDesktopMinWindowHeight=640`。
- `desktop_gateways.dart`：窗口/托盘/热键三个抽象接口与 6 类窗口事件；`DesktopWindowCloseDecision` 暴露 `isCancelable` / `isCancelled` / `cancel()`，严格区分「用户点 X 的可取消关闭」与「系统关机或外部直接 WM_CLOSE 的不可取消关闭」。
- `desktop_monitors.dart`：基于 Win32 `GetSystemMetrics`（纯值参数，零指针分配、零传递依赖 `package:ffi` 引用）实现主屏工作区与虚拟桌面多屏越界判断；提供 `FallbackDesktopMonitorProvider`。
- `desktop_shell_storage.dart`：`shared_preferences` 持久化窗口 bounds（JSON）、最大化标记、`closeToTray`（默认 true）、`minimizeToTray`（默认 false），JSON 损坏安全回退，内存兜底。
- `native_desktop_gateways.dart`：原生网关实现（`window_manager` / `tray_manager` / `hotkey_manager`）。热键注册 6 组（媒体键 `NativeKey179`/`176`/`177` + `Ctrl+Alt+P` / `Ctrl+Alt+Right` / `Ctrl+Alt+Left`），先挂 `addListener` 再注册，单个失败容错跳过，释放时先 `unregisterWithId` 再 `dispose`。
- `desktop_shell_service.dart`：协调器。监听 `stateStream` 动态更新托盘播放/暂停文案（做 label 去重，避免进度高频发射导致频繁写原生菜单）；`quitApplication()` 不 `exit(0)`，按「持久化（800ms 超时）→ 清订阅/热键/托盘（幂等）→ `requestClose()` → 兜底 `WM_CLOSE`」流程干净退出。
- `desktop_startup.dart`：`prepareDesktopStartup()` 在 `main()` `runApp` 前设最小尺寸并恢复合法 bounds（首帧 Show 即最终大小，无跳变），最大化标记通过 `DesktopStartupHandoff` 在首帧后应用一次；越界/损坏自动居中。
- `main.dart` / `biting_app.dart` / `settings_page.dart`：接线 `prepareDesktopStartup()` 与 `desktopShellKeepAliveProvider`；设置页末尾（「关于」之后，`Platform.isWindows` 时）新增「桌面行为（Windows）」卡片（`settings_close_to_tray_switch` / `settings_minimize_to_tray_switch` 两个 SwitchListTile + 快捷键说明），放在页尾是为不破坏既有 `library_settings_ui_test.dart` 的首屏文本断言与滚动锚点（旧测试一行未改全通过）。

### 3. 单测抓出并已修复的 3 个真实实现缺陷
1. **不可取消关闭被误拦截进托盘**：原实现若 `closeToTray=true`，外部直接 `WM_CLOSE`/关机请求也会 `cancel()+hide()`，跳过托盘清理和热键注销（幽灵托盘/孤儿热键）。已修为关闭分支第一优先级判断 `!decision.isCancelable || _isQuitting` 时直接清理并放行。
2. **「拖完窗口立刻最大化」丢失正常 bounds**：500ms 去抖未到即最大化时，正常尺寸会被跳过。已新增 `_captureNormalBoundsNow()` 在窗口几何变化时同步刷新内存正常 bounds（非最小化非最大化且尺寸合法才记），磁盘落盘仍走去抖。
3. **托盘 label 高频重复写入**：`stateStream` 随播放进度高频触发原逻辑每次都写原生菜单。已加 `_lastTrayPlayLabel` 缓存仅在文案真实变化时调用原生接口，并在托盘初始化成功后显式 `setTooltip('BiTing')`。

### 4. 测试门禁
- `test/desktop/desktop_shell_test.dart`：25 项（纯函数 6 + storage 4 + service 行为 12 + Riverpod 隔离 3，`testWidgets` + `tester.pump` 虚拟时钟驱动，结束零悬挂 Timer）。
- `test/desktop/desktop_settings_card_test.dart`：1 项 widget 测试（验证两个开关默认值 true/false 与点击持久化）。
- `flutter analyze --no-pub`：**No issues found!（0 issue）**；`flutter test`：**150/150 全部通过**（原 124 + 新增 26）。

### 5. 本机实机验收（用户前台在玩 NBA2KOL2，全程零打扰验证）
**约束遵守**：全程不 `SetForegroundWindow`（仅在必要时备用了未触发的恢复预案，实测游戏前台窗口句柄恒为 `461152` 零变化）、不发字符按键、不弹托盘右键菜单（防抢焦点）、播放测试全程 `volume=0.0` 静音、截图用 `PrintWindow` 后台抓取、恢复窗口用 `ShowWindow(hwnd, 4 /* SW_SHOWNOACTIVATE */)`。测试结束后已恢复用户默认窗口记忆 `1280×800 @ (80,50)`、开关默认值，并清理全部测试启动的进程。

| 验收项 | 实测证据 | 结论 |
| --- | --- | --- |
| Release 冷启动 ≤ 2s | 5 次从 `Start-Process` 到 `IsWindowVisible` 为真的耗时：`1006 / 1187.1 / 1015.1 / 987.6 / 963.6 ms`，**中位数 1006ms**；5/5 外部 `WM_CLOSE` 均 150~166ms 干净退出 | 通过 |
| 点 X 进托盘 | 发 `WM_SYSCOMMAND SC_CLOSE`：`visible=False, processAlive=True, isQuitting=false, trayAvailable=true`（Debug 与 Release 两版均实测一致） | 通过 |
| 最小化行为与开关 | 默认 `SC_MINIMIZE` → `isIconic=True, visible=True`（普通最小化留任务栏）；开启 `minimizeToTray` 后 `SC_MINIMIZE` → `visible=False`（隐藏进托盘）；关闭开关恢复默认并落盘 | 通过 |
| 窗口位置/尺寸/最大化持久化 | `SetWindowPos` 改到 `(180,110) 1360×860`：磁盘 `shared_preferences.json` 精确落盘 `{"x":180.0,"y":110.0,"width":1360.0,"height":860.0}`；`SC_MAXIMIZE` 后 `max=True` 且正常 bounds 不被覆盖；`SC_RESTORE` 恢复精确 | 通过 |
| 重启首帧记忆恢复 | 关闭后重新启动 Release `biting.exe`：首帧 `GetWindowRect` 直接为 `(180,110,1360x860)`，`isMax=False`，不闪跳、不抢前台焦点 | 通过 |
| 托盘菜单 4 项与动态文案 | 直接读取原生 C++ `MenuItem` 的 label：暂停态为「播放」→ `play()` 后变为「暂停」→ 再 `pause()` 变回「播放」；菜单结构为显示主窗口/播放暂停/下一首/分隔线/退出 BiTing，左/双击恢复与「退出 BiTing」均绑定真实回调 | 通过 |
| 托盘「退出 BiTing」退出闭环 | 调用与菜单完全同一入口的 `quitApplication()`：`biting.exe` 残留 **0**，外部试注册 6 个热键全部成功（`FREE`，证明全局热键已全部从系统注销无残留），`flutter run` wrapper 与派生 `dart` 进程全部随之退出 | 通过 |
| 不可取消关闭（`WM_CLOSE`）退出 | 向窗口直接 `PostMessageW(WM_CLOSE)`：进程 8s 内退出，`biting` 残留 0，6 个热键外部复测全部 `FREE`（无误入托盘、无孤儿热键） | 通过 |
| 全局热键注册与回调链路 | ① 外部独立进程用 Win32 `RegisterHotKey` 试注册全部 6 组，**6/6 均返回错误码 `1409`（已被 BiTing 独占注册）**；② 向真实热键消息窗口 `NativeApiShortcutManager` 投递 `WM_HOTKEY id=1..6`：id=1 播放→暂停、id=2 切 idx=1 并播放、id=3 切回 idx=0、id=4 暂停、id=5 切 idx=1、id=6 切回 idx=0，**6/6 精确响应**且游戏前台句柄 `461152` 未变 | 通过 |
| 设置页「桌面行为」卡片 | 后台 push 设置页滚至页尾截图核验：两开关默认一开一关、文案清晰、宽度与上方「关于」卡片一致；截后已 pop 回首页 | 通过 |
| 进程与孤儿终检 | 验收结束 `biting` / `flutter_tester` / `MSBuild` / `cl.exe` / `link.exe` / `adb` / 相关 `dart.exe` 全部为 **0** | 通过 |

- **关于物理模拟按键 `SendInput` 的补充说明**：在用户当前前台运行腾讯游戏 `NBA2KOL2`（带 ACE 反作弊保护）时，外部用 `keybd_event`/`SendInput` 模拟按键注入虽然 `SendInput` 返回成功，但系统未将其路由为发给 BiTing 的全局 `WM_HOTKEY`（前台游戏输入保护环境隔离所致），并非 BiTing 未注册（系统热键表 `1409` 冲突与消息窗口 `WM_HOTKEY` 直达 6/6 响应已交叉证明）。用户退出游戏或切回普通桌面后，可直接亲手按键盘媒体键/`Ctrl+Alt` 组合键与鼠标点托盘图标做最终手感确认。
- **Android 端不受影响验证（`cnativeapi` 移动端隔离实测）**：本机执行 `flutter build apk --debug --target-platform android-arm64 --no-pub`（临时 `kotlin.incremental=false` 并在构建后恢复），退出码 **0**（耗时 198.8s），产出 `app-debug.apk`（112,457,796 B）。解包核验：**APK 内 `.dll` 或含 `cnativeapi`/`nativeapi` 条目数 = 0**；`lib/` 下仅有既有 Android 原生库（`libflutter.so`、`libsqlite3.so`、`libdartjni.so`、`libdatastore_shared_counter.so` 及 debug 渲染层 `libVkLayer_khronos_validation.so`），**桌面原生核心零泄漏进 Android 包**。注：恢复脚本对 `android/gradle.properties` 的自动恢复曾把 UTF-8 中文注释误按 ANSI 解码写成乱码，经 `git diff` 门禁当场发现后已直接从 git HEAD 原始 blob 字节流无损写回，核验 `git hash-object android/gradle.properties`（`3617fd8a...`）与 HEAD blob **100% 一致**（文件零改动）；APK 仅作出包内容验证未安装到手机（本机 debug 证书与手机现有签名不同）。

## 阶段 8：发布收口（Android 正式签名、版本/命名统一、GitHub Release 自动发布流水线）

> 状态：**已完成并正式发布 `v0.1.0`**（2026-12-29）。用户四项拍板全部落地并经云端实测闭环：① 沿用 `bc17aba4...` 证书转为独立正式密钥库；② Android 同时发布 arm64 与 universal 两个包；③ 打 `v*` tag 自动创建 GitHub Release；④ 先推 `main` + 手动试跑核验产物，通过后再正式打 `v0.1.0` tag 发布。

### 1. 用户四项拍板与范围冻结
- **正式签名（手机数据保留）**：将云机历史装机密钥（原 `debug.keystore` 内 `androiddebugkey` 条目，证书 SHA-256 为 `BC:17:AB:A4:BC:1A:23:6B:8E:59:7C:0C:01:76:FC:3B:C1:FB:70:95:C3:54:04:5E:D7:69:AE:B3:76:ED:0D:F8`，有效期 2026-12-18 至 2056-12-10）用 `keytool -importkeystore` **原样导入新建独立正式密钥库 `biting-release.jks`**（PKCS12、新别名 `biting`、32 位随机字母数字强密码，store 与 key 同密码）。**私钥与证书字节不变、仅换密钥库容器与密码，故证书指纹仍为 `bc17aba4...`**，历史交付包装机用户可直接覆盖安装保留登录 Cookie、本地收藏与播放历史。
- **密钥传输与存放安全**：私钥库在跨机器（云机→本机）传输时使用 **AES-256-CBC 对称加密**后上传临时链接，AES Key/IV 独立传递，公网链接上仅有密文；密码与说明文件同样加密传输后落盘到本机仓库外目录 `E:\DevTools\biting-signing\`（含 `biting-release.jks` 与 `KEYSTORE_INFO.txt` 供用户离线备份），本机 `keytool` 校验密码与证书指纹 PASS。仓库内 `android/key.properties` 指向外部绝对路径 `E:/DevTools/biting-signing/biting-release.jks`，`git check-ignore` 实测确认被 `android/.gitignore` 忽略；GitHub 端通过云机已登录的 `gh secret set`（stdin 传入、自动 libsodium 加密）写入 4 个 Actions Secrets：`ANDROID_KEYSTORE_BASE64`、`ANDROID_KEYSTORE_PASSWORD`、`ANDROID_KEY_ALIAS`、`ANDROID_KEY_PASSWORD`，**全程不在聊天或终端打印密码明文，仓库零密钥文件入库**。
- **Android 发布产物**：同时产出 `BiTing-<version>-android-arm64.apk`（`--target-platform android-arm64` 单 ABI）与 `BiTing-<version>-android-universal.apk`（`flutter build apk --release` 不带 `--target-platform` 的默认多 ABI fat 包），每次构建后立即拷贝重命名并用 `tool/release_tool.py verify-apk` 断言 ABI 集合与零桌面 DLL（杜绝第二次构建覆盖 `app-release.apk` 导致两包相同）。
- **版本与包名收口**：`pubspec.yaml` 为 `version: 0.1.0+1`，`AppInfo` 保持 `0.1.0` / `'1'`（不引入 `package_info_plus` 新依赖），新增 `test/core/app_info_test.dart` 读取 `pubspec.yaml` 强制断言版本同步。所有 CI 包名改由 `python tool/release_tool.py version` 动态生成 `BiTing-<version>-...`，去除 `windows.yml` 中硬编码的 `m7-desktop` 与 `tags: ['v*']`（tag 触发统一由 `release.yml` 负责，避免重复编译）。
- **自动 GitHub Release（`.github/workflows/release.yml`）**：推送 `v*` tag 或手动 `workflow_dispatch` 触发。
  - 门禁：`quality`（`analyze lib test tool` + `flutter test`）→ 并行 `android` 与 `windows`。
  - tag 触发时先跑 `check-tag` 校验 `v<x.y.z>` 与 `pubspec.yaml` versionName 严格一致；`android` job 强制要求 Secrets 完整（`setup-keystore` 拒绝缺失 Secrets 时回退 debug），并用 `java -jar apksigner.jar verify --print-certs` 断言两个 APK 证书指纹严格等于 `bc17aba4...`；`windows` job 用 `verify-win-zip` 校验 zip 内 8 项文件（含 `README.txt`）存在且非空。CI 临时密钥文件由 `cleanup-keystore`（仅 `GITHUB_ACTIONS=true` 生效，防本机误删）清理。
  - 只有 `refs/tags/v` 触发时才运行 `publish` job（`permissions: contents: write`）：下载全部中转产物合并到 `dist/`，用 `tool/release_tool.py make-sums` 统一生成 GNU 标准 `SHA256SUMS.txt` 并渲染 `tool/release_notes.md`（自动填入各附件真实大小、MD5、SHA-256 及证书指纹），再用 runner 自带 `gh release create`（重跑幂等 `--clobber`）发布 GitHub Release 并上传 4 个正式附件。
- **日常 `CI`（`build.yml`）兼容**：当 Secrets 存在时日常 main CI 的 arm64 release 包也用正式证书签名并校验指纹（CI 下载包也能覆盖装机），未配 Secrets 的 fork 仓库回退 debug 编译验证；包内 ABI 隔离检查同步启用。
- **Windows 代码签名**：按既定拍板不做 Authenticode 付费代码签名；包内说明 `tool/windows_package_note.txt` 与 Release 正文均写明 SmartScreen「更多信息→仍要运行」处理方法，并将哈希核对指引更新为 Release 页 `SHA256SUMS.txt` / 哈希表。

### 2. 本地自检、云端试跑与 `v0.1.0` 正式发版实测台账（全部真实执行）

#### 2.1 本地自检与提交链（本机 Windows，`E:\Demo\BiListen`）
- `dart format`、`flutter analyze lib test tool` → **0 issue**；`flutter test` → **151/151 全部通过**（含新增 `test/core/app_info_test.dart` 版本一致性测试）。
- 三个 workflow（`build.yml` / `windows.yml` / `release.yml`）全部 `run` 块扫描 **100% 纯 ASCII**（规避 Windows PowerShell 5.1 编码坑）。
- 提交链（本机 commit 后经云机 git bundle 中继推送至远端 `origin/main`，SHA 完全一致；全程严格精准 `git add -- <files>`，3 个仅 CRLF 差异的 `generated_plugin_registrant.*` / `generated_plugins.cmake` 未提交，`android/key.properties` 与 `dist/` 由 `.gitignore` 忽略，密码泄漏扫描 0 命中）：
  - 阶段 8 主体提交：`cacef1895d7628abe39bf866ca75f2dfc962fdce`（短 `cacef18`，11 个文件）。
  - 首轮云端验签正则兼容修复提交：`709d67218fdbd530aae13ba37b84615caecece23`（短 `709d672`，修复 `tool/release_tool.py` 的 `verify-apk-signing` 正则 + `README.md` 排错 16 ⑤⑥）。**该提交即 `v0.1.0` 正式版出包提交**。
  - 本机最终全量回归（纯文档收口前复跑）：`flutter analyze lib test tool` 0 issue、`flutter test` 151/151 全绿（见本节交付回复真实输出）。

#### 2.2 首轮云端实测抓出的真实问题与最小修复（根因→修复→验证）
- **问题**：commit `cacef18` 首次推送后，日常 `CI` run `52521450191` 的 Android job 在 `verify-apk-signing` 报 `未能解析出 Signer #1 证书 SHA-256` 退出码 1；首轮试跑 run `52521452084` 也在同一步骤失败（其之前的 arm64 / universal 编译与 ABI 校验均已 success）。
- **根因（拉取失败 job 纯文本日志查明）**：GitHub runner 预装 `build-tools` 为 **37.0.0**（本机为 **36.0.0**），新版 `apksigner` 输出前缀从 `Signer #1 certificate SHA-256 digest:` 改为 **`V2 Signer: certificate SHA-256 digest:`**（`#1` 后为空格、`V2 Signer` 后带冒号）。APK 本身**签名完全正确**（日志中 SHA-256 就是 `bc17aba4bc1a...0df8`），仅解析正则过严导致误判。
- **最小修复**：正则改为共用常量 `CERT_DIGEST_RE = r'(?:Signer #1\s+|V\d+\s+Signer:\s+)certificate SHA-256 digest:\s*([0-9a-fA-F]+)'`，对全部匹配项去重后断言集合均为 `bc17aba4...`；本机对旧/新 4 组样例自测 PASS、对本地 `build-tools 36.0.0` 实签 APK 运行 `verify-apk-signing` PASS 后推送 `main`。

#### 2.3 GitHub Actions 全绿记录
| 工作流与触发方式 | Run ID | Commit | 结果 | URL |
|---|---|---|---|---|
| 日常 `CI`（push main） | **`52523614332`** | `709d672` | **`success`**（`quality` 与 Android 正式签名包 `verify-apk` + `verify-apk-signing` 全绿） | https://github.com/ChenL-eon/BiListen/actions/runs/52523614332 |
| 日常 `Build Windows`（push main） | **`52523614255`** | `709d672` | **`success`**（动态包名 `BiTing-0.1.0-windows-x64.zip` 与 `verify-win-zip` 通过） | https://github.com/ChenL-eon/BiListen/actions/runs/52523614255 |
| `Release` 手动试跑 `workflow_dispatch`（不建 Release） | **`52523618820`** | `709d672` | **`success`**（Gate、Android 双包、Windows 全 success，`publish` job 按设计 **`skipped`**，远端 Releases 保持 0） | https://github.com/ChenL-eon/BiListen/actions/runs/52523618820 |
| **`Release` 正式 tag 推送 `v0.1.0`** | **`52525717612`** | `709d672` | **`success`**（`Release Gate`、`Android Signed Release`、`Windows x64 Release Package`、`Create GitHub Release and Upload Verified Assets` 4/4 全 `success`） | https://github.com/ChenL-eon/BiListen/actions/runs/52525717612 |

#### 2.4 手动试跑产物独立下载核验（云机实际下载 Artifact 后复核）
- 试跑 Artifact `release-pkg-android`、`release-pkg-windows` 实际下载解包后共 3 个文件：
  - `BiTing-0.1.0-android-arm64.apk`：22,914,673 B，引擎 ABI（含 `libflutter.so` 的目录）= `['arm64-v8a']`；
  - `BiTing-0.1.0-android-universal.apk`：63,670,696 B，引擎 ABI = `['arm64-v8a', 'armeabi-v7a', 'x86_64']`（注：`--target-platform android-arm64` 单包 `lib/` 目录下也会出现 `armeabi-v7a`/`x86_64` 目录，但里面仅有第三方 AAR 的几十 KB 辅助 `.so`，没有引擎与 AOT 代码，`verify-apk` 按「引擎 ABI」判定，口径准确）；
  - `BiTing-0.1.0-windows-x64.zip`：含 `biting.exe`（CMake `BINARY_NAME` 为 `biting`）、`flutter_windows.dll`、`libmpv-2.dll`、`data/app.so`、`README.txt`、`app_icon.ico` 等完整文件。
- 用纯 Python 解析两个 APK 的 `APK Sig Block 42` v2/v3 签名块提取证书 DER，再用 `openssl x509 -fingerprint -sha256` 独立计算，**两个包证书 SHA-256 均为 `bc17aba4bc1a236b8e597c0c0176fc3bc1fb7095c354045ed769aeb376ed0df8`**。

#### 2.5 正式 Release `v0.1.0` 与线上附件实际下载复核
- **Tag**：annotated tag `v0.1.0`，tag 对象 SHA `bad330683940817c11900a302e7f1910b4027b56`，指向出包提交 `709d67218fdbd530aae13ba37b84615caecece23`（远端 `refs/tags/v0.1.0^{}` 已核对一致）。
- **Release**：ID `502405533`，标题 `BiTing v0.1.0`，`draft=false`、`prerelease=false`，`target_commitish=709d67218fdbd530aae13ba37b84615caecece23`。
- **正式 Release 地址**：**<https://github.com/ChenL-eon/BiListen/releases/tag/v0.1.0>**
- **线上附件独立复核**：通过 `browser_download_url` 实际下载全部 4 个附件到独立目录，逐个计算真实字节数、MD5、SHA-256，与 `SHA256SUMS.txt`、Release 正文哈希表格三方交叉比对**100% 一致**，正文无任何 `{{` 占位符残留：

| 正式附件名 | 字节数 | 大小 | MD5 | SHA-256 |
|---|---:|---:|---|---|
| `BiTing-0.1.0-android-arm64.apk` | 22,914,673 | 21.85 MB | `f5c542977ce0b0d7bc6fe719a2c0d885` | `eb6e18caa7305606ddaff68c060fdf09d784e13110c07228a3429e1b9b327baf` |
| `BiTing-0.1.0-android-universal.apk` | 63,670,696 | 60.72 MB | `2f6c545d9ce8a6117f15e7ea2f39f919` | `3446ac25fb0f4ec9c540ec62350e78f81b7104d67d1e5f3691bfb9776ff80c36` |
| `BiTing-0.1.0-windows-x64.zip` | 21,851,465 | 20.84 MB | `4a58ea89ff422e3ad71f293965e9fa82` | `631214c295f68eee5cccad8d463318da1ffeb18ff3687f9f3bc806172574bede` |
| `SHA256SUMS.txt` | 上述 3 项 GNU 格式 SHA-256 清单 | — | — | 与实际下载文件逐项一致 |

- **线上 APK 独立验签与 ABI 复验**：对 Release 实际下载的两个 APK 再次从 APK Signing Block 解析证书 DER 并用 openssl 计算 SHA-256，**两者均为 `bc17aba4...`**；arm64 包引擎 ABI 仅 `arm64-v8a`，universal 包引擎 ABI 为 `arm64-v8a` / `armeabi-v7a` / `x86_64`；Windows zip 关键可执行文件与 DLL 完整。
- **未执行项如实说明（验收诚信铁律）**：正式发布包尚未在用户实体手机上执行「覆盖安装并核对登录态/收藏/历史保留」的真机操作（本轮用户未要求连接真机），已提供 Release 正式 arm64 包与本机预先打好的同证书 arm64 包供覆盖装机验收；密钥库 `E:\DevTools\biting-signing\biting-release.jks` 与密码文件 `KEYSTORE_INFO.txt` 待用户自行打开并做离线备份。

## 阶段 9A：B 站云端收藏夹与云端播放历史只读展示（二期第 1 项）

> 2026-12-29 用户从二期列表中拍板开发 4 项（9A 云端只读 → 9B Windows SMTC → 9C 歌词与桌面歌词 → 9D 密码/短信登录），指令「全按你的推荐来」授权同步修改 `AGENTS.md` 与 `docs/PRD.md` 范围条款；约定每阶段只做本地 commit、未经确认不 push 不打 tag。本节为 **9A** 交付记录。

### 9A.1 实现范围与边界
- **入口与视觉**：资料库 `LibraryPage` 顶部胶囊 Tab 由 2 个扩为 **3 个**：「本地收藏」「播放历史」（文字、`initialTab: 0/1` 与原测试 Key 完全不变）+ 第 3 个 `Key('library_cloud_tab')`「云端」（`maxWidth` 360→480，沿用阶段 6 极光翡翠绿设计 tokens）。懒加载：未点开「云端」Tab 不发任何云端请求。
- **未登录态**：显示极光翡翠绿登录引导卡（「登录后查看 B 站云端」），按钮 `Key('cloud_login_button')` 跳转 `QrLoginPage`；扫码成功后 `AuthController.refreshAfterLogin()` 触发 `authStateProvider` 更新，`cloudFoldersProvider`/`cloudHistoryProvider` 因 `ref.watch(authStateProvider)` 自动拉取。
- **云端收藏夹**：子胶囊切换「云端收藏夹」（`Key('cloud_subtab_folders')`）/「云端历史」（`Key('cloud_subtab_history')`）与刷新按钮（`Key('cloud_refresh_button')`），支持下拉刷新与错误重试（`Key('cloud_retry_button')`）。列表项 `ValueKey('cloud_folder_${folder.id}')` 点击进入二级页 `CloudFolderDetailPage`（分页加载、下拉刷新、「播放列表」按钮 `Key('cloud_folder_play_all_button')` 仅将 `canPlayAudio` 条目入队）。条目 `ValueKey('cloud_media_${item.id}')`：`type == 2 && bvid.isNotEmpty` 可起播，`TrackRef.cid` 传 `null` 由播放前详情补全；`type != 2`（如音频合集 `type=3`）原样展示并标注「非视频收藏（类型 X）」，点击仅弹 SnackBar 提示不调起播（SnackBar 改为 `hideCurrentSnackBar()` 后再弹，连点立即反馈）。
- **云端播放历史**：子页使用 `history/cursor` 游标分页（`max=0, viewAt=0, business=''` 起步），`cursor.max == 0` 判定无下一页，`loadMore()` 防并发重入、按 `bvid|cid|viewAt` 去重合并、加载失败恢复状态并由 UI catch 弹提示不闪整屏错误。点击条目传 `history.cid` 起播；`progress > 0` 且（`duration <= 0` 或 `progress < duration - 3`）时传 `initialPosition` 断点续播，否则从头播。
- **协议层与铁律合规**：
  - `CloudLibraryRepository` 只发 3 个只读 GET（`/x/v3/fav/folder/created/list-all`、`/x/v3/fav/resource/list`、`/x/web-interface/history/cursor`），路径不含 `/wbi/` 不发 `w_rid`，不碰任何写接口、不需要 csrf；Cookie 由 `BiliClient` 的 `CookieJar` 统一携带。
  - **铁律 12**：协议层对 `list`/`medias` 完整解析返回，**不按 `type` 或 10 分钟时长做任何过滤**（`API.md` 5.2 已同步修正），非视频提示只在 UI 层。
  - **本地/云端严格隔离**：云端页面与仓储绝不调用 `LibraryService` 写入、绝不写本地 SQLite、绝不调 B 站写接口。只有用户主动点起播某条内容时，既有的全局 `history_recorder` 会照常把「这次本机真实播放行为」记入本地历史（产品预期行为），UI 文案如实写「不修改 B 站数据，不批量写入本地收藏/历史」。
  - **零新增依赖**：`pubspec.yaml` / `pubspec.lock` 未改动。

### 9A.2 自检与验证结果（真实执行输出）
- **离线测试与静态检查**：
  - `dart format`：涉及文件已全部格式化。
  - `flutter analyze lib test tool` → `No issues found!`（0 issue）。
  - `flutter test` → **`00:08 +162: All tests passed!`**（原 151 条 + 9A 新增 11 条全绿；含真实线上完整 JSON fixture `cloud_fav_resource_online.json` 类型断言、3 个新 fixture 协议解析、鉴权 Cookie 透传、-101/-412 映射、非视频条目不丢弃、游标去重分页、未登录不自动发请求与 widget 交互跳转）。
- **真实 B 站线上匿名只读冒烟（2026-12-29 本机 `BiliClient` 实跑，非模拟）**：
  - 游客 buvid 暖机通过；搜索 `洛天依` → `view` 取样本 UP 主 `mid=36081646`。
  - 匿名 `list-all` 返回 **`code=0` 共 18 个收藏夹**，首个 `id=90917946`、`fid=909179`（线上证实 `id` 与 `fid` 不同）、`title=默认收藏夹`、`mediaCount=26`。
  - 匿名 `resource/list`（`media_id=90917946`）返回 **`code=0` 共 5 条、`hasMore=true`**：线上真实字段类型实测 `duration=229`（**int 秒**）、`type=2`（**int**）、`bvid` 直接返回、`upper.name=洛天依`、`cover` 为 `http://...`（客户端已规范化为 `https://`）。原样截取前 4 条存入 `test/fixtures/cloud_fav_resource_online.json`（公开稿件数据，无用户隐私）。
  - 匿名 `history/cursor` 返回 **`code=-101`（「账号未登录」）**，符合预期。
  - 临时冒烟脚本已删除，仓库无残留。
- **Windows 实机构建与实窗验证**：
  - `flutter build windows --release` **构建成功**（产物 `build/windows/x64/runner/Release/biting.exe`）。
  - 本机真实 `biting.exe` 实窗鼠标点击抓图（`PrintWindow` 实测图片保存在 `.refs/win_acceptance/s9a_09_library_three_tabs.jpg` 与 `s9a_11_cloud_guest_card.jpg`）：确认资料库标题、「本地收藏 / 播放历史 / 云端」三胶囊 Tab、原 2 条本地收藏完好显示、「云端」选中态白胶囊与游客登录引导卡（云图标 + 「登录后查看 B 站云端」+「扫码登录 B 站」按钮）视觉渲染正常；验证后测试窗口已最小化留在任务栏、前台焦点归还原窗口。
- **未执行项（按验收诚信铁律如实标注，严禁视为已通过）**：
  - 真实账号登录 Cookie 下的**私密收藏夹可见性、登录后云端收藏夹详情线上翻页、云端播放历史真实数据展示与 `cursor` 翻页、点击历史条目 `initialPosition` 线上断点续播**尚未执行，**待用户扫码登录后亲手实机验收**。
  - Android 端 APK 本轮未重新出包装机（9A 代码跨端共用无平台分支，待后续 9A~9D 完成后统一或按用户节奏出包）。
  - 按约定**仅本地 commit，未 push、未打 tag**。

## 阶段 9B：Windows 系统媒体面板（SMTC）（二期第 2 项）

### 9B.1 实现范围与架构（零新增 pub 依赖，原生 DLL + dart:ffi）
- **自研 C++/WinRT DLL `biting_smtc.dll`**（`windows/biting_smtc/`）：CMake 独立 `SHARED` target，链接 `WindowsApp.lib` 与 `ole32`，通过 `ISystemMediaTransportControlsInterop::GetForWindow(hwnd)` 绑定 BiTing 主窗口 HWND；所有 WinRT 对象只在专用 STA 工作线程创建与操作（标准消息泵），下行 FFI 拷贝参数入队立即返回，上行 WinRT 事件只写整数 code 入队由 Dart `Timer.periodic`（200ms）轮询拉取，绝不在非 Dart 线程跑 FFI 回调；`biting_smtc_stop()` 幂等 join 工作线程、注销订阅并释放 SMTC COM 对象。
- **纯 `dart:ffi` 桥接**（`native_smtc_bridge.dart`）：仅用内置 `dart:ffi` + 系统 `msvcrt.dll` 的 `malloc/free` 分配释放 UTF-8 缓冲（`finally` 成对释放），不引入未授权的 `package:ffi`。`SmtcBridge` 抽象 + `const NoopSmtcBridge` 保证 Android、测试与 DLL 加载失败环境安全降级。
- **封面本地上传（`SmtcCoverCache`）**：针对 SMTC 系统后台直接拉 B 站封面 URL 无 Referer 可能被 403 的坑，用独立 Dio（带封面 `Referer`/`User-Agent`，URL `normalizeImageUrl` 补 https）预下载到系统临时目录 `BiTingSMTC/smtc_cover_<md5>.jpg`（先写 `.part` 再原子 rename，滚动清理 7 天前旧文件），原生优先用 `StorageFile::GetFileFromPathAsync` + `CreateFromFile` 设置封面流，失败回退 `CreateFromUri`。异步下载完成只补发一次纯 `setMetadata(coverPath: ...)`，并校验请求序号与 `bvid:cid` 曲目身份，切歌后旧封面绝不串图。
- **时间线解耦与真实分集时长**（实机抓出的真问题修复）：
  - 原生 `SetMetadata` 不再写 `TimelineProperties`，杜绝封面/标题补全时把进度清零；
  - Dart `_durationMsOf` 只采用播放器真实解析的 `s.duration`（不再用多 P 稿件整稿 `durationSec` 兜底），刷新条件由「仅从 0 变有值」改为 `durationMs != _lastSentDurationMs`，保证首帧估值（整稿时长）变为真实分集时长时立即修正系统面板总时长。
- **热键互斥与开关**：设置页桌面行为卡片新增 `Key('settings_smtc_switch')` 开关，持久化 `biting.desktop.smtc_enabled`（默认开启）。只有收到原生 `initResult` 且 `value == 0` 才回调 `onSmtcActiveChanged(true)` 通知桌面壳注销物理媒体键热键（`NativeKey179/176/177`，`includePhysicalMediaKeys: false`），保留 `Ctrl+Alt+P / → / ←` 备用键；init 失败、1800ms 超时或手动关开关立即恢复物理媒体键热键。`SmtcController` 严格配对通知 `_notifiedActive`（未成功激活过绝不补发多余的 `false`）。
- **构建与 CI**：`windows/CMakeLists.txt` 引入 `add_subdirectory(biting_smtc)` 并随 Release 输出；`release_tool.py`（含包内说明 `windows_package_note.txt`）与 `.github/workflows/windows.yml`、`release.yml` 均强制校验 `biting_smtc.dll` 存在非空；README 清理了旧「不做 SMTC」表述并补充使用与互斥说明；详细 FFI 契约见 `docs/API.md` 第 9 节。

### 9B.2 质量门禁与 Windows 系统级实机验收结果（真实执行）
- `dart format lib/src/desktop test/desktop` 已跑；`flutter analyze lib test tool` → **`No issues found!`**；`flutter test` → **`+176: All tests passed!`**（9B 新增 14 项单测/widget 测试，含分集时长修正、封面补发不扰时间线/切歌作废、热键互斥、开关持久化、退出零重注册）。
- `flutter build windows --release` 构建成功，产物 `biting_smtc.dll`（74,752 B）位于 Release 根目录；最新构建临时打包 zip 经 `tool/release_tool.py verify-win-zip` 校验通过（含 `biting_smtc.dll` 共 9 项关键文件核验）。
- **本机 Win11 系统级 WinRT 外部探针实测（独立 C++/WinRT `smtc_probe.exe` 在 `.refs` gitignore 目录，直接查询系统真实会话与模拟系统面板指令）**：
  - 元数据与封面流：`TITLE`/`ARTIST` 与当前播放分集一致，封面流真实可读（`THUMB=BYTES(412098, JPEG, FF D8 FF E0 ...)` 与 `BYTES(359794, JPEG, ...)`），切歌后封面同步切换；
  - 时长与进度：第 1 首 `EndMs=248546`、第 2 首 `EndMs=159957`（真实分集时长，非整稿 11732000）；
  - SMTC 面板反向控制：`pause` 后播放器真停（间隔 2s 两次 `PosMs` 不变）→ `seek 20000` 精确落点 `PosMs=20000` → `play` 恢复推进 → `next` / `previous` 在多首队列中真实切到另一首再切回（标题与封面同步更新）；
  - 物理媒体键互斥：SMTC 确认接管后发硬件 `VK_MEDIA_PLAY_PAUSE` 两次，依次单次切换 `Playing(4) → Paused(5) → Playing(4)`，无双触发跳变；
  - 设置页 SMTC 开关实窗点击（`CopyFromScreen` 真实屏幕像素 + 客户区物理鼠标点击）：关闭开关后系统会话 `TOTAL_SESSIONS=0`，物理媒体键回退由 App 热键成功单次接管；重开开关后会话恢复（`TOTAL_SESSIONS=1`）且封面/元数据/当前暂停态完整同步；
  - 托盘与退出：真实鼠标点击标题栏 X 后窗口隐藏（`IsWindowVisible=False`）、进程保留、托盘内音乐与 SMTC 持续播放；外部 `WM_CLOSE` 不可取消关闭路径退出后 `biting.exe` 剩余进程数 = **0**、`TOTAL_SESSIONS` = **0**，无 `smtc`/`biting` 孤儿进程残留。
- **未执行项（按验收诚信铁律如实标注，不夸大）**：
  - 本机任务栏为 Win11 定制 XAML 任务栏（`TrayNotifyWnd` 下无经典 `ToolbarWindow32`，模拟点 `^` 展开面板未打开），未自动物理点击托盘右键菜单「退出 BiTing」；`quitApplication()` 内部调用的 `_cleanupResourcesBeforeExit()` 与原生关闭清理路径已验证进程与 SMTC 会话清零，**留待用户亲手右键托盘点一次「退出 BiTing」确认手感与干净退出**。
  - 干净全新解压 zip 的人工双击安装体验与远端 GitHub Actions（`windows.yml`/`release.yml`）云端编译因遵守「未经确认不 push」尚未触发执行。
  - 按约定**仅本地 commit，未 push、未打 tag**。

## 阶段 9C：歌词展示（LRC）与 Windows 桌面悬浮歌词（二期第 3 项）

### 9C.1 实现范围与架构（零新增 pub 依赖）
- **双端歌词视图（Android + Windows）**：
  - 全屏播放页顶栏新增「黑胶 / 歌词」分段胶囊（默认仍为黑胶视图）；`lyric_panel.dart` 展示来源标签（B 站 CC / 网易云曲名·歌手）、手动匹配标记与工具栏（桌面歌词开关显示器图标、锁定态锁图标、重搜按钮）。
  - `lrc_parser.dart` 解析行级 `[mm:ss.xx]` 时间标签（不做逐字）；支持当前行居中高亮自动跟播、点击歌词行 seek 到对应时间；拖拽列表**或桌面鼠标滚轮**偏离时暂停自动跟随并显示「回到当前行」按钮，点击恢复跟播。
  - **手动重搜弹窗**：打开预填 `LyricsRepository.cleanKeywordFromTitle(track.title, partTitle: track.partTitle)`（免打字直接点搜索）；展示当前分集真实时长；候选列表单选后写入本地记忆（`biting.lyrics.manual_matches`，仅存 `{songId, name, artist}` 于 `shared_preferences`，上限 200 条），支持「恢复自动匹配」清记忆并强制刷新。
- **歌词数据层 `lib/src/data/lyrics/`（协议与策略细则已写入 `docs/API.md` 第 10 节）**：
  - **B 站 CC / AI 字幕优先（仅登录态）**：经协议层 `BiliClient`（WBI 自动签名）请求 `GET https://api.bilibili.com/x/player/wbi/v2?bvid=...&cid=...`，读取 `data.subtitle.subtitles[]`（2026-12-29 实测游客态恒空，故仅在 `authState` 已登录时请求）；按「人工中文 > 其它人工 > AI 中文 > 其它 AI」排序最多试前 2 轨；`subtitle_url` 补 `https:` 并限 `hdslb.com` / `bilibili.com` 白名单子域、用不带 B 站 Cookie 的独立 dio 拉 BCC JSON `body[]`，有效行 ≥ 3 行才采用；`auth_key` 只存内存会话缓存不落盘。
  - **网易云公开 LRC 兜底**：独立 dio（剥 Cookie 头、桌面 Chrome UA、`Referer: https://music.163.com/`）调 `POST /api/cloudsearch/pc` 与 `GET /api/song/lyric?id=...` 只取 `lrc.lyric`；全局串行节流 ≥ 450ms、connect/receive 超时各 6s；`songCount=0` 时 `result.songs` 缺省属**真实真空结果**绝不重试；网络/业务异常在仓库层最多重试 1 次（退避 350ms 在节流链外执行，重试请求带 `Connection: close` 避半开 keep-alive 连接）。
  - **时长容差与关键词策略**：用引擎真实当前分集 `duration`（不用多 P 整稿 `durationSec` 兜底）与候选 `duration` 比，容差 30000ms；容差内最多试前 3 个候选；超容差返回 `ranked.take(8)` 候选态不盲目错配；多关键词降级（清洗标题 → 短关键词）；`LyricBundle` 成功结果写内存 `_sessionCache`（`bvid:cid`），空结果/候选态不写缓存。
- **Windows 桌面悬浮歌词（自研 Win32 原生 DLL，零自建线程/消息循环）**：
  - `windows/biting_lyrics/biting_lyrics.cpp`（CMake target `biting_lyrics`，链接 GDI+）+ 纯 `dart:ffi` 桥（`native_desktop_lyrics_bridge.dart`，仅用内置 `dart:ffi` + `msvcrt.dll` 分配释放 UTF-8 缓冲）+ `DesktopLyricsController` 状态同步（`DesktopLyricsBridge` 抽象 + Noop 保证 Android 与 `FLUTTER_TEST=true` 下绝不加载原生 DLL）。
  - 窗口为 `WS_POPUP` + `WS_EX_LAYERED | WS_EX_TOPMOST | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE` 置顶圆角半透明胶囊，绘制当前行与下一行，全部 Win32 操作在 Flutter 主平台线程执行，上行事件（1 关闭 / 2 锁定 / 3 拖动或滚轮缩放结束）由 Dart `Timer.periodic` 轮询拉取，绝不在非 Dart 线程跑 FFI 回调。
  - 未锁定支持拖动位置、滚轮缩放字号 80%~160%、原生右上角「锁定」「关闭」按钮；锁定置 `WS_EX_TRANSPARENT` 真实鼠标穿透，三条解锁路径互不依赖（设置页锁开关、托盘右键「解锁桌面歌词（鼠标穿透中）」、歌词面板锁图标）。
  - 持久化键（`shared_preferences`）：`biting.desktop.lyrics_enabled`、`lyrics_locked`、`lyrics_window_x`、`lyrics_window_y`、`lyrics_font_scale`。
- **桌面壳、托盘、设置页与打包**：
  - 托盘右键在「下一首」与「退出 BiTing」之间插入「开启/关闭桌面歌词」与「锁定桌面歌词/解锁桌面歌词（鼠标穿透中）」动态文案菜单项（未开启时点锁定项先开启再切换锁定，保证必有可见反馈）；原生窗「关闭」按钮回传 code 1 后同步回写 `lyrics_enabled=false` 并实时刷新主窗歌词页与设置页开关状态。
  - 设置页「桌面行为（Windows）」卡片新增「桌面悬浮歌词」与「锁定桌面歌词（鼠标穿透）」两个开关（默认开/关分别为 false / false，均持久化并在重启后恢复位置与字号）。
  - 生命周期：`DesktopShellService` 把 `LyricsController` 注入桌面壳，启动恢复桌面歌词开关/锁定/位置；`dispose` 与 `_cleanupResourcesBeforeExit()` 幂等释放歌词控制器与原生桥，`biting_lyrics_destroy` 先置空全局句柄再 `DestroyWindow` 销毁歌词窗与隐藏代理 owner。
  - 构建与 CI：`windows/CMakeLists.txt` 引入 `biting_lyrics`；`release.yml`（必需文件列表与打包）、`windows.yml`、`tool/release_tool.py verify_win_zip_entries` 均已加入 `biting_lyrics.dll` 非空强校验；包内说明 `tool/windows_package_note.txt`（CI 拷为 zip 内 `README.txt`）已含完整 9B/9C 使用说明。9C 离线 fixture：`netease_cloudsearch_online.json`、`netease_lyric_online.json`。

### 9C.2 Windows Release 实机验收抓出并修复的 7 个真实缺陷（全部先红后绿 + 重编实机闭环）
> 本阶段严格遵守「实机发现 → 根因定位与最小复现 → 先写失败测试复现红 → 最小修复转绿 → 重编 Release 实机客观证据复验」流程，全部在真实 Windows 桌面环境跑通：

1. **整稿时长 11732s 污染 TAKE 版歌词匹配与弹窗时长误显**：
   - 根因：多 P/合集稿件 `TrackRef.durationSec` 是整稿总时长（实测 11732s = `195:32`），起播分集真实时长约 248546ms（`4:08`）；歌词匹配与重搜弹窗在引擎真实时长未接入或兜底时误用整稿 `durationSec` 比对候选，导致 `夜に駆ける` TAKE 版版本匹配受干扰、弹窗顶部误显 `195:32`。
   - 修复：歌词链路统一以播放器真实 `s.duration` 为当前曲目时长（未就绪时不用整稿时长硬卡容差），弹窗时长同步显示真实分集时长。实机 `夜に駆ける` 自动命中 `夜に駆ける - From THE FIRST TAKE · YOASOBI`、重搜弹窗显示 `4:08`。
2. **手动重搜单次网络异常被吞成「暂无搜索结果」+ 弹窗需手打关键词**：
   - 根因：手动重搜原先以 `throwOnError: false` 单次请求、异常被吞成空列表，UI 只能显示「暂无搜索结果」，无法区分网络故障与真实无结果；弹窗关键词也未做标题清洗预填。
   - 修复：弹窗预填清洗后关键词 `夜に駆ける - From THE FIRST TAKE - YOASOBI`；`searchManually` 以 `throwOnError: true` 委托仓库层（重试收敛在仓库层，controller 单次调用不嵌套重试），异常时映射 `searchError` 显示网络异常文案，真实空结果才显示无结果。实机截图 `36`/`37` 确认预填词与候选列表正常。
3. **桌面悬浮歌词因 owner 绑主窗，在主窗最小化/点 X 进托盘时被系统连带隐藏**：
   - 根因：Win32 对 `WS_POPUP` owned 窗口有系统级联动——owner（主窗）最小化或 `SW_HIDE` 时，系统自动隐藏所有 owned 窗口（清 `WS_VISIBLE`）。若改为完全无 owner 的置顶 `WS_POPUP`，它会成为 Z 序最前的无 owner 可见窗，被 `.NET Process.MainWindowHandle` 误识别成进程主窗（后续 `window_manager`/`Get-RunnerMainHwnd` 抓错窗口）。
   - 修复（**隐藏代理 Owner**）：`biting_lyrics.cpp` 用 DLL 自建的 0×0、`WS_POPUP`、类名 `Static`、扩展样式 `WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE`、从不 `ShowWindow` 的隐藏辅助窗口 `proxyOwner` 作为歌词窗 owner；同时 `WndProc` 拦截 `WM_SYSCOMMAND` 的 `SC_MINIMIZE`/`SC_MAXIMIZE` 返回 0 防悬浮窗被系统最小化成屏幕角落遗留小条；`biting_lyrics_destroy` 先清空全局句柄再分别 `DestroyWindow(g_state.hwnd)` 与 `DestroyWindow(g_state.proxyOwner)`。实机用**真实物理鼠标点 X** 验证：`mainVis=False`（主窗进托盘）时 `lyricVis=True`（悬浮歌词在桌面显示），间隔 5s 截取的悬浮窗区域图 MD5 不同（歌词持续跟播刷新）；随后走不可取消退出后原歌词 HWND `2950930` 与 Proxy Owner HWND `2557688` 的 `IsWindow` 均为 `False`、`Get-Process biting` 数量为 `0`，零残留。
4. **滚轮缩放与启动恢复时窗口右缘超出屏幕工作区**：
   - 根因：悬浮窗基尺寸 `920×116`，110% 缩放后宽 `1012px`，贴屏幕右缘或从持久化恢复旧坐标时未按新尺寸夹取，右/下边缘伸出屏幕外。
   - 修复：实现 `ClampFullyIntoWorkArea`（基于窗口所在显示器 `MonitorFromWindow` + `GetMonitorInfo` 的 `rcWork`），在 `biting_lyrics_show` 启动恢复位置与每次滚轮缩放（以窗口中心为锚点计算新左上角）后统一执行工作区完整夹取。实机验证缩放与重启恢复后窗口完整落在工作区内。
5. **桌面歌词面板用鼠标滚轮滚动不触发暂停自动跟随，也不出「回到当前行」按钮**：
   - 根因：`lyric_panel.dart` 原先只监听 `ScrollStartNotification && notification.dragDetails != null`（只覆盖按住拖拽），桌面鼠标滚轮产生的是 `PointerScrollEvent`，不会触发拖拽分支。
   - 修复：抽幂等 `_pauseAutoFollow()`（未在自动跟随态或已 `unmounted` 时直接返回），列表外层包 `Listener(onPointerSignal: (event) { if (event is PointerScrollEvent) _pauseAutoFollow(); })` 与原拖拽通知并存。
   - 先红后绿测试：新增 widget 测试「鼠标滚轮滚动歌词也暂停自动跟随并显示回到当前行，点击后恢复跟随」（`TestPointer` `PointerDeviceKind.mouse` 发送滚轮事件，断言按钮出现、跨句 seek 120s 后 `ScrollController.position.pixels` 不被程序拽回、点按钮后回中）。
   - 实机验证：歌词列表滚轮上滚回顶部后，右下角出现「回到当前行」胶囊，6 秒内播放进度 `01:00 → 01:06` 列表纹丝不动（截图 `34_wheel_scrolled.png`、`34b_wheel_after_6s.png`）；点击按钮后列表回中当前行 `抱きしめた温もりで溶かすから` 且按钮消失（截图 `35_back_to_current_restored.png`）。
6. **重搜弹窗网络异常时上方「网络异常」、中央却写死「暂无搜索结果」自相矛盾**：
   - 根因：`_LyricSearchSheet` 列表区 `s.searchResults.isEmpty` 分支恒渲染写死的 `'暂无搜索结果'`。
   - 修复：中央文本改为 `s.searchError.isNotEmpty ? s.searchError : '暂无搜索结果（可修改关键词后重试）'`，异常态颜色用 `AppTokens.coralRed`、正常空态用 `AppTokens.textMuted`（无硬编码色值）。测试改为断言异常时 `find.text('暂无搜索结果')` `findsNothing`（先红后绿通过）。
7. **网易云冷连接偶发 6s 超时无重试保护，导致「恢复自动匹配/自动链路」偶发误报「未找到匹配歌词」**：
   - 根因与最小复现（独立纯 Dart `dart run` 探针直连 `https://music.163.com/api/cloudsearch/pc`）：同一关键词 `夜に駆ける - From THE FIRST TAKE - YOASOBI`，**第 0 次冷连接请求 6163ms `receive timeout`**，紧接着第 1~4 次请求 **125~188ms** 返回 `status=200 code=200 songCount=23 songsLen=8`。原 `resolveLyrics` 自动链路 `searchCandidates` 默认 `throwOnError: false` 把单次超时吞成 `[]`，手动恢复自动/自动匹配落入「未找到匹配歌词」（而 `empty` 结果本就不写 `_sessionCache`，排除了缓存污染假设；手动选择第 2 条普通版 `夜に駆ける` `songId=1409311773` 后 `manual_matches` 写入与副标题切换已先实测正确）。
   - 修复（重试收敛在仓库层）：`lyrics_repository.dart` 的 `searchCandidates` 改为最多 2 次尝试循环，调用私有 `_searchOnce(..., forceNewConnection: attempt > 0)`；首次异常在节流队列 `_scheduleNetease` **外**退避 `searchRetryDelay`（构造器参数，默认 350ms，不阻塞其它排队任务）再试第 2 次，`forceNewConnection: true` 时 `Options.headers` 加 `'Connection': 'close'` 避开半开连接池；`rawSongs == null`（`songCount=0` 真空结果）在 `_searchOnce` 正常返回 `[]` **绝不重试**；2 次均失败按 `throwOnError` 抛 `LyricsSearchException` 或返回 `[]`。`lyrics_providers.dart` 的 `searchManually` 同步去掉外层 `for` 重试循环，防 2×2=4 次放大。
   - 先红后绿测试：新增 3 个 `FakeHttpClientAdapter` 用例——①首次 `receiveTimeout` 后第 2 次成功且第 1 次不带 `Connection: close`、第 2 次带 `close`；②重试后拿到 `songCount=0` 返回空列表不抛异常且总请求恰为 2 次；③首次真空结果总请求恰为 1 次不重试。另有 controller 测试验证 `fakeRepo.searchCalls == 1`（不嵌套重试）与成功/异常/真空三态文案映射。
   - 实机验证：重编 Release 后全新冷启动 App 起播 `夜に駆ける`，自动命中 `夜に駆ける - From THE FIRST TAKE · YOASOBI`（截图 `43_cold_auto_lyrics.png`），歌词居中高亮、跟播正常。

### 9C.3 质量门禁与 Windows 实机验收结果（全部真实执行）

- **离线全量自检与线上冒烟（最终代码实测输出）**：
  - `dart format lib test tool` → `Formatted 116 files (0 changed) in 0.69 seconds.`
  - `flutter analyze lib test tool` → `No issues found! (ran in 2.7s)`（0 issue）
  - `flutter test` → `00:10 +213: All tests passed!`（**213/213 全部通过**；较 9B 的 176 项净增 37 项，覆盖 LRC/BCC 解析、CC 优先级与 host 白名单、网易云解析/时长容差/关键词降级/会话缓存边界/手动记忆/重试干净连接与真空不重试、LyricPanel 渲染/点击 seek/滚轮暂停跟随/弹窗时长与三态文案/重试单次委托、桌面歌词控制器三解锁/开关持久化/原生事件回写/销毁、桌面壳集成与打包门禁）
  - `dart run tool/smoke_lyrics.dart` → **6/6 PASS，`LYRICS_SMOKE_ALL_PASSED`**：
    1. 噪声括号清洗保留歌名与歌手 `got="YOASOBI - 夜に駆ける"`；
    2. 时长优选精准命中 TAKE 版 `夜に駆ける - From THE FIRST TAKE · YOASOBI`（`lines=59`）；
    3. 普通版带噪声标题自动匹配 `夜に駆ける · YOASOBI`（`lines=60`）；
    4. 目标时长严重不符进入候选待确认不盲配（`candidates=8`，提示版本差距大）；
    5. 手动选择候选后本曲后续直接命中记忆版本；
    6. 网易云歌词请求全程未携带 Cookie 头（`cookieLeak=false`）。
- **Windows Release 构建与最终本地验收 zip 门禁**：
  - `flutter build windows --release` 构建成功（最新 AOT 产物 `build/windows/x64/runner/Release/data/app.so`，8,602,584 B，`biting_lyrics.dll` 与 `biting_smtc.dll` 均在 Release 根目录）。
  - 本地里程碑验收包：`dist/BiTing-0.1.0-m9c-lyrics-windows-x64.zip`（仅本地实机验收用，**未打 tag、未创建 GitHub Release**）；打包前已将最新 `tool/windows_package_note.txt` 拷为 Release 下 `README.txt`（与 CI 步骤一致），用与 CI 相同的 `ZipFile.CreateFromDirectory(..., CompressionLevel.Optimal, $false)` 平铺压缩。
  - `python tool/release_tool.py verify-win-zip dist/BiTing-0.1.0-m9c-lyrics-windows-x64.zip` → `WIN_ZIP_CHECK_OK`：
    - 字节数：`22,558,439`；MD5：`4235a6f1e5cbd8c396ed78aed4c8525b`；SHA-256：`b7091b1cf6e12b6ade0746ca667249ff44a24fc2b629158e3a27727b59aab726`；
    - 额外用 Python `zipfile` 读回 zip 内 `README.txt` 与磁盘 `tool/windows_package_note.txt` 做字节比对：`README_MATCH_NOTE=True`（8243 字节），确认包内说明非旧缓存，且 `biting_lyrics.dll`、`biting_smtc.dll` 均在包内。
- **本机 Windows Release 实机逐项验收结果（真实鼠标/滚轮 + Win32 句柄样式/prefs/外部 SMTC 探针 + 截图像素核验）**：
  - **自动匹配与正常跟播**：游客态起播 `夜に駆ける - From THE FIRST TAKE - YOASOBI`（`BV19Dq6BcEwW`、cid `34869019050`），SMTC 外部探针实测 `STATUS=4`、`EndMs=248546`（真实分集 4:08），歌词面板来源为网易云 TAKE 版并居中高亮推进，点击歌词行可 seek、自然播放跨句正常；乱码无歌名稿件 `Video_1793868048939_667第2版` 不乱配其它歌曲（诚实提示未找到）。截图 `33`、`43` 及最终健康现场 `52_final_clean_stage.png`（停在 TAKE 版歌词 Tab `02:35 / 04:08` 居中高亮，悬浮歌词同步显示）。
  - **手动重搜、选候选与恢复自动**：弹窗预填词与真实时长 `4:08` 正常（`36`/`37`）；手动选第 2 条普通版 `夜に駆ける`（`songId=1409311773`）后 `manual_matches` 正确写入且面板副标题变 `夜に駆ける · YOASOBI`（`38`）；「恢复自动匹配」清空 `manual_matches` 并重新自动命中（`43`）。
  - **滚轮暂停跟随与回到当前行**：滚轮上滚后 6s 播放 `01:00→01:06` 列表不动、「回到当前行」按钮出现，点击后恢复居中（`34`/`34b`/`35`）。
  - **桌面悬浮歌词开关、锁定穿透与多路解锁**：
    - 原生「锁定」按钮：点击后 `exStyle` 由 `0x08080088` 变 `0x080800A8`（`WS_EX_TRANSPARENT` 置位），prefs `lyrics_locked=True`；`WindowFromPoint(770, 944)` 返回下层窗口 HWND `65942` 而非歌词窗，证明真实鼠标穿透（注：锁定态下点悬浮窗本身任何位置都会穿透到下层的，这是设计行为）。
    - 解锁路径 1（歌词面板锁图标 `lyric_desktop_lock_button`）：点击后 `exStyle` 回 `0x08080088`、prefs `False`、主窗锁图标变回开锁态。
    - 解锁路径 2（设置页 `settings_desktop_lyrics_lock_switch`）：开启锁开关 → `exStyle=0x080800A8`、prefs `True`；关闭 → `0x08080088`、prefs `False`。
    - 设置页桌面悬浮歌词开关（`settings_desktop_lyrics_switch`）：关闭后悬浮窗 `vis=False`、prefs `lyrics_enabled=False`；开启后 `vis=True`、prefs `True`。
    - 原生「关闭」按钮（未锁定态点击）：`SW_HIDE` 后 `IsWindow=True`（句柄保留复用）但 `vis=False`、prefs `lyrics_enabled=False`，主窗歌词页显示器图标实时变灰、锁图标隐藏、重搜按钮左移（截图 `45_native_closed_ui_sync.png`）；再点歌词面板显示器图标恢复 `vis=True`、prefs `True`。
  - **重启恢复**：持久化 `enabled=True, locked=False, x=550, y=880, scale=110` 后冷启动 App，悬浮歌词自动恢复显示，实测 `rect=(550,880)-(1562,1007)`（`1012x127`）、`exStyle=0x08080088`，位置、尺寸与字号精确还原。
  - **托盘与退出清理（区分 PostMessage 与真实鼠标点击）**：
    - **真实物理鼠标点右上角 X**：`close_to_tray=true` 下进程存活（`procAlive=True`）、主窗隐藏进托盘（`mainVis=False`）、桌面悬浮歌词继续可见（`lyricVis=True`）且间隔 5s 截图内容 MD5 不同（持续跟播刷新，截图 `49a`/`49b`）。
    - **不可取消退出路径**：向主窗 `PostMessage(WM_CLOSE)` 被 `window_manager` 判定为 `isCancelable == false`（按设计不截留、直接执行 `_cleanupResourcesBeforeExit()` 放行退出，保证系统关机不卡死）。实测退出后 `Get-Process biting` 数量为 `0`，原歌词窗与 Proxy Owner 窗口 `IsWindow=False`，零孤儿进程、零孤儿窗口。
- **未执行 / 待用户亲手确认项（按验收诚信铁律如实标注，严禁写成已通过）**：
  1. **登录态 B 站 CC / AI 字幕线上实机未执行**：本阶段 Windows 实机验收全程处于**游客模式**（未登录），游客态 `x/player/wbi/v2` `subtitles` 实测为空、网易云兜底已充分实测；B 站 CC 拉取、轨道优先级与 BCC 解析已有离线单测，但**扫码登录后真实账号下 CC/AI 字幕的真实下发、`auth_key` 拉取与优先级命中尚未线上实机验证**，待用户扫码登录后亲手验收（9D 登录功能完成后一并验证更方便）。
  2. **托盘右键「开启/关闭桌面歌词」「锁定/解锁桌面歌词」菜单项物理鼠标点击未自动执行**：本机为 Win11 定制 XAML 任务栏（`TrayNotifyWnd` 下无经典 `ToolbarWindow32`），自动化物理点菜单不可靠。相关菜单动态文案、开关状态同步与单测已覆盖，且设置页/歌词面板两条解锁路径已实机点验通过，**托盘菜单这两项物理点击留用户亲手右键确认**。
  3. **Android 端 APK 本轮未出包安装验收**：歌词面板与数据层跨端共用、有离线单测与 widget 测试，但二期 9C 的 Android APK 尚未在实体手机上安装实测（桌面悬浮歌词本身仅 Windows）；建议待 9D 完成后按用户节奏统一出正式签名 Android 包验收。
  4. 远端 GitHub Actions（`build.yml` / `windows.yml`）因遵守「未经确认不 push」尚未触发运行；本地 zip 未做第三方干净目录人工双击全流程（本地直接跑的是同目录 Release 构建产物并做全量实机点验）。
  5. 按约定**仅本地 commit，未 push、未打 tag**。

## 阶段 9D：账号密码与短信验证码登录（二期第 4 项）

### 9D.1 实现范围、依赖与架构
- **新增依赖（用户「全按你的推荐来」明确授权，精确锁定）**：`webview_flutter: 4.14.1`（仅 Android 内嵌极验页使用，Windows 不引用不实例化，杜绝跨端 `MissingPluginException`）、`encrypt: 5.0.3`（纯 Dart RSA PKCS#1 v1.5 公钥加密）。`pubspec.lock` 已同步提交。
- **登录页三方式切换（`lib/src/features/login/qr_login_page.dart`）**：`SegmentedButton`（key `login_mode_segmented`）「扫码登录（默认）/ 账号密码 / 短信验证码」；`_visitedTabs` 懒挂载（未访问密码/短信 Tab 不发 `country/list`）；全页唯一常驻 `TextButton`「取消」（key `login_page_cancel_button`）；二维码缩至 184×184 并与「刷新二维码」「取消」紧凑排布，三 Tab 在 600px 测试视口与实机 800px 窗口内均一屏可见。
- **协议层（`web_login_repository.dart`、`login_password_crypto.dart`，契约见 `docs/API.md` 第 11 节）**：
  - `BiliClient` 新增 `postFormEnvelope`（`Uri.encodeQueryComponent` 手工编码 `application/x-www-form-urlencoded`）与私有 `_decodeEnvelope`；登录请求统一桌面 UA + `Referer: https://passport.bilibili.com/login`，`BiliHeaderInterceptor` 保证 `passport` **绝不带 `Origin`**（单测 + 线上只读冒烟双重验证）。
  - 密码 `hash + password`（不 trim）用 `web/key` PEM 公钥做 RSA PKCS#1 v1.5 加密（密文 128B 随机填充），超 117B 或公钥异常抛友好 `BiliApiException` 不泄露原文；公钥、`hash`、`captcha` 每次现取、仓库零实例字段缓存（在滑块通过后再取 `web/key`，规避 `hash` 短有效期）。
  - **成功三重门**：`code == 0 && data.status == 0 && CookieJar.hasSessdata`（防 `status=2` 风控分支携预置旧 Cookie 误判成功）；绝不自动请求 `data.url`，仅经 `sanitizeBiliVerifyUrl`（https + `bilibili.com` 或其子域 + 无 userInfo）过滤后由用户主动点「打开官方验证页」（Windows）或复制链接（移动端）。
  - **短信链路**：`country/list` 合并 `common`/`others` 去重、中国大陆（`id='1'`, `country_id='86'`）置顶，异常降级默认列表不阻塞；`sms/send` 的 `cid` 传国家条目 `id`（非 `country_id`），返回一次性 `captcha_key` 后 `login/sms` 提交 `code + captcha_key`（不重复传极验参数）；手机号或国家变更后旧 `captcha_key` 作废提示重取。60s 重发 `Timer.periodic` 在归零与 `dispose` 双 `cancel`；`_gen` 代数令牌防过期异步回写；密码/短信码点击提交立即 `controller.clear()`（局部变量持有用于本次请求），绝不落盘、绝不写日志，catch 只输出中文映射不拼异常 `toString()`。
- **极验 GT3 双端形态（只走官方 `gt.0.4.9.js`，`https: true`）**：
  - Android：`AndroidGeetestDialog` + `webview_flutter`（`loadHtmlString(baseUrl: 'https://passport.bilibili.com/login')`），JS Channel `BiTingGeetest` 回传 JSON；测试环境（`FLUTTER_TEST=true`）与桌面平台绝不挂载。
  - Windows：`WindowsGeetestService` 绑定 `127.0.0.1` 随机端口一次性内存 `HttpServer`（HTML 不落盘），`rundll32 url.dll,FileProtocolHandler` 拉起系统默认浏览器；回调 `/cb?sid=...` 校验 16 字节随机 `sid`（伪造返回 404）；成功/`暂不验证`取消/90s 超时/`cancelActive`/Provider 销毁均关闭 `HttpServer` 与 `Timer`，绝不 kill 用户浏览器。

### 9D.2 实机抓出并闭环修复的真实缺陷（CDP 根因分析）
- **缺陷现象（Windows Release 首轮实机）**：回环页能加载 `gt.0.4.9.js` 且 `onReady` 触发（按钮变可用），但自动 `verify()` 与手动点击按钮均**不弹出任何滑块浮层**。
- **根因定位（Python 本地起临时回环服务 + 独立 profile Edge 的 CDP 网络/DOM/Console 抓包与三组 A/B 对照实验，进程与端口均已回收确认）**：
  1. `gettype.php` 对 B 站该 `gt` 下发的核心脚本是 **`fullpage.9.2.0-guwyxh.js`（极验无感优先组件）**，即便传 `new_captcha: false` 也不变；
  2. `product: 'popup'`（或不调 `appendTo`）下极验内部不挂载 DOM，`verify()` **完全空转**（实测 `geetestElCount = 0`、点击两次均无任何 `ajax.php` 二次请求、`onError` 亦不触发）；
  3. A/B 实验证实：改为 **`product: 'bind'` 并在 callback 首行执行 `captchaObj.appendTo('#gt_mount')`** 后，验证组件正常挂载，调用 `verify()` 立即触发 `ajax.php` 风控判定并自动弹出极验官方二次验证浮层（实测下发汉字点选 `click.3.1.2.js`）。
- **修复与回归固化**（`geetest_html.dart`）：固定 `product: 'bind'` + `appendTo('#gt_mount')`；卡片内置 `<div id="gt_mount">`；`onReady` 后延迟 300ms 自动 `verify()`（无感高信誉直过、需验证立即弹窗）并保留「开始安全验证」按钮手动触发；新增 `onClose` 监听（用户点浮层 `×` 只恢复「重新安全验证」按钮不中断会话，防极验内部切换验证类型误杀）；卡片说明与按钮文案适配「滑块或点选」。单测 `geetest_loopback_test.dart` 增加 `"product: 'bind'"`、`captchaObj.appendTo('#gt_mount')`、禁止 `product: 'popup'` 断言防回归。
- **顺手修复 UI 小瑕疵（`sms_login_panel.dart`）**：国家/地区下拉框宽度由 `126` 加宽至 `152`，修复实机短信 Tab 显示 `+86 中国...` 省略号问题。

### 9D.3 自检与产物核验（真实工具输出）
- `dart format lib test tool` → `Formatted 130 files (0 changed)`；`flutter analyze lib test tool` → **`No issues found!`**。
- `flutter test` → **`+237: All tests passed!`**（新增 3 个测试文件 24 个用例：仓库 RSA/协议/风控/短信 16 个、HTML 与真实 127.0.0.1 回环 6 组、三方式 UI 5 个，并含新增 `bind+appendTo` 回归断言；基线测试无破坏）；`lib/` 下 `package:flutter/material.dart` 引用数为 `0`。
- `dart run tool/smoke_web_login.dart`（只读 GET `captcha`/`web/key`/`country/list` 与本地 RSA 自检，绝不 POST 登录、绝不发短信）→ **6/6 `[PASS]`、`WEB_LOGIN_SMOKE_ALL_PASSED`**（`gt=ac597a4506fee079629df5d8b66dd4fe`、两次 challenge 不同、`country/list` 共 240 项且中国大陆 `id=1` 置顶、RSA 密文 128B 随机不重复、CookieJar 无 SESSDATA、passport 无 `Origin`）。
- `flutter build windows --release` 成功；最终本地验收包 `dist/BiTing-0.1.0-m9d-login-windows-x64.zip`（22760587 字节，MD5 `8bee79810f15bf339b939d843b2aa0b1`，SHA-256 `425b20be0ec325c6af77b1cfa7183cd938f4e7ce8761a9fc605ddcc0df54406c`）经 `python tool/release_tool.py verify-win-zip` 输出 **`WIN_ZIP_CHECK_OK`**（内置 `README.txt` 与 `tool/windows_package_note.txt` 逐字节一致 `README_BYTE_IDENTICAL=True`）。

### 9D.4 Windows Release 本机实机验证（已执行 vs 待用户亲手验收）
- **已在本机 Windows Release 实机验证通过（截图与系统状态核验）**：
  1. 登录页默认「扫码登录」且真实二维码、倒计时正常；切换「账号密码」「短信验证码」正常，未进对应 Tab 前不发多余请求；
  2. 短信 Tab 国家/地区下拉框完整显示 **`+86 中国大陆`**，省略号修复生效；
  3. 密码框空值点击登录本地拦截「请输入账号和密码」不发请求；填入占位测试串（**刻意不完成图形验证，绝不向 B 站提交假密码**）点击「登录」后：线上 `fetchCaptcha` 成功、`biting.exe` 进程内 `127.0.0.1` 随机端口正常监听、默认浏览器自动打开回环页并**无需手动点击即自动弹出极验官方验证浮层**（实测下发汉字点选图形、遮罩与按钮完整）；
  4. 点极验浮层左下 `×`：浮层关闭，回环引导页恢复显示「验证窗口已关闭，可点击下方按钮重新验证」与可用按钮「重新安全验证」，会话未误杀；
  5. 点「暂不验证」：浏览器页显示「已退出本次验证」，BiTing 密码面板立即解除「验证登录中…」恢复「登录」可用，系统网络接口核验 `biting.exe` **剩余监听端口数为 `0`**（零孤儿端口、零孤儿进程）。
- **未执行 / 待用户亲手验收项（按验收诚信铁律如实标注，严禁写成已通过）**：
  1. **真实账号密码 + 手动完成极验滑块/点选后的真实登录提交**（RSA 密文服务端校验、Cookie 下发与登录态展示）未执行；
  2. **`code=0 status=2` 真实风控二次验证分支**与「打开官方验证页」白名单跳转真实账号未执行；
  3. **真实手机号发送短信验证码（`sms/send`）与短信码登录**未执行（受防骚扰与实名纪律限制，绝不使用假号触发）；
  4. **Android 端 `webview_flutter` 内嵌极验 `AndroidGeetestDialog` 与整套 9A/9C/9D 二期 Android APK 尚未出包真机安装实测**（本机若用调试证书出包证书指纹与正式 `bc17aba4...` 不同，正式验收应使用 `android/key.properties` 正式签名包以免卸载覆盖）；Windows zip 未经第三方干净目录解压人工双击，但 `Release/` 实跑二进制已做上述实机验证。
  5. 登录后联动验收项（可登录后顺手一起做）：9A 私密云端收藏夹/云端播放历史拉取、9C 登录态 B 站 CC/AI 字幕命中、9B 托盘右键「退出 BiTing」物理点击；用户日常 Edge 里此前验证留下的 `BiTing 安全验证`（127.0.0.1 回环地址）标签页可直接关闭（对应临时端口均已关闭，不影响后续使用）。
  6. 按约定**仅本地 commit，未 push、未打 tag**（9A~9D 四个本地 commit 是否 push、是否发二期版本由用户拍板）。

## 二期 9A~9D 代码审计与缺陷修复（2026-12-30）

### 审计结论与修复清单（零新增依赖，未改公共接口契约）
- **9B Windows SMTC 与桌面热键**
  1. 修复 SMTC 会话被 `stop()` 停止后再次开启无法恢复事件轮询（`_stopped` 标志在 `start` 成功后正确复位）；
  2. 设置页 SMTC 开关切换后「物理媒体键归属」文案不刷新：新增 `hotkeysRevisionStream` 在热键按策略重注册后广播，桌面热键描述 provider 监听并自刷新；
  3. `NativeSmtcBridge` 新增纯 Dart `forTesting` 构造器（测试不加载 DLL、不解引用原生指针），并给 `setMetadata` 补空指针保护。
- **9D 密码/短信登录与极验回环**
  4. 回环 `HttpServer.bind` 异步等待窗口期被 `cancelActive()` 或连续第二次 `start()` 取消：改为同步创建 completer 立即返回 `completer.future`，bind 迟到完成后立即检查 `_finished` 并 `close(force: true)` 关端口，绝不弹浏览器也不泄漏监听端口；
  5. 回环页面 `/cb` 回调处理包 `try/finally`，确保响应处理异常时也回传回调并关闭端口；HTTP 请求订阅显式取消；
  6. 极验 HTML 移除阻塞式 `<script src=...>` 标签，改为页面内动态 `script` 加载官方 `gt.0.4.9.js`（`https: true`）+ 12s 加载超时提示与手动重载按钮，失败不再白屏卡死；保留 `product: 'bind'` + `appendTo('#gt_mount')` + 300ms 自动 `verify` + 手动按钮 +「暂不验证」与 `onClose` 语义；
  7. `web_login_repository` 登录响应 `data.status == null` 时明确抛 `BiliApiException(-65504)`，杜绝 CookieJar 残留旧 `SESSDATA` 被误判为登录成功。
- **9A 云端只读并发与分页**
  8. 云端历史 `_generation` 代数守卫：`refresh`/`build` 递增代数，迟到 `loadMore` 结果与失败回滚在 `ref.mounted` 与代数不一致时直接丢弃；`build` 中 `ref.onDispose` 同步递增旧代数，拦截登出/rebuild 在途旧实例写回；
  9. 收藏夹二级页引入 `_requestSeq` 请求序号丢弃过期首屏/翻页响应，首屏与分页按条目 `id` 去重合并（分页列表下标隔项结构保持不变）。
- **9C 歌词链路与桌面歌词联动**
  10. 网易云兜底串行队列支持 `shouldSkip` 过期跳过：切歌后排队中的旧歌任务在真正执行请求前直接跳过，不占用 450ms 节流配额、不触发异常重试；
  11. 同 bvid 补齐真实 `cid` 时，仅在**已登录**（具备查 CC 资格）且当前歌词非 B 站 CC/AI CC 来源且开启自动匹配时重查一次 CC，避免未登录或已在播 CC 的歌重复请求；
  12. 歌词已 `ready` 后用户才开启桌面悬浮歌词开关：监听 `desktopBehaviorPrefsProvider` 的 `lyricsEnabled` 由 false→true 切换，微任务立即把当前歌词行推送给桌面歌词窗口，无需等切歌。

### 自检真实输出（本机 Windows，PowerShell，已先 `. E:\DevTools\env-biting.ps1`）
- 新增跨平台回归测试 **13 项**（全部不依赖 Linux/Windows 原生 DLL 加载，可在 CI `ubuntu-latest` 与本地 Windows 运行）：SMTC 2、9D 回环与 HTML 3、`status` 缺失 1、云端历史并发/登出 2、收藏夹跨页去重 1、热键描述刷新 1、网易云队列跳过 1、歌词控制器 cid/CC 与桌面歌词后开启 2；测试总数由 237 增至 **250**。
- 登出并发回归测试额外连续运行 **5 次**，5/5 `All tests passed!`。
- `dart format lib test` → `Formatted 128 files (0 changed) in 0.71 seconds.`
- `flutter analyze lib test tool` → `No issues found! (ran in 2.8s)`（`ANALYZE_EXIT=0`）
- `flutter test` → `00:17 +250: All tests passed!`（`TEST_EXIT=0`，250/250 全绿）
- **孤儿进程检查**：测试结束后 PowerShell 检查 `biting` / `flutter_tester` / `adb` / `dartaotruntime` 进程均为 **0 残留**；回环端口占用测试断言监听端口已关闭。
- **本轮尚未执行（诚实记录，不写成已通过）**：未重编 Windows Release 安装包做本轮修复的实机点击回归；未执行真实账号密码+极验滑块/点选提交、`status=2` 风控真实链路、真实手机号短信发送与登录；未在登录态实机拉取私密云端收藏/历史与 B 站 CC 字幕；二期 Android 正式签名包（证书 `bc17aba4...`）未装机验收。以上均待用户拍板后亲手验收。Git 状态：所有修复与本文档改动保留在工作区，**未 git commit、未 push、未打 tag**。

## 变更日志
- 2026-12-30：**二期 9A~9D 代码审计缺陷修复完成（工作区待 commit）**：按审查报告修复 SMTC 停止后重开与热键文案刷新、极验回环 bind 窗口期取消/并发关端口与 `/cb` finally 回传、极验脚本非阻塞加载超时重试、`status` 缺失防旧 Cookie 误判、云端历史代数防迟到覆盖与登出写回、收藏夹分页序号与跨页去重、歌词队列跳过期任务、登录态补齐 cid 重查 CC、桌面歌词后开启立即同步当前词；新增 13 项跨平台回归测试，`analyze` 0 issue、`flutter test` 250/250 全绿、登出测试 5 连跑稳定、孤儿进程 0 残留。未实机项如实标注，未本地 commit、未 push、未打 tag。
- 2026-12-30：**阶段 9D（账号密码与短信验证码登录）开发完成并本地提交**：新增 `webview_flutter: 4.14.1`（仅 Android）与 `encrypt: 5.0.3`；登录页升级「扫码（默认）/密码/短信」懒挂载三方式，RSA PKCS1#1.5 加密与每次现取公钥/captcha，成功三重门（`code=0 && status=0 && SESSDATA`）、`status=2` 白名单手动验证绝不自动跳 URL，短信 `captcha_key` 与 60s 倒计时及 `cid=country.id` 契约；极验只走官方 `gt.0.4.9.js` + `https: true`，Android 内嵌 WebView、Windows `127.0.0.1` 一次性回环（随机 `sid` 防伪造、90s 超时与取消即关端口不杀浏览器）。CDP 定位并修复「B 站 `gt` 下发 `fullpage.js` 无感组件，缺 `appendTo` 导致 `verify()` 空转不弹窗」真缺陷，改为 `product: 'bind'` + `appendTo` 并补 `onClose` 恢复与回归断言；顺手加宽短信区号下拉修复 `+86 中国...` 省略号。`analyze` 0 issue、`test` 237/237 全绿、只读线上冒烟 `WEB_LOGIN_SMOKE_ALL_PASSED`、Windows Release 构建与 `WIN_ZIP_CHECK_OK` 通过；本机实机验证区号完整、回环页自动弹出官方验证浮层、点浮层 `×` 恢复重试按钮、点「暂不验证」回传取消与端口清零（`0` 残留）。真实密码提交/手动图形验证/真实短信登录、status=2 真实风控、Android 真机装机如实留待用户亲手确认。**仅本地 commit，未 push、未打 tag**。
- 2026-12-29：**阶段 9C（歌词展示 LRC 与 Windows 桌面悬浮歌词）开发完成、Windows Release 实机验收通过并本地提交**：零新增 pub 依赖。登录态优先经 `BiliClient` 拉 `x/player/wbi/v2` 字幕（人工中文/人工/AI 中文/AI 优先级、白名单子域与有效行护栏）+ 网易云公开 LRC 兜底（独立 dio 零 Cookie、≥450ms 串行节流、6s 超时、`songCount=0` 真空不重试、异常退避 350ms 带 `Connection: close` 重试 1 次收敛在仓库层）；当前分集真实时长 30s 容差防错配、超容差列候选不盲配、手动重搜预填与本地 200 条记忆、点击歌词 seek、拖拽或鼠标滚轮暂停跟随与「回到当前行」；Windows 自研 `biting_lyrics.dll`（Win32 GDI+ 置顶分层胶囊，隐藏代理 owner `proxyOwner` 隔离主窗最小化/托盘隐藏且不被 `.NET MainWindowHandle` 误判、Proxy Owner 随退出销毁、`WM_SYSCOMMAND` 防缩成小条、工作区完整夹取、`WS_EX_TRANSPARENT` 真实穿透与三入口解锁、原生关闭回写开关 UI）；托盘与设置页开关同步持久化，CMake/CI/zip 门禁/包内说明/`README`/`API.md` 第 10 节/`PRD.md` 同步。实机抓出并先红后绿闭环修复 7 个真实缺陷；`dart format` 0 changed、`flutter analyze lib test tool` 0 issue、`flutter test` 213/213 全绿、`dart run tool/smoke_lyrics.dart` 6/6 PASS（`LYRICS_SMOKE_ALL_PASSED`）；最终本地验收 zip `dist/BiTing-0.1.0-m9c-lyrics-windows-x64.zip` 经 `verify-win-zip` 通过（MD5 `4235a6f1e5cbd8c396ed78aed4c8525b`）且内置 README 与最新说明逐字节一致。登录态 B 站 CC 线上实机、托盘歌词菜单物理点击与二期 Android APK 装机如实留待用户亲手确认。**仅本地 commit，未 push、未打 tag**。
- 2026-12-29：**阶段 9B（Windows 系统媒体面板 SMTC）开发完成、系统级实机验收通过并本地提交**：自研 `biting_smtc.dll`（C++/WinRT STA 工作线程 + 队列 + 事件泵，`ISystemMediaTransportControlsInterop` 绑定 HWND）+ 纯 `dart:ffi` 桥（零新增 pub 依赖）；`SmtcController` 节流推送、封面经 `SmtcCoverCache` 预下载本地流上屏、真实分集时长修正与元数据/时间线解耦（实机修复进度清零与整稿时长污染 2 个真问题）；仅 `initResult(0)` 后接管物理媒体键并与 App 热键互斥防双跳（保留 `Ctrl+Alt` 备用键），设置页新增 SMTC 开关（默认开、持久化）；CMake/CI/zip 校验/README/`API.md` 同步。`analyze` 0 issue、`test` 176/176 全绿、Windows release 构建与 zip 门禁通过，外部 WinRT 探针实测封面流可读、SMTC play/pause/next/previous/seek 与物理媒体键单次控制、设置页开关关闭会话与热键回退恢复、点 X 进托盘续播及退出后进程/SMTC 会话清零全部通过。托盘右键「退出 BiTing」菜单物理点击留用户亲手确认。**仅本地 commit，未 push、未打 tag**。
- 2026-12-29：**阶段 9A（云端收藏夹与云端播放历史只读展示）开发完成并本地提交**：资料库扩为 3 Tab（新增「云端」，懒加载），含未登录引导卡、云端收藏夹列表/二级详情分页/可播条目队列播放、非视频条目原样展示与 UI 提示、云端历史 `cursor` 游标分页去重与 `progress` 断点续播；`AGENTS.md` / `PRD.md` / `API.md` 已同步授权范围与接口实测记录；新增 4 份 fixture（含 1 份 2026-12-29 真线上响应 `cloud_fav_resource_online.json`）与 11 项单测/widget 测试。`analyze` 0 issue、`test` 162/162 全绿、Windows release 构建成功并实窗截图核验游客态 UI；匿名线上只读冒烟通过（公开收藏夹列表/夹内资源 `code=0`、匿名历史 `-101`）。账号登录态下私密收藏夹/云端历史翻页与续播待用户扫码实机验收。**仅本地 commit，未 push、未打 tag**。
- 2026-12-29：**阶段 8（发布收口）正式完成并发布 `v0.1.0`（本条由纯 `docs:` commit 补记，仅改 `docs/PROGRESS.md` 与 `README.md`，不改动出包代码与 tag）**：出包提交 `709d67218fdbd530aae13ba37b84615caecece23`（前置阶段 8 主体提交 `cacef18` + `apksigner` 37.x `V2 Signer` 输出格式兼容修复）；日常 `CI`（`52523614332`）、`Build Windows`（`52523614255`）、`Release` 手动试跑（`52523618820`，`publish` 按预期跳过）与正式 tag 推送触发的 `Release`（`52525717612`）全部 `success`。正式发布页 <https://github.com/ChenL-eon/BiListen/releases/tag/v0.1.0> 已上线，4 个正式附件（arm64 APK、universal APK、Windows zip、`SHA256SUMS.txt`）已从线上实际下载复核字节数、MD5、SHA-256 与 `SHA256SUMS.txt`/正文哈希表完全一致，两个 APK 独立解析证书指纹均为 `bc17aba4...`。待用户在实体手机上做正式包覆盖装机数据保留确认与密钥离线备份。
- 2026-12-27：**阶段 7 远端 CI 与 Build Windows 双双全绿与绿色包三重核验通过（纯文档补记，忽略 CI 触发）**：
  - 修复链：在 `eb145e1` 之后推入 `83953f2`（`skip_platforms` 补 `linux/macos`）与 `0f0cfa2`（修正 `windows.yml` 的 `upload-artifact` `path` 残留旧名 `BiTing-0.1.0-m5-windows-x64.zip` 导致只上传 229 字节 MD5 清单的问题，同步将 tag `m7-desktop-shell` 对齐到 `0f0cfa2`）。`origin/main` 最终提交为 `0f0cfa2a6934fdcda84a9f84ad98648742edd545`，本阶段连同前置本地未推 commit `9e47704`、`ae3c7d5`、`4e5a6fa` 及 tag `m6-figma-ui`、`m6-planA-fix` 均已同步至 GitHub（本地本机无 GitHub 代理直连超时，推送经云机 git bundle 中继完成，SHA 完全一致）。
  - **远程 CI（`.github/workflows/build.yml`）**：run **`52132102205`**（commit `0f0cfa2`，URL `https://github.com/ChenL-eon/BiListen/actions/runs/52132102205`）→ **conclusion = `success`**：`quality` job（Ubuntu 3.50.4 下 `flutter analyze` 0 issue + `flutter test` 全绿）`success`；`android` job（`flutter build apk --release --target-platform android-arm64` 云端编译）`success`。
  - **Build Windows（`.github/workflows/windows.yml`）**：run **`52132102298`**（commit `0f0cfa2`，URL `https://github.com/ChenL-eon/BiListen/actions/runs/52132102298`）→ **conclusion = `success`**，云端强校验 `cnativeapi.dll` 与托盘 `app_icon.ico` 全部通过。
  - **Windows 交付绿色包解包三重核验（下载真实 Artifact 解压实测，非仅看 job 状态）**：Artifact `BiTing-0.1.0-m7-desktop-windows-x64`（Artifact ID `17984864897`，外层 zip 字节数 **`21,832,677`**，SHA-256 `1c8124a860a9f07b6eb9e6df760b44e0ae9fd692431067ba09b0e67e2d486186` 与 API digest 一致）；内含内层 **`BiTing-0.1.0-m7-desktop-windows-x64.zip`（21,851,361 字节，MD5 `13407c09141336fe4b5f7b0dfa119864`）** 与 `windows-zip-md5.txt`，**内层 zip MD5 与清单记录 100% 一致**。内层 zip 七项关键文件齐全且非零：`biting.exe`（91,648 B）、`cnativeapi.dll`（1,949,696 B，桌面壳原生核心 DLL）、`flutter_windows.dll`（21,333,504 B）、`libmpv-2.dll`（15,525,902 B）、`data/app.so`（8,340,440 B）、中文说明 `README.txt`（4,870 B）、`data/flutter_assets/windows/runner/resources/app_icon.ico`（33,772 B）。
  - **剩余待用户亲手确认项**：本机后台自动化已验证热键注册与 `WM_HOTKEY` 分发链路 6/6，但当时前台游戏 `NBA2KOL2` 隔离了 `SendInput` 模拟键路由，物理键盘媒体键与 `Ctrl+Alt` 组合键的手感、鼠标点托盘图标与右键菜单点击留待用户方便时亲手按一遍确认。
- 2026-12-27：阶段 7 首次推送远端实测与 Linux CI 跨平台修复。本地提交 `eb145e1`（`BiTing · 阶段 7`，19 个文件，严格排除 3 个 CRLF 生成文件）及 tag `m7-desktop-shell`（连同前置 `9e47704`、`ae3c7d5`、`4e5a6fa` 与 tag `m6-figma-ui`、`m6-planA-fix`）经云机中继推送至 `origin/main`（`b8ec04e -> eb145e1`）。首轮 Actions：Build Windows run `52130494357` 正常启动编译；CI run `52130494358` 的 `analyze` 在 Linux **0 issue 通过**，但 `flutter test` 在 native assets 阶段失败——根因是 `cnativeapi` 的 `skip_platforms` 只写了 `[android, ios]` 漏了 `linux`，导致 Linux 宿主触发 `cnativeapi` hook 报 `pkg-config --cflags gtk+-3.0 x11 xi failed`。最小修复为 `skip_platforms: [android, ios, linux, macos]`（源码 `hook/build.dart` 确认非 Windows 命中后直接 `return`），本地复测 `analyze` 0 issue、`test` 150/150 全绿、`pubspec.lock` 无变动；同步重推远端验证完整 CI 与 Build Windows。
- 2026-12-27：完成阶段 7（Windows 桌面壳）开发、单测修复与本机实机后台验收：新增窗口记忆/最大化首帧恢复、点 X 默认进托盘、最小化到托盘可选开关（默认普通最小化）、4 项托盘菜单与动态播放文案、6 组全局媒体键与 `Ctrl+Alt` 备用快捷键（不做 SMTC）、设置页桌面行为卡片；修复单测抓出的不可取消关闭误拦截、先拖后最大化丢 bounds、菜单 label 高频写原生 3 个真实缺陷。`analyze` 0 issue、`test` 150/150 全绿、Release 构建通过、冷启动中位数 1006ms（≤2s 达标）；托盘退出与 `WM_CLOSE` 退出均验证进程/热键/子进程零残留；Android 包隔离验证见上节。拍板不做代码签名，已在 README 与包内说明写明 SmartScreen 提示与处理方法。已推送远端并通过 CI 与 Build Windows（tag `m7-desktop-shell` 指向全绿 commit `0f0cfa2`）。
- 2026-12-27：在本地 Windows 电脑完成阶段 4b / 5 / 6 实机补验（经 Dart VM Service 直连真实 Windows debug runner，全程静音、后台无感抓图、不抢用户游戏前台，未改 `lib/` 代码）：4b 播放/队列/切音质续播通过，审查 #7「mpv 自然播完连跳」经不 seek 自然播完与临末播完双重实测**证伪**；5 的 SQLite 落盘、断点续播（误差 0.00s）与 `shared_preferences` 持久化全部通过；6 的宽屏侧栏、双列搜索网格、全宽播放条、双栏播放页、个人中心三渐变卡、居中详情弹窗均截图核验通过。新记录「起播后未出 duration 极短窗口 seek 被 mpv 丢弃」与「单曲循环下 `_recoverMidPlayError` 非链接错误 `allowSkipOnFail:true` 理论可能切歌」两个边界供用户拍板是否处理。本地 `HEAD=4e5a6fa`（tag `m6-planA-fix`）等 3 个 commit / 2 个 tag 及本次 `PROGRESS.md` 记录**均未 push**。
- 2026-12-27：用户拍板顺手修复「搜索提交后子页面返回软键盘自动弹出」P2 交互问题。根因为原 `FocusScope.of(context).unfocus()` 仅清外层 scope 历史、且按钮点击抢走焦点使输入框 `unfocus` 早退；改为对当前持有焦点的节点（`_searchFocusNode` 或 `primaryFocus`）调用 `unfocus()` 清空当前页面 scope 的 `_focusedChildren`。新增 2 项焦点回归测试（改前复现红、改后绿），`analyze` 0 issue、`test` 124/124 全绿；重打 arm64 并用云机证书重签 `BiTing-0.1.0-m6-fixA2-arm64-signed.apk`（MD5 `d65511398f44e4783fd900f798f4a00a`）覆盖装机，真机复验按钮/键盘提交后手动点框正常弹键盘、进出设置/详情/切 Tab 均不再自动弹键盘。**未 commit、未 push**。
- 2026-12-27：完成阶段 6 Android 首轮真机验收并针对用户选定的「方案 A」（P0 三项 + P1 四项 + 审查 #1/#3/#4 顺手修 + 去「阶段 6」角标）完成修复与回归测试；`analyze` 0 issue、`test` 122/122 全绿（新增 12 项回归测试）；重打 arm64 release 并用云机证书重签（`bc17aba4...`）`install -r` 免卸载装机，真机复验 P0-1/P0-2/P0-3、审查 #1、横卡/账号卡/队列分集名/详情自动定位全部通过，无崩溃 ANR 与孤儿进程残留。所有改动保留在本地工作区**未 commit、未 push**，待用户拍板。
- 2026-12-27：用户在本地 Windows 电脑提供两张音乐 App 参考稿截图并拍板「参照这个风格，拿到 Figma 直接写，然后你自己适配一下 windows 端」（豁免计划确认）。完成阶段 6 全页面 UI 与宽屏桌面适配（tokens 极光翡翠绿体系、黑胶组件、波浪进度条、桌面侧栏与全宽控制台、个人中心页；不动业务/协议/播放/DB 逻辑、零新增依赖）；修复 `ListTile` 背景包裹断言与 450ms 转场临界；`analyze` 0 issue、`test` 110/110 全绿；本机 Windows release 成功并实拉窗口截图核验，解决 Kotlin 增量缓存 `FilePageCache` bug 与 GitHub so 下载代理问题后标准单 ABI arm64 APK 出包核验通过（如实记录本机 debug 证书与云机不同）。提交本地 commit 并打本地 tag `m6-figma-ui`（未 push，待用户确认）。
- 2026-12-27：用户确认阶段 5 Android 真机验收完毕（通过）；拍板阶段 6 计划转到用户本地电脑开发，当前任务暂停等待用户通知；已将交接状态同步 GitHub `main`（`docs/` 提交，`m5-library-settings` tag 保持指向出包提交 `f41a31b` 不动）。
- 2026-12-26：完成阶段 0 文档（API.md 基于 BiliPod 真实源码 + B 站线上冒烟实测写成，附 5 份脱敏 fixture 和 WBI 测试向量）；完成阶段 1 Flutter 工程骨架、Android/Windows 标识定制、CI workflow；本地通过 analyze、5 项测试与 APK 构建，打 tag `m1-skeleton`。
- 2026-12-27：用户拍板阶段 1 遗留项（包名 `com.biting.app` 固定；游客默认可用本地收藏/历史；暂不开发 UP 主搜索；歌词先不做；暂未创建 GitHub 仓库），同步修订 `PRD.md`、`AGENTS.md`、`API.md`。完成阶段 2 纯 Dart 协议层（CookieJar + 加密存储 + WBI 签名/Key 缓存 + 扫码登录会话 + 视频搜索/详情/DASH 取流）、Riverpod 状态层与可装机验收 UI；修复单测抓出的 `Max-Age` 时钟源不一致与扫码退出依赖 autoDispose 时序问题；离线测试 47/47 通过，真实 B 站联网冒烟 8/8 通过。
- 2026-12-27：完成阶段 3 最小可听闭环（`just_audio` + `audio_service` 封装隔离于 Android 目录，纯 Dart `BitingPlaybackService` 处理队列/循环/切音质续播/403 重解析防死循环/预取下一首），接入常驻迷你播放条与全屏播放骨架（无歌词、无视频画面、无倍速/定时），首页详情支持播放全部与选集即播；离线测试 62/62 通过，`flutter analyze lib test tool` 0 issue，联网冒烟全 PASS；构建 arm64 APK 并打 tag `m3-playback`，真机播放项待用户验收。
- 2026-12-27：用户真机安装 `m3-playback` 包验收 6 项全部正常，阶段 3 正式闭环；下一步进入阶段 4（选集队列管理 + Windows `media_kit` 播放），待确认 Windows 出包/实机验证路径后动工。
- 2026-12-27：用户拍板阶段 4 拆分为 4a（完整队列管理）与 4b（Windows media_kit 播放），Windows 出包采用 GitHub 私有仓库 + Actions 云端编译。完成 4a 代码（5 个队列接口 + QueuePage + 3 处入口）与 14 项新测试（总计 76/76 通过、analyze 0 issue、联网冒烟 ALL_PASSED），构建 `m4a-queue` APK 交付真机验收。
- 2026-12-27：用户确认阶段 4a 队列管理真机验收全部正常；用户提供已创建的 GitHub 仓库 `https://github.com/ChenL-eon/BiListen.git`，正式进入阶段 4b（Windows `media_kit` 播放 + GitHub Actions 云端编译 Windows 包）。
- 2026-12-27：完成阶段 4b 代码与本地验证（`media_kit` 端口隔离 + `MediaKitAudioEngine` + Windows 分支接入 + 403 文本扩展 + 12 项新测试，总计 88/88 通过、analyze 0 issue、冒烟 ALL_PASSED）；推送到公开仓库 `https://github.com/ChenL-eon/BiListen`（复用云主机现有 credential helper，scopes 含 `repo`/`workflow`，无需用户提供新 token），远程 CI 与 Build Windows 均跑通全绿；产出并三重核验 Windows 绿色包 `BiTing-0.1.0-m4b-windows-x64.zip`（MD5 `351916fd67b13a8096251a702f326065`），tag `m4b-windows-playback` 精确指向构建提交 `abd12b5`，交付用户 Windows 实机验收。
- 2026-12-27：用户反馈 Windows 端暂时无法验证，拍板先推进阶段 5（4b Windows 实机验收挂起待后续一次补验）。完成阶段 5 本地收藏/历史（drift）与默认音质/循环设置持久化（shared_preferences）、断点续播 `initialPosition` 接口与历史节流记录器、资料库/设置页及收藏/历史/设置入口；新增 22 项测试，全量 110/110 通过、analyze 0 issue、联网冒烟 ALL_PASSED。

## 项目发布状态与后续可选验收（v0.1.0 已正式发布）
- **当前阶段**：阶段 1~8 全部完成，`v0.1.0` 已通过 `release.yml` 自动发布至 GitHub Releases（tag 指向 `709d672`）。二期 4 项（用户 2026-12-29 拍板）**9A（云端只读，本地 commit `a71bf06`）→ 9B（Windows SMTC，本地 commit `ea1f197`）→ 9C（LRC 与 Windows 桌面悬浮歌词，本地 commit `1390019`）→ 9D（密码/短信登录，随本条 PROGRESS 一并本地 commit）开发与协议/桌面非提交段验收均已完成**，全程仅本地 commit、未经确认绝不 push、不打 tag。后续由用户拍板：① 亲手完成 9D 真实凭据登录/真实短信、登录后 9A 云端与 9C B 站 CC 字幕验收；② 是否统一 push 9A~9D 四个本地提交（本机连 GitHub 需经云机 bundle 中继）并出正式签名 Android 验收包；③ 二期版本号升级与正式发版节奏。
- **发布后用户亲手确认项（可选/非阻塞开发）**：① 在实体手机上用 Release 页的 `BiTing-0.1.0-android-arm64.apk`（或本地预打同证书包）直接覆盖安装（无需卸载），确认登录 Cookie、本地收藏与播放历史完整保留；② 在 Windows 完整解压正式 zip 运行 `biting.exe`，在设置页「关于」核对版本 `0.1.0 (1)`；③ 将 `E:\DevTools\biting-signing\biting-release.jks` 与 `KEYSTORE_INFO.txt`（密码）备份到 U 盘/移动硬盘等离线介质妥善保存（**后续所有版本必须沿用此密钥签名，丢失将无法覆盖升级**）。
