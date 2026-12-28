#!/usr/bin/env python3
"""Unit tests for scripts/verify_apk_onnxruntime_dex.py and Android R8 config."""

from __future__ import annotations

import io
import pathlib
import re
import sys
import tempfile
import unittest
import zipfile
from contextlib import redirect_stderr, redirect_stdout

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent
if str(REPO_ROOT) not in sys.path:
    sys.path.insert(0, str(REPO_ROOT))

from scripts.verify_apk_onnxruntime_dex import (
    REQUIRED_DESCRIPTOR,
    main,
    verify_apk_onnxruntime_dex,
)


def _write_fake_apk(path: pathlib.Path, entries: dict[str, bytes]) -> pathlib.Path:
    with zipfile.ZipFile(path, "w", compression=zipfile.ZIP_DEFLATED) as zf:
        for name, content in entries.items():
            zf.writestr(name, content)
    return path


class VerifyApkOnnxRuntimeDexTest(unittest.TestCase):
    def test_passes_when_tensor_info_in_primary_dex(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            apk = _write_fake_apk(
                pathlib.Path(td) / "app-release.apk",
                {
                    "AndroidManifest.xml": b"manifest",
                    "classes.dex": (
                        b"dex\n039\x00"
                        b"Lai/onnxruntime/OrtEnvironment;\x00"
                        b"Lai/onnxruntime/OrtSession;\x00"
                        b"Lai/onnxruntime/TensorInfo;\x00"
                    ),
                },
            )
            result = verify_apk_onnxruntime_dex(apk)
            self.assertEqual(result.dex_entries, ("classes.dex",))
            self.assertTrue(result.has_tensor_info)
            self.assertEqual(result.onnx_class_count, 3)

    def test_passes_when_tensor_info_in_multidex_and_deduplicates(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            apk = _write_fake_apk(
                pathlib.Path(td) / "multidex-release.apk",
                {
                    "classes.dex": b"dex\n039\x00Lcom/honjow/fehviewer/MainActivity;\x00",
                    "classes2.dex": (
                        b"dex\n039\x00"
                        b"Lai/onnxruntime/OrtSession$Result;\x00"
                        b"Lai/onnxruntime/TensorInfo;\x00"
                    ),
                    "classes3.dex": (
                        b"dex\n039\x00"
                        b"Lai/onnxruntime/TensorInfo;\x00"
                        b"Lai/onnxruntime/OnnxTensor;\x00"
                    ),
                },
            )
            result = verify_apk_onnxruntime_dex(apk)
            self.assertEqual(result.dex_entries, ("classes.dex", "classes2.dex", "classes3.dex"))
            self.assertTrue(result.has_tensor_info)
            self.assertEqual(result.onnx_class_count, 3)

            stdout = io.StringIO()
            with redirect_stdout(stdout):
                exit_code = main([str(apk)])
            self.assertEqual(exit_code, 0)
            self.assertIn("ONNX Runtime DEX OK", stdout.getvalue())
            self.assertIn("classes*.dex=3", stdout.getvalue())
            self.assertIn("Lai/onnxruntime/ descriptors=3", stdout.getvalue())

    def test_fails_when_tensor_info_is_stripped(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            apk = _write_fake_apk(
                pathlib.Path(td) / "stripped-release.apk",
                {
                    "classes.dex": (
                        b"dex\n039\x00"
                        b"Lai/onnxruntime/OrtEnvironment;\x00"
                        b"Lai/onnxruntime/OrtSession;\x00"
                    ),
                },
            )
            with self.assertRaisesRegex(ValueError, re.escape(REQUIRED_DESCRIPTOR.decode("ascii"))):
                verify_apk_onnxruntime_dex(apk)

            stderr = io.StringIO()
            with redirect_stderr(stderr):
                exit_code = main([str(apk)])
            self.assertEqual(exit_code, 1)
            self.assertIn("TensorInfo", stderr.getvalue())

    def test_fails_when_apk_has_no_root_classes_dex(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            apk = _write_fake_apk(
                pathlib.Path(td) / "no-dex.apk",
                {
                    "AndroidManifest.xml": b"manifest",
                    "assets/classes.dex": REQUIRED_DESCRIPTOR,
                },
            )
            with self.assertRaisesRegex(ValueError, r"no classes\*\.dex"):
                verify_apk_onnxruntime_dex(apk)

    def test_android_proguard_configuration_preserves_onnxruntime(self) -> None:
        proguard_path = REPO_ROOT / "android" / "app" / "proguard-rules.pro"
        gradle_path = REPO_ROOT / "android" / "app" / "build.gradle"

        proguard_text = proguard_path.read_text(encoding="utf-8")
        self.assertIn("-keep class ai.onnxruntime.** { *; }", proguard_text)
        self.assertIn("-keep class com.microsoft.onnxruntime.** { *; }", proguard_text)
        self.assertIn(
            "-keepclasseswithmembernames class ai.onnxruntime.** { native <methods>; }",
            proguard_text,
        )

        gradle_text = gradle_path.read_text(encoding="utf-8")
        proguard_lines = re.findall(
            r"proguardFiles\s+getDefaultProguardFile\('proguard-android-optimize\.txt'\),\s*'proguard-rules\.pro'",
            gradle_text,
        )
        self.assertGreaterEqual(
            len(proguard_lines),
            2,
            "Both release and debug buildTypes must wire proguard-rules.pro",
        )


if __name__ == "__main__":
    unittest.main()
