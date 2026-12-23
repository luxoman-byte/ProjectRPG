#!/usr/bin/env python3
"""Build labelled Pillow contact sheets for Visual Development Lab 1.0.

All inputs are drafts under generated/. These JPGs are review artifacts, not
game assets or approved art. No AI generation occurs here.
"""
from __future__ import annotations

import argparse
import json
import math
from pathlib import Path
from typing import Any, Iterable

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / "generated" / "mockups" / "visual_lab_01"
REPORT = ROOT / "generated" / "reports" / "visual_lab_01"
FONTS = Path(r"C:\Windows\Fonts")
SERIF_B = FONTS / "georgiab.ttf"
SANS = FONTS / "segoeui.ttf"
SANS_SB = FONTS / "seguisb.ttf"
SANS_B = FONTS / "segoeuib.ttf"
NAVY_TOP = (10, 27, 40)
NAVY_BOT = (19, 47, 61)
INK = (28, 59, 66)
CREAM = (255, 243, 214)
GOLD = (241, 198, 119)
GOLD_HI = (255, 229, 162)
CYAN = (104, 225, 218)
MUTED = (170, 194, 194)
REJECT = (232, 130, 116)
GOOD = (128, 230, 193)


def ft(size: int, path: Path = SANS) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(str(path), size)


def background(width: int, height: int) -> Image.Image:
    t = np.linspace(0, 1, height, dtype=np.float32)[:, None, None]
    top = np.array(NAVY_TOP, dtype=np.float32)[None, None, :]
    bottom = np.array(NAVY_BOT, dtype=np.float32)[None, None, :]
    arr = np.rint(top + (bottom - top) * t).astype(np.uint8)
    arr = np.broadcast_to(arr, (height, width, 3)).copy()
    return Image.fromarray(arr, "RGB")


def text(d: ImageDraw.ImageDraw, xy: tuple[float, float], s: str, size: int, fill: tuple = CREAM,
         path: Path = SANS, anchor: str = "la", spacing: int = 4) -> None:
    d.text(xy, s, font=ft(size, path), fill=fill, anchor=anchor, spacing=spacing)


def wrap(d: ImageDraw.ImageDraw, s: str, size: int, max_width: int, path: Path = SANS) -> list[str]:
    f = ft(size, path)
    out: list[str] = []
    for paragraph in s.split("\n"):
        line = ""
        for word in paragraph.split():
            candidate = (line + " " + word).strip()
            if d.textlength(candidate, font=f) <= max_width:
                line = candidate
            else:
                if line:
                    out.append(line)
                line = word
        out.append(line)
    return out


def rrect(d: ImageDraw.ImageDraw, box: tuple[float, float, float, float], radius: int, fill: tuple,
          outline: tuple | None = None, width: int = 1) -> None:
    d.rounded_rectangle(box, radius=radius, fill=fill, outline=outline, width=width)


def paste_rounded(canvas: Image.Image, img: Image.Image, xy: tuple[int, int], radius: int) -> None:
    w, h = img.size
    mask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, w - 1, h - 1), radius=radius, fill=255)
    copy = img.convert("RGBA")
    copy.putalpha(mask)
    canvas.paste(copy, xy, copy)


def save_jpeg(image: Image.Image, path: Path, quality: int = 92) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    image.convert("RGB").save(path, "JPEG", quality=quality, optimize=True, subsampling=0)
    print(f"SHEET_OK {path.name} {image.width}x{image.height}")


def header(d: ImageDraw.ImageDraw, width: int, title: str, subtitle: str, y: int = 34) -> None:
    # Decorative line-and-diamond rules frame the editorial header.
    text(d, (width / 2, y), title, 38, GOLD_HI, SERIF_B, anchor="mt")
    text(d, (width / 2, y + 52), subtitle, 18, MUTED, SANS, anchor="mt")
    cy = y + 21
    # Start outside the measured title text; long titles intentionally use only
    # the diamonds rather than allowing a rule to cross the lettering.
    half_title = d.textlength(title, font=ft(38, SERIF_B)) / 2
    inner = max(52, half_title + 24)
    side = max(inner + 120, 460)
    side = min(side, width / 2 - 24)
    for sign in (-1, 1):
        x0, x1 = width / 2 + sign * inner, width / 2 + sign * side
        if abs(x1 - x0) >= 38:
            d.line((min(x0, x1), cy, max(x0, x1), cy), fill=(132, 168, 165), width=1)
        cx = x0
        d.polygon([(cx, cy - 5), (cx + 5, cy), (cx, cy + 5), (cx - 5, cy)], fill=GOLD)


# ---------------------------------------------------------------------------
# ENVIRONMENT_VARIANTS.jpg
# ---------------------------------------------------------------------------

ENV_CRITERIA = ["Ракурс", "Нет горизонта", "Свободный центр", "Маршруты", "Масштаб построек",
                "Архитектура", "Арт-качество", "Цвет", "Место героя", "Пригодность HUD"]
# Visual judgement by the lead; independent reviewer notes are a separate check.
ENV_SCORES: dict[str, list[int]] = {
    "lab01_env_a_winter_v1": [2, 8, 2, 2, 2, 6, 7, 8, 3, 3],
    "lab01_env_a_winter_v2": [2, 9, 1, 1, 1, 6, 7, 8, 1, 2],
    "lab01_env_a_winter_v3": [1, 9, 1, 1, 1, 6, 7, 8, 1, 1],
    "lab01_env_b_green_v1": [5, 9, 6, 7, 7, 6, 7, 8, 7, 7],
    "lab01_env_b_green_v2": [8, 9, 5, 7, 6, 6, 7, 8, 6, 7],
    "lab01_env_b_green_v3": [8, 9, 8, 8, 8, 8, 8, 9, 8, 8],
    "lab01_env_c_blossom_v1": [7, 9, 6, 8, 7, 7, 8, 9, 6, 7],
    "lab01_env_c_blossom_v2": [7, 9, 5, 6, 3, 3, 9, 9, 5, 4],
    "lab01_env_c_blossom_v3": [9, 9, 9, 8, 8, 8, 9, 9, 8, 8],
}
SELECTED_ENV = {"lab01_env_a_winter_v1": "A", "lab01_env_b_green_v3": "B", "lab01_env_c_blossom_v3": "C"}
ENV_NOTES = {
    "lab01_env_a_winter_v1": "Лучший из слабых A: есть ступени, фонари, снег и тёплый свет. Но дверь-доминанта в центре, широкой площади нет, масштаб особняка подавляет героя.",
    "lab01_env_a_winter_v2": "Стена особняка с огромными окнами крупным планом. Городской площади и игровых маршрутов фактически нет; масштаб человека не считывается.",
    "lab01_env_a_winter_v3": "Почти симметричное крыльцо и гигантская дверь занимают центр. Это атмосферная иллюстрация входа, а не площадка для перемещения героя.",
    "lab01_env_b_green_v1": "Уютный замкнутый двор: много зелени, света и фактуры. Фонтан близок к оси героя, обзор мягче и более иллюстративный; маршруты читаются хуже, чем у B3.",
    "lab01_env_b_green_v2": "Самый строгий top-down и ясная симметрия дорог. Но руинные колонны и ступени доминируют в центре; под героя остаётся трава/периферия, а не свободная площадь.",
    "lab01_env_b_green_v3": "ВЫБРАН ДЛЯ B. Высокий диагональный вид, широкая связная сеть светлых дорожек, читаемые вода, фонари и портал, сильная глубина. Минусы: декор под HUD и сказочный, а не строго «европейский» городок.",
    "lab01_env_c_blossom_v1": "Живописный цветущий сад с изогнутой дорогой и павильоном. Красиво и достаточно высоко, но это скорее сад/променад, чем широкая центральная городская площадь.",
    "lab01_env_c_blossom_v2": "Очень красивая цветущая аллея крупным планом. Мало городской архитектуры, доминируют стволы/кроны и бордюр; масштаб и HUD-пригодность слабее.",
    "lab01_env_c_blossom_v3": "ВЫБРАН ДЛЯ C. Максимально свободная светлая площадь, ясные широкие маршруты, цельная бирюзово-золотая палитра на сакуре. Минусы: крыши читаются как восточные/азиатские павильоны, а не European; крупный декор вверху справа конкурирует с HUD.",
}


def sheet_environments() -> None:
    records = {r["asset_id"]: r for r in json.loads((REPORT / "generated_assets.json").read_text(encoding="utf-8"))["records"]}
    width = 1980
    margin, gap = 36, 20
    cell_w = (width - margin * 2 - gap * 2) // 3
    image_h = round(cell_w * 704 / 1280)
    card_h = 520
    top = 128
    height = top + 3 * card_h + 2 * gap + 100
    sheet = background(width, height)
    d = ImageDraw.Draw(sheet)
    header(d, width, "ENVIRONMENT VARIANTS  ·  3 × 3 CONCEPTS",
           "Visual Development Lab 1.0  ·  SDXL Base 1.0  ·  1280×704  ·  оценки 0–10  ·  приоритет — игровая читаемость, не только красота")
    for i, (asset_id, scores) in enumerate(ENV_SCORES.items()):
        row, col = divmod(i, 3)
        x = margin + col * (cell_w + gap)
        y = top + row * (card_h + gap)
        selected = asset_id in SELECTED_ENV
        outline = GOLD if selected else (61, 93, 104)
        rrect(d, (x, y, x + cell_w, y + card_h), 18, (18, 43, 55), outline, 3 if selected else 1)
        rec = records[asset_id]
        img = Image.open(ROOT / rec["source_png"]).convert("RGB").resize((cell_w - 16, image_h - 9), Image.Resampling.LANCZOS)
        # The 16 px horizontal and 9 px vertical inset preserve the 1280:704 ratio within rounding.
        paste_rounded(sheet, img, (x + 8, y + 8), 13)
        if selected:
            rrect(d, (x + 16, y + 18, x + 175, y + 49), 12, (15, 55, 63), GOLD, 2)
            text(d, (x + 95.5, y + 33), f"ВЫБРАН · {SELECTED_ENV[asset_id]}", 15, GOLD_HI, SANS_B, anchor="mm")
        else:
            rrect(d, (x + 16, y + 18, x + 131, y + 49), 12, (62, 35, 42), (221, 139, 127), 2)
            text(d, (x + 73.5, y + 33), "ОТКЛОНЁН", 15, (255, 207, 193), SANS_B, anchor="mm")
        title = asset_id.replace("lab01_env_", "").replace("_", " ").upper()
        text(d, (x + 14, y + image_h + 8), title, 17, GOLD_HI, SANS_B)
        avg = sum(scores) / len(scores)
        text(d, (x + cell_w - 14, y + image_h + 8), f"{avg:.1f} / 10", 19, GOOD if selected else (224, 205, 180), SANS_B, anchor="ra")
        meta = f"seed {rec['seed']}  ·  {rec['generation_seconds']:.2f} с"
        text(d, (x + 14, y + image_h + 32), meta, 14, (131, 193, 192), SANS)
        # Small score strip, ten cells.
        bx, by = x + 14, y + image_h + 56
        bw = (cell_w - 28 - 9 * 4) // 10
        for j, score in enumerate(scores):
            colr = (117, 218, 198) if score >= 8 else ((231, 190, 110) if score >= 6 else (222, 128, 113))
            rrect(d, (bx + j * (bw + 4), by, bx + j * (bw + 4) + bw, by + 23), 5, (26, 57, 68))
            text(d, (bx + j * (bw + 4) + bw / 2, by + 12), str(score), 15, colr, SANS_B, anchor="mm")
        lines = wrap(d, ENV_NOTES[asset_id], 15, cell_w - 28)
        for k, line in enumerate(lines[:3]):
            text(d, (x + 14, y + image_h + 87 + k * 18), line, 15, (229, 235, 223))
    fy = height - 83
    d.line((margin, fy, width - margin, fy), fill=(72, 111, 119), width=1)
    text(d, (margin, fy + 12), "Критерии слева направо: ракурс · нет горизонта · свободный центр · маршруты · масштаб построек · архитектура · арт-качество · цвет · место героя · пригодность HUD.", 15, MUTED)
    text(d, (margin, fy + 36), "Оценки субъективны и обоснованы видимым содержимым. Все девять PNG сохранены как CONCEPT; A1 выбран лишь как лучший экспериментальный среди неудачных A. Статус APPROVED не присвоен.", 15, GOLD)
    save_jpeg(sheet, ART / "ENVIRONMENT_VARIANTS.jpg")


# ---------------------------------------------------------------------------
# SKILL_ICONS_COMPARISON.jpg
# ---------------------------------------------------------------------------

ICONS = [
    ("arcane_star_original", "ARCANE STAR", "исходная магия · 1024²", "УСЛОВНО ПРИГОДНА", 8),
    ("fireball", "FIREBALL · огонь", "новая · 1024²", "НЕ ИКОНКА", 3),
    ("ice_lance", "ICE LANCE · лёд", "новая · 1024²", "НЕ ИКОНКА", 3),
    ("healing", "HEALING · исцеление", "новая · 1024²", "УСЛОВНО", 6),
    ("arcane_shield", "ARCANE SHIELD", "новая · 1024²", "ПРИГОДНА В МАКЕТ", 7),
    ("lightning", "LIGHTNING · молния", "новая · 1024²", "ПРИГОДНА В МАКЕТ", 7),
    ("teleportation", "TELEPORTATION", "новая · 1024²", "ПРИГОДНА В МАКЕТ", 8),
]


def sheet_icons() -> None:
    manifest = {r["slug"]: r for r in json.loads((ART / "icons" / "icons_derivatives.json").read_text(encoding="utf-8"))["records"] if r["size"] == 128}
    width = 2100
    margin, gap = 34, 13
    cols = 7
    cell_w = (width - 2 * margin - (cols - 1) * gap) // cols
    top = 122
    card_h = 686
    height = top + card_h + 128
    sheet = background(width, height)
    d = ImageDraw.Draw(sheet)
    header(d, width, "SKILL ICONS COMPARISON  ·  ИСХОДНАЯ + 6 НОВЫХ КАНДИДАТОВ",
           "Единый fantasy anime стиль? · различимость способностей и цвета · читаемость 64–72 px · контраст · без текста и встроенного UI")
    for i, (slug, title, sub, verdict, score) in enumerate(ICONS):
        x = margin + i * (cell_w + gap)
        y = top
        good = "ПРИГОДНА" in verdict or "УСЛОВНО" in verdict
        bad = verdict == "НЕ ИКОНКА"
        accent = REJECT if bad else (GOLD if "УСЛОВНО" in verdict else GOOD)
        rrect(d, (x, y, x + cell_w, y + card_h), 18, (18, 43, 56), accent if bad else (67, 104, 112), 2)
        rec = manifest[slug]
        meta = json.loads((ROOT / rec["file"]).with_suffix(".json").read_text(encoding="utf-8"))
        src = ROOT / meta["derivative_of"]  # original, never modify it
        big = Image.open(src).convert("RGB").resize((230, 230), Image.Resampling.LANCZOS)
        paste_rounded(sheet, big, (x + (cell_w - 230) // 2, y + 20), 22)
        # Thin inner accent like a review specimen mount.
        rrect(d, (x + (cell_w - 230) // 2, y + 20, x + (cell_w + 230) // 2, y + 250), 22, None, accent, 2)
        text(d, (x + cell_w / 2, y + 270), title, 21, GOLD_HI, SANS_B, anchor="mt")
        text(d, (x + cell_w / 2, y + 299), sub, 14, (142, 187, 188), SANS, anchor="mt")
        fv = ft(14, SANS_B)
        tw = int(d.textlength(verdict, font=fv)) + 26
        rrect(d, (x + (cell_w - tw) / 2, y + 327, x + (cell_w + tw) / 2, y + 357), 14, (23, 56, 66), accent, 1)
        text(d, (x + cell_w / 2, y + 342), verdict, 14, accent, SANS_B, anchor="mm")
        text(d, (x + cell_w / 2, y + 379), f"Оценка как иконки: {score} / 10", 15, CREAM, SANS_SB, anchor="mt")
        # Native-size samples, grouped in two rows so no icon is stretched.
        text(d, (x + 14, y + 420), "РЕАЛЬНЫЕ УМЕНЬШЕННЫЕ КОПИИ · LANCZOS", 11, (128, 197, 197), SANS_B)
        d.line((x + 14, y + 444, x + cell_w - 14, y + 444), fill=(61, 97, 107), width=1)
        a128 = Image.open(ROOT / manifest[slug]["file"]).convert("RGB")
        path96 = ART / "icons" / f"{slug}_96x96.png"
        path72 = ART / "icons" / f"{slug}_72x72.png"
        path64 = ART / "icons" / f"{slug}_64x64.png"
        i96, i72, i64 = (Image.open(p).convert("RGB") for p in (path96, path72, path64))
        # Row 1: 128 and 96 actual pixels. Row 2: 72 and 64 actual pixels.
        xr1 = x + (cell_w - (128 + 16 + 96)) // 2
        sheet.paste(a128, (xr1, y + 454)); sheet.paste(i96, (xr1 + 128 + 16, y + 470))
        text(d, (xr1 + 64, y + 584), "128 px", 12, MUTED, SANS, anchor="mt")
        text(d, (xr1 + 128 + 16 + 48, y + 568), "96 px", 12, MUTED, SANS, anchor="mt")
        xr2 = x + (cell_w - (72 + 18 + 64)) // 2
        sheet.paste(i72, (xr2, y + 604)); sheet.paste(i64, (xr2 + 72 + 18, y + 606))
        text(d, (xr2 + 36, y + 676), "72 px", 12, MUTED, SANS, anchor="mt")
        text(d, (xr2 + 72 + 18 + 32, y + 670), "64 px", 12, MUTED, SANS, anchor="mt")
    fy = height - 109
    d.line((margin, fy, width - margin, fy), fill=(72, 111, 119), width=1)
    text(d, (margin, fy + 12), "Цветовая дифференциация: огонь — оранжевый; лёд — голубой; лечение — зелёный/белый; щит — бирюзово-фиолетовый; молния — сине-фиолетовая; телепорт — маджента/циан; исходная — циан/золото.", 16, MUTED)
    text(d, (margin, fy + 38), "Главные дефекты: Fireball и Ice Lance — сюжетные иллюстрации персонажей, а не изолированные иконки; Healing — декоративный цветок в массивной рамке без ясного магического действия.", 16, (255, 185, 166))
    text(d, (margin, fy + 64), "Shield, Lightning и Teleport — абстрактные эмблемы, но узнаются в 72 px; на 64 px филигрань сливается. Fireball и Ice Lance сохранены как честно отклонённые CONCEPT и НЕ включены в HUD.", 16, GOLD)
    save_jpeg(sheet, ART / "SKILL_ICONS_COMPARISON.jpg")


# ---------------------------------------------------------------------------
# CHARACTER_SCALE_COMPARISON.jpg
# ---------------------------------------------------------------------------


def read_env_720(path: Path) -> Image.Image:
    arr = np.asarray(Image.open(path).convert("RGB"))
    return Image.fromarray(np.pad(arr, ((8, 8), (0, 0), (0, 0)), mode="reflect"), "RGB")


def make_test_bg(kind: str, size: tuple[int, int], env_path: Path | None) -> Image.Image:
    w, h = size
    if kind == "env" and env_path is not None:
        env = read_env_720(env_path)
        # Crop around the actual centre placement region of the recommended green courtyard.
        return env.crop((380, 168, 960, 630)).resize((w, h), Image.Resampling.LANCZOS)
    pairs = {
        "light": ((253, 246, 224), (226, 217, 190)),
        "dark": ((13, 31, 48), (32, 61, 80)),
        "colour": ((30, 151, 157), (96, 187, 138)),
    }
    top, bottom = pairs[kind]
    t = np.linspace(0, 1, h, dtype=np.float32)[:, None, None]
    arr = np.array(top, dtype=np.float32)[None, None, :] + (np.array(bottom, dtype=np.float32) - np.array(top, dtype=np.float32))[None, None, :] * t
    arr = np.broadcast_to(np.rint(arr).astype(np.uint8), (h, w, 3)).copy()
    rgb = Image.fromarray(arr, "RGB").convert("RGBA")
    # Subtle central pool of light helps separate stylised character silhouettes.
    glow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow, "RGBA")
    if kind == "light":
        gd.ellipse((w * 0.16, h * 0.05, w * 0.84, h * 0.95), fill=(255, 255, 255, 18))
    elif kind == "dark":
        gd.ellipse((w * 0.15, h * 0.02, w * 0.85, h * 0.90), fill=(102, 177, 186, 22))
    else:
        gd.ellipse((w * 0.2, h * 0.03, w * 0.8, h * 0.95), fill=(228, 255, 215, 16))
    rgb = Image.alpha_composite(rgb, glow)
    return rgb.convert("RGB")


def add_sprite_with_shadow(cell: Image.Image, cutout: Image.Image, body_height: int) -> None:
    w, h = cell.size
    cx = w * 0.5
    baseline = h * 0.72
    scale = body_height / 697.0
    side = int(round(768 * scale))
    spr = cutout.resize((side, side), Image.Resampling.LANCZOS)
    left = int(round(cx - 447.0 * scale))
    top = int(round(baseline - 744.0 * scale))
    base_rgba = cell.convert("RGBA")
    # Static soft contact shadow, scaled proportionally but kept legible.
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    a = np.zeros((h, w), dtype=np.float32)
    for rx, ry, op in [(32.0, 8.3, 0.31), (23.0, 6.1, 0.29), (14.0, 4.1, 0.20)]:
        rxx, ryy = rx * scale, ry * scale
        aa = op * np.exp(-0.5 * (((xx - cx) / rxx) ** 2 + ((yy - baseline + 0.5) / ryy) ** 2))
        a = 1.0 - (1.0 - a) * (1.0 - aa)
    shadow = np.zeros((h, w, 4), dtype=np.uint8)
    shadow[..., 0], shadow[..., 1], shadow[..., 2] = 9, 20, 33
    shadow[..., 3] = np.clip(a * 255, 0, 255).astype(np.uint8)
    base_rgba.alpha_composite(Image.fromarray(shadow, "RGBA"))
    base_rgba.alpha_composite(spr, (left, top))
    cell.paste(base_rgba.convert("RGB"))


def sheet_character() -> None:
    cutout = Image.open(ART / "character" / "CUTOUT_mage_concept_001_RGBA.png").convert("RGBA")
    env_path = ROOT / "generated" / "environments" / "lab01_env_b_green_v3_20261223T164530Z_4c24eafc.png"
    width, height = 1900, 1540
    sheet = background(width, height)
    d = ImageDraw.Draw(sheet)
    header(d, width, "CHARACTER SCALE COMPARISON  ·  mage_concept_001",
           "Прозрачный черновик вырезки · масштаб по телу, не по всему PNG · светлый / тёмный / цветной / выбранное окружение B3")
    margin = 34
    label_w = 178
    gap = 18
    cols = ["СВЕТЛЫЙ ФОН", "ТЁМНЫЙ ФОН", "ЦВЕТНОЙ ФОН", "ВЫБРАННОЕ ОКРУЖЕНИЕ · B3"]
    cell_w = (width - margin * 2 - label_w - 3 * gap) // 4
    cell_h = 284
    top = 190
    row_gap = 20
    for j, title in enumerate(cols):
        x = margin + label_w + j * (cell_w + gap)
        text(d, (x + cell_w / 2, 133), title, 18, GOLD_HI if j == 3 else (205, 224, 216), SANS_B, anchor="mt")
        d.line((x + 35, 164, x + cell_w - 35, 164), fill=GOLD if j == 3 else (106, 148, 151), width=2 if j == 3 else 1)
    bg_cache: dict[str, Image.Image] = {}
    for i, target in enumerate((90, 100, 115, 130)):
        y = top + i * (cell_h + row_gap)
        rrect(d, (margin, y, margin + label_w - 1, y + cell_h - 1), 18, (17, 43, 55), (82, 120, 126), 1)
        text(d, (margin + label_w / 2, y + 72), f"{target} px", 36, GOLD_HI, SERIF_B, anchor="mm")
        text(d, (margin + label_w / 2, y + 116), "высота тела", 15, MUTED, SANS_SB, anchor="mm")
        text(d, (margin + label_w / 2, y + 143), f"спрайт целиком ≈ {round(target * 736 / 697)} px", 13, (130, 204, 202), SANS, anchor="mm")
        text(d, (margin + label_w / 2, y + 195), "без короны-шпиля,", 13, MUTED, SANS, anchor="mm")
        text(d, (margin + label_w / 2, y + 213), "крыльев и посоха", 13, MUTED, SANS, anchor="mm")
        for j, kind in enumerate(("light", "dark", "colour", "env")):
            x = margin + label_w + j * (cell_w + gap)
            key = f"{kind}:{target}"
            srcsize = (cell_w, cell_h - 26)  # reserve a caption strip below the scene
            if kind not in bg_cache:
                bg_cache[kind] = make_test_bg(kind, srcsize, env_path if kind == "env" else None)
            cell = bg_cache[kind].copy()
            add_sprite_with_shadow(cell, cutout, target)
            frame = Image.new("RGB", (cell_w, cell_h), (12, 34, 46))
            frame.paste(cell, (0, 0))
            fd = ImageDraw.Draw(frame)
            # Caption contrast strip makes the specimen readable but does not enlarge the sprite.
            fd.rectangle((0, cell_h - 26, cell_w, cell_h), fill=(12, 34, 46))
            cap = { "light": "Тёмный контур и тень читаются; волосы менее контрастны",
                    "dark": "Яркие крылья и посох; тёмный плащ частично сливается",
                    "colour": "Белые волосы и крылья выделяются; плащ близок к фону",
                    "env": "B3: дорожка, зелень и вода; тень помогает постановке"}[kind]
            text(fd, (cell_w / 2, cell_h - 13), cap, 12, (211, 228, 221), SANS, anchor="mm")
            rrect(d, (x - 1, y - 1, x + cell_w, y + cell_h), 13, None, (217, 179, 107) if j == 3 else (65, 101, 110), 2 if j == 3 else 1)
            sheet.paste(frame, (x, y))
    fy = height - 92
    d.line((margin, fy, width - margin, fy), fill=(72, 111, 119), width=1)
    text(d, (margin, fy + 12), "Определение высоты: от макушки волос (≈y47 исходных 768 px) до нижней подошвы правого сапога (≈y744); корона-шпиль, крылья, посох, свечение и подпись не входят.", 17, MUTED)
    text(d, (margin, fy + 39), "Спрайт сохраняет исходные пропорции и прозрачность. Все четыре размера — производные DRAFT; mage_concept_001 остаётся неутверждённым кандидатом персонажа, а не игровым ассетом.", 17, GOLD)
    save_jpeg(sheet, ART / "CHARACTER_SCALE_COMPARISON.jpg")


# ---------------------------------------------------------------------------
# CUTOUT_EDGE_CHECK.jpg — extra evidence, not a replacement for required sheets.
# ---------------------------------------------------------------------------


def sheet_edges() -> None:
    cut = Image.open(ART / "character" / "CUTOUT_mage_concept_001_RGBA.png").convert("RGBA")
    width, height = 1800, 840
    sheet = background(width, height)
    d = ImageDraw.Draw(sheet)
    header(d, width, "CUTOUT EDGE CHECK  ·  mage_concept_001",
           "Один и тот же RGBA-черновик на светлом и тёмном фоне · увеличенные фрагменты 3× для контроля краёв")
    panels = [("КОРОНА / ВОЛОСЫ", (300, 50, 520, 250)), ("ПОСОХ / КРИСТАЛЛ", (23, 108, 250, 330)),
              ("КРЫЛО СПРАВА", (548, 38, 744, 260)), ("ПЛАЩ / КРАЙ", (590, 355, 748, 560)), ("НОГИ / САПОГИ", (350, 620, 550, 752))]
    y0 = 136
    card_w = 332
    gap = 18
    margin = (width - (card_w * len(panels) + gap * (len(panels) - 1))) // 2
    for i, (title, crop) in enumerate(panels):
        x = margin + i * (card_w + gap)
        rrect(d, (x, y0, x + card_w, y0 + 638), 17, (18, 43, 55), (78, 115, 122), 2)
        text(d, (x + card_w / 2, y0 + 16), title, 17, GOLD_HI, SANS_B, anchor="mt")
        piece = cut.crop(crop)
        scale = (card_w - 24) / piece.width
        resized = piece.resize((int(piece.width * scale), int(piece.height * scale)), Image.Resampling.LANCZOS)
        for k, (label, col) in enumerate([("СВЕТЛЫЙ", (245, 235, 208)), ("ТЁМНЫЙ", (18, 38, 54))]):
            py = y0 + 48 + k * 289
            tile = Image.new("RGBA", (card_w - 24, 259), col + (255,))
            # Fit and centre; keep aspect ratio. Long staff crop is taller, so allow vertical crop only via fit.
            rw, rh = resized.size
            if rh > 243:
                ratio = 243 / rh
                show = resized.resize((int(rw * ratio), 243), Image.Resampling.LANCZOS)
            else:
                show = resized
            tx = (tile.width - show.width) // 2
            ty = (tile.height - show.height) // 2
            tile.alpha_composite(show, (tx, ty))
            sheet.paste(tile.convert("RGB"), (x + 12, py))
            text(d, (x + 20, py + 8), label, 11, (44, 77, 80) if k == 0 else (198, 229, 222), SANS_B)
    fy = height - 51
    text(d, (width / 2, fy), "ВЫВОД: корона, волосы, перья крыла, плащ и сапоги сохраняют прозрачные мягкие края. Свечение посоха вырезано как плотная бирюзовая форма с недостаточной полупрозрачностью — DRAFT, не production-ready.", 17, GOLD, SANS_SB, anchor="mt")
    save_jpeg(sheet, ART / "CUTOUT_EDGE_CHECK.jpg")


# ---------------------------------------------------------------------------
# ALL_MOCKUPS_PREVIEW.jpg
# ---------------------------------------------------------------------------


def sheet_mockups() -> None:
    width, height = 1920, 804
    sheet = background(width, height)
    d = ImageDraw.Draw(sheet)
    header(d, width, "ALL MOCKUPS PREVIEW  ·  VISUAL DEVELOPMENT LAB 1.0",
           "Три статичных макета кадра 1280×720 · SDXL CONCEPT environment + DRAFT cutout + Pillow UI MOCKUP · это не игровой рендер")
    margin, gap = 36, 24
    cell_w = (width - 2 * margin - 2 * gap) // 3
    img_h = round(cell_w * 720 / 1280)
    top = 140
    entries = [("A_WINTER", "A · ЗИМНЯЯ ПЛОЩАДЬ", "Экспериментальный: площадь не читается", "4.3 / 10", REJECT),
               ("B_GREEN", "B · ЗЕЛЁНЫЙ ГОРОД", "РЕКОМЕНДОВАН условно: маршруты и глубина", "6.6 / 10", GOOD),
               ("C_BLOSSOM", "C · ЦВЕТУЩИЙ ГОРОД", "Сильная запасная тема: свободная площадь", "6.1 / 10", GOLD)]
    for i, (key, title, sub, score, accent) in enumerate(entries):
        x = margin + i * (cell_w + gap)
        y = top
        rrect(d, (x, y, x + cell_w, y + 466), 16, (18, 43, 55), accent if key != "A_WINTER" else (111, 132, 137), 3 if key != "A_WINTER" else 1)
        image = Image.open(ART / f"MOCKUP_{key}.png").convert("RGB").resize((cell_w - 14, img_h - 8), Image.Resampling.LANCZOS)
        paste_rounded(sheet, image, (x + 7, y + 7), 11)
        text(d, (x + 14, y + img_h + 8), title, 21, GOLD_HI, SANS_B)
        text(d, (x + cell_w - 14, y + img_h + 8), score, 23, accent, SANS_B, anchor="ra")
        text(d, (x + 14, y + img_h + 39), sub, 16, (219, 230, 220))
    fy = height - 102
    d.line((margin, fy, width - margin, fy), fill=(72, 111, 119), width=1)
    text(d, (margin, fy + 13), "Все три: 1280×720 · герой 105 px (тело) · x=640 (50%) · подошвы y=414 (57,5%) · одинаковый HUD-макет и масштаб героя · мягкая нарисованная тень.", 18, MUTED)
    text(d, (margin, fy + 42), "Итоговые оценки независимого Visual QA по 12 критериям задания; не приёмка владельца. Один и тот же интерфейс проверяет совместимость с тремя палитрами.", 18, GOLD)
    save_jpeg(sheet, ART / "ALL_MOCKUPS_PREVIEW.jpg")


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--preset", choices=["environment-variants", "skill-icons", "character-scale", "cutout-edges", "all-mockups", "all"], default="all")
    args = ap.parse_args()
    actions = {
        "environment-variants": sheet_environments, "skill-icons": sheet_icons,
        "character-scale": sheet_character, "cutout-edges": sheet_edges, "all-mockups": sheet_mockups,
    }
    for name, action in actions.items():
        if args.preset in (name, "all"):
            action()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
