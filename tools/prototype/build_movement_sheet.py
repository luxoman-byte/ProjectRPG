#!/usr/bin/env python3
"""Build a labelled comparative contact sheet from real Godot sequence frames."""
from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont, ImageOps

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "screenshots/prototype_0_1"
SEQ = OUT / "movement_sequence"


def font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont:
    candidates = ["C:/Windows/Fonts/segoeuib.ttf" if bold else "C:/Windows/Fonts/segoeui.ttf",
                  "C:/Windows/Fonts/arialbd.ttf" if bold else "C:/Windows/Fonts/arial.ttf"]
    for path in candidates:
        try:
            return ImageFont.truetype(path, size)
        except OSError:
            pass
    return ImageFont.load_default()


def main() -> int:
    manifest = json.loads((OUT / "capture_manifest.json").read_text(encoding="utf-8"))
    meta = manifest["movement_sequence"]
    frames = sorted(SEQ.glob("frame_*.jpg"))
    if len(frames) != meta["total_frames"] or not frames:
        raise RuntimeError("sequence frame count mismatch")
    samples = {int(row["index"]): (row, pos, speed, leg) for row, pos, speed, leg in zip(
        meta["samples"], meta["sample_positions"], meta["sample_speeds"], meta["sample_legs"])}
    # Include the final three frames as well as the earlier evenly spaced ones.
    picks = [0, 4, 8, 12, 16, 20, 24, 28, 32, 36, 40, 44, 48, 49, 50, 51]
    cols, thumb_w, thumb_h, gap = 4, 464, 261, 14
    header_h, label_h = 76, 38
    rows = (len(picks) + cols - 1) // cols
    width = gap + cols * (thumb_w + gap)
    height = header_h + gap + rows * (thumb_h + label_h + gap)
    sheet = Image.new("RGB", (width, height), (16, 34, 40))
    draw = ImageDraw.Draw(sheet)
    draw.text((gap + 4, 12), "ProjectRPG — Playable Prototype 0.1 · реальная последовательность движения", font=font(27, True), fill=(245, 221, 156))
    draw.text((gap + 4, 48), f"Godot 4.8 · {meta['total_frames']} кадров · {meta['fps']:.0f} кадр/с · {meta['duration_s']:.1f} с · реальный viewport 1280×720 · не концепт-макет", font=font(17), fill=(178, 222, 219))
    leg_ru = {"to_portal": "к порталу", "return_to_start": "обратно", "to_water_edge": "к воде", "to_east_branch": "к восточной ветви", "to_central_plaza": "по центральной площади"}
    for slot, index in enumerate(picks):
        sample = samples.get(index)
        if sample is None:
            raise RuntimeError(f"missing manifest sample {index}")
        row, pos, speed, leg = sample
        col, rr = slot % cols, slot // cols
        x = gap + col * (thumb_w + gap)
        y = header_h + gap + rr * (thumb_h + label_h + gap)
        with Image.open(frames[index]) as im:
            tile = ImageOps.fit(im.convert("RGB"), (thumb_w, thumb_h), Image.Resampling.LANCZOS)
        sheet.paste(tile, (x, y))
        draw.rectangle((x, y + thumb_h, x + thumb_w - 1, y + thumb_h + label_h - 1), fill=(25, 62, 69))
        label = f"{index:02d}  ·  t = {index / meta['fps']:.1f} с  ·  {leg_ru.get(leg, leg)}"
        detail = f"Луна: ({pos[0]:.1f}, {pos[1]:.1f})  ·  {speed:.0f} ед/с"
        draw.text((x + 9, y + thumb_h + 4), label, font=font(15, True), fill=(250, 234, 195))
        draw.text((x + 9, y + thumb_h + 19), detail, font=font(13), fill=(185, 228, 224))
    target = SEQ / "MOVEMENT_SEQUENCE_SHEET.jpg"
    sheet.save(target, "JPEG", quality=92, optimize=True)
    print("SHEET", target.relative_to(ROOT), sheet.size, target.stat().st_size)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
