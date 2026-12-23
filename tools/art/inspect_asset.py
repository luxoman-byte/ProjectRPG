#!/usr/bin/env python3
"""Read-only inventory/quality probe for ProjectRPG visual assets.

Uses only the already bundled Pillow and NumPy. Does not modify the inspected
image. Useful for format/size checks, alpha/trim checks and evidence JSON.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import sys
from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def inspect_image(path: Path) -> dict[str, Any]:
    with Image.open(path) as image:
        image.load()
        info: dict[str, Any] = {
            "path": str(path),
            "name": path.name,
            "format": image.format,
            "mode": image.mode,
            "width": image.width,
            "height": image.height,
            "bytes": path.stat().st_size,
            "sha256": sha256_file(path),
            "has_icc_profile": bool(image.info.get("icc_profile")),
        }
        rgba = np.asarray(image.convert("RGBA"), dtype=np.uint8)
        rgb = rgba[..., :3].astype(np.float32)
        alpha = rgba[..., 3]
        if "A" in image.getbands():
            visible = alpha > 0
            ys, xs = np.nonzero(visible)
            if xs.size:
                bbox = [int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1]
                trim_width, trim_height = bbox[2] - bbox[0], bbox[3] - bbox[1]
            else:
                bbox = None
                trim_width = trim_height = 0
            total = int(alpha.size)
            info["alpha"] = {
                "bbox_nonzero_xyxy": bbox,
                "trim_width": trim_width,
                "trim_height": trim_height,
                "fully_transparent_fraction": float(np.mean(alpha == 0)),
                "semi_transparent_fraction": float(np.mean((alpha > 0) & (alpha < 255))),
                "fully_opaque_fraction": float(np.mean(alpha == 255)),
                "min_alpha": int(alpha.min()),
                "max_alpha": int(alpha.max()),
                "total_pixels": total,
            }
            subject_rgb = rgb[alpha >= 250]
        else:
            subject_rgb = rgb.reshape(-1, 3)
        if subject_rgb.size:
            luma = (
                0.2126 * subject_rgb[:, 0]
                + 0.7152 * subject_rgb[:, 1]
                + 0.0722 * subject_rgb[:, 2]
            )
            info["luma"] = {
                "mean": round(float(luma.mean()), 2),
                "std": round(float(luma.std()), 2),
                "min": round(float(luma.min()), 2),
                "max": round(float(luma.max()), 2),
            }
        return info


def parse_expected(value: str) -> tuple[int, int]:
    try:
        width, height = value.lower().split("x", 1)
        result = (int(width), int(height))
    except (ValueError, TypeError) as exc:
        raise argparse.ArgumentTypeError("ожидается WxH, например 1280x720") from exc
    if result[0] <= 0 or result[1] <= 0:
        raise argparse.ArgumentTypeError("стороны должны быть положительными")
    return result


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("paths", nargs="+", help="изображения для read-only проверки")
    parser.add_argument("--expect", type=parse_expected, action="append", default=[],
                        help="допустимый размер WxH; можно повторять")
    parser.add_argument("--require-alpha", action="store_true",
                        help="требовать настоящий альфа-канал")
    parser.add_argument("--json-out", type=Path, help="записать отчёт JSON")
    parser.add_argument("--quiet", action="store_true")
    args = parser.parse_args()

    reports = []
    ok = True
    for name in args.paths:
        path = Path(name)
        if not path.is_file():
            print(f"[FAIL] нет файла: {path}", file=sys.stderr)
            ok = False
            continue
        try:
            report = inspect_image(path)
        except Exception as exc:  # Pillow raises several format-specific types.
            print(f"[FAIL] {path.name}: {exc}", file=sys.stderr)
            ok = False
            continue
        problems: list[str] = []
        if args.expect and (report["width"], report["height"]) not in args.expect:
            problems.append("размер не соответствует --expect")
        if args.require_alpha and "alpha" not in report:
            problems.append("нет альфа-канала")
        if "alpha" in report and report["alpha"]["max_alpha"] == 0:
            problems.append("альфа-канал полностью пустой")
        report["contract_problems"] = problems
        reports.append(report)
        if problems:
            ok = False
        if not args.quiet:
            line = (
                f"{'OK' if not problems else 'FAIL'} {path.name} | {report['format']} "
                f"{report['mode']} {report['width']}x{report['height']} | "
                f"{report['bytes']} bytes | sha256 {report['sha256'][:12]}…"
            )
            print(line)
            if "alpha" in report:
                a = report["alpha"]
                print(
                    "   alpha bbox={bbox} trim={trim_width}x{trim_height} "
                    "transparent={fully_transparent_fraction:.2%} "
                    "semi={semi_transparent_fraction:.2%} opaque={fully_opaque_fraction:.2%}".format(**a)
                )
            if report.get("luma"):
                print("   luma mean={mean} std={std} range={min}…{max}".format(**report["luma"]))
            for problem in problems:
                print(f"   [contract] {problem}", file=sys.stderr)
    if args.json_out:
        args.json_out.parent.mkdir(parents=True, exist_ok=True)
        args.json_out.write_text(
            json.dumps({"ok": ok, "expect": [f"{w}x{h}" for w, h in args.expect],
                        "reports": reports}, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8", newline="\n",
        )
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
