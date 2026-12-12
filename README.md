# Segmeris

[English](README.en.md) · [下载稳定版](https://github.com/blueokanna/Segmeris/releases/latest) · [部署 API](DOCKER_README.md) · [在线更新](docs/app-updates.md) · [构建与发布](docs/releasing.md)

Segmeris 是一款跨平台媒体下载器，支持 HLS 点播、媒体直链和 Bilibili 页面。Flutter 客户端负责选择音视频流、管理队列和恢复任务，Rust 引擎负责解析、传输和媒体处理。视频导出为 MP4，选中的字幕另存为同名 SRT。

![Segmeris 中文 Web 界面，显示已识别的 HLS 媒体、完成的下载任务及历史记录](docs/screenshots/home-zh.png)

*Segmeris 1.1.1（构建号 5002），Web JavaScript 发布构建。本地 API 服务下载仓库中的 [HLS 点播样本](android/app/src/androidTest/assets/hls-duration/index.m3u8)，由 FFmpeg 转封装为 MP4。*

## 安装

从 [GitHub Releases](https://github.com/blueokanna/Segmeris/releases) 选择与设备架构匹配的文件。每个正式版本均提供 `SHA256SUMS` 和 `release-manifest.json`，可用于核对文件大小和 SHA-256。

| 平台 | 发布文件 | 安装与运行条件 |
| --- | --- | --- |
| Android | `Segmeris-android-*.apk` | 按架构选择 `arm64-v8a`、`armeabi-v7a` 或 `x86_64`。使用系统媒体组件，默认导出至公共 Downloads 目录 |
| Windows x64 | `Segmeris-windows-x64-setup.exe` 或 `Segmeris-windows-x64.zip` | 安装器按当前用户安装。便携版需完整解压。内置浏览器依赖 WebView2 |
| Linux x64 | `Segmeris-linux-x64.tar.gz` | 完整解压，按包内 `SYSTEM-DEPENDENCIES.txt` 安装 GTK、Secret Service 等依赖 |
| macOS | `Segmeris-macos-arm64.zip` 或 `Segmeris-macos-x64.zip` | 分别适用于 Apple 芯片与 Intel。需另行安装 FFmpeg 和 ffprobe |
| Web | `Segmeris-web-js.zip` 或 `Segmeris-web-wasm.zip` | 将解压后的内容部署到静态服务器，并连接 [Segmeris API](#web-与-api-部署) |
| iOS | `Segmeris-ios-arm64-unsigned.ipa` | 可选的未签名归档，需 Apple 签名身份与描述文件 |

Windows 和 Linux 正式分发包包含 FFmpeg 和 ffprobe。Windows 安装器与主程序尚无 Authenticode 分发签名，macOS 应用尚无 Developer ID 签名和公证。各平台的[签名与产物说明](docs/releasing.md)列出了完整的分发条件。

## 下载与恢复

1. 在 **资源地址** 输入网页链接、分享文本、M3U8 地址或媒体直链。M3U8 和媒体直链可以直接下载。
2. 选择 **分析资源**，查看当前会话可用的清晰度、编码、音轨和字幕。Bilibili 支持 BV、av、短链接、多 P、合集、系列与番剧。选集按顺序执行，每集开始前重新解析可用地址。
3. 设置输出文件名和保存位置。在 **下载参数** 中调整并发数、重试次数与码率。码率为 `0` 时优先保留原始编码，格式不兼容时仍可能需要转码。
4. 选择 **下载媒体**。支持暂停的任务可在传输阶段暂停和继续。任务卡支持复制流地址，音视频分离时会复制两条地址。转码和导出阶段不可暂停。

应用会保存未完成任务的请求参数和输出位置。重新启动后按顺序恢复意外中断的任务，手动暂停的任务等待用户继续，失败任务可单独重试。分片缓存通过校验后可复用。直链续传依赖服务器的 Range 支持及 ETag 或 Last-Modified 等校验信息。

登录方式包括 Bilibili 扫码、支持平台上的内置授权浏览器和自定义请求头。清晰度、试看范围和字幕以站点对当前账号开放的内容为准。原生客户端通过系统安全存储保存凭据。Web 页面的令牌和登录凭据仅在当前页面会话内有效，刷新后可能需要重新输入。

## 记录保留与在线更新

![Segmeris 设置页，已选择退出应用时全部清空，显示实际安装版本和 GitHub 检查结果](docs/screenshots/settings-zh.png)

**设置 → 完成记录保留时间** 支持长期保留、按天清理及 **退出应用时全部清空**。退出清空模式下，已完成的任务卡和历史记录仍在本次会话中显示，切换到后台不会清理。重新启动应用或刷新网页后，完成记录不再恢复。自动清理保留媒体文件、暂停任务、失败任务和其他未完成任务。Web 端清理仅作用于客户端记录与恢复信息，服务端任务和文件由 API 管理。

**设置 → 应用更新** 显示已安装版本和最近检查时间。应用在前台每两分钟检查一次 GitHub 稳定版，也可手动立即检查。配置[发布事件通知](docs/app-updates.md#启用发布通知)后，客户端收到发布事件即重新查询 GitHub。网络中断或 GitHub 限流可能延迟检查。

选择更新后，客户端会下载与平台和架构匹配的安装包，核对文件长度、`SHA256SUMS` 和可用的 GitHub 摘要。Android 还会验证包名、版本名、递增的版本码和签名证书。Android 与 Windows 通过系统安装器或安装向导完成更新。Linux 和 macOS 打开已校验归档所在目录。Web 端在站点部署匹配版本后刷新。iOS 或缺少匹配安装包时，可查看官方发行说明。

界面采用 Material 3 Expressive 组件、Material Symbols Rounded 图标和弹簧动效，支持动态配色、AMOLED 主题、明暗模式、字体选择及系统减少动效设置。布局根据屏幕宽度和字号调整，空间充足时并排展示资源与下载队列。下载进度独立刷新，媒体候选项按页显示。

## 媒体支持范围

| 输入或处理方式 | 行为与限制 |
| --- | --- |
| HLS 点播 | 支持已结束的播放列表、主列表变体、独立音轨、AES-128、`EXT-X-MAP`、`BYTERANGE` 和 `DISCONTINUITY`。检查范围响应和分片长度 |
| 直播与受保护内容 | 不支持持续录制、未结束的 EVENT 播放列表、SAMPLE-AES 或 DRM |
| 转封装 | 直接复制压缩样本并重建 MP4 容器。Android 在发布到 MediaStore 前检查时长 |
| 桌面转码 | Windows 支持 NVENC、AMF、Quick Sync 和 Media Foundation 硬件编码。Linux 支持 NVENC、Quick Sync、VAAPI 和 V4L2 M2M。外部 FFmpeg 还可提供 Rockchip MPP 或 macOS VideoToolbox |
| 移动平台 | Android 使用 MediaCodec 和 MediaMuxer，iOS 使用 AVFoundation 和 VideoToolbox。设备编解码能力和后台执行时间受系统限制 |

### 硬件编码

在 **下载参数** 中将视频码率设为正值即可请求 H.264 编码。桌面端先读取 FFmpeg 的编码器列表，再用 1280 × 720 的三帧画面试编码。硬件编码失败时会使用 `libx264` 重试。Linux 会依次检查可见的 DRM 渲染节点，运行账户须有相应设备的访问权限。

视频码率为 `0` 时，FFmpeg 直接复制视频流。仅调整音频码率时会重新编码音轨，视频仍保留原始编码。**设置** 中的运行环境显示设备探测结果，任务卡显示当前任务实际采用的处理方式。Web 版使用 API 服务器的硬件和驱动。可通过 `FERRISLOAD_FFMPEG_PATH` 指定外部 FFmpeg 可执行文件，建议将匹配版本的 `ffprobe` 放在同一目录。

## Web 与 API 部署

Web 客户端将资源分析和下载交给 Rust API。文件保存在服务器下载目录，浏览器仅展示进度和结果。前端静态文件与 API 分开部署。

在仓库根目录构建 API 镜像。以下命令适用于 POSIX shell，将端口仅绑定到本机，并将下载目录挂载到 `./downloads`。

```sh
mkdir -p downloads
docker build -f Dockerfile.api -t segmeris-api .
docker run -d --name segmeris-api -p 127.0.0.1:3000:3000 \
  -v "$PWD/downloads:/app/downloads" segmeris-api
curl -fsS --retry 5 --retry-connrefused http://127.0.0.1:3000/health
```

确保容器用户 `appuser` 对挂载目录具有写权限。将 Web 发布包解压到 `web-dist` 后，可用 `python -m http.server 8080 --bind 127.0.0.1 --directory web-dist` 在本机预览。打开 `http://127.0.0.1:8080`，在设置中将 API 地址设为 `http://127.0.0.1:3000`。

远程 API 必须使用 HTTPS。对外部署时设置 `FERRISLOAD_API_TOKEN` 并限制访问范围。默认禁止访问私有、回环和链路本地媒体地址。需要访问可信内网媒体源时，可为 API 进程设置 `FERRISLOAD_ALLOW_PRIVATE_NETWORKS=1`。部署参数与接口格式见 [Docker 指南](DOCKER_README.md)。

## 源码构建与验证

CI 使用 Flutter 3.50.0、Dart 3.14.0 和 Rust stable。Rust 最低版本为 1.89。Android 构建使用 JDK 17、Android SDK 37、Gradle 9.3.1 和 AGP 9.1.1。生成可覆盖安装的正式 APK 前，需配置[发布签名](docs/releasing.md#android-签名)。

从源码运行桌面版需要 FFmpeg 和 ffprobe。Linux 编译安全存储插件需要 `libsecret-1-dev`。Windows 需要 Visual Studio 的“使用 C++ 的桌面开发”工作负载、与 MSVC 工具集匹配的 C++ ATL 组件以及符号链接权限。

```sh
flutter pub get --enforce-lockfile
flutter run
```

| 目标 | 命令 |
| --- | --- |
| Android 分架构 APK | `flutter build apk --release --split-per-abi` |
| Windows x64 | `powershell -ExecutionPolicy Bypass -File scripts/build_windows.ps1` |
| Linux / macOS | `flutter build linux --release` 或 `flutter build macos --release` |
| Web | `flutter build web --release`，WebAssembly 构建追加 `--wasm` |

Cargokit 随 Flutter 编译 Rust 库。修改公开 Rust 接口后，使用与 `rust/Cargo.toml` 一致的 `flutter_rust_bridge_codegen` 执行 `flutter_rust_bridge_codegen generate`。依赖版本见[依赖说明](docs/dependencies.md)。

```sh
python scripts/check_versions.py
python scripts/check_app_identity.py
flutter analyze --no-pub
flutter test --no-pub
cargo fmt --manifest-path rust/Cargo.toml --all --check
cargo test --manifest-path rust/Cargo.toml --workspace --features api-server --locked
```

提交[问题报告](https://github.com/blueokanna/Segmeris/issues)时，请附平台、版本、处理模式、复现步骤及脱敏日志。请移除 Cookie、令牌和私人授权链接。

## 许可证

本项目采用 [PolyForm Strict License 1.0.0](LICENSE)。请仅下载有权保存的内容。
