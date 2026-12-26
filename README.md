# BiTing

播放源来自哔哩哔哩的跨端音乐播放器（Android + Windows）。

技术栈：Flutter（Material 3 / `material_ui`）+ Dart，状态管理 Riverpod，网络 dio，本地库 drift（阶段 5 引入），Android 播放 just_audio + audio_service（阶段 3），Windows 播放 media_kit（阶段 4）。

## 必读文档

- [`AGENTS.md`](./AGENTS.md) — AI 开发铁律、目录约定、任务指令模板
- [`docs/PRD.md`](./docs/PRD.md) — 产品范围与 Figma 设计规范
- [`docs/PROGRESS.md`](./docs/PROGRESS.md) — 当前阶段、关键决策、已知风险
- [`docs/API.md`](./docs/API.md) — B 站接口、WBI 签名、Cookie/风控与 CDN 请求头实测记录

## 包名与版本

- Dart 包名：`biting`
- Android `applicationId` / `namespace`：`com.biting.app`
- 应用显示名：`BiTing`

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
  flutter build windows --debug   # 产物在 build\windows\x64\runner\Debug\biting.exe
  ```

## CI

推送 `main` 分支或提 PR 会触发 GitHub Actions（`.github/workflows/build.yml`），在 Ubuntu 上执行 `flutter analyze`、`flutter test` 和 `flutter build apk --debug`，并在 Artifacts 上传 `biting-android-debug-apk`（阶段 1 用 debug 签名便于直接侧载验收，正式签名在阶段 8 配置）。

## 当前进度

阶段 1（工程骨架）已完成本地构建与测试验证，详见 [`docs/PROGRESS.md`](./docs/PROGRESS.md)。

## 本地环境排错备忘（首次实测踩坑记录）

以下是首次在云端 Linux 沙箱实际跑通 `flutter build apk` 遇到的真实问题与有效解法，换机器或换 AI 工具接手时可直接参考：

1. **空字符串代理变量**：若 shell 中存在 `HTTP_PROXY=""`、`HTTPS_PROXY=""`，`sdkmanager` 会报 `MalformedURLException: no protocol`。构建前先 `unset HTTP_PROXY HTTPS_PROXY http_proxy https_proxy`。
2. **JDK 证书不受信（PKIX path building failed）**：带 HTTPS 审计网关的环境使用自签根证书，curl 能通但独立 JDK 17 不信任。需用 `keytool -importcert -cacerts -storepass changeit -file <根证书.crt>` 导入 `$JAVA_HOME/lib/security/cacerts`。
3. **Gradle 直连 Google Maven / Maven Central 超时**：若 Java 高并发下载卡住，可在**本机** `$GRADLE_USER_HOME/init.d/`（或 `~/.gradle/init.d/`）放 init script 把仓库重写到阿里云镜像（`https://maven.aliyun.com/repository/google`、`central`、`gradle-plugin`），保留 Flutter 引擎仓库 `download.flutter.io` 不变。**镜像配置只放本机，不要硬编码进工程 `build.gradle.kts`，避免 CI 和海外网络变慢。**
4. **AGP 9 自动安装 NDK 解压到 `llvm-addr2line` 报错**：Flutter 3.50 默认 `ndkVersion = flutter.ndkVersion`（实测对应 **NDK 28.2.13676358**），纯 Dart 工程也会触发 AGP 检查并调 sdkmanager 下载。若 SDK 目录位于 FUSE/网络文件系统，sdkmanager 内置 Java 解压器对符号链接设置权限可能失败。解法：手动下载 `https://dl.google.com/android/repository/android-ndk-r28c-linux.zip`，用系统 `unzip` 解压并把顶层目录 `android-ndk-r28c` 放到 `<android-sdk>/ndk/28.2.13676358`（内含 `source.properties`）。AGP 检测到目录已就绪后不再调用 sdkmanager。
5. **用 Python `zipfile` 解压 build-tools / platform-tools 后权限丢失**：`adb`、`aapt2` 等会报 `Permission denied`，执行 `chmod u+x` 补可执行权限即可（AGP 构建内部使用自己缓存的 aapt2，不受影响）。
6. **小内存机器（如 4GB 无 swap）**：`android/gradle.properties` 已将 `org.gradle.jvmargs` 限为 `-Xmx1536m -XX:MaxMetaspaceSize=768m`，不要调回 `-Xmx8G` 以防 OOM。
7. **APK 体积说明**：debug 包约 153MB（含多架构调试库与未裁剪资源）属正常；日常装机测试请用 `flutter build apk --release --split-per-abi` 产出的 `app-arm64-v8a-release.apk`（十几 MB）。
