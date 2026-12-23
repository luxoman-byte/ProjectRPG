#!/usr/bin/env python3
"""Prepare the small, selected runtime asset set for Playable Prototype 0.1.

Copies are explicit and provenance-preserving. Nothing under generated/ is
modified. Generated/draft art retains its earlier status; these copies are
DRAFT runtime resources for the prototype, not APPROVED/FINAL art.
"""
from __future__ import annotations

import hashlib
import json
import shutil
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
# Godot project root is client/, so runtime assets must be inside res://.
ASSETS = ROOT / "client" / "prototype_assets"


def sha(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def copy_record(src: Path, rel: str, status: str, origin: dict | None = None) -> dict:
    dst = ASSETS / rel
    dst.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(src, dst)
    if sha(src) != sha(dst):
        raise RuntimeError(f"copy hash mismatch: {src}")
    return {
        "path": rel.replace("\\", "/"), "status": status, "bytes": dst.stat().st_size,
        "sha256": sha(dst), "source_path": src.relative_to(ROOT).as_posix(),
        "source_sha256": sha(src), **(origin or {}),
    }


def make_portrait(cutout: Path) -> dict:
    side = 256
    top, bottom = np.array([42, 153, 166], dtype=np.float32), np.array([16, 63, 89], dtype=np.float32)
    t = np.linspace(0.0, 1.0, side, dtype=np.float32)[:, None, None]
    arr = np.rint(top[None, None, :] + (bottom - top)[None, None, :] * t).astype(np.uint8)
    arr = np.broadcast_to(arr, (side, side, 3)).copy()
    bg = Image.fromarray(arr, "RGB").convert("RGBA")
    # Soft radial light behind the face, then circular alpha.
    glow = Image.new("RGBA", (side * 2, side * 2), (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse((150, 80, 470, 400), fill=(123, 236, 222, 45))
    glow = glow.resize((side, side), Image.Resampling.LANCZOS)
    bg = Image.alpha_composite(bg, glow)
    mask = Image.new("L", (side, side), 0)
    ImageDraw.Draw(mask).ellipse((2, 2, side - 3, side - 3), fill=255)
    bg.putalpha(mask)
    with Image.open(cutout) as source:
        rgba = source.convert("RGBA").crop((300, 94, 600, 394)).resize((side, side), Image.Resampling.LANCZOS)
    rgba.putalpha(rgba.getchannel("A"))
    # Clip portrait paste to inner circle leaving a teal painted rim.
    inner = Image.new("L", (side, side), 0)
    ImageDraw.Draw(inner).ellipse((8, 8, side - 9, side - 9), fill=255)
    # Resize overlay to inner area with a little zoom on the face and centred eyes.
    rgba = rgba.resize((236, 236), Image.Resampling.LANCZOS).filter(ImageFilter.UnsharpMask(radius=0.7, percent=55, threshold=2))
    canvas = bg.copy()
    layer = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    layer.alpha_composite(rgba, (10, 6))
    layer.putalpha(Image.composite(layer.getchannel("A"), Image.new("L", (side, side), 0), inner))
    canvas = Image.alpha_composite(canvas, layer)
    dst = ASSETS / "ui" / "portrait_luna_round_draft.png"
    dst.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(dst, "PNG", optimize=True)
    return {
        "path": "ui/portrait_luna_round_draft.png", "status": "DRAFT_PROTOTYPE",
        "bytes": dst.stat().st_size, "sha256": sha(dst), "width": side, "height": side,
        "derived_from": cutout.relative_to(ROOT).as_posix(), "source_sha256": sha(cutout),
        "method": "Pillow crop(300,94,600,394) of existing RGBA cutout, LANCZOS downscale, mild unsharp, teal gradient backdrop, circular alpha; original untouched",
        "note": "Round UI portrait derivative. Cutout glow remains a known limitation of the DRAFT source.",
    }


def make_minimap(source: Path) -> dict:
    """A reduced version of the real test painting for the HUD radar frame."""
    side = 160
    canvas = Image.new("RGBA", (side, side), (7, 34, 42, 255))
    # Warm dark-teal disc, with subtle edge vignette; the map itself is real B3.
    mask = Image.new("L", (side, side), 0)
    ImageDraw.Draw(mask).ellipse((1, 1, side - 2, side - 2), fill=255)
    with Image.open(source) as image:
        small = image.convert("RGB").resize((side, 88), Image.Resampling.LANCZOS)
    small.putalpha(255)
    canvas.paste(small, (0, 36))
    canvas.putalpha(mask)
    # Fine navy-teal rim inside the disc, leaving outer pixels clean for UI frame.
    rim = ImageDraw.Draw(canvas)
    rim.ellipse((1, 1, side - 2, side - 2), outline=(21, 102, 108, 255), width=2)
    dst = ASSETS / "ui" / "minimap_green_plaza_draft.png"
    dst.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(dst, "PNG", optimize=True)
    return {
        "path": "ui/minimap_green_plaza_draft.png", "status": "DRAFT_PROTOTYPE",
        "bytes": dst.stat().st_size, "sha256": sha(dst), "width": side, "height": side,
        "derived_from": source.relative_to(ROOT).as_posix(), "source_sha256": sha(source),
        "method": "Real raw B3 resized to160x88 with LANCZOS, placed in a160px circular dark-teal HUD disc; no invented map geography",
        "note": "Minimap background only; live player and portal markers are drawn separately by the Godot HUD at runtime from real world coordinates.",
    }


def main() -> int:
    ASSETS.mkdir(exist_ok=True)
    raw = ROOT / "generated/environments/lab01_env_b_green_v3_20261223T164530Z_4c24eafc.png"
    cut = ROOT / "generated/mockups/visual_lab_01/character/CUTOUT_mage_concept_001_RGBA.png"
    manifest: dict = {
        "schema": "projectrpg.prototype_asset_provenance.v1",
        "stage": "ProjectRPG Playable Prototype 0.1",
        "note": "Only selected small resources copied from generated/. Art originally experimental; runtime uses DRAFT/CONCEPT derivatives, owner approval of final art is not implied.",
        "records": [],
    }
    src_copy = copy_record(raw, "environments/green_plaza_b3_source_1280x704.png", "CONCEPT",
                           {"note": "Byte-identical selected raw B3 clean environment, seed620203."})
    manifest["records"].append(src_copy)
    manifest["records"].append(copy_record(cut, "characters/luna_mage_cutout_draft.png", "DRAFT_PROTOTYPE",
                                           {"note": "Byte-identical RGBA cutout DRAFT; staff glow is dense/opaque, not final art."}))
    manifest["records"].append(make_portrait(cut))
    manifest["records"].append(make_minimap(raw))
    icons = [
        ("arcane_star", "arcane_star_original_128x128.png", "magic_skill_icon_001_20261223T161756Z_b112c2a1.png"),
        ("healing", "healing_128x128.png", "lab01_icon_healing_20261223T164857Z_00a7e25f.png"),
        ("arcane_shield", "arcane_shield_128x128.png", "lab01_icon_arcaneshield_20261223T164920Z_f9e99d03.png"),
        ("lightning", "lightning_128x128.png", "lab01_icon_lightning_20261223T164944Z_d8ff0a35.png"),
        ("teleportation", "teleportation_128x128.png", "lab01_icon_teleport_20261223T165007Z_982b92ed.png"),
    ]
    base = ROOT / "generated/mockups/visual_lab_01/icons"
    for name, fname, original in icons:
        ic = base / fname
        orig = ROOT / "generated/icons" / original
        manifest["records"].append(copy_record(ic, f"icons/{name}.png", "CONCEPT",
            {"production_status": "DRAFT runtime icon for Prototype 0.1", "original_generated_png": orig.relative_to(ROOT).as_posix(),
             "original_generated_sha256": sha(orig), "note": "Existing 128px derivative; not redrawn or approved as final."}))
    (ASSETS / "PROVENANCE.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n")
    for rec in manifest["records"]:
        print("ASSET", rec["status"], rec["path"], rec["bytes"], rec["sha256"][:16])
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
