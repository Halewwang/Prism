#!/usr/bin/env python3
"""Check the installed DMG layout using the project's existing dmg-builder."""
from pathlib import Path
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "node_modules/dmg-builder/vendor"))
from ds_store import DSStore
from mac_alias import Alias, kBookmarkPath


def require(condition: bool, message: str) -> None:
    if not condition:
        raise SystemExit(f"DMG layout verification failed: {message}")


if len(sys.argv) != 2:
    raise SystemExit("usage: verify-dmg-layout.py <mount-point>")

mount = Path(sys.argv[1])
require((mount / "Prism.app").is_dir(), "Prism.app directory missing")
require((mount / "Applications").is_symlink(), "Applications symlink missing")
require(os.readlink(mount / "Applications") == "/Applications", "Applications symlink target mismatch")
require((mount / ".background/install.png").is_file(), ".background/install.png missing")

with DSStore.open(str(mount / ".DS_Store"), "r") as store:
    bounds = store["."]["bwsp"]
    require(bounds["WindowBounds"] == "{{200, 200}, {640, 400}}", f"unexpected WindowBounds: {bounds['WindowBounds']!r}")
    require(bounds["ShowToolbar"] is False, "ShowToolbar must be False")
    require(bounds["ShowStatusBar"] is False, "ShowStatusBar must be False")
    require(bounds["ShowPathbar"] is False, "ShowPathbar must be False")
    require(store["."]["icvl"] == (b"type", b"icnv"), "icon view layout mismatch")
    require(store["Prism.app"]["Iloc"] == (175, 160), "Prism.app icon position mismatch")
    require(store["Applications"]["Iloc"] == (465, 160), "Applications icon position mismatch")
    options = store["."]["icvp"]
    require(options["backgroundType"] == 2, "backgroundType must be 2")
    require(options["iconSize"] == 112.0, "iconSize must be 112.0")
    background_path = Alias.from_bytes(options["backgroundImageAlias"]).target.posix_path
    require(background_path == "/.background/install.png", f"unexpected background alias path: {background_path!r}")
    require(store["."]["pBBk"][kBookmarkPath] == [".background", "install.png"], "bookmark path mismatch")

print("Installer layout verified: 640×400, local background, Prism → Applications.")
