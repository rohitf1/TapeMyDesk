#!/usr/bin/env python3
"""Materialize the TapeMyDesk sources on the two pinned upstream revisions."""
from pathlib import Path
from tempfile import TemporaryDirectory
import filecmp
import json
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[1]
OBS = ROOT / "obs-studio"
WS = OBS / "plugins/obs-websocket"


def git(repo, *args, **kwargs):
    return subprocess.run(["git", "-C", repo, *args], **kwargs)


def apply_patch(repo, name):
    patch = ROOT / "patches" / (name + ".patch")
    if git(repo, "apply", "--reverse", "--check", patch, capture_output=True).returncode == 0:
        return
    git(repo, "apply", "--check", patch, check=True)
    git(repo, "apply", patch, check=True)


def install_source(source, target):
    if target.exists():
        if filecmp.cmp(source, target, shallow=False):
            return
        raise SystemExit(f"Local changes at {target}. Reconcile this file with {source} before preparing again.")
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(source, target)


def prepare_branding():
    branding = ROOT / "native/branding"
    images = OBS / "frontend/forms/images/tapemydesk"
    catalog = OBS / "frontend/cmake/macos/Assets.xcassets"
    iconset = catalog / "TapeMyDesk.appiconset"
    # Use the same macOS icon sizes as the upstream Xcode project.
    contents = catalog / "AppIcon.appiconset/Contents.json"
    install_source(contents, iconset / "Contents.json")
    with TemporaryDirectory() as tmp:
        original = Path(tmp) / "tapemydesk.png"
        subprocess.run(["sips", "-s", "format", "png", branding / "tapemydesk.svg",
                        "--out", original], check=True, stdout=subprocess.DEVNULL)
        install_source(original, images / original.name)
        for spec in json.loads(contents.read_text())["images"]:
            pixels = int(spec["size"].split("x")[0]) * int(spec["scale"].removesuffix("x"))
            icon = Path(tmp) / spec["filename"]
            subprocess.run(["sips", "-z", str(pixels), str(pixels), original, "--out", icon],
                           check=True, stdout=subprocess.DEVNULL)
            install_source(icon, iconset / icon.name)
    for svg in sorted(branding.glob("tray-*.svg")):
        install_source(svg, images / svg.name)


def main():
    git(ROOT, "submodule", "update", "--init", "--recursive", "--depth", "1", "--jobs", "4", check=True)
    apply_patch(OBS, "obs-studio")
    apply_patch(WS, "obs-websocket")
    for source in sorted((ROOT / "native/obs-websocket").iterdir()):
        install_source(source, WS / "src" / source.name)
    prepare_branding()
    print("TapeMyDesk sources ready in", OBS)


if __name__ == "__main__":
    main()
