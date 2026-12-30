# BiListen {{TAG}} — B 站音源跨端音乐播放器（Android + Windows）

> 音源来自哔哩哔哩稿件音频流（`bvid + cid` 纯音频播放），协议实现参考开源项目 [BiliPod](https://github.com/ChenL-eon/BiliPod)，仅供个人学习交流，请支持正版与 UP 主创作。本仓库地址：<https://github.com/ChenL-eon/BiListen>。

## 一、下载哪个包？

| 平台 | 推荐人群 | 下载文件 |
|---|---|---|
| Android | **绝大多数现代安卓手机（推荐）**，与历次真机验收包一致 | **`BiListen-{{VERSION}}-android-arm64.apk`** |
| Android | 极少数老旧 32 位手机、x86/x86_64 模拟器备用 | `BiListen-{{VERSION}}-android-universal.apk` |
| Windows | Windows 10 / 11 64 位电脑（绿色免安装，**整目录解压**） | **`BiListen-{{VERSION}}-windows-x64.zip`** |
| 校验清单 | 核对下载文件是否完整未损坏 | `SHA256SUMS.txt` |

## 二、Android 安装与覆盖升级说明

- 包名：`com.bilisten.app`；正式签名证书 SHA-256 指纹：`{{CERT_SHA256_COLON}}`。
- **历史交付包老用户（阶段 3 / 5 / 6 的 `bc17aba4...` 签名包）**：本次正式版沿用同一张签名证书（证书指纹完全一致），**可直接覆盖安装，登录 Cookie、本地收藏与播放历史全部保留**，无需卸载！
- **早期本机 debug 签名包用户（证书指纹为 `c21795bb...` 等非 `bc17aba4` 开头的包）**：因签名证书不同，系统会提示冲突，需先备份确认后卸载旧包再安装新包（卸载会清空本地登录态、收藏和历史）。
- 系统提示「未知来源应用」时，按提示允许当前浏览器或文件管理器安装即可。

## 三、Windows 绿色包运行说明（重要）

1. **必须先下载 `BiListen-{{VERSION}}-windows-x64.zip` 并完整解压到一个文件夹**，再双击里面的 `bilisten.exe`！切勿只把 `bilisten.exe` 单独拷出来运行——它依赖同目录的 `cnativeapi.dll`、`flutter_windows.dll`、`libmpv-2.dll` 等 DLL 与 `data/` 目录。
2. **SmartScreen 提示**：本项目为个人免费开源项目，不做付费 Authenticode 代码签名。首次运行若弹出「Windows 已保护你的电脑」，点击 **「更多信息」→「仍要运行」** 即可。
3. **托盘与退出**：点窗口右上角 **X 默认最小化到系统托盘**继续播放（设置页可改）；彻底退出请**右键托盘图标 →「退出 BiListen」**（先保存窗口位置、注销全局热键并释放资源后正常退出）。
4. 全局快捷键（无需窗口在前台）：键盘媒体键（播放/暂停、上一首、下一首）及备用组合键 `Ctrl+Alt+P`（播放/暂停）、`Ctrl+Alt+← / →`（上一首/下一首）。部分带反作弊保护的大型游戏前台运行时会拦截系统全局热键，属 Windows/游戏安全策略限制。

## 四、文件哈希与完整性校验

**正式签名证书 SHA-256**：`{{CERT_SHA256}}`（可用 Android SDK `apksigner verify --print-certs` 自行核对）

{{HASH_TABLE}}

**一键核对方法**：

- Linux / macOS / Git Bash：在本文件同目录下载 `SHA256SUMS.txt` 后执行 `sha256sum -c SHA256SUMS.txt`（Windows zip 可同法核对）。
- Windows PowerShell：`Get-FileHash -Algorithm SHA256 .\BiListen-{{VERSION}}-windows-x64.zip`（APK 同理替换文件名），输出值与上表 `SHA-256` 列一致即完好。
- Windows CMD：`certutil -hashfile BiListen-{{VERSION}}-windows-x64.zip SHA256`（末参数换成 `MD5` 可核对 MD5 列）。

## 五、v{{VERSION}} 功能与边界说明

- **包含功能**：B 站扫码登录与游客模式（游客可搜索/播放/本地收藏/历史）；视频稿件搜索（自动风控重试）；多 P / 合集选集详情与完整播放队列；纯音频后台播放（通知栏控制）与断点续播；默认音质 6 档选择与实际档位自动降级；本地收藏与播放历史（drift SQLite，仅存本机）；极光翡翠绿视觉与 Windows 宽屏桌面适配；Windows 窗口记忆、托盘与全局媒体键/热键。
- **明确不做（v0.1 冻结范围）**：UP 主搜索、歌词、视频画面、非扫码登录、Windows SMTC 系统媒体面板、离线下载、云同步/收藏历史同步到 B 站、倍速、定时关闭、付费/充电内容绕过、10 分钟以下时长过滤。
- **已知边界**：播放队列保存在内存中，杀进程重启后清空（本地收藏与播放历史持久化保留）；未做 Windows 代码签名，SmartScreen 提示属预期现象。
