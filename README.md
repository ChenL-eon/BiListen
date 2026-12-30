# BiListen

播放源来自哔哩哔哩的跨端音乐播放器（Android + Windows）。

技术栈：Flutter（Material 3 / `material_ui`）+ Dart，状态管理 Riverpod，网络 dio，本地库 drift（阶段 5 引入），Android 播放 just_audio + audio_service（阶段 3），Windows 播放 media_kit / `media_kit_libs_windows_audio`（阶段 4b，纯音频无视频输出）。

GitHub 仓库：`https://github.com/ChenL-eon/BiListen`（公开仓库，源码无密钥/Cookie，GitHub Actions 公开仓库免费不限分钟数）。

## 必读文档

- [`AGENTS.md`](./AGENTS.md) — AI 开发铁律、目录约定、任务指令模板
- [`docs/PRD.md`](./docs/PRD.md) — 产品范围与 Figma 设计规范
- [`docs/PROGRESS.md`](./docs/PROGRESS.md) — 当前阶段、关键决策、已知风险
- [`docs/API.md`](./docs/API.md) — B 站接口、WBI 签名、Cookie/风控与 CDN 请求头实测记录

## 包名与版本

- Dart 包名：`bilisten`
- Android `applicationId` / `namespace`：`com.bilisten.app`
- 应用显示名：`BiListen`

## 正式版下载与安装（GitHub Releases）

- 正式版发布页：<https://github.com/ChenL-eon/BiListen/releases>（打 `v*` tag 触发 `.github/workflows/release.yml` 自动构建、校验并发布，无需登录即可下载）。
- **当前最新正式版**：**[`v0.1.0`（BiListen 首个正式跨端版）](https://github.com/ChenL-eon/BiListen/releases/tag/v0.1.0)** —— 包含 `BiListen-0.1.0-android-arm64.apk`、`BiListen-0.1.0-android-universal.apk`、`BiListen-0.1.0-windows-x64.zip` 与 `SHA256SUMS.txt` 共 4 个附件。
- 下载选择：
  - **Android 主流手机**：`BiListen-<version>-android-arm64.apk`（与历次真机验收一致的 arm64 单包）。
  - **Android 老旧 32 位设备 / 模拟器备用**：`BiListen-<version>-android-universal.apk`（含 `armeabi-v7a` / `arm64-v8a` / `x86_64` 等多 ABI）。
  - **Windows x64 电脑**：`BiListen-<version>-windows-x64.zip`（绿色免安装，**必须完整解压整个目录后双击 `bilisten.exe`**，切勿只拷出单个 exe）。
  - **完整性核验**：下载同页的 `SHA256SUMS.txt`，或对照 Release 正文自动生成的 MD5 / SHA-256 表（Windows PowerShell 执行 `Get-FileHash -Algorithm SHA256 <文件路径>`）。
- **Android 签名一致性与覆盖升级（阶段 8 收口）**：
  - 正式签名证书沿用历史装机证书，SHA-256 指纹为 `BC:17:AB:A4:BC:1A:23:6B:8E:59:7C:0C:01:76:FC:3B:C1:FB:70:95:C3:54:04:5E:D7:69:AE:B3:76:ED:0D:F8`（`bc17aba4...` 开头，有效期至 2056 年）。
  - 安装过 `m3/m5/m6` 等历史交付包（`bc17aba4...` 证书）的用户，**直接覆盖安装本正式版即可保留登录 Cookie、本地收藏与播放历史**。
  - 密钥库为独立的 `biting-release.jks`（alias `biting`，PKCS12），本机存放于仓库外的私密目录，`android/key.properties` 指向它（两者均被 `.gitignore` 忽略，绝不入库）；云端通过 GitHub Actions Secrets（`ANDROID_KEYSTORE_BASE64`、`ANDROID_KEYSTORE_PASSWORD`、`ANDROID_KEY_ALIAS`、`ANDROID_KEY_PASSWORD`）注入，**本机与 GitHub Release 云端构建签名完全一致**。
  - 首次运行 Windows 绿色包若遇 SmartScreen「Windows 已保护你的电脑」，点击「更多信息」→「仍要运行」（已拍板不做付费代码签名）。

## 本地构建

- Android（Linux / macOS / Windows 均可）：

  ```bash
  flutter pub get
  flutter analyze
  flutter test
  flutter build apk --debug
  ```

- Windows 桌面（**必须在 Windows 上构建**，需安装 Visual Studio 2022 的「使用 C++ 的桌面开发」工作负载）：

  ```powershell
  flutter config --enable-windows-desktop
  flutter pub get
  flutter build windows --debug   # 产物在 build\windows\x64\runner\Debug\bilisten.exe
  ```

## CI 与云端出包（GitHub Actions）

仓库远程为 `https://github.com/ChenL-eon/BiListen`。两套工作流均精确锁定与本地一致的 **Flutter `3.50.4`**（stable）与 **JDK 17**：

1. **`.github/workflows/build.yml`（CI）**：推送 `main`、PR 或手动触发时运行：
   - `quality` job（`ubuntu-latest`）：`flutter analyze lib test tool`（0 issue 门禁）+ `flutter test`；
   - `android` job（`ubuntu-latest`，依赖 `quality` 通过）：`flutter build apk --release --target-platform android-arm64`，上传 `bilisten-android-ci-release-apk`。
   - 注意：阶段 8 起，CI 的 Android job 若检测到 Secrets 中已配置 `ANDROID_KEYSTORE_BASE64` 则自动使用正式证书签名并核对 `bc17aba4...` 指纹（此时 CI 包也可直接覆盖装机）；未配置 Secrets 的仓库 fork 才回退 debug 签名（此时仅作编译验证，不可覆盖正式证书包）。日常正式版下载仍推荐直接使用 GitHub Releases 页面产物。
2. **`.github/workflows/windows.yml`（Build Windows）**：推送 `main` 或手动 `workflow_dispatch` 时在 `windows-latest` 运行（纯改 `docs/**` 或 `README.md` 不会触发；`v*` tag 的正式包统一交给 `release.yml` 构建，避免重复打包）：
   - `flutter build windows --release`（使用 `media_kit_libs_windows_audio` 纯音频 libmpv，CMake 自动下载校验 `libmpv-2.dll`）；
   - 按 `pubspec.yaml` 的 `version` 动态生成 `BiListen-<version>-windows-x64.zip`（不再硬编码里程碑名），并用 `tool/release_tool.py verify-win-zip` 对 zip 内 `bilisten.exe`、`flutter_windows.dll`、`libmpv-2.dll`、`media_kit_libs_windows_audio_plugin.dll`、`data/app.so`、`cnativeapi.dll`、`bilisten_smtc.dll`、`bilisten_lyrics.dll`、`app_icon.ico`、`README.txt` 做存在性与非空强校验（Windows job 打包前还会把 `tool/windows_package_note.txt` 拷为 Release 目录下的 `README.txt`）；
   - 上传 Artifact `BiListen-windows-x64-portable`（含内层版本 zip 和 `windows-zip-md5.txt`）。**必须完整解压整个 zip 到一个文件夹后双击 `bilisten.exe`**。
3. **`.github/workflows/release.yml`（Release，阶段 8 新增正式发布流水线）**：推送 `v*` tag（如 `v0.1.0`）或手动 `workflow_dispatch` 时运行：
   - **手动 `workflow_dispatch`（在 `main` 上触发）仅作试跑**：跑 `quality`（`analyze` + `test`）→ 双端构建与强校验，上传测试用 Artifact `release-pkg-android`（含 arm64 与 universal 两个正式签名 APK）、`release-pkg-windows`（含 Windows zip），**`publish` job 自动跳过、不创建 Release**，供正式打 tag 前验证包体与签名。
   - **推送 `v*` tag 正式发版**：额外强校验 tag 版本号（去掉 `v`）与 `pubspec.yaml` `version` 的 `versionName` 完全一致（不一致直接失败）；`android` job 强制要求 Secrets 中的正式密钥库，拒绝回退 debug 签名，对两个 APK 分别校验 ABI 集合与零桌面 DLL、并用 `apksigner verify --print-certs` 断言证书指纹等于 `bc17aba4...`；`windows` job 强校验 zip 内容。
   - 以上门禁全部通过后，`publish` job 才会创建（或幂等更新）GitHub Release，统一计算并上传 `BiListen-<version>-android-arm64.apk`、`BiListen-<version>-android-universal.apk`、`BiListen-<version>-windows-x64.zip` 与 `SHA256SUMS.txt`，Release 正文由 `tool/release_notes.md` 模板自动渲染真实哈希与大小。
   - **发布新版本的标准步骤**：① 修改 `pubspec.yaml` 的 `version: x.y.z+n` 并同步修改 `lib/src/core/constants/app_info.dart`（`test/core/app_info_test.dart` 会强制校验两者一致）；② 本地 `analyze` / `test` 通过后 commit 推送 `main`；③ 先在 Actions 手动 `workflow_dispatch` 试跑 `Release` 确认打包全绿（可选但推荐）；④ 打 tag `git tag -a v<x.y.z> -m "BiListen v<x.y.z>"` 并 `git push origin v<x.y.z>`，等待 `Release` 工作流全绿后自动出现在 Releases 页面。

## 当前进度

- **阶段 1~5（Android）与 4a**：均已通过真机验收（阶段 5 tag `m5-library-settings`）。Android 收藏/播放历史为本地 drift SQLite 持久化（不同步 B 站），支持断点续播、默认音质与循环持久化。
- **阶段 4b / 5 / 6 的 Windows 实机补验**：已在本机 Windows 上全部完成（`media_kit` 纯音频播放与队列、切音质原进度续播、SQLite 落盘与断点续播误差 0.00s、设置持久化、宽屏 UI 截图逐页核验均通过，详见 [`docs/PROGRESS.md`](./docs/PROGRESS.md)）。
- **阶段 6 UI 还原与真机验收修复**：已按用户两张参考稿完成极光渐变 + 翡翠绿主题、右露黑胶、正弦波浪进度、中央光环黑胶钮、个人中心三渐变卡与 Windows 宽屏（≥900px 左侧栏 + 全宽控制台 + 双栏播放页）适配，并完成 Android 真机「方案 A」与搜索焦点释放修复（本地 commit `4e5a6fa`，tag `m6-planA-fix`）。
- **阶段 7（Windows 桌面壳）**：窗口位置/尺寸/最大化记忆与首帧恢复、点 X 进托盘（可配置）、最小化到托盘可选（默认普通最小化）、托盘右键菜单与动态「播放/暂停」文案、全局媒体键与 `Ctrl+Alt` 备用快捷键、设置页「桌面行为（Windows）」开关卡片均已实现、推送远端并通过 CI 与 Build Windows（里程碑 tag `m7-desktop-shell` 指向 `0f0cfa2`）。
- **阶段 8（发布收口，已完成并正式发布 `v0.1.0`）**：Android release 改为读取 `android/key.properties` 使用正式密钥库（沿用 `bc17aba4...` 证书指纹，老用户覆盖安装数据保留）并配置 GitHub Actions Secrets；版本号与包名按 `pubspec.yaml` 自动收口（消除 `m7` 硬编码，新增 `app_info_test.dart` 防版本漂移）；新增 `.github/workflows/release.yml`，tag `v0.1.0`（指向出包提交 `709d672`）自动发布流水线 run `52525717612` 全绿，已上线 GitHub Release `v0.1.0` 并经线上实际下载复核 4 个附件哈希、签名证书与 ABI 一致（详见「正式版下载与安装」与 [`docs/PROGRESS.md`](./docs/PROGRESS.md)）。
- **二期新增功能（2026-12-29 用户拍板，按 9A→9B→9C→9D 串行推进，仅本地提交、未经确认不 push）**：
  - **9A 云端收藏夹与云端历史（只读）**：资料库新增「云端」Tab（收藏夹列表/二级详情分页/可播条目起播、云端历史游标分页与 `progress` 断点续播）；本地收藏/历史仍纯本地存储，不回写 B 站（已本地 commit `a71bf06`）。
  - **9B Windows SMTC 系统媒体面板**：自研 `bilisten_smtc.dll`（C++/WinRT + `dart:ffi`）接入系统媒体控制，含本地封面流上屏、真实分集时长同步、SMTC 与物理媒体键热键互斥（保留 `Ctrl+Alt` 备用键）及设置页开关（已本地 commit `ea1f197`）。
  - **9C 歌词展示与 Windows 桌面悬浮歌词**：播放页「黑胶 / 歌词」切换、B 站登录态 CC/AI 字幕优先 + 网易云公开 LRC 兜底（零 Cookie 外发、音频仍 100% B 站）、30s 时长容差防错配与手动重搜记忆、自研 `bilisten_lyrics.dll` Win32 置顶悬浮歌词（Proxy Owner 防托盘连带隐藏、锁定穿透三入口解锁）。已完成 Windows Release 本机实机验收，详见下文专节与 [`docs/PROGRESS.md`](./docs/PROGRESS.md)。
  - **9D 账号密码 / 短信验证码登录**：登录页升级「扫码登录（默认）/ 账号密码 / 短信验证码」三方式切换；极验 GT3 仅走官方 `gt.0.4.9.js`（`https: true` + `product: 'bind'` + `appendTo` 挂载，无感优先，风控需要时弹官方滑块/点选浮层），Android 用 `webview_flutter` 内嵌，Windows 用本机 `127.0.0.1` 随机端口一次性回环 + 系统默认浏览器；密码 RSA PKCS1#1.5 加密、hash/验证参数每次现取不缓存、密码与短信码提交即清绝不落盘、风控 `status=2` 绝不自动跳转链接（白名单校验官方域名的手动按钮）；已完成开发、237/237 测试与线上参数只读冒烟，以及 Windows Release 实机「非提交段」验证（区号完整显示、回环页自动弹出极验官方浮层、`onClose` 恢复重试、「暂不验证」取消回传与端口即时关闭），真实账号密码提交/手动图形验证/真实短信登录留用户亲手验收，详见下文专节与 [`docs/PROGRESS.md`](./docs/PROGRESS.md)。
- 队列暂存内存（App 进程内有效，杀进程重启清空，符合产品定义）。

防发旧包提示：Flutter AOT 的 `libapp.so` 中文字符串按 UTF-16LE 存储、纯英文 Key 按 UTF-8 存储；解包检索特征字符串时需按对应编码核对。

## Windows 桌面壳（阶段 7）

代码位于 `lib/src/desktop/`，核心协调器为 `DesktopShellService`，在 `main()` `runApp` 前通过 `prepareDesktopStartup()` 完成首帧前的窗口位置/尺寸预恢复（避免先弹默认 1280×800 再跳变），非 Windows 或测试环境（`FLUTTER_TEST=true`）完全不实例化原生网关。

- **窗口尺寸 / 位置 / 最大化记忆**：
  - 正常拖动或缩放后实时更新内存中的正常 bounds（500ms 去抖落盘），即使「刚拖完立刻最大化」也不会丢失正常尺寸；
  - 最大化/最小化时不覆盖正常 bounds；支持记忆最大化状态并在下次首帧显示后自动最大化；
  - 最小窗口尺寸 `960×640`；若记忆坐标超出当前所有显示器工作区（如外接屏拔掉）或本地缓存损坏，自动回退居中保护。
  - 持久化键（`shared_preferences`，Windows 路径 `%APPDATA%\com.bilisten.app\BiListen\shared_preferences.json`，文件内键名带 `flutter.` 前缀）：`biting.desktop.window_bounds`、`biting.desktop.window_maximized`、`biting.desktop.close_to_tray`、`biting.desktop.minimize_to_tray`。
- **关闭与最小化行为（用户拍板值）**：
  - **点 X（`closeToTray`，默认 `true`）**：默认隐藏进系统托盘继续播放；设置页「关闭按钮最小化到托盘」可关闭。若系统发出不可取消关闭（关机/外部直接 `WM_CLOSE`）或正在走主动退出流程，则直接清理资源并放行退出，绝不拦截成托盘驻留。
  - **点最小化（`minimizeToTray`，默认 `false`）**：默认普通最小化缩到任务栏；设置页「最小化到系统托盘」开启后隐藏进托盘。
- **系统托盘**：
  - 左键单击或双击恢复并激活主窗口；右键弹出菜单：`显示主窗口`、`播放`（或 `暂停`，文案随播放状态切换且仅在变化时写原生接口）、`下一首` + 分隔线 + `开启桌面歌词`（开启后文案变 `关闭桌面歌词`）与 `锁定桌面歌词`（锁定后文案变 `解锁桌面歌词（鼠标穿透中）`）+ 分隔线 + `退出 BiListen`，tooltip 为 `BiListen`（桌面歌词菜单项在 Windows 桌面歌词控制器可用时挂载）。
  - **「退出 BiListen」**（`quitApplication()`）：不调用 `exit(0)`，先带超时保护地保存窗口状态 → 注销全局热键并移除托盘图标 → 请求关闭主窗口让 Flutter runner 正常退出（释放 SQLite 与 libmpv），并带超时兜底 `WM_CLOSE`。
- **全局快捷键**（`hotkey_manager: 0.4.1` 新 API `package:hotkey_manager/native.dart`，底层 `cnativeapi` Win32 `RegisterHotKey`）：
  - 键盘媒体键：播放/暂停（`NativeKey179` / `0xB3`）、下一首（`NativeKey176` / `0xB0`）、上一首（`NativeKey177` / `0xB1`）——注意 Windows 端解析器只认 `NativeKey<vk>` 前缀，不能写 `MediaPlayPause` 字样；
  - 备用组合键：`Ctrl+Alt+P`（播放/暂停）、`Ctrl+Alt+→`（下一首）、`Ctrl+Alt+←`（上一首），防止媒体键被其他软件占用；
  - 共 6 组同时注册，单个组合注册失败只跳过该项不影响其余与启动；二期 9B 起支持 **Windows 系统媒体面板（SMTC）**（自研 `bilisten_smtc.dll` + `dart:ffi`，零新增 pub 插件），默认开启、可在设置页「Windows 系统媒体面板（SMTC）」关闭。

- **Windows 系统媒体面板（SMTC，阶段 9B）**：
  - 音量弹窗媒体卡 / 系统媒体中心展示封面、标题、UP 主与播放进度/时长，支持系统面板播放/暂停、上一首/下一首、拖动进度控制 BiListen；
  - **热键互斥防双跳**：只有收到原生 `initResult(0)` 确认 SMTC 在本窗口就绪后，才注销 `NativeKey179/176/177` 物理媒体键热键（把物理媒体键交给系统 SMTC 面板派发），始终保留 `Ctrl+Alt+P` / `Ctrl+Alt+→` / `Ctrl+Alt+←` 备用快捷键；若 SMTC 初始化失败/超时/用户关闭开关，自动恢复物理媒体键热键；
  - **封面本地上传**：`SmtcCoverCache` 用独立 Dio 携带封面 Referer/UA 预下载封面到系统临时目录 `BiListenSMTC/`（原子写入），原生通过 `StorageFile` 流设给 SMTC，避免系统后台拉 B 站 CDN 无 Referer 被 403；
  - 点 X 隐藏进托盘后播放与 SMTC 不中断；退出时 `SmtcController.dispose()` 同步 `stop` 原生工作线程（join、注销 WinRT 事件订阅、释放 SMTC COM 对象），不留孤儿线程或残留媒体会话；
  - Windows 打包必须包含 `bilisten_smtc.dll`（CMake target `bilisten_smtc` 编译进 Release 根目录，CI 与 `release_tool.py verify-win-zip` 已做强校验）。

## 歌词展示与 Windows 桌面悬浮歌词（二期 9C，零新增 pub 依赖）

- **双端歌词视图（Android + Windows）**：
  - 全屏播放页顶部新增「黑胶 / 歌词」分段胶囊切换（默认仍为黑胶视图），歌词页顶部显示来源标签（`B 站 CC` / 网易云曲名·歌手）、手动匹配状态与工具栏按钮；
  - 歌词解析为**行级 LRC**（不做逐字），支持当前行高亮居中自动跟播、点击任意歌词行跳转播放进度、手动拖拽列表或**鼠标滚轮滚动**时暂停自动跟随并弹出「回到当前行」胶囊（点击立即回中并恢复跟随）；
  - **手动重搜弹窗**：打开即预填清洗后的歌名关键词（无需打字可直接点「搜索」），展示真实当前分集时长（非多 P 整稿时长）；网络超时/异常明确提示「歌词搜索超时或网络异常…」，真实空结果才提示「暂无搜索结果（可修改关键词后重试）」；支持点选候选版本（本地记忆该 `bvid:cid` 偏好，最多 200 条）与「恢复自动匹配」。
- **歌词来源与防错配护栏**（接口细则与参数实测见 [`docs/API.md`](./docs/API.md) 第 10 节）：
  - **登录 B 站账号后优先读 CC / AI 字幕**：仅登录态调 WBI 接口 `x/player/wbi/v2` 获取 `data.subtitle.subtitles`（游客实测该列表为空），按「人工中文 > 其它人工 > AI 中文 > 其它 AI」优先级最多尝试前 2 轨，BCC JSON 解析有效行 ≥ 3 行才采用；`subtitle_url` 的 `auth_key` 只存内存不持久化，字幕文件域名严格限制 `hdslb.com` / `bilibili.com` 子域；
  - **网易云公开 LRC 兜底**：无 CC 字幕或游客态时，用独立 dio 调网易云公开搜索 `/api/cloudsearch/pc` 与歌词 `/api/song/lyric` 接口（只取 `lrc.lyric` 行级歌词文本，**绝不携带 B 站 Cookie、绝不下载/播放第三方音频**，BiListen 音频 100% 来自 B 站）；串行节流 ≥ 450ms、单次超时 6s；冷连接偶发超时在仓库层自动退避 350ms 并以 `Connection: close` 干净连接重试 1 次（真实 `songCount=0` 空结果绝不重试）；
  - **时长容差防错配**：以引擎解析出的当前分集真实时长（而非多 P 整稿 `durationSec`）比对候选时长，容差 **30 秒**；容差内最多试前 3 个候选，全部超容差时不盲目错配，返回前 8 个候选请用户手动确认版本。
- **Windows 桌面悬浮歌词**（自研 `bilisten_lyrics.dll` Win32 GDI+ 置顶分层窗口，Flutter 主线程同步调用、零自建线程/消息循环、零孤儿进程）：
  - 置顶圆角半透明胶囊显示当前行 + 下一行，不抢焦点、不占任务栏按钮与 Alt+Tab；
  - **开启/关闭入口**：设置页「桌面悬浮歌词」开关（`settings_desktop_lyrics_switch`，默认关闭）、歌词面板右上角显示器图标、系统托盘右键「开启桌面歌词 / 关闭桌面歌词」，三处状态实时同步并持久化（重启 App 自动恢复位置、字号、锁定态与开关）；
  - **交互**：未锁定时按住正文拖动位置、鼠标滚轮缩放字号（80%~160%，以中心为锚点缩放后自动夹回屏幕工作区防超出边缘）；点原生窗右上角「关闭」会关闭悬浮窗并同步回写设置开关与主窗歌词页按钮状态；
  - **锁定穿透与三条独立解锁路径**：锁定后设置 `WS_EX_TRANSPARENT` 真实鼠标穿透（点击落到下方窗口），**解锁永不锁死**：① 设置页「锁定桌面歌词（鼠标穿透）」开关；② 托盘右键「解锁桌面歌词（鼠标穿透中）」；③ 歌词面板右上角解锁图标；
  - **托盘与最小化不消失**：原生窗口采用 DLL 私有的隐藏代理窗口（Proxy Owner）作为 owner，使主窗最小化或点 X 隐藏进托盘时桌面悬浮歌词**继续显示并实时跟播刷新**（`WM_SYSCOMMAND` 同时拦截 `SC_MINIMIZE`/`SC_MAXIMIZE` 防窗口被系统缩成小条）；
  - **优雅退出零残留**：托盘「退出 BiListen」或系统关机/外部不可取消 `WM_CLOSE` 走统一资源清理链，同步销毁歌词窗口与 Proxy Owner、释放句柄并停止控制器（注：用脚本向主窗 `PostMessage(WM_CLOSE)` 会被 `window_manager` 视为不可取消关闭而直接退出进程，这是刻意保留的系统关机安全语义，与真实鼠标点 X 进托盘不同）；
  - **打包**：Release 根目录必须包含 `bilisten_lyrics.dll`（CMake target `bilisten_lyrics`，CI 与 `release_tool.py verify-win-zip` 均已强制校验）。

- **依赖与原生库打包（`pubspec.yaml`）**：
  - 精确锁定 `window_manager: 0.7.2`、`tray_manager: 0.9.2`、`hotkey_manager: 0.4.1`，三包统一走新 API 入口。
  - `hooks.user_defines.cnativeapi`：`skip_platforms: [android, ios, linux, macos]` 保证非 Windows 平台（含 Linux CI 测试宿主）不编译也不打包桌面原生核心（Android APK 内零 `.dll`）；`include_modules` 仅保留窗口/托盘/菜单/图像/快捷键/显示器/应用退出/画布闭包（含 `canvas_view`，否则链接缺 `FlushPendingWin32Canvases`），大幅缩短编译时间。
  - Release 绿色包必须包含 `cnativeapi.dll` 与 `data/flutter_assets/windows/runner/resources/app_icon.ico`（CI 已加文件存在性强校验）。
- **代码签名与 SmartScreen（用户拍板不做 Authenticode 签名）**：本项目不购买代码签名证书、不做 Authenticode 签名。首次运行本地或下载的 exe 可能出现 SmartScreen「Windows 已保护你的电脑」提示，点击「**更多信息**」→「**仍要运行**」即可；可从 GitHub Actions Artifact 内附的 `windows-zip-md5.txt` 核对压缩包 MD5 确认来源完整。

## 账号密码与短信验证码登录（二期 9D）

- **三方式切换且扫码为主**：`lib/src/features/login/qr_login_page.dart` 顶部为 `SegmentedButton`（key `login_mode_segmented`）：「扫码登录」（默认）/「账号密码」/「短信验证码」。密码与短信面板**懒挂载**（`_visitedTabs` 未访问不放进树，默认扫码不发 `country/list`）；全页任何 Tab 只保留**唯一**底部「取消」按钮。
- **协议层**（`lib/src/data/bili/web_login_repository.dart`、`login_password_crypto.dart`，契约见 [`docs/API.md`](./docs/API.md) 第 11 节）：
  - 统一走 `BiliClient`（`postFormEnvelope` 手工 `Uri.encodeQueryComponent` 编码 form 字符串），显式桌面 UA + `Referer: https://passport.bilibili.com/login`、**绝不带 `Origin`**；
  - 密码为 `hash + password`（不 trim）经 `web/key` 公钥 **RSA PKCS1#1.5** 加密（`encrypt: 5.0.3`），**公钥、hash、`captcha`（`token/gt/challenge`）每次点击现取、仓库类零字段缓存**；
  - 短信先 `sms/send`（`cid` 传国家条目 `id`，中国大陆默认 `'1'`）拿一次性 `captcha_key`，再 `login/sms` 提交 `code + captcha_key`，**短信登录不重复拉滑块**；
  - **绝不请求 `data.url`**（与扫码一致）；**成功必须同时满足 `code == 0`、`data.status == 0`、`CookieJar` 已收到 `SESSDATA`**（防 `status=2` 风控分支误判成功，也防预置旧 SESSDATA 误判）；`data.url` 只经 `sanitizeBiliVerifyUrl`（仅允许 https、`bilibili.com` 或其子域、无用户信息）白名单过滤后由用户**主动点击**打开（移动端只提供复制官方验证链接）。
- **极验 GT3 官方安全验证（只加载官方 `gt.0.4.9.js`，开启 `https: true`，不逆向滑块/点选加密）**：
  - **无感优先与 `bind + appendTo` 强制契约（CDP 实测根因）**：B 站 `gt` 在极验服务端固定下发 `fullpage.js` 无感组件；漏调 `appendTo` 时 `verify()` 空转无浮层。故初始化固定 `product: 'bind'`，回调首行 `captchaObj.appendTo('#gt_mount')`：`onReady` 后延迟 300ms 自动 `verify()` 一次（信誉通过直接无感 `onSuccess` 不弹窗，需二次验证自动弹出极验官方滑块或点选浮层），同时保留「开始安全验证 / 重新安全验证」按钮手动 `verify()`；监听 `onClose` 仅恢复重试按钮不误杀会话，用户点底部「暂不验证」才回传 `cancel` 关闭会话。
  - **Android**：`AndroidGeetestDialog` 内嵌 `webview_flutter`（精确锁定 `4.14.1`），`loadHtmlString(html, baseUrl: 'https://passport.bilibili.com/login')`，通过 `addJavaScriptChannel('BiListenGeetest')` 以 `window.BiListenGeetest.postMessage(json)` 回传结果；仅 Android 分支引用/实例化，杜绝跨端 `MissingPluginException`。
  - **Windows**：`WindowsGeetestService` 在 `127.0.0.1` 随机端口启动一次性内存 `HttpServer`（HTML 不落盘），`rundll32 url.dll,FileProtocolHandler` 调系统默认浏览器打开，页面加载官方 `gt.0.4.9.js` 并带 `https: true`（极验服务端实测接受 `127.0.0.1` Referer）；回调 `/cb?sid=<随机16字节>&...` 严格校验 `sid` 防本机跨站伪造；**90s 超时或点「暂不验证」立即取消 Timer 并 `server.close()` 关闭端口，绝不 kill 浏览器进程**；成功或取消由内存 HTML 展示结果说明，用户自行关标签即可。
  - 启动分发与测试隔离：`geetest_launcher.dart` 优先查测试注入 `geetestTestOverrideProvider`（测试绝不弹真浏览器/WebView），生产再按 `Platform.isAndroid` / `Platform.isWindows` 分发。
- **隐私与防孤儿纪律**：密码与短信验证码只存 `TextEditingController`，发起提交后立即清空（失败也不回填）；`Timer.periodic` 60s 重发倒计时在归零与 `dispose` 双重 `cancel`；`_gen` 代数令牌丢弃过期异步；所有 catch 只映射中文安全错误码文案，**绝不拼接异常 `toString()`**（防 Dio 表单参数泄露）。

## 协议联网冒烟（可选，会真实请求 B 站）

协议层纯 Dart、不依赖播放/Flutter 插件，改协议后可直接在项目根目录跑纯 Dart 冒烟脚本（内置 2s 间隔低频请求，只打印 Cookie 名称不打印值）：

```bash
dart run tool/smoke_guest.dart
```

覆盖：buvid 暖机 → WBI 搜索（含 `~`/`&` 特殊字符）→ 详情与选集 → DASH playurl → 桌面 UA/Referer 拉音频首 1KB（验 206）→ 扫码二维码生成。请勿高频连续运行。

歌词线上冒烟（纯 Dart，只拉歌词文本、不下载音频，网易云请求不携带 B 站 Cookie）：

```bash
dart run tool/smoke_lyrics.dart
```

覆盖：标题噪声清洗保留歌名歌手 → TAKE 版按时长优选精准命中 → 普通版带噪声标题自动匹配 → 时长严重不符进入候选确认而不盲目错配 → 手动选择记忆命中 → 网易云请求全程零 Cookie 泄露（成功打印 `LYRICS_SMOKE_ALL_PASSED`，内置限流间隔，请勿高频连跑）。

9D 登录参数线上**只读**冒烟（只 GET `captcha` / `web/key` / `country/list` 并做本地 RSA 加密自检，绝不提交登录、绝不发送短信）：

```bash
dart run tool/smoke_web_login.dart
```

成功打印 `WEB_LOGIN_SMOKE_ALL_PASSED`。

## 本地环境排错备忘（首次实测踩坑记录）

以下是首次在云端 Linux 沙箱实际跑通 `flutter build apk` 遇到的真实问题与有效解法，换机器或换 AI 工具接手时可直接参考：

1. **空字符串代理变量**：若 shell 中存在 `HTTP_PROXY=""`、`HTTPS_PROXY=""`，`sdkmanager` 会报 `MalformedURLException: no protocol`。构建前先 `unset HTTP_PROXY HTTPS_PROXY http_proxy https_proxy`。
2. **JDK 证书不受信（PKIX path building failed）**：带 HTTPS 审计网关的环境使用自签根证书，curl 能通但独立 JDK 17 不信任。需用 `keytool -importcert -cacerts -storepass changeit -file <根证书.crt>` 导入 `$JAVA_HOME/lib/security/cacerts`。
3. **Gradle 直连 Google Maven / Maven Central 超时**：若 Java 高并发下载卡住，可在**本机** `$GRADLE_USER_HOME/init.d/`（或 `~/.gradle/init.d/`）放 init script 把仓库重写到阿里云镜像（`https://maven.aliyun.com/repository/google`、`central`、`gradle-plugin`），保留 Flutter 引擎仓库 `download.flutter.io` 不变。**镜像配置只放本机，不要硬编码进工程 `build.gradle.kts`，避免 CI 和海外网络变慢。**
4. **AGP 9 自动安装 NDK 解压到 `llvm-addr2line` 报错**：Flutter 3.50 默认 `ndkVersion = flutter.ndkVersion`（实测对应 **NDK 28.2.13676358**），纯 Dart 工程也会触发 AGP 检查并调 sdkmanager 下载。若 SDK 目录位于 FUSE/网络文件系统，sdkmanager 内置 Java 解压器对符号链接设置权限可能失败。解法：手动下载 `https://dl.google.com/android/repository/android-ndk-r28c-linux.zip`，用系统 `unzip` 解压并把顶层目录 `android-ndk-r28c` 放到 `<android-sdk>/ndk/28.2.13676358`（内含 `source.properties`）。AGP 检测到目录已就绪后不再调用 sdkmanager。
5. **用 Python `zipfile` 解压 build-tools / platform-tools 后权限丢失**：`adb`、`aapt2` 等会报 `Permission denied`，执行 `chmod u+x` 补可执行权限即可（AGP 构建内部使用自己缓存的 aapt2，不受影响）。
6. **小内存机器（如 4GB 无 swap）并发编译内存 thrashing**：`android/gradle.properties` 已将 `org.gradle.jvmargs` 限为 `-Xmx1024m -XX:MaxMetaspaceSize=512m -XX:ReservedCodeCacheSize=128m` 并设置 `org.gradle.workers.max=1`。原因：引入 `just_audio`/`audio_service` 后，首次 release 编译若 Gradle daemon（1.5G）+ Dart `frontend_server`（1.3G）+ 多 R8/Kotlin worker（各 0.5G+）并发，总 RSS 会超过 4GB 导致系统零可用内存、进程卡在 page fault 抖动（CPU 接近 0、内存占用不变）。限为单 worker + 1G 堆后可稳定编译；切勿调回 `-Xmx4G/8G`。
7. **APK 产物路径与防发错包铁律**：debug 包约 150MB 属正常。单 ABI release 命令 `flutter build apk --release --target-platform android-arm64`（**不带 `--split-per-abi`**）的产物是 **`build/app/outputs/flutter-apk/app-release.apk`**，而不是 `app-arm64-v8a-release.apk`（后者是 `--split-per-abi` 的路径，若之前构建过可能残留旧包！）。每次交付前必须核对：交付文件 MD5 == 本轮 `app-release.apk` 的 MD5，并解包确认含本阶段特征字符串/类名。
8. **本地 SDK 装在项目内 `.toolchains/` 时 `flutter analyze` 卡十几分钟不动**：`flutter analyze` 不带路径参数时会把「项目根目录」作为 `includedPaths` 传给分析服务器，`analysis_options.yaml` 的 `exclude` 只能过滤结果不能阻止扫描队列遍历 `.toolchains/` 里的 Flutter SDK / JDK / Gradle 缓存（数十万文件在网络云盘上极慢）。**本地应执行 `flutter analyze lib test tool`（实测 25.6s 完成、0 issue）**；CI（GitHub 干净 runner，项目内无 `.toolchains`）直接执行 `flutter analyze` 即可，`.github/workflows/build.yml` 无需修改。
9. **含原生钩子包后多 ABI release 并发卡锁（`.dart_tool/hooks_runner` `.lock`）**：引入带原生资产钩子的传递依赖（如 `flutter_secure_storage`）后，默认 `--split-per-abi` 一次并发跑 3 个 ABI（arm/arm64/x64）的 assemble，钩子运行器在同一进程内重复打开同一 `.lock` 文件句柄，在 FUSE 网络云盘上自死锁（CPU 近 0、`ls -l /proc/<pid>/fd` 可见多个 `.lock`）。解法：用 `./gradlew --stop` 优雅停掉卡死的 Gradle daemon 后，指定单 ABI 构建 `flutter build apk --release --target-platform android-arm64` 即可一次通过。
10. **音频播放插件与测试踩坑**：① `just_audio` 0.10.6 的 `AudioPlayer.play()` 返回的 Future 要等到本次播放结束/暂停才 complete，绝不能直接 `await`（否则业务层阻塞到整首播完），内部需非阻塞触发并捕获异步错误；② `just_audio` 自然播完时 `processingState` 变为 `completed`（`playing=false`），应统一转为单一 `completed` 事件交业务层按循环模式处理，避免先闪一下 `paused`；③ `StreamController.broadcast(sync: true)` 禁止在事件回调同步栈内重入 `add`（会抛 StateError），异步流默认用非同步广播；④ **`flutter_test` 的 `testWidgets` 运行在 FakeAsync 虚拟时钟下，直接 `await` 含 dio 超时 Timer 的网络 Future 会因时钟不推进而死等**——纯业务/播放核心测试一律用普通 `test`（真实事件循环）并设置单用例 `Timeout`，Widget UI 测试才用 `testWidgets`；⑤ Android 13+ 通知栏媒体控制需声明并申请 `POST_NOTIFICATIONS` 运行时权限，本项目在 `MainActivity` 用 Android 原生 API 申请，不引入依赖表外的 `permission_handler`；⑥ 使用 `audio_service` 时 `MainActivity` 须继承 `AudioServiceActivity`，且 `AudioService.init` 全局只调一次（缓存同一 Future），service/receiver 与前台服务权限须声明在主工程 `AndroidManifest.xml`。
11. **GitHub Actions Windows 打包三连坑（阶段 4b 首次云端编译实测）**：① **PowerShell here-string 截断 YAML `run: |` 块**：在 YAML 块标量里写多行 `@" ... "@` 时，若 here-string 正文行顶格（0 缩进），会直接终止 YAML 块，导致工作流连 job 都不创建即失败（特征：Actions 运行名称显示为文件路径 `.github/workflows/xxx.yml` 而非 `name:` 值）。**解法：多行说明文字放仓库独立文本文件（如 `tool/windows_package_note.txt`），用 `Copy-Item` 拷入产物目录，不在 YAML 内嵌多行文本**。② **Windows PowerShell 5.1 无 BOM 中文导致括号解析失败**：`shell: powershell` 用的是 Windows PowerShell 5.1，把无 BOM UTF-8 的临时 `.ps1` 按系统 ANSI 解码，脚本里的中文字符串/中文注释会吞掉后续引号或 `}` 触发 `Missing closing '}'`（ParseException，脚本根本没运行）。**解法：写进 PowerShell `run` 正文的代码必须 100% 纯 ASCII（步骤 `name` 字段中文无妨，不写入 `.ps1`）；纯英文 Key/字符串可在本地 Python 加 `run_str.isascii()` 断言把关**。③ **`Compress-Archive` 与 .NET Framework `ZipFile.CreateFromDirectory` 的 zip 条目分隔符**：PowerShell 5.1 在 Windows 上写出的 zip 条目路径含 `\`（Windows 资源管理器、7-Zip、WinRAR 解压均完全正常；非 Windows 工具若按仅 `/` 解析需注意），交付与校验脚本按 `\`/`/` 统一规范化处理即可。另外下载 Actions 日志/Artifact API 遇到 302 跳转 Azure 存储时，**跳转后的请求必须去掉 `Authorization` 头**，否则 Azure 返回 403。
12. **阶段 5 drift / SQLite / 测试隔离备忘**：① `app_database.g.dart` **已提交进 git**，CI 与 Windows Actions 只跑 `pub get` 无需额外 `build_runner` 步骤；若改表结构，本地先 `dart run build_runner build`（首次 AOT 编译 builder 约 60~100s，后续增量几秒）并重新跑 `dart format` 与全量测试。② `sqlite3 3.x` 通过原生资产钩子自动为 Android/Windows 捆绑原生库，**不要手动引入已停更的 `sqlite3_flutter_libs`（最新 `0.6.0+eol` 为空壳）**。③ **`testWidgets`（FakeAsync 时钟）中不要让默认 `libraryServiceProvider` 订阅 drift `watch()` 流**：测试销毁组件树取消订阅时 drift `StreamQueryStore.markAsClosed` 会创建一个零时长清理 Timer，FakeAsync 不推进它会在收尾 invariant 报 `A Timer is still pending`；因此测试环境（`FLUTTER_TEST=true`）默认走纯内存 `InMemoryLibraryService`，真 SQLite 验证放在普通 `test()`（真实事件循环）中用 `NativeDatabase.memory()` 或临时 `.sqlite` 文件重开测试。④ Windows 上 `shared_preferences` / `path_provider` 的原生插件注册由 Windows runner 上 `flutter build windows` 自动重新生成 `windows/flutter/generated_plugin_registrant.cc`，不要手改该生成文件。
13. **4GB 无 swap 云机构建阶段 5 APK 内存活锁解法（实测有效）**：引入 drift 后 Dart 前端编译器 `frontend_server` 峰值 RSS 约 1.4GB；若与默认 `-Xmx1024m`（G1GC）Gradle daemon（RSS ~1.7GB）及常驻 KotlinCompileDaemon（~430MB）叠加，会把 4GB 无 swap 内存耗尽（available < 50MB）导致前端进程 0% CPU 卡在缺页回收（不报错也不退出）。临时构建办法：先把 `android/gradle.properties` 备份到 `/tmp`，改为 `org.gradle.jvmargs=-Xmx640m -XX:MaxMetaspaceSize=384m -XX:ReservedCodeCacheSize=64m -XX:+UseSerialGC`、`org.gradle.workers.max=1`、`kotlin.compiler.execution.strategy=in-process`（**保留原模板 `android.newDsl=false`、`android.builtInKotlin=false` 两行**），构建前确认旧 Gradle/Kotlin 进程已退出，出包后恢复原 `android/gradle.properties`（不提交本地特调值）。实测修改后 Gradle RSS 降至 ~600MB、总可用内存保持 >1.8GB，一次出包成功。另注意：Linux 下不要在匹配字符串相同的当前 Bash 命令里跑 `pkill -f "xxx"`（会匹配到 Bash 自身命令行导致自杀 exit 137），也不要在构建期对大 `gradle-home` 目录做全量 `find` 阻塞管道。
14. **Windows 本地 Kotlin 2.x 增量缓存关闭失败（`Could not close incremental caches ... is already registered`）与 SQLite 下载超时**：① 本机首次跑 `flutter build apk` 若在 `:audio_session:compileReleaseKotlin` 报 `Could not close incremental caches ... .tab`，用 `gradlew :audio_session:compileReleaseKotlin --stacktrace` 可见根因是 Kotlin `IncrementalCompilerRunner` 回退 `compileNonIncrementally` 时 `FilePageCache.registerPagedFileStorage` 抛 `Storage ... is already registered`（Kotlin 编译器自身 `caches-jvm` 重复注册 bug，清 `build/<module>` 缓存与 `--stop` daemon 仍会复现）。**解法（不动仓库配置）**：临时备份 `android/gradle.properties` 并追加 `kotlin.incremental=false`，出包后 `finally` 恢复原文件（注意 PowerShell 直接给 `gradlew` 传参时 `'-Pkotlin.incremental=false'` 必须加单引号，否则 `.` 会被 PowerShell 拆断；`ORG_GRADLE_PROJECT_kotlin.incremental` 环境变量映射对该带点 key 实测无效）。② `sqlite3 3.x` 的 native asset hook 默认从 GitHub Releases 直连下载 `libsqlite3.<abi>.android.so`，国内直连常超时（`HttpException`）。若本机代理端口可用（如 `127.0.0.1:7897`），只在当前构建进程临时设置 `HTTP_PROXY`/`HTTPS_PROXY`/`http_proxy`/`https_proxy` 环境变量即可让 Dart `HttpClient` 下载成功（Gradle 需先 `--stop` 旧 daemon 避免旧环境残留），不改系统代理注册表。③ **历史签名不一致提醒（已在阶段 8 解决）**：阶段 8 之前未配 `key.properties` 时 `release` 构建回退使用构建机 `~/.android/debug.keystore`（debug 签名），导致本机（`c21795bb...`）与云机（`bc17aba4...`）签名不同。阶段 8 起已改为优先读取 `android/key.properties` 指向的正式密钥库 `biting-release.jks`（证书指纹 `bc17aba4...`），只要本机 `android/key.properties` 存在，本地与云端包即可互相覆盖安装；若某台新机器没有 `key.properties` 而打出了 debug 签名包，覆盖安装前仍须先核对 `apksigner verify --print-certs`。
16. **阶段 8 正式签名与 GitHub Release 发版排错备忘**：① `android/app/build.gradle.kts` 解析 `key.properties` 的 `storeFile` 时：绝对路径直接使用，相对路径相对于 `android/`（rootProject）目录解析——建议统一在 `key.properties` 写绝对路径（CI 由 `tool/release_tool.py setup-keystore` 自动写 `$GITHUB_WORKSPACE/android/biting-release.jks` 的绝对路径），避免 Gradle 默认按模块目录 `android/app/` 找相对路径报 `Keystore file not found`。② **密钥私钥绝不通过公网临时下载链接明文传输**：跨机器迁移 keystore 时用 AES-256-CBC 加密 `.jks` 后再传密文，密钥与 IV 走独立通道回本机解密；GitHub Actions Secrets 一律通过已认证的 `gh secret set <NAME>`（stdin 传入）写入，不打印明文密码到终端或日志。③ **正式发版门禁防呆**：`release.yml` 在 tag 触发时会先跑 `check-tag` 校验 `v<x.y.z>` 与 `pubspec.yaml` versionName 一致，并且强制要求 `ANDROID_KEYSTORE_*` Secrets 完整存在（缺失立即失败，绝不静默降级为 debug 签名发正式版）；两次 APK 构建（`--target-platform android-arm64` 与不带参数的 universal 默认构建）产物路径同为 `app-release.apk`，**每次构建后必须立即拷贝改名到独立目录再跑第二次构建**，否则第二次会覆盖第一次产物导致发重包。④ 若误发了需要撤回正式发布的 Release，可在 GitHub Releases 页面删除该 Release 并删除远端 tag（`git push origin :refs/tags/vX.Y.Z`）后修复重发；切勿在正式包已分发后随意换签名密钥（换证书会导致所有老用户无法覆盖安装）。⑤ **`apksigner` 输出格式随 `build-tools` 版本变化**：`36.0.0` 输出 `Signer #1 certificate SHA-256 digest: ...`（`#1` 后空格无冒号），而 `37.0.0`（GitHub runner 最新 build-tools）改为 `V2 Signer: certificate SHA-256 digest: ...`（`V2 Signer` 后带冒号，并按 V1/V2/V3 多行打印）。用正则解析验签指纹时必须兼容两种格式，不能写死 `Signer #1`。⑥ 别名若与常见词同名（如 `biting`）且作为 Secret 存储，GitHub Actions 日志会把所有出现的该词自动打码为 `***`（仅影响日志可读性，不影响实际签名，证书 SHA-256 hex 不受影响）。
15. **阶段 7 Windows 桌面壳与全局热键调试踩坑**：① `cnativeapi` 的 `skip_platforms` **必须包含全部非 Windows 平台 `[android, ios, linux, macos]`**——只写 `[android, ios]` 时 Linux CI 执行 `flutter test` 也会触发 `cnativeapi` build hook 去找 `gtk+-3.0 / x11 / xi` 开发包报 `Building native assets failed`；`include_modules` 必须保留 `shortcut_manager` 及其传递依赖 `shortcut` 闭包与 `canvas_view`；`hotkey_manager 0.4.x` 请用 `package:hotkey_manager/native.dart` 的 `ShortcutManager.instance.registerWithOptions`（先 `addListener` 监听 `ShortcutActivatedEvent` 再注册，释放时先 `unregisterWithId` 再 `dispose`），注销不彻底会导致热键继续占用（外部试注册报 Win32 错误码 `1409` `ERROR_HOTKEY_ALREADY_REGISTERED` 可用于验证是否真注册成功或退出后是否释放干净）。② Win32 热键窗口是 `HWND_MESSAGE` 下的 message-only 窗口（类名 `NativeApiShortcutManager`），不被普通 `EnumWindows`/`EnumThreadWindows` 枚举；用 C# `FindWindowExW((IntPtr)(-3), IntPtr.Zero, "NativeApiShortcutManager", null)` 时必须显式指定 `[DllImport("user32.dll", CharSet = CharSet.Unicode)]`——默认 `CharSet.Ansi` 会把类名字符串按 ANSI 字节传给 Unicode API 导致返回句柄 0，极易误判「窗口不存在」。③ 当前台运行带反作弊保护的大型网游（如腾讯 ACE 游戏）时，`SendInput`/`keybd_event` 注入的按键会被游戏输入保护隔离而不走全局 `WM_HOTKEY` 路由；这不代表应用热键失效（向热键消息窗口 `PostMessageW(WM_HOTKEY, ...)` 与系统热键表 `1409` 交叉验证即可确认应用链路正常），退出游戏或切回普通桌面后即可用真实键盘按键触发。④ Dart VM Service 在目标对象实例上下文 `evaluate` 查私有字段不如 `getObject` 的 `fields` 可靠（Dart 跨库私有符号受限），读原生 `MenuItem.label` 可直接调 `c.native_menu_item_get_label(nativeHandle)`；PowerShell 函数返回哈希表必须写 `return ,$map` 防止哈希表被拆成键值对流。
17. **本地 CMake 下载中断残留空壳与残缺缓存导致 Windows 安装阶段报错（更名/清 build 实测）**：① 强杀卡在 `nuget` 下载的 `flutter build windows` 后，`build/windows/x64` 下可能残留 **0 字节空壳 `nuget.exe`**（令 CMake `if(NOT EXISTS ...)` 误判已下载并在 SHA256 校验失败）或残缺 `CMakeCache.txt`（`CMAKE_INSTALL_PREFIX` 停留为默认 `C:/Program Files/<project>`，导致 MSBuild 末尾 `cmake_install.cmake` 报 `MSB3073` / `file cannot create directory: C:/Program Files/...`）。**解法：只删 `CMakeCache.txt` 与 `CMakeFiles` 两个配置缓存（切勿每次整删 `build/windows/x64`，以保留已下好的 mpv `.7z`、`nuget.exe` 和 `packages/`）**，让 Flutter 重新生成干净的 CMake 缓存即可。② 外部预编译包可用 `curl.exe -fL --connect-timeout 10 --max-time 120` 手动下载后**严格核对插件 CMake 写死的官方哈希**再放入 `${CMAKE_BINARY_DIR}`：mpv `20230924` 压缩包 MD5 `cd738e16e2a19626d7cfa48801524f8c`（GitHub 直连被重置时可试镜像 `https://ghproxy.net/<github原始链接>`）、`nuget.exe 5.10.0` SHA256 `852b71cc8c8c2d40d09ea49d321ff56fd2397b9d6ea9f96e532530307bbbafd3`；若 nuget 下载空壳大小为 0 须先删掉再下。WIL / WebView2 两个 `.nupkg` 若本机全局缓存 `C:\Users\<user>\.nuget\packages\` 已有，可用该 `nuget.exe install ... -OutputDirectory build/windows/x64/packages -NonInteractive` 离线秒装。
18. **引入 `webview_flutter` 后 Android Release 构建在 JDK 17 下触发 `lintVitalAnalyzeRelease` 崩溃**：项目根 `settings.gradle.kts` 使用 AGP `9.3.1`，其内置 Lint 的 `JavaDocParser` 在解析带 `{@link}` Javadoc 的源码（如 `webview_flutter_android` 的 `AndroidWebkitLibrary.g.kt`）时会调用 JDK 21 才有的 `java.util.List.removeLast()`，在 **JDK 17 运行时**直接抛 `java.lang.NoSuchMethodError: 'java.lang.Object java.util.List.removeLast()'` 导致 `:webview_flutter_android:lintVitalAnalyzeRelease` 失败（debug 构建不跑 lintVital 故不报错）。**解法（不要关 lint）**：Android Release 构建统一使用 **JDK 21** 运行 Gradle。CI `release.yml` 与 `build.yml` 的 `android` job 已通过 `setup-java` 指定 `java-version: '21'`（`quality` 单测 job 保持 17 不变）；本机若 `env-biting.ps1` 默认设的是 JDK 17，编译 Android APK 时在当前 PowerShell 会话内覆盖：`$env:JAVA_HOME = 'C:\Program Files\Microsoft\jdk-21.0.12.101-hotspot'`（或本机任一 JDK 21 路径），并从 `$env:Path` 中去掉旧 `jdk17\bin` 后把 `"$env:JAVA_HOME\bin"` 放到最前，再执行 `flutter build apk --release`。
