# GitHub Releases 在线更新

在 **设置 → 应用更新** 查看当前版本、构建号和上次成功检查时间。选择 **检查更新** 可立即查询 [Segmeris 正式版本](https://github.com/blueokanna/Segmeris/releases)。有新版本时，首页与设置页共用同一个更新任务。首页选择“稍后”可收起提示，设置页仍可操作。

## 检查时机

- 应用启动或返回前台时检查。最近两分钟内成功取得的结果可复用，之后每两分钟重新验证一次。隐藏或进入后台时停止定时检查和实时订阅。
- 配置下文的发布通知服务后，前台客户端收到新发行事件会立即向 GitHub 重新查询。未配置或通知连接中断时，定时检查仍然生效。新版本的实际可见时间取决于 GitHub API、网络和限流状态。
- 手动检查和发布事件均绕过两分钟缓存。连续发布时，客户端将 15 秒内的后续通知合并为一次补充检查。检查或安装期间收到的通知会在当前操作结束后处理。网络错误按 30 秒到 16 分钟的间隔退避。
- 403、429 或剩余配额为零时，根据 `Retry-After` 和 `X-RateLimit-Reset` 延后请求。没有有效期限时等待一小时。手动检查也遵守限流期限。

## 启用发布通知

仓库维护者可部署 [release_events.mjs](../scripts/release_events.mjs)。客户端仅订阅公开的发行 ID。接收服务不需要 GitHub 访问令牌、媒体 API 凭据或签名证书私钥。

1. 在部署主机上使用 Node.js 22 或更新版本。通过进程管理器注入随机密钥 `SEGMERIS_WEBHOOK_SECRET`，至少 32 字节。运行 `node scripts/release_events.mjs`。默认监听 `127.0.0.1:8787`，可用 `PORT` 修改端口。
2. 用 HTTPS 反向代理将 `POST /github` 和 `GET /events` 转发到同一个服务进程。为 `/events` 禁用响应缓冲和缓存，读取超时应大于 55 秒。服务每 20 秒发送心跳。多副本部署需要另行提供实例间广播。
3. 在 `blueokanna/Segmeris` 的 **Settings → Webhooks** 中添加 `/github` 的公网 HTTPS 地址，选择 `application/json`，填写相同的密钥，仅订阅 **Releases** 事件。检查 GitHub 测试投递是否返回 200。
4. 在 **Settings → Secrets and variables → Actions → Variables** 中设置 `SEGMERIS_RELEASE_EVENTS`，值为完整的 `/events` HTTPS 地址，不包含凭据、查询参数或片段。[发布工作流](../.github/workflows/release.yml) 会将其写入后续构建。自行构建时给 `flutter build` 传入 `--dart-define=SEGMERIS_RELEASE_EVENTS=https://<域名>/events`。客户端只需要公开 URL，Webhook 密钥仅保存在服务器与 GitHub。
5. 使用 `curl -N https://<域名>/events` 查看连接与心跳。正式版本发布后，GitHub 投递记录应显示 202，事件流应收到 `data: <release-id>`。重复投递、草稿、预发布和其他仓库事件返回 204，签名无效返回 401。

服务使用原始请求体验证 GitHub 的 `X-Hub-Signature-256`，限制请求体为 1 MiB，按发行 ID 去重。仅接受正式版 `published` 或 `released` 事件。连接恢复后可重放最近两分钟内的最后一次通知。客户端去重并限制触发频率，断线后自动重连。事件没有指定下载地址或触发安装的能力。

## 版本和资产

客户端从 `PackageInfo` 读取本地版本和构建号，在 [官方 API 返回的最近 100 个发行](https://api.github.com/repos/blueokanna/Segmeris/releases?per_page=100) 中按 SemVer 选择最高稳定版本。跳过草稿、预发布和无法解析的历史标签。相同语义版本仅在双方均有数字构建号时比较构建号。

[发布脚本](../scripts/release.py) 从 `pubspec.yaml` 生成单行标记。标记中的版本须与标签一致，解析后从界面显示的发行说明中移除。

```text
<!-- segmeris-release {"version":"1.1.1","build_number":5002} -->
```

进程 ABI 来自 `Abi.current()`。接受 `Segmeris-{suffix}` 和 `Segmeris-{tag}-{suffix}` 格式。重复资产名、空文件、上传未完成、地址不匹配或缺少 `SHA256SUMS` 都会阻止直接安装。

| 运行环境 | 匹配的文件后缀 | 用户选择更新后的操作 |
| --- | --- | --- |
| Android | `android-arm64-v8a.apk`、`android-armeabi-v7a.apk`、`android-x86_64.apk` | 首次可能需允许来自此来源的安装，返回后再次选择更新。校验 APK 后由系统安装器请求确认 |
| Windows x64 | `windows-x64-setup.exe`，其次为 `windows-x64.zip` | 启动当前用户安装向导。仅有 ZIP 时打开所在目录 |
| Linux x64 | `linux-x64.tar.gz` | 打开归档所在目录，解压后替换应用目录 |
| macOS arm64 / x64 | 对应的 `macos-<架构>-unsigned.zip` 或 `macos-<架构>.zip` | 在 Finder 中显示归档，手动替换应用 |
| Web | 同源 `version.json` | 站点部署的应用名、版本和可用构建号匹配后刷新。部署方负责更新静态文件 |
| iOS 或无匹配资产 | 官方发行页面 | 查看说明。未签名 IPA 需要 Apple 签名和描述文件 |

## 校验与失败处理

元数据请求禁止重定向，超时 12 秒，上限 4 MiB。成功结果、ETag 和独立的限流期限存入 `segmeris.app_update.success.v1`。304 响应仅复用对应缓存。网络或解析失败不会改写上次成功时间。

下载仅由用户操作触发。客户端从官方仓库同一标签的 HTTPS 路径获取校验文件和安装包。只接受指向 `release-assets.githubusercontent.com/github-production-release-asset/` 的 HTTPS 重定向，最多两跳。更新请求与媒体请求使用独立客户端。

`SHA256SUMS` 不超过 64 KiB，目标文件必须恰好出现一次。安装包上限为 512 MiB，连接和数据流空闲超时均为 30 秒。客户端流式写入 `download.part`，核对实际长度、SHA-256 及 GitHub 提供的 `digest`。校验通过后才重命名。取消或失败会清理暂存目录，后续启动时清理超过一天的旧更新缓存。

Android 还会核对包名、版本名、递增的版本码和全部当前签名证书，并通过限定缓存目录的 `FileProvider` 临时授予读取权限。校验和用于检查文件完整性。Windows 分发文件尚无 Authenticode 签名，macOS 构建尚无 Developer ID 签名和公证。详见[发布与签名](releasing.md)。

## 本地验证

```sh
node --test scripts/tests/release_events_test.mjs
flutter test --no-pub test/app/app_update_test.dart test/app/update_download_test.dart
flutter analyze --no-pub
```

通知服务测试在回环地址上验证签名、过滤、重复投递、事件重放和多客户端接收。Flutter 测试通过受控时钟、HTTP 响应和安装回调验证检查、取消、完整性校验及平台交接。操作系统安装确认需要在相应平台上单独验收。
