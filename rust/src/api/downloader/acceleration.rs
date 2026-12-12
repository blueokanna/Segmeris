use super::run_ffmpeg;
use anyhow::{Result, bail};
use std::{
    path::{Path, PathBuf},
    sync::Mutex,
    time::{Duration, Instant, SystemTime},
};

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(super) enum AccelType {
    Nvidia,
    Amd,
    IntelQuickSync,
    WindowsMediaFoundation,
    LinuxVaapi(u32),
    LinuxV4l2M2m,
    RockchipMpp,
    AppleVideoToolbox,
    Cpu,
    VideoCopy,
}

impl AccelType {
    pub(super) fn label(self) -> &'static str {
        match self {
            Self::Nvidia => "NVIDIA NVENC",
            Self::Amd => "AMD AMF",
            Self::IntelQuickSync => "Intel Quick Sync",
            Self::WindowsMediaFoundation => "Windows Media Foundation",
            Self::LinuxVaapi(_) => "Linux VAAPI",
            Self::LinuxV4l2M2m => "Linux V4L2 M2M",
            Self::RockchipMpp => "Rockchip MPP",
            Self::AppleVideoToolbox => "Apple VideoToolbox",
            Self::Cpu => "CPU libx264",
            Self::VideoCopy => "FFmpeg video stream copy",
        }
    }

    pub(super) fn encoder(self) -> &'static str {
        match self {
            Self::Nvidia => "h264_nvenc",
            Self::Amd => "h264_amf",
            Self::IntelQuickSync => "h264_qsv",
            Self::WindowsMediaFoundation => "h264_mf",
            Self::LinuxVaapi(_) => "h264_vaapi",
            Self::LinuxV4l2M2m => "h264_v4l2m2m",
            Self::RockchipMpp => "h264_rkmpp",
            Self::AppleVideoToolbox => "h264_videotoolbox",
            Self::Cpu => "libx264",
            Self::VideoCopy => "copy",
        }
    }
}

#[derive(PartialEq)]
struct Executable {
    path: PathBuf,
    modified: SystemTime,
    len: u64,
}

impl Executable {
    fn identify(path: &Path) -> Option<Self> {
        // A bare PATH lookup may select a different binary on the next run.
        if !path.is_absolute() {
            return None;
        }
        let metadata = path.metadata().ok()?;
        Some(Self {
            path: path.to_owned(),
            modified: metadata.modified().ok()?,
            len: metadata.len(),
        })
    }
}

struct ProbeResult {
    executable: Executable,
    encoder: AccelType,
    checked: Instant,
}

// Only one process-wide FFmpeg is configured. Serialize cold probes to avoid
// opening multiple temporary hardware sessions when a batch starts together.
static PROBE: Mutex<Option<ProbeResult>> = Mutex::new(None);

pub(super) fn invalidate_probe(failed: AccelType) {
    let mut entry = PROBE.lock().unwrap_or_else(|error| error.into_inner());
    if entry.as_ref().is_some_and(|hit| hit.encoder == failed) {
        *entry = None;
    }
}

pub(super) fn video_encoder(ffmpeg_path: &Path, video_bitrate: u32) -> Result<AccelType> {
    if video_bitrate == 0 {
        return Ok(AccelType::VideoCopy);
    }
    let Some(executable) = Executable::identify(ffmpeg_path) else {
        return detect_acceleration(ffmpeg_path);
    };
    let mut entry = PROBE.lock().unwrap_or_else(|error| error.into_inner());
    if let Some(hit) = entry.as_ref()
        && hit.executable == executable
        && hit.checked.elapsed()
            < Duration::from_secs(if hit.encoder == AccelType::Cpu {
                30
            } else {
                300
            })
    {
        return Ok(hit.encoder);
    }
    let encoder = detect_acceleration(ffmpeg_path)?;
    *entry = Some(ProbeResult {
        executable,
        encoder,
        checked: Instant::now(),
    });
    Ok(encoder)
}

#[cfg(target_os = "linux")]
fn render_nodes() -> Vec<u32> {
    let mut nodes = std::fs::read_dir("/dev/dri")
        .into_iter()
        .flatten()
        .filter_map(|item| {
            item.ok()?
                .file_name()
                .to_str()?
                .strip_prefix("renderD")?
                .parse()
                .ok()
        })
        .collect::<Vec<u32>>();
    nodes.sort_unstable();
    nodes.truncate(8);
    nodes
}

fn detect_acceleration(ffmpeg_path: &Path) -> Result<AccelType> {
    let output = run_ffmpeg(
        ffmpeg_path,
        &["-hide_banner".to_string(), "-encoders".to_string()],
        Duration::from_secs(30),
    )?;

    if !output.status.success() {
        bail!("FFmpeg could not enumerate its encoders");
    }
    let list = String::from_utf8_lossy(&output.stdout);
    let candidates = [
        AccelType::Nvidia,
        AccelType::Amd,
        AccelType::IntelQuickSync,
        #[cfg(target_os = "windows")]
        AccelType::WindowsMediaFoundation,
        #[cfg(target_os = "macos")]
        AccelType::AppleVideoToolbox,
    ]
    .into_iter();
    #[cfg(target_os = "linux")]
    let candidates = candidates
        .chain(render_nodes().into_iter().map(AccelType::LinuxVaapi))
        .chain([AccelType::LinuxV4l2M2m, AccelType::RockchipMpp]);
    for candidate in candidates.chain([AccelType::Cpu]) {
        if lists_encoder(&list, candidate.encoder()) && probe_ffmpeg_encoder(ffmpeg_path, candidate)
        {
            return Ok(candidate);
        }
    }
    bail!("FFmpeg is installed but no usable H.264 encoder passed the runtime probe")
}

fn lists_encoder(list: &str, encoder: &str) -> bool {
    list.lines()
        .any(|line| line.split_whitespace().nth(1) == Some(encoder))
}

fn probe_ffmpeg_encoder(ffmpeg_path: &Path, accel: AccelType) -> bool {
    run_ffmpeg(ffmpeg_path, &probe_arguments(accel), Duration::from_secs(8))
        .is_ok_and(|output| output.status.success())
}

fn probe_arguments(accel: AccelType) -> Vec<String> {
    let mut args: Vec<String> = [
        "-hide_banner",
        "-loglevel",
        "error",
        "-nostdin",
        "-f",
        "lavfi",
        "-i",
        "color=c=black:s=1280x720:r=30",
        "-frames:v",
        "3",
        "-an",
        "-c:v",
        accel.encoder(),
    ]
    .into_iter()
    .map(str::to_owned)
    .collect();
    push_accel_encode_args(&mut args, accel);
    args.extend(["-f", "null", "-"].into_iter().map(str::to_owned));
    args
}

/// Appends the hardware-acceleration specific arguments (device init, frame
/// upload filters, encoder presets) for a real transcode run.
pub(super) fn push_accel_encode_args(args: &mut Vec<String>, accel: AccelType) {
    match accel {
        AccelType::Nvidia => args.extend([
            "-preset".to_string(),
            "p4".to_string(),
            "-rc".to_string(),
            "vbr".to_string(),
        ]),
        AccelType::Cpu => args.extend(["-preset".to_string(), "medium".to_string()]),
        AccelType::WindowsMediaFoundation => args.extend([
            "-hw_encoding".to_string(),
            "1".to_string(),
            "-vf".to_string(),
            "format=nv12".to_string(),
        ]),
        AccelType::LinuxVaapi(node) => args.extend([
            "-vaapi_device".to_string(),
            format!("/dev/dri/renderD{node}"),
            "-vf".to_string(),
            "format=nv12,hwupload".to_string(),
        ]),
        AccelType::IntelQuickSync => args.extend(["-vf".to_string(), "format=nv12".to_string()]),
        AccelType::LinuxV4l2M2m | AccelType::RockchipMpp => {
            args.extend(["-vf".to_string(), "format=nv12".to_string()])
        }
        AccelType::AppleVideoToolbox => args.extend(["-allow_sw".to_string(), "0".to_string()]),
        AccelType::Amd | AccelType::VideoCopy => {}
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn encoder_listing_matches_names_not_descriptions_or_prefixes() {
        let list =
            " V..... h264_nvenc NVIDIA encoder\n V..... libx264 H.264 / h264_qsv compatible\n";
        assert!(lists_encoder(list, "h264_nvenc"));
        assert!(!lists_encoder(list, "h264"));
        assert!(!lists_encoder(list, "h264_qsv"));
    }

    #[test]
    fn probes_use_real_conversion_settings_and_supported_frame_size() {
        for accel in [
            AccelType::Nvidia,
            AccelType::Amd,
            AccelType::IntelQuickSync,
            AccelType::WindowsMediaFoundation,
            AccelType::LinuxVaapi(129),
            AccelType::LinuxV4l2M2m,
            AccelType::RockchipMpp,
            AccelType::AppleVideoToolbox,
            AccelType::Cpu,
        ] {
            let args = probe_arguments(accel);
            let mut conversion = Vec::new();
            push_accel_encode_args(&mut conversion, accel);
            assert!(
                args.iter()
                    .any(|arg| arg == "color=c=black:s=1280x720:r=30")
            );
            if !conversion.is_empty() {
                assert!(
                    args.windows(conversion.len())
                        .any(|part| part == conversion)
                );
            }
        }
        let args = probe_arguments(AccelType::AppleVideoToolbox);
        assert!(args.windows(2).any(|pair| pair == ["-allow_sw", "0"]));
        let args = probe_arguments(AccelType::WindowsMediaFoundation);
        assert!(args.windows(2).any(|pair| pair == ["-hw_encoding", "1"]));
        assert!(
            probe_arguments(AccelType::LinuxVaapi(129)).contains(&"/dev/dri/renderD129".into())
        );
    }

    #[test]
    fn stream_copy_does_not_require_any_h264_encoder() {
        assert_eq!(
            video_encoder(Path::new("/missing/ffmpeg"), 0)
                .unwrap()
                .encoder(),
            "copy"
        );
    }
}
