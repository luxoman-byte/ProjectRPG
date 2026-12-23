#!/usr/bin/env python3
"""Prepare a transparent character draft from a flat studio-background concept.

Existing local libraries only: Pillow, OpenCV GrabCut, NumPy. No learned matte
model, no rembg, no downloads. The source is opened read-only; the RGBA result
is a separate derivative draft. A uniform-background estimate initialises
GrabCut; a narrow soft edge and colour decontamination reduce grey fringes.

This is appropriate for the slate-background mage_concept_001. It is NOT a
general-purpose remover for arbitrary complex backgrounds.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def estimate_background(rgb: np.ndarray, border: int = 4) -> np.ndarray:
    """Median of the outside border; the source must have a clean studio rim."""
    samples = np.concatenate([
        rgb[:border].reshape(-1, 3), rgb[-border:].reshape(-1, 3),
        rgb[:, :border].reshape(-1, 3), rgb[:, -border:].reshape(-1, 3),
    ])
    return np.median(samples, axis=0).astype(np.float32)


def prepare(input_path: Path, output_path: Path, *, iterations: int, feather: float,
            low: float, high: float, trim: bool, pad: int,
            mask_out: Path | None, report_json: Path | None) -> dict:
    if feather <= 0:
        raise ValueError("feather sigma must be > 0")
    if not 0 <= low < high:
        raise ValueError("expected 0 <= low < high")
    original_hash = sha256_file(input_path)
    with Image.open(input_path) as image:
        source_mode = image.mode
        rgb_image = image.convert("RGB")
        rgb = np.asarray(rgb_image, dtype=np.float32)
    height, width = rgb.shape[:2]
    background = estimate_background(rgb)
    distance = np.sqrt(np.sum((rgb - background) ** 2, axis=2))
    # Definite rim is background. Close-to-rim colours are probable background;
    # strongly different colours are probable foreground. GrabCut refines them.
    labels = np.full((height, width), cv2.GC_PR_BGD, dtype=np.uint8)
    labels[distance > low] = cv2.GC_PR_FGD
    labels[distance > high] = cv2.GC_FGD
    labels[:3] = labels[-3:] = cv2.GC_BGD
    labels[:, :3] = labels[:, -3:] = cv2.GC_BGD
    # Very flat background regions between staff/wing/limbs must stay BG seeds.
    labels[distance <= max(2.0, low * 0.35)] = cv2.GC_BGD
    bgr = np.ascontiguousarray(rgb[..., ::-1].astype(np.uint8))
    bgd_model = np.zeros((1, 65), np.float64)
    fgd_model = np.zeros((1, 65), np.float64)
    cv2.grabCut(bgr, labels, None, bgd_model, fgd_model, iterations, cv2.GC_INIT_WITH_MASK)
    binary = np.isin(labels, [cv2.GC_FGD, cv2.GC_PR_FGD]).astype(np.uint8)

    # Keep substantive connected foreground pieces (main figure, staff, wings).
    count, components, stats, _ = cv2.connectedComponentsWithStats(binary, 8)
    areas = [(int(stats[i, cv2.CC_STAT_AREA]), i) for i in range(1, count)]
    areas.sort(reverse=True)
    if not areas:
        raise RuntimeError("GrabCut found no foreground; cutout not produced")
    largest = areas[0][0]
    kept = [i for area, i in areas if area >= max(24, int(largest * 0.002))]
    clean = np.isin(components, kept).astype(np.uint8)
    # A very small closing joins antialias pinholes without filling large gaps.
    clean = cv2.morphologyEx(clean, cv2.MORPH_CLOSE, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (3, 3)))
    # Remove isolated single-pixel noise.
    clean = cv2.morphologyEx(clean, cv2.MORPH_OPEN, np.ones((2, 2), np.uint8))
    softened = cv2.GaussianBlur(clean.astype(np.float32), (0, 0), sigmaX=feather, sigmaY=feather)
    # Do not let blur create a wide grey halo: clamp sub-2% spill to fully clear.
    softened[softened < 0.02] = 0
    alpha = np.clip(softened, 0.0, 1.0)

    # Colour decontamination for antialiased boundary pixels. Interior colours
    # remain untouched; the estimated original backdrop is removed only where
    # the reconstructed pixel is already substantially transparent.
    foreground = rgb.copy()
    partial = (alpha > 0.02) & (alpha < 0.995)
    a = np.clip(alpha[partial, None], 0.05, 1.0)
    foreground[partial] = np.clip((rgb[partial] - (1.0 - a) * background) / a, 0, 255)
    foreground[alpha <= 0.02] = background
    rgba = np.dstack([
        np.rint(foreground).astype(np.uint8), np.rint(alpha * 255.0).astype(np.uint8),
    ])
    rgba_image = Image.fromarray(rgba, "RGBA")
    output_path.parent.mkdir(parents=True, exist_ok=True)
    rgba_image.save(output_path, "PNG", optimize=True)
    saved = Image.open(output_path).convert("RGBA")
    bbox = saved.getchannel("A").getbbox()
    if bbox is None:
        raise RuntimeError("result alpha is empty")
    if trim:
        x0, y0, x1, y1 = bbox
        box = (max(0, x0 - pad), max(0, y0 - pad), min(width, x1 + pad), min(height, y1 + pad))
        rgba_image.crop(box).save(output_path.with_name(output_path.stem + "_TRIMMED.png"), "PNG", optimize=True)
    if mask_out is not None:
        mask_out.parent.mkdir(parents=True, exist_ok=True)
        Image.fromarray(np.rint(alpha * 255).astype(np.uint8), "L").save(mask_out)
    transparent = alpha <= 0.02
    semi = (alpha > 0.02) & (alpha < 0.995)
    report = {
        "status": "DRAFT_CUTOUT", "source_mode": source_mode,
        "source": str(input_path), "source_sha256": original_hash,
        "output": str(output_path), "output_sha256": sha256_file(output_path),
        "method": "estimated flat background -> seeded OpenCV GrabCut -> connected components -> soft alpha edge -> boundary colour decontamination",
        "parameters": {"grabcut_iterations": iterations, "gaussian_feather_sigma_px": feather,
                       "bg_distance_low": low, "bg_distance_high": high, "trim": trim, "pad": pad},
        "estimated_background_rgb": [round(float(x), 2) for x in background],
        "source_size": [width, height], "alpha_bbox_nonzero_xyxy": list(bbox),
        "components_total": int(count - 1), "components_kept": len(kept),
        "largest_component_area_px": largest,
        "foreground_fraction": round(float((~transparent).mean()), 5),
        "semi_transparent_fraction": round(float(semi.mean()), 5),
        "opaque_fraction": round(float((alpha >= 0.995).mean()), 5),
        "quality_note": "Machine cutout draft, not APPROVED art. Must be viewed on light/dark/colour backgrounds; fine glow/feather edge fidelity is limited.",
    }
    if report_json is not None:
        report_json.parent.mkdir(parents=True, exist_ok=True)
        report_json.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n")
    return report


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--input", required=True, type=Path, help="исходный PNG на однородном фоне (не изменяется)")
    parser.add_argument("--output", required=True, type=Path, help="новый RGBA PNG; существующий не перезаписывается")
    parser.add_argument("--iterations", type=int, default=6)
    parser.add_argument("--feather", type=float, default=0.75, help="sigma мягкого края альфы, px")
    parser.add_argument("--low", type=float, default=7.0, help="порог вероятного переднего плана от фона, RGB distance")
    parser.add_argument("--high", type=float, default=20.0, help="порог явного переднего плана от фона, RGB distance")
    parser.add_argument("--trim", action="store_true", help="дополнительно сохранить обрезанную копию <stem>_TRIMMED.png")
    parser.add_argument("--pad", type=int, default=8)
    parser.add_argument("--mask-out", type=Path)
    parser.add_argument("--report-json", type=Path)
    args = parser.parse_args()
    if args.output.exists():
        print(f"Отказ: результат уже существует и не будет перезаписан: {args.output}", file=sys.stderr)
        return 3
    if args.trim and args.output.with_name(args.output.stem + "_TRIMMED.png").exists():
        print("Отказ: TRIMMED-результат уже существует", file=sys.stderr)
        return 3
    try:
        report = prepare(args.input, args.output, iterations=args.iterations, feather=args.feather,
                         low=args.low, high=args.high, trim=args.trim, pad=args.pad,
                         mask_out=args.mask_out, report_json=args.report_json)
    except Exception as exc:
        print(f"Ошибка подготовки вырезки: {exc}", file=sys.stderr)
        return 1
    print(f"DRAFT_CUTOUT={report['output']}")
    print(f"ALPHA_BBOX={report['alpha_bbox_nonzero_xyxy']} foreground={report['foreground_fraction']:.2%} semi={report['semi_transparent_fraction']:.2%}")
    print(f"SHA256={report['output_sha256']}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
