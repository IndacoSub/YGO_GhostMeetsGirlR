#!/usr/bin/env python3
"""Export an Android arm64 APK with smaller illustrations."""

import argparse
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import zipfile


PROJECT = Path(__file__).resolve().parents[1]
PORTRAITS_WITH_PIXEL_REGIONS = {"human_forms", "spiritual_forms"}


def limit_import(path, size):
    settings = path.read_text(encoding="utf-8")
    settings, count = re.subn(r"^process/size_limit=\d+$", f"process/size_limit={size}", settings, flags=re.MULTILINE)
    if count != 1:
        raise ValueError(f"Limite di importazione assente: {path.name}")
    path.write_text(settings, encoding="utf-8")


def stage_project(directory):
    stage = directory / "game"
    shutil.copytree(PROJECT, stage, ignore=shutil.ignore_patterns(
        ".godot", "exports", "tests", "tools", "midi", "__pycache__"))
    for metadata in (stage / "art" / "prologue").glob("*.png.import"):
        limit_import(metadata, 1024)
    for metadata in (stage / "art" / "battle" / "portraits").glob("*.png.import"):
        if metadata.name.removesuffix(".png.import") not in PORTRAITS_WITH_PIXEL_REGIONS:
            limit_import(metadata, 1024)
    limit_import(stage / "art" / "battle" / "arena" / "clearing.png.import", 1024)
    return stage


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=shutil.which("godot") or "godot")
    parser.add_argument("--release", action="store_true", help="firma l’APK con il keystore release di Godot")
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    variant = "release" if args.release else "debug"
    output = (args.output or PROJECT / "exports" / f"GhostMeetsGirl-Android-arm64-{variant}.apk").resolve()
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="gmg-android-", dir=output.parent) as temp:
        directory = Path(temp)
        project = stage_project(directory)
        android = directory / output.name
        engine = [args.godot, "--headless", "--path", str(project)]
        subprocess.run(engine + ["--editor", "--import", "--quit"], check=True)
        subprocess.run(engine + [f"--export-{variant}", "Android", str(android)], check=True)
        with zipfile.ZipFile(android) as archive:
            for name in ("AndroidManifest.xml", "lib/arm64-v8a/libgodot_android.so"):
                archive.getinfo(name)
            if invalid := archive.testzip():
                raise ValueError(f"Archivio APK danneggiato: {invalid}")
        android.replace(output)
    print(output)


if __name__ == "__main__":
    main()
