# BiTing

播放源来自哔哩哔哩的跨端音乐播放器（Android + Windows）。

技术栈：Flutter（Material 3 / `material_ui`）+ Dart，状态管理 Riverpod，网络 dio，本地库 drift（阶段 5 引入），Android 播放 just_audio + audio_service（阶段 3），Windows 播放 media_kit / `media_kit_libs_windows_audio`（阶段 4b，纯音频无视频输出）。

GitHub 仓库：`https://github.com/ChenL-eon/BiListen`（公开仓库，源码无密钥/Cookie，GitHub Actions 公开仓库免费不限分钟数）。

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

## CI 与云端出包（GitHub Actions）

仓库远程为 `https://github.com/ChenL-eon/BiListen`。两套工作流均精确锁定与本地一致的 **Flutter `3.50.4`**（stable）与 **JDK 17**：

1. **`.github/workflows/build.yml`（CI）**：推送 `main`、PR 或手动触发时运行：
   - `quality` job（`ubuntu-latest`）：`flutter analyze lib test tool`（0 issue 门禁）+ `flutter test`；
   - `android` job（`ubuntu-latest`，依赖 `quality` 通过）：`flutter build apk --release --target-platform android-arm64`，上传 `biting-android-ci-release-apk`。
   - 注意：CI runner 上的 Android release 使用 GitHub 云端自动生成的 debug 签名，**与本地交付包签名指纹（`bc17aba4...`）不同**，CI 的 Android artifact 仅作远程编译验证；日常装机覆盖升级请用本地交付的 APK（签名一致可保留登录态）。
2. **`.github/workflows/windows.yml`（Build Windows，已实测云端绿灯产出绿色包）**：推送 `main`、正式发布 tag（`v*`）或手动 `workflow_dispatch` 时在 `windows-latest` 运行（纯改 `docs/**` 或 `README.md` 不会触发）：
   - `flutter build windows --release`（使用 `media_kit_libs_windows_audio` 纯音频 libmpv，CMake 自动下载校验 `libmpv-2.dll`）；
   - 自动校验 `biting.exe`、`flutter_windows.dll`、`libmpv-2.dll`、`media_kit_libs_windows_audio_plugin.dll`、`data/app.so` 齐全并写入「使用说明.txt」，打成完整绿色包 `BiTing-0.1.0-m4b-windows-x64.zip`；
   - 上传 Artifact `BiTing-0.1.0-m4b-windows-x64`（内含 `BiTing-0.1.0-m4b-windows-x64.zip` 和 `windows-zip-md5.txt` 哈希清单；在 GitHub 仓库 Actions 对应运行页底部下载，下载后先解开外层 artifact zip 取出内层包）。**必须完整解压整个 zip 到一个文件夹后双击 `biting.exe`，不能只拷出 exe 单文件运行；包内附有中文 `README.txt` 说明。**

## 当前进度

阶段 1（`m1-skeleton`）、阶段 2（协议层 + 扫码登录 + 视频搜索，`m2-auth`）、阶段 3（最小可听闭环，`m3-playback`）与 **4a（完整队列管理，`m4a-queue`）均已通过用户真机验收**。当前交付 **阶段 4b（Windows `media_kit` 播放 + GitHub Actions 云端编译，tag `m4b-windows-playback`）**：

- **4a 完整队列管理（已验收通过）**：独立队列页 `QueuePage`，支持追加到队尾、下一首播放、删除单曲（删当前首自动切补位、删唯一首停止）、手柄拖拽排序或点击跳播、清空待播；全屏右上角、迷你播放条、详情弹窗三处入口齐全。
- **4b Windows `media_kit` 播放（当前交付）**：
  - 引入 `media_kit: 1.2.6` + `media_kit_libs_windows_audio: 1.0.9`（纯音频包，不含 `media_kit_video`）。
  - 架构采用「纯 Dart 引擎适配层 + 端口隔离 + 条件导入」：`MediaKitAudioEngine` 实现 `AudioEngine` 接口与上层 `BitingPlaybackService` 对接（双端共用队列、循环模式、切音质原进度续播、403 自动重解析续播、预取下一首逻辑）；原生 mpv 封装在 `RealMediaKitPlayerPort`（仅 `Platform.isWindows` 分支经条件导入实例化，懒加载 `MediaKit.ensureInitialized()`，`PlaylistMode.none` 关闭引擎层循环，`Media.httpHeaders` 透传防盗链头，`Media.start` 起始进度定位，`setVolume` 把业务 0~1 换算为 mpv 0~100，播完 120ms 去抖合并 `playing(false)` 与 `completed(true)` 避免闪暂停）。
  - 播放内核配置 `vo: 'null'`、`osc: false`、`libass: false`（纯音频、无视频画面、无 mpv 屏幕控制条），音量合成器显示名 `BiTing`。
  - 首页标题为 **`BiTing · 阶段 4b`**（Windows 窗口 AppBar 一眼确认新包）。
  - Windows 绿色包由 `.github/workflows/windows.yml` 在 `windows-latest` 编译打包并交付验收（用户 Windows 无需安装任何开发环境）。

队列暂存内存（App 进程内有效，杀进程重启清空；队列持久化与队列偏好归阶段 5 设置范围）。详见 [`docs/PROGRESS.md`](./docs/PROGRESS.md)。

防发旧包提示：Flutter AOT 的 `libapp.so` 中文字符串按 UTF-16LE 存储、纯英文 Key 按 UTF-8 存储；解包检索特征字符串时需按对应编码核对。

## 协议联网冒烟（可选，会真实请求 B 站）

协议层纯 Dart、不依赖播放/Flutter 插件，改协议后可直接在项目根目录跑纯 Dart 冒烟脚本（内置 2s 间隔低频请求，只打印 Cookie 名称不打印值）：

```bash
dart run tool/smoke_guest.dart
```

覆盖：buvid 暖机 → WBI 搜索（含 `~`/`&` 特殊字符）→ 详情与选集 → DASH playurl → 桌面 UA/Referer 拉音频首 1KB（验 206）→ 扫码二维码生成。请勿高频连续运行。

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
14. **Windows 本地 Kotlin 2.x 增量缓存关闭失败（`Could not close incremental caches ... is already registered`）与 SQLite 下载超时**：① 本机首次跑 `flutter build apk` 若在 `:audio_session:compileReleaseKotlin` 报 `Could not close incremental caches ... .tab`，用 `gradlew :audio_session:compileReleaseKotlin --stacktrace` 可见根因是 Kotlin `IncrementalCompilerRunner` 回退 `compileNonIncrementally` 时 `FilePageCache.registerPagedFileStorage` 抛 `Storage ... is already registered`（Kotlin 编译器自身 `caches-jvm` 重复注册 bug，清 `build/<module>` 缓存与 `--stop` daemon 仍会复现）。**解法（不动仓库配置）**：临时备份 `android/gradle.properties` 并追加 `kotlin.incremental=false`，出包后 `finally` 恢复原文件（注意 PowerShell 直接给 `gradlew` 传参时 `'-Pkotlin.incremental=false'` 必须加单引号，否则 `.` 会被 PowerShell 拆断；`ORG_GRADLE_PROJECT_kotlin.incremental` 环境变量映射对该带点 key 实测无效）。② `sqlite3 3.x` 的 native asset hook 默认从 GitHub Releases 直连下载 `libsqlite3.<abi>.android.so`，国内直连常超时（`HttpException`）。若本机代理端口可用（如 `127.0.0.1:7897`），只在当前构建进程临时设置 `HTTP_PROXY`/`HTTPS_PROXY`/`http_proxy`/`https_proxy` 环境变量即可让 Dart `HttpClient` 下载成功（Gradle 需先 `--stop` 旧 daemon 避免旧环境残留），不改系统代理注册表。③ **本机 debug.keystore 与云机不同**：`debug` 签名 release 包证书来自构建机 `~/.android/debug.keystore`；在本地 Windows 电脑首次出包的证书 SHA-256 与云机历史包（`bc17aba4...`）不同，覆盖安装前必须先核对 `apksigner verify --print-certs`——不同证书需先卸载旧包（会清本机 Cookie/本地库）再装。
