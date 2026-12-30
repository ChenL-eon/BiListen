# BiListen {{TAG}} — B 站音源跨端音乐播放器（Android + Windows）

> 音源来自哔哩哔哩稿件音频流（`bvid + cid` 纯音频播放），协议实现参考开源项目 [BiliPod](https://github.com/ChenL-eon/BiliPod)，仅供个人学习交流，请支持正版与 UP 主创作。本仓库地址：<https://github.com/ChenL-eon/BiListen>。

## 一、下载哪个包？

| 平台 | 推荐人群 | 下载文件 |
|---|---|---|
| Android | **绝大多数现代安卓手机（推荐）**，与历次真机验收包一致 | **`BiListen-{{VERSION}}-android-arm64.apk`** |
| Android | 极少数老旧 32 位手机、x86/x86_64 模拟器备用 | `BiListen-{{VERSION}}-android-universal.apk` |
| Windows | Windows 10 / 11 64 位电脑（绿色免安装，**整目录解压**） | **`BiListen-{{VERSION}}-windows-x64.zip`** |
| 校验清单 | 核对下载文件是否完整未损坏 | `SHA256SUMS.txt` |

## 二、Android 安装与升级说明（更名换包名必看）

- 包名：`com.bilisten.app`；正式签名证书 SHA-256 指纹：`{{CERT_SHA256_COLON}}`（证书未更换，仍是同一张正式证书）。
- **重要：自旧版 `BiTing` 更名为 `BiListen` 并更换了 Android 包名**（由 `com.biting.app` 改为 `com.bilisten.app`）。Android 按包名识别应用，因此：
  - **不能覆盖安装在旧 `BiTing` 上**。安装本版后会与旧 `BiTing` **并存**（桌面出现两个应用图标），互不冲突。
  - **本地数据不会跨包自动带入**：Android 应用沙箱相互隔离，新包首次启动时本地收藏/历史为空、登录态需重新登录一次（云端收藏夹与云端历史登录后可只读查看）。
  - 建议先安装本版验证功能与登录正常，再**手动卸载旧 `BiTing`**（卸载旧包只清旧包沙箱，不影响新包）。
- 系统提示「未知来源应用」时，按提示允许当前浏览器或文件管理器安装即可。

## 三、Windows 绿色包运行说明（重要）

1. **必须先下载 `BiListen-{{VERSION}}-windows-x64.zip` 并完整解压到一个文件夹**，再双击里面的 `bilisten.exe`！切勿只把 `bilisten.exe` 单独拷出来运行——它依赖同目录的 `cnativeapi.dll`、`flutter_windows.dll`、`libmpv-2.dll` 等 DLL 与 `data/` 目录。
2. **从旧 Windows 版 `BiTing` 迁移**：程序名与可执行文件已更名为 `BiListen` / `bilisten.exe`。首次启动 `BiListen` 时会自动把旧版的偏好设置、登录 Cookie 与本地收藏/历史库复制到新位置（只复制不删除旧文件，若新位置已有文件则不覆盖）。切换前请先退出旧版 `BiTing` 窗口。
3. **SmartScreen 提示**：本项目为个人免费开源项目，不做付费 Authenticode 代码签名。首次运行若弹出「Windows 已保护你的电脑」，点击 **「更多信息」→「仍要运行」** 即可。
4. **托盘与退出**：点窗口右上角 **X 默认最小化到系统托盘**继续播放（设置页可改）；彻底退出请**右键托盘图标 →「退出 BiListen」**（先保存窗口位置、注销全局热键并释放资源后正常退出）。
5. **快捷键与 SMTC**：支持 Windows 系统媒体面板（SMTC，封面上系统面板）与键盘物理媒体键，并始终保留备用组合键 `Ctrl+Alt+P`（播放/暂停）、`Ctrl+Alt+← / →`（上一首/下一首）。SMTC 开启期间自动停用物理媒体键全局热键防一次按键跳两首。部分带反作弊保护的大型游戏前台运行时会拦截系统全局热键，属 Windows/游戏安全策略限制。

## 四、文件哈希与完整性校验

**正式签名证书 SHA-256**：`{{CERT_SHA256}}`（可用 Android SDK `apksigner verify --print-certs` 自行核对）

{{HASH_TABLE}}

**一键核对方法**：

- Linux / macOS / Git Bash：在本文件同目录下载 `SHA256SUMS.txt` 后执行 `sha256sum -c SHA256SUMS.txt`（Windows zip 可同法核对）。
- Windows PowerShell：`Get-FileHash -Algorithm SHA256 .\BiListen-{{VERSION}}-windows-x64.zip`（APK 同理替换文件名），输出值与上表 `SHA-256` 列一致即完好。
- Windows CMD：`certutil -hashfile BiListen-{{VERSION}}-windows-x64.zip SHA256`（末参数换成 `MD5` 可核对 MD5 列）。

## 五、v{{VERSION}} 功能与边界说明

- **本期主要更新（v0.1.0 → v0.2.0）**：
  - **品牌更名**：正式由 BiTing 更名为 **BiListen**，启用全新绿底音符图标；Android 包名改为 `com.bilisten.app`，Windows 主程序改为 `bilisten.exe`。
  - **登录方式扩充（9D）**：默认仍为 B 站扫码登录，新增「账号密码」（RSA 公钥现取加密）与「短信验证码」登录；官方极验安全验证在 Windows 端**优先在软件内嵌弹窗完成**（不跳外部浏览器，内嵌初始化/加载失败或缺失运行库时自动回退原浏览器方案）。密码/短信码仅内存即时使用、绝不落盘。
  - **云端收藏/历史只读（9A）**：资料库新增「云端」入口，登录后可只读浏览 B 站云端收藏夹与云端播放历史并起播/按云端进度续播；本地收藏与历史仍仅存本机 SQLite，绝不回写 B 站。
  - **Windows 系统媒体面板 SMTC（9B）**：接入系统媒体卡、音量弹窗与锁屏控制，展示曲目/UP 主/封面/进度；SMTC 开启期间自动停用物理媒体键全局热键防连跳两首。
  - **行级 LRC 歌词与桌面悬浮歌词（9C）**：优先拉取 B 站稿件 CC/AI 字幕（需登录 Cookie），无字幕时用网易云公开 LRC 文本兜底（绝不带 B 站 Cookie），支持手动重搜、时长防错配确认；Windows 桌面悬浮歌词支持拖动、滚轮缩放、锁定鼠标穿透及托盘/设置页多路解锁。
  - **质量加固**：二期代码审计修复与 Windows 内嵌极验会话协调、启动一次性数据迁移均配套单元测试。
- **既有核心功能**：游客/扫码搜索播放、多 P 与合集选集、完整播放队列、纯音频后台播放（Android 通知栏控制）与断点续播、音质 6 档选择与自动降级、本地收藏/历史、极光翡翠绿黑胶风视觉与 Windows 宽屏双栏适配、窗口记忆与系统托盘。
- **明确不做（保持红线）**：UP 主搜索、视频画面播放、离线下载、本地收藏回写 B 站 / 云同步、倍速、定时关闭、付费/充电内容绕过、逐字卡拉 OK 歌词、10 分钟以下时长过滤。
- **已知边界**：播放队列保存在内存中，杀进程重启后清空（本地收藏与播放历史持久化保留）；歌词为行级 LRC（非逐字）；Windows 未做付费代码签名，SmartScreen 提示属预期现象；密码/短信登录的实机风控表现受 B 站服务端策略约束。
