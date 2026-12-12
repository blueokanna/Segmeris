# Segmeris

[简体中文](README.md) · [Latest stable release](https://github.com/blueokanna/Segmeris/releases/latest) · [API deployment](DOCKER_README.md) · [App updates](docs/app-updates.md) · [Release guide](docs/releasing.md)

Segmeris is a cross-platform media downloader for HLS video on demand, direct media URLs and Bilibili pages. The Flutter client handles stream selection, queues and task recovery. The Rust engine discovers media, transfers files and coordinates processing. Video is exported as MP4, with selected subtitles saved as a separate SRT file under the same basename.

![Segmeris web app showing an HLS source, a completed download and its history entry](docs/screenshots/home-en.png)

*Segmeris 1.1.1 (build 5002), WebAssembly release build. A local Segmeris API downloaded the repository’s [HLS fixture](android/app/src/androidTest/assets/hls-duration/index.m3u8) and remuxed it to MP4 with FFmpeg.*

## Installation

Choose a package for your platform and processor from [GitHub Releases](https://github.com/blueokanna/Segmeris/releases). Each stable release includes `SHA256SUMS` and `release-manifest.json` for checking file sizes and SHA-256 hashes.

| Platform | Release asset | Installation and runtime requirements |
| --- | --- | --- |
| Android | `Segmeris-android-*.apk` | Choose `arm64-v8a`, `armeabi-v7a` or `x86_64`. Android uses system media components and exports to public Downloads by default |
| Windows x64 | `Segmeris-windows-x64-setup.exe` or `Segmeris-windows-x64.zip` | The installer runs per user. Extract the entire ZIP for portable use. The embedded browser requires WebView2 |
| Linux x64 | `Segmeris-linux-x64.tar.gz` | Extract the entire archive and install the GTK, Secret Service and other dependencies listed in `SYSTEM-DEPENDENCIES.txt` |
| macOS | `Segmeris-macos-arm64.zip` or `Segmeris-macos-x64.zip` | Choose Apple silicon or Intel. Install FFmpeg and ffprobe separately |
| Web | `Segmeris-web-js.zip` or `Segmeris-web-wasm.zip` | Serve the extracted files on a static host and connect to the [Segmeris API](#web-and-api-deployment) |
| iOS | `Segmeris-ios-arm64-unsigned.ipa` | Optional unsigned archive. Installation requires an Apple signing identity and provisioning profile |

Windows and Linux release packages include FFmpeg and ffprobe. The Windows installer and executable lack Authenticode distribution signatures. The macOS builds lack Developer ID signatures and notarization. See the [release guide](docs/releasing.md) for packaging and signing details.

## Downloads and recovery

1. Enter a page URL, shared text containing a link, an M3U8 URL or a direct media URL in **Source URL**. M3U8 and direct media links can start downloading immediately.
2. Select **Analyze source** to inspect available qualities, codecs, audio streams and subtitles. Bilibili support includes BV and av identifiers, short links, multipart videos, collections, series and episodes. Queued episodes run in order, with fresh URLs resolved as each episode starts.
3. Set the output filename and destination. **Download options** controls concurrency, retries and bitrates. A bitrate of `0` favors stream copy. Incompatible formats may require transcoding.
4. Select **Download media**. During transfer, the task card offers pause and resume controls on supported downloads. Copying stream URLs returns both links for separate audio and video tracks. Pausing is unavailable during conversion and export.

Segmeris saves request parameters and output locations for unfinished tasks. On restart, interrupted transfers resume in order, explicitly paused tasks wait for user input and failed tasks remain available for retry. The engine reuses validated segments. Direct file resumption depends on HTTP Range support and validators such as ETag or Last-Modified.

Authentication options include Bilibili QR sign-in, an embedded browser on supported platforms and custom headers. Account permissions determine available qualities, previews and subtitles. Native clients keep credentials in platform secure storage. Web tokens and login credentials last for the current page session and may need to be entered again after a reload.

## Record retention and updates

![Settings with Clear all on exit selected, installed version and a successful GitHub release check](docs/screenshots/settings-en.png)

**Settings → Keep completed records** supports indefinite retention, timed cleanup and **Clear all on exit**. With the exit option selected, completed tasks and history stay visible during the current session, including while the app is in the background. Restarting the app or reloading the page clears those entries. Automatic cleanup preserves downloaded files, paused tasks, failures and other unfinished work. Web cleanup affects the client’s history and recovery data. The API manages server-side tasks and files independently.

**Settings → App updates** shows the installed version and the last successful check. The foreground app checks GitHub for stable releases every two minutes. Select **Check for updates** for an immediate check. When [release notifications](docs/app-updates.md#启用发布通知) are configured, a publication event triggers a fresh GitHub query. Network failures and GitHub rate limits can delay detection.

When you select an update, Segmeris downloads the matching package and checks its length, `SHA256SUMS` entry and GitHub digest when available. Android also checks the package name, version name and signing certificates, and requires a higher version code. Android and Windows hand off installation to the system or setup wizard. Linux and macOS open the folder containing the verified archive. The web client reloads once the host deploys a matching build. On iOS or when no compatible package is available, the client links to the official release notes.

The interface uses Material 3 Expressive components, Material Symbols Rounded and spring motion. It supports dynamic colors, AMOLED themes, light and dark modes, font selection and the system reduced-motion preference. The layout adapts to screen width and text size. Progress updates run independently of the source form and history. Long lists of media variants are paginated.

## Media support

| Source or operation | Behavior and limits |
| --- | --- |
| HLS video on demand | Finalized playlists, master variants, separate audio, AES-128, `EXT-X-MAP`, `BYTERANGE` and `DISCONTINUITY`. Range responses and segment lengths are validated |
| Live and protected streams | Continuous recording, unfinished EVENT playlists, SAMPLE-AES and DRM are unsupported |
| Remuxing | Copies compressed samples and rebuilds the MP4 container. Android checks duration before publishing to MediaStore |
| Desktop transcoding | Windows supports NVENC, AMF, Quick Sync and hardware Media Foundation. Linux supports NVENC, Quick Sync, VAAPI and V4L2 M2M. External FFmpeg builds can also provide Rockchip MPP or macOS VideoToolbox |
| Mobile platforms | Android uses MediaCodec and MediaMuxer. iOS uses AVFoundation and VideoToolbox. Device codecs and OS background execution limits apply |

### Hardware encoding

Set a positive video bitrate under **Download options** to request H.264 encoding. Segmeris reads FFmpeg’s encoder list and tests candidates by encoding three 1280 × 720 frames. If hardware encoding fails, the engine retries with `libx264`. Linux checks available DRM render nodes in order. The account running Segmeris needs access to the device.

With the video bitrate set to `0`, FFmpeg copies the video stream. Adjusting only the audio bitrate re-encodes the audio and preserves the original video. **Settings** shows detected capabilities. The task card identifies the processing mode used for a download. Web downloads use the API server’s hardware and drivers. To select an external FFmpeg executable, set `FERRISLOAD_FFMPEG_PATH` and place a matching `ffprobe` in the same directory.

## Web and API deployment

The web client delegates analysis and downloads to the Rust API. Files remain in the server’s download directory. Deploy the static frontend and API separately.

Run the following commands from the repository root in a POSIX shell. They build the API container, bind its port to loopback and mount `./downloads` for persistent output.

```sh
mkdir -p downloads
docker build -f Dockerfile.api -t segmeris-api .
docker run -d --name segmeris-api -p 127.0.0.1:3000:3000 \
  -v "$PWD/downloads:/app/downloads" segmeris-api
curl -fsS --retry 5 --retry-connrefused http://127.0.0.1:3000/health
```

Ensure the container’s `appuser` can write to the mounted directory. Extract a web release into `web-dist` and run `python -m http.server 8080 --bind 127.0.0.1 --directory web-dist` for local use. Open `http://127.0.0.1:8080` and set the API URL to `http://127.0.0.1:3000` in Settings.

Remote APIs require HTTPS. Configure `FERRISLOAD_API_TOKEN` and restrict network access for exposed deployments. The API blocks private, loopback and link-local media sources by default. Set `FERRISLOAD_ALLOW_PRIVATE_NETWORKS=1` on the API process only when trusted internal sources are required. See the [Docker guide](DOCKER_README.md) for configuration and request formats.

## Building and testing

CI uses Flutter 3.50.0, Dart 3.14.0 and stable Rust. The minimum Rust version is 1.89. Android builds use JDK 17, Android SDK 37, Gradle 9.3.1 and AGP 9.1.1. Configure [release signing](docs/releasing.md#android-签名) before building APKs for in-place upgrades.

Running desktop builds from source requires FFmpeg and ffprobe. Linux needs `libsecret-1-dev` to compile the secure storage plugin. Windows needs the Visual Studio **Desktop development with C++** workload, the C++ ATL component matching the MSVC toolset and permission to create symbolic links.

```sh
flutter pub get --enforce-lockfile
flutter run
```

| Target | Command |
| --- | --- |
| Per-ABI Android APKs | `flutter build apk --release --split-per-abi` |
| Windows x64 | `powershell -ExecutionPolicy Bypass -File scripts/build_windows.ps1` |
| Linux / macOS | `flutter build linux --release` or `flutter build macos --release` |
| Web | `flutter build web --release` or add `--wasm` for WebAssembly |

Cargokit compiles the Rust library as part of the Flutter build. After changing the public Rust API, run `flutter_rust_bridge_codegen generate` with the version specified in `rust/Cargo.toml`. See the [dependency notes](docs/dependencies.md) for pinned versions.

```sh
python scripts/check_versions.py
python scripts/check_app_identity.py
flutter analyze --no-pub
flutter test --no-pub
cargo fmt --manifest-path rust/Cargo.toml --all --check
cargo test --manifest-path rust/Cargo.toml --workspace --features api-server --locked
```

Include the platform, version, processing mode, reproduction steps and redacted logs in [issue reports](https://github.com/blueokanna/Segmeris/issues). Remove cookies, tokens and private signed URLs.

## License

Segmeris uses the [PolyForm Strict License 1.0.0](LICENSE). Download only content you have permission to save.
