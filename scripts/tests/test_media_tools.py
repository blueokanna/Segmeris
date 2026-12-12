"""Packaging regressions that previously hid unavailable hardware encoders."""
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import bundle_ffmpeg as media


class EncoderInventoryTests(unittest.TestCase):
    def test_cpu_only_windows_bundle_is_rejected_even_if_descriptions_mention_gpu(self):
        old = " V....D libx264 H.264 encoder h264_nvenc\n V....D libx264rgb RGB\n"
        with self.assertRaisesRegex(media.MediaToolsError, "h264_nvenc"):
            media.verify_encoder_inventory(old, "Windows")

    def test_linux_package_must_keep_software_fallback(self):
        listing = "\n".join(f" V..... {name} encoder" for name in
                            ("h264_vaapi", "h264_qsv", "h264_v4l2m2m", "h264_nvenc"))
        with self.assertRaisesRegex(media.MediaToolsError, "libx264"):
            media.verify_encoder_inventory(listing, "Linux")
        encoders = media.verify_encoder_inventory(listing + "\n V....D libx264 H.264", "Linux")
        self.assertIn("h264_vaapi", encoders)

    def test_codec_header_download_requires_the_pinned_upstream(self):
        source = media.load_lock(media.DEFAULT_LOCK)["sources"]["nv-codec-headers"]
        for altered in (source["url"].replace("FFmpeg/", "other/"),
                        source["url"].rsplit("/", 1)[0] + "/master"):
            with self.assertRaises(media.MediaToolsError):
                media.trusted_source_url(altered, "nv-codec-headers")
