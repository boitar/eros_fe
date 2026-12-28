#!/usr/bin/env python3
"""Verify that an Android APK retains ONNX Runtime JNI classes in its DEX files."""

from __future__ import annotations

import dataclasses
import pathlib
import re
import sys
import zipfile

REQUIRED_DESCRIPTOR = b"Lai/onnxruntime/TensorInfo;"
ONNX_DESCRIPTOR_PATTERN = re.compile(rb"Lai/onnxruntime/[A-Za-z0-9_$/]+;")
DEX_ENTRY_PATTERN = re.compile(r"^classes(?:\d+)?\.dex$")


@dataclasses.dataclass(frozen=True)
class ApkOnnxDexCheckResult:
    apk_path: pathlib.Path
    dex_entries: tuple[str, ...]
    onnx_descriptors: frozenset[bytes]
    has_tensor_info: bool

    @property
    def onnx_class_count(self) -> int:
        return len(self.onnx_descriptors)


def _dex_sort_key(name: str) -> tuple[int, str]:
    if name == "classes.dex":
        return (1, name)
    match = re.fullmatch(r"classes(\d+)\.dex", name)
    return (int(match.group(1)) if match else 0, name)


def verify_apk_onnxruntime_dex(apk_path: pathlib.Path | str) -> ApkOnnxDexCheckResult:
    """Scan all root classes*.dex entries in an APK for ONNX Runtime descriptors."""
    path = pathlib.Path(apk_path)
    if not path.is_file():
        raise FileNotFoundError(f"APK not found: {path}")

    with zipfile.ZipFile(path, "r") as zf:
        dex_entries = tuple(
            sorted(
                (name for name in zf.namelist() if DEX_ENTRY_PATTERN.fullmatch(name)),
                key=_dex_sort_key,
            )
        )
        if not dex_entries:
            raise ValueError(f"APK {path.name} contains no classes*.dex entries")

        has_tensor_info = False
        onnx_descriptors: set[bytes] = set()
        for entry in dex_entries:
            data = zf.read(entry)
            if REQUIRED_DESCRIPTOR in data:
                has_tensor_info = True
            onnx_descriptors.update(ONNX_DESCRIPTOR_PATTERN.findall(data))

    if not has_tensor_info:
        raise ValueError(
            f"APK {path.name} is missing required ONNX Runtime descriptor "
            f"{REQUIRED_DESCRIPTOR.decode('ascii')} across {len(dex_entries)} DEX file(s) "
            f"(found {len(onnx_descriptors)} Lai/onnxruntime/ descriptors). "
            "Verify android/app/proguard-rules.pro and proguardFiles in android/app/build.gradle."
        )

    return ApkOnnxDexCheckResult(
        apk_path=path,
        dex_entries=dex_entries,
        onnx_descriptors=frozenset(onnx_descriptors),
        has_tensor_info=has_tensor_info,
    )


def main(argv: list[str] | None = None) -> int:
    args = sys.argv[1:] if argv is None else argv
    if not args:
        print(
            "Usage: verify_apk_onnxruntime_dex.py <apk_path> [<apk_path> ...]",
            file=sys.stderr,
        )
        return 2

    for raw_path in args:
        try:
            result = verify_apk_onnxruntime_dex(raw_path)
        except (FileNotFoundError, zipfile.BadZipFile, ValueError) as exc:
            print(f"ERROR: {exc}", file=sys.stderr)
            return 1
        print(
            f"APK {result.apk_path.name} | ONNX Runtime DEX OK | "
            f"classes*.dex={len(result.dex_entries)} | "
            f"Lai/onnxruntime/ descriptors={result.onnx_class_count} | "
            "TensorInfo=present"
        )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
