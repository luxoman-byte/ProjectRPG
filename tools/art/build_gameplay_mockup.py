#!/usr/bin/env python3
"""Compose Visual Development Lab 1.0 static gameplay game-frame MOCKUPS.

This is an illustrative Pillow composition, not a game renderer. It places
the cleaned CONCEPT character, a soft fake contact shadow and an original
vector-drawn UI MOCKUP over selected environment concepts. No game logic,
camera follow, animation, collision, physics or interactive controls exist.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
from pathlib import Path
from typing import Any, Iterable

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[2]
SS = 2
WIDTH, HEIGHT = 1280, 720
HOTKEYS = ["1", "2", "3", "4", "5"]

# Filled in main() from the manifest; editing these is a deliberate art choice.
OUTPUT_DIR = ROOT / "generated" / "mockups" / "visual_lab_01"
CUTOUT_PATH = OUTPUT_DIR / "character" / "CUTOUT_mage_concept_001_RGBA.png"
SOURCE_BY_ID: dict[str, str] = {}
PRIMARY_ICON = ROOT / "generated" / "icons" / "magic_skill_icon_001_20261223T161756Z_b112c2a1.png"

FONT_DIR = Path(r"C:\Windows\Fonts")
F_REG = FONT_DIR / "segoeui.ttf"
F_SEMI = FONT_DIR / "seguisb.ttf"
F_BOLD = FONT_DIR / "segoeuib.ttf"
F_SERIF = FONT_DIR / "georgiab.ttf"

INK = (24, 67, 75, 255)
INK_SOFT = (63, 95, 98, 255)
DARK_TEAL = (12, 43, 55, 255)
DEEP_INK = (8, 29, 40, 255)
GOLD = (211, 164, 87, 255)
GOLD_HI = (255, 232, 166, 255)
GOLD_DARK = (104, 69, 30, 255)
TEAL = (49, 188, 193, 255)
CYAN = (110, 232, 228, 255)
CREAM = (255, 247, 225, 255)
CREAM_LOW = (237, 217, 180, 255)

# Selection is based on gameplay suitability in the written evaluation, not
# simply the prettiest image. All three A variants were insufficient; A1 is
# retained as the least unsuitable experimental composition.
SELECTED = {
    "A_WINTER": ("lab01_env_a_winter_v1", "winter"),
    "B_GREEN": ("lab01_env_b_green_v3", "green"),
    "C_BLOSSOM": ("lab01_env_c_blossom_v3", "blossom"),
}
ICON_IDS = {
    "teleport": "lab01_icon_teleport",
    "shield": "lab01_icon_arcaneshield",
    "lightning": "lab01_icon_lightning",
    "healing": "lab01_icon_healing",
}
HERO_NAME = "Луна"
HERO_TITLE = "Хранительница звёзд"
CHARACTER_BODY_HEIGHT_SRC = 697.0   # hair crown of head y≈47 → lowest boot y≈744; excludes crown, wings, staff
CHARACTER_FEET_X_SRC = 447.0
CHARACTER_FEET_Y_SRC = 744.0
HERO_SCREEN_X = 640.0               # 50.0% of 1280
HERO_SCREEN_FEET_Y = 414.0          # 57.5% of 720
MAIN_BODY_HEIGHT = 105.0            # inside requested 100–115 px


def px(value: float) -> int:
    return int(round(value * SS))


def coords(values: Iterable[float]) -> tuple[int, ...]:
    return tuple(px(v) for v in values)


_FONTS: dict[tuple[Path, int], ImageFont.FreeTypeFont] = {}


def font(path: Path, size: float) -> ImageFont.FreeTypeFont:
    key = (path, round(size * 10))
    if key not in _FONTS:
        _FONTS[key] = ImageFont.truetype(str(path), px(size))
    return _FONTS[key]


def gradient_rgba(width: int, height: int, top: tuple[int, int, int],
                  bottom: tuple[int, int, int], horizontal: bool = False) -> Image.Image:
    t = np.linspace(0.0, 1.0, width if horizontal else height, dtype=np.float32)
    if horizontal:
        t = t[None, :, None]
    else:
        t = t[:, None, None]
    top_a = np.array(top, dtype=np.float32)[None, None, :]
    bot_a = np.array(bottom, dtype=np.float32)[None, None, :]
    rgb = np.rint(top_a + (bot_a - top_a) * t).astype(np.uint8)
    rgb = np.broadcast_to(rgb, (height, width, 3)).copy()
    alpha = np.full(rgb.shape[:2] + (1,), 255, dtype=np.uint8)
    return Image.fromarray(np.concatenate([rgb, alpha], axis=2), "RGBA")


def add_gradient_round(canvas: Image.Image, box: tuple[float, float, float, float], radius: float,
                       top: tuple[int, int, int], bottom: tuple[int, int, int],
                       horizontal: bool = False, outline: tuple | None = None, border: float = 1.0) -> None:
    x0, y0, x1, y1 = coords(box)
    w, h = x1 - x0, y1 - y0
    if w <= 0 or h <= 0:
        return
    grad = gradient_rgba(w, h, top, bottom, horizontal)
    mask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, w - 1, h - 1), radius=px(radius), fill=255)
    grad.putalpha(mask)
    canvas.alpha_composite(grad, (x0, y0))
    if outline is not None:
        d = ImageDraw.Draw(canvas, "RGBA")
        d.rounded_rectangle((x0, y0, x1 - 1, y1 - 1), radius=px(radius), outline=outline, width=max(1, px(border)))


def add_rounded_shadow(canvas: Image.Image, box: tuple[float, float, float, float], radius: float,
                       blur: float = 6.0, offset: tuple[float, float] = (0, 4),
                       color: tuple[int, int, int] = (7, 25, 36), opacity: int = 110) -> None:
    x0, y0, x1, y1 = coords(box)
    pad = int(math.ceil(blur * SS * 3.5)) + 2
    w, h = x1 - x0 + pad * 2, y1 - y0 + pad * 2
    mask = Image.new("L", (w, h), 0)
    ox, oy = px(offset[0]), px(offset[1])
    ImageDraw.Draw(mask).rounded_rectangle(
        (pad + ox, pad + oy, pad + ox + x1 - x0 - 1, pad + oy + y1 - y0 - 1),
        radius=px(radius), fill=opacity)
    mask = mask.filter(ImageFilter.GaussianBlur(blur * SS))
    solid = Image.new("RGBA", (w, h), color + (0,))
    solid.putalpha(mask)
    canvas.alpha_composite(solid, (x0 - pad, y0 - pad))


def txt(draw: ImageDraw.ImageDraw, x: float, y: float, value: str, size: float,
        color: tuple, font_path: Path = F_REG, anchor: str = "la",
        stroke: float = 0.0, stroke_fill: tuple | None = None) -> None:
    draw.text((px(x), px(y)), value, font=font(font_path, size), fill=color, anchor=anchor,
              stroke_width=px(stroke) if stroke else 0, stroke_fill=stroke_fill)


def ellipse(canvas: Image.Image, center: tuple[float, float], rx: float, ry: float | None = None,
            fill: tuple | None = None, outline: tuple | None = None, width: float = 1.0) -> None:
    ry = rx if ry is None else ry
    cx, cy = center
    ImageDraw.Draw(canvas, "RGBA").ellipse(coords((cx - rx, cy - ry, cx + rx, cy + ry)),
                                         fill=fill, outline=outline, width=max(1, px(width)))


def polygon(canvas: Image.Image, points: Iterable[tuple[float, float]], fill: tuple,
            outline: tuple | None = None, width: float = 1.0) -> None:
    ImageDraw.Draw(canvas, "RGBA").polygon([(px(x), px(y)) for x, y in points], fill=fill,
                                          outline=outline, width=max(1, px(width)))


def line(draw: ImageDraw.ImageDraw, points: Iterable[tuple[float, float]], fill: tuple,
         width: float = 1.0, joint: str | None = "curve") -> None:
    xy = [(px(x), px(y)) for x, y in points]
    if joint:
        draw.line(xy, fill=fill, width=max(1, px(width)), joint=joint)
    else:
        draw.line(xy, fill=fill, width=max(1, px(width)))


def paste_circle_icon(canvas: Image.Image, path: Path, cx: float, cy: float, diameter: float) -> None:
    d = px(diameter)
    icon = Image.open(path).convert("RGBA").resize((d, d), Image.Resampling.LANCZOS)
    mask = Image.new("L", (d, d), 0)
    ImageDraw.Draw(mask).ellipse((0, 0, d - 1, d - 1), fill=255)
    icon.putalpha(ImageChops.multiply(icon.getchannel("A"), mask))
    canvas.alpha_composite(icon, (px(cx) - d // 2, px(cy) - d // 2))


# ---------------------------------------------------------------------------
# HUD — original vector-drawn static mockup, drawn at 2× then downsampled.
# ---------------------------------------------------------------------------


def draw_hero_panel(canvas: Image.Image) -> None:
    d = ImageDraw.Draw(canvas, "RGBA")
    # Parchment/gilt status card behind the round portrait.
    add_rounded_shadow(canvas, (103, 20, 386, 123), 21, blur=7, offset=(0, 5), opacity=135)
    add_gradient_round(canvas, (108, 20, 386, 123), 21, (255, 251, 237), (238, 219, 183),
                       outline=GOLD_DARK, border=1.6)
    d.rounded_rectangle(coords((113, 25, 381, 118)), radius=px(17), outline=(239, 199, 119, 230), width=px(1.0))
    d.line(coords((143, 25, 174, 25)), fill=CYAN, width=px(1.4))
    # Title/name.
    txt(d, 128, 28, HERO_NAME, 28, INK, F_SERIF)
    txt(d, 131, 57, HERO_TITLE, 10.5, (61, 105, 108, 255), F_SEMI)
    # Level capsule.
    add_gradient_round(canvas, (312, 33, 371, 58), 12.5, (250, 211, 127), (186, 130, 62),
                       outline=GOLD_DARK, border=1.0)
    txt(d, 341.5, 45.4, "УР. 25", 12.5, (49, 42, 28, 255), F_BOLD, anchor="mm")
    # HP/MP bars.
    # Text colours were measured against the darkest/lightest gradient stops:
    # cream #FFFBEB is ≥4.7:1 on both (UI review follow-up, 2026-12-23).
    for y, top, bottom, label, value, width, height in [
        (72, (190, 72, 97), (128, 41, 76), "HP", "12 480 / 12 480", 231, 17),
        (94, (30, 122, 146), (17, 92, 128), "MP", "7 640 / 8 650", 204, 16),
    ]:
        bx0, bx1 = 128, 359
        d.rounded_rectangle(coords((bx0 - 1.5, y - 1.5, bx1 + 1.5, y + height + 1.5)), radius=px(height / 2 + 1.5),
                            fill=(47, 39, 32, 235), outline=GOLD_HI, width=px(1.2))
        fill_w = width
        add_gradient_round(canvas, (bx0, y, bx0 + fill_w, y + height), height / 2, top, bottom,
                           horizontal=True)
        # Gloss and inner stroke keep the bars warm rather than flat.
        d.line(coords((bx0 + 12, y + 3.1, bx0 + fill_w - 12, y + 3.1)), fill=(255, 255, 255, 85), width=px(1.2))
        txt(d, bx0 + 8, y + height / 2 + 0.3, label, 10.5, (255, 251, 235, 255), F_BOLD, anchor="lm",
            stroke=0.35, stroke_fill=(49, 34, 41, 160))
        txt(d, bx0 + width - 8, y + height / 2 + 0.3, value, 11.0, (255, 251, 235, 255), F_SEMI, anchor="rm",
            stroke=0.35, stroke_fill=(20, 36, 48, 170))
    # Portrait: a real crop of the cutout on a small painted teal backdrop.
    cx, cy = 62.0, 66.0
    add_rounded_shadow(canvas, (cx - 51, cy - 51, cx + 51, cy + 51), 51, blur=6, offset=(0, 4), opacity=145)
    ellipse(canvas, (cx, cy), 51, fill=None, outline=(255, 244, 199, 170), width=2.4)
    add_gradient_round(canvas, (cx - 50, cy - 50, cx + 50, cy + 50), 50, (255, 232, 159), (153, 96, 43),
                       outline=GOLD_DARK, border=1.4)
    ellipse(canvas, (cx, cy), 46.3, fill=(80, 53, 29, 255))
    add_gradient_round(canvas, (cx - 43, cy - 43, cx + 43, cy + 43), 43, (40, 151, 162), (16, 63, 89),
                       outline=GOLD_HI, border=1.3)
    with Image.open(CUTOUT_PATH) as raw:
        crop = raw.convert("RGBA").crop((300, 94, 600, 394))
    side = px(84)
    portrait = crop.resize((side, side), Image.Resampling.LANCZOS)
    mask = Image.new("L", (side, side), 0)
    ImageDraw.Draw(mask).ellipse((0, 0, side - 1, side - 2), fill=255)
    portrait.putalpha(ImageChops.multiply(portrait.getchannel("A"), mask))
    canvas.alpha_composite(portrait, (px(cx) - side // 2, px(cy) - side // 2))
    ellipse(canvas, (cx, cy), 42.3, outline=(155, 244, 235, 160), width=0.9)
    # Small jewels around the rim.
    for angle in range(0, 360, 45):
        a = math.radians(angle - 90)
        gx, gy = cx + math.cos(a) * 47.6, cy + math.sin(a) * 47.6
        ellipse(canvas, (gx, gy), 2.0 if angle in (0, 180) else 1.5,
                fill=(106, 237, 229, 255) if angle in (0, 180) else (255, 233, 158, 255))


def draw_quest_panel(canvas: Image.Image) -> None:
    d = ImageDraw.Draw(canvas, "RGBA")
    add_rounded_shadow(canvas, (20, 169, 273, 291), 15, blur=6, offset=(0, 4), opacity=105)
    add_gradient_round(canvas, (20, 170, 273, 291), 15, (255, 248, 227), (237, 216, 178),
                       outline=GOLD_DARK, border=1.5)
    d.rounded_rectangle(coords((25, 175, 268, 286)), radius=px(11), outline=(233, 194, 119, 200), width=px(0.9))
    # Two tabs; the active one joins the parchment below.
    for x0, x1, label, active in [(20, 137, "Задания", True), (134, 243, "Команда", False)]:
        add_rounded_shadow(canvas, (x0, 141, x1, 185), 13, blur=4, offset=(0, 2), opacity=90)
        if active:
            add_gradient_round(canvas, (x0, 141, x1, 185), 13, (255, 249, 230), (241, 222, 185),
                               outline=GOLD_DARK, border=1.4)
            txt(d, (x0 + x1) / 2, 160, label, 15.5, INK, F_BOLD, anchor="mm")
        else:
            add_gradient_round(canvas, (x0, 142, x1, 183), 12, (39, 113, 121), (20, 69, 86),
                               outline=(244, 209, 133), border=1.3)
            txt(d, (x0 + x1) / 2, 159.5, label, 14.5, (255, 239, 198), F_SEMI, anchor="mm")
    # Small original diamond seal.
    polygon(canvas, [(38, 188), (45, 195), (38, 202), (31, 195)], fill=(247, 207, 126), outline=GOLD_DARK, width=1)
    polygon(canvas, [(38, 191), (42, 195), (38, 199), (34, 195)], fill=(65, 188, 192))
    txt(d, 52, 188.2, "ТЕКУЩЕЕ ЗАДАНИЕ", 9.8, (132, 89, 38), F_BOLD)
    txt(d, 51, 204.0, "Первые шаги в городе", 15.0, INK, F_BOLD)
    txt(d, 37, 228.0, "Осмотрите центральную площадь", 11.2, INK_SOFT)
    txt(d, 37, 244.0, "и поговорите со смотрителем.", 11.2, INK_SOFT)
    txt(d, 37, 266.0, "Прогресс", 9.8, (132, 89, 38), F_SEMI, anchor="lm")
    d.rounded_rectangle(coords((105, 262.5, 226, 269.5)), radius=px(3.5), fill=(85, 75, 65, 150))
    add_gradient_round(canvas, (105, 262.5, 105 + 121 / 3, 269.5), 3.5, (103, 229, 214), (31, 156, 176), horizontal=True)
    txt(d, 252, 266.0, "1 / 3", 9.9, INK, F_BOLD, anchor="rm")


MINIMAP_THEMES: dict[str, dict[str, Any]] = {
    "winter": {"top": (117, 152, 185), "bottom": (44, 82, 124), "patch": (186, 218, 229, 120),
               "patch2": (105, 170, 186, 110), "road": (248, 233, 205), "edge": (114, 140, 164),
               "roof": (82, 107, 144), "roof_hi": (213, 183, 136), "dot": (142, 240, 234, 255)},
    "green": {"top": (77, 146, 123), "bottom": (28, 79, 76), "patch": (112, 190, 117, 150),
              "patch2": (42, 172, 157, 130), "road": (249, 230, 186), "edge": (108, 122, 99),
              "roof": (171, 98, 69), "roof_hi": (246, 200, 140), "dot": (125, 241, 225, 255)},
    "blossom": {"top": (134, 95, 135), "bottom": (66, 49, 95), "patch": (236, 154, 179, 125),
                "patch2": (120, 154, 190, 105), "road": (250, 226, 204), "edge": (122, 83, 110),
                "roof": (91, 120, 167), "roof_hi": (242, 191, 137), "dot": (137, 237, 231, 255)},
}


def draw_minimap(canvas: Image.Image, theme_name: str) -> None:
    d = ImageDraw.Draw(canvas, "RGBA")
    theme = MINIMAP_THEMES[theme_name]
    cx, cy = 1183.0, 98.0
    add_rounded_shadow(canvas, (cx - 81, cy - 81, cx + 81, cy + 81), 81, blur=8, offset=(0, 4), opacity=125)
    add_gradient_round(canvas, (cx - 80, cy - 80, cx + 80, cy + 80), 80, (255, 232, 156), (155, 99, 41),
                       outline=GOLD_DARK, border=1.5)
    ellipse(canvas, (cx, cy), 74, fill=(82, 52, 25, 255))
    add_gradient_round(canvas, (cx - 72, cy - 72, cx + 72, cy + 72), 72, (255, 222, 132), (185, 124, 53),
                       outline=DEEP_INK, border=1.1)
    # Beaded outer gold band.
    for i, angle in enumerate(range(0, 360, 15)):
        a = math.radians(angle)
        gx, gy = cx + 76.4 * math.cos(a), cy + 76.4 * math.sin(a)
        ellipse(canvas, (gx, gy), 1.55, fill=GOLD_HI if i % 2 == 0 else (118, 77, 36, 255))
    r = 69.3
    dmap = px(2 * r)
    map_im = gradient_rgba(dmap, dmap, theme["top"], theme["bottom"]).convert("RGBA")
    dm = ImageDraw.Draw(map_im, "RGBA")
    # Soft painted zones: tiny garden/snow/petal districts, not an actual map.
    for relx, rely, rw, rh, col in [
        (0.20, 0.27, 0.20, 0.15, theme["patch"]), (0.73, 0.22, 0.22, 0.16, theme["patch2"]),
        (0.72, 0.73, 0.27, 0.20, theme["patch"]), (0.25, 0.76, 0.22, 0.17, theme["patch2"]),
        (0.82, 0.48, 0.15, 0.26, theme["patch"]),
    ]:
        dm.ellipse((int((relx - rw / 2) * dmap), int((rely - rh / 2) * dmap),
                    int((relx + rw / 2) * dmap), int((rely + rh / 2) * dmap)), fill=col)
    # Broad pale paths converging on a round plaza.
    paths = [
        [(0.18, 0.07), (0.28, 0.25), (0.45, 0.38), (0.50, 0.50), (0.56, 0.64), (0.71, 0.82), (0.89, 0.92)],
        [(0.05, 0.72), (0.22, 0.66), (0.40, 0.56), (0.50, 0.50), (0.66, 0.40), (0.83, 0.32), (0.95, 0.25)],
        [(0.50, 0.50), (0.52, 0.30), (0.48, 0.08)],
    ]
    for path in paths:
        pts = [(int(x * dmap), int(y * dmap)) for x, y in path]
        dm.line(pts, fill=theme["edge"], width=int(dmap * 0.107), joint="curve")
        dm.line(pts, fill=theme["road"], width=int(dmap * 0.079), joint="curve")
        # Round endpoints soften the schematic ribbon.
        for x, y in (pts[0], pts[-1]):
            rad = int(dmap * 0.0395)
            dm.ellipse((x - rad, y - rad, x + rad, y + rad), fill=theme["road"])
    dm.ellipse((int(dmap * 0.35), int(dmap * 0.36), int(dmap * 0.64), int(dmap * 0.65)),
               fill=theme["edge"])
    dm.ellipse((int(dmap * 0.375), int(dmap * 0.385), int(dmap * 0.615), int(dmap * 0.625)),
               fill=theme["road"])
    dm.ellipse((int(dmap * 0.425), int(dmap * 0.435), int(dmap * 0.575), int(dmap * 0.575)),
               outline=theme["edge"], width=max(1, int(dmap * 0.008)))
    # Stylised buildings clustered at the perimeter.
    for relx, rely, ww, hh in [
        (0.19, 0.19, 0.095, 0.065), (0.29, 0.13, 0.07, 0.05), (0.77, 0.17, 0.11, 0.07),
        (0.86, 0.29, 0.07, 0.055), (0.80, 0.63, 0.09, 0.07), (0.11, 0.46, 0.075, 0.09),
        (0.25, 0.88, 0.10, 0.055), (0.78, 0.90, 0.085, 0.055), (0.65, 0.21, 0.06, 0.06),
    ]:
        x0, y0 = int((relx - ww / 2) * dmap), int((rely - hh / 2) * dmap)
        x1, y1 = int((relx + ww / 2) * dmap), int((rely + hh / 2) * dmap)
        dm.rounded_rectangle((x0, y0, x1, y1), radius=max(2, int(dmap * 0.02)), fill=theme["roof"])
        dm.line([(x0 + 3, y0 + 2), (x1 - 3, y0 + 2)], fill=theme["roof_hi"], width=max(1, int(dmap * 0.012)))
    # Tiny service dots, a few warm gold pins and the player arrow.
    for relx, rely, col, rad in [(0.33, 0.45, theme["dot"], 0.021), (0.66, 0.58, theme["dot"], 0.018),
                                  (0.45, 0.69, (255, 215, 111, 255), 0.024),
                                  (0.62, 0.32, (255, 151, 157, 255), 0.019)]:
        x, y, rr = relx * dmap, rely * dmap, rad * dmap
        dm.ellipse((x - rr, y - rr, x + rr, y + rr), fill=col, outline=(46, 52, 65, 210), width=max(1, int(dmap * 0.007)))
    mask = Image.new("L", (dmap, dmap), 0)
    ImageDraw.Draw(mask).ellipse((0, 0, dmap - 1, dmap - 1), fill=255)
    map_im.putalpha(mask)
    canvas.alpha_composite(map_im, (px(cx - r), px(cy - r)))
    ellipse(canvas, (cx, cy), r, outline=(255, 239, 175, 235), width=1.2)
    ellipse(canvas, (cx, cy), r + 3.1, outline=(92, 56, 25, 235), width=1.0)
    # A small dark cartouche keeps the north letter readable over the pale road.
    ellipse(canvas, (cx, cy - 51.5), 9.4, fill=(12, 45, 59, 220), outline=(255, 231, 164, 220), width=1.0)
    txt(d, cx, cy - 51.4, "С", 10.0, (255, 241, 193, 250), F_BOLD, anchor="mm")
    # Gold player arrow at the centre.
    polygon(canvas, [(cx, cy - 9), (cx + 7, cy + 8), (cx, cy + 4.6), (cx - 7, cy + 8)],
            fill=(255, 242, 178, 255), outline=(89, 62, 33, 255), width=1.1)
    polygon(canvas, [(cx, cy - 4.5), (cx + 3, cy + 4.6), (cx, cy + 2.1), (cx - 3, cy + 4.6)],
            fill=(51, 196, 198, 255))
    # Top and bottom finials.
    polygon(canvas, [(cx, 9), (cx + 8, 18), (cx, 27), (cx - 8, 18)], fill=(255, 223, 132), outline=GOLD_DARK, width=1.1)
    polygon(canvas, [(cx, 13.5), (cx + 4, 18), (cx, 22.5), (cx - 4, 18)], fill=(52, 200, 201))
    ellipse(canvas, (cx, 175), 4.1, fill=(44, 179, 187, 255), outline=(255, 232, 158, 255), width=1.1)
    # Three small service medallions beneath the map.
    for i, sx in enumerate((1144.0, 1183.0, 1222.0)):
        sy = 195.5
        add_rounded_shadow(canvas, (sx - 18, sy - 18, sx + 18, sy + 18), 18, blur=3, offset=(0, 2), opacity=115)
        add_gradient_round(canvas, (sx - 18, sy - 18, sx + 18, sy + 18), 18, (255, 224, 143), (153, 96, 43),
                           outline=GOLD_DARK, border=1.0)
        ellipse(canvas, (sx, sy), 14.4, fill=(18, 68, 82, 250), outline=(255, 234, 170, 225), width=1.0)
        glyph = (255, 235, 173, 255)
        if i == 0:  # envelope
            d.rounded_rectangle(coords((sx - 8, sy - 5.5, sx + 8, sy + 5.5)), radius=px(1.5), outline=glyph, width=px(1.4))
            line(d, [(sx - 7.5, sy - 4.8), (sx, sy + 1.0), (sx + 7.5, sy - 4.8)], fill=glyph, width=1.4, joint=None)
        elif i == 1:  # satchel
            d.arc(coords((sx - 5.5, sy - 9, sx + 5.5, sy + 1.5)), start=180, end=360, fill=glyph, width=px(1.5))
            d.rounded_rectangle(coords((sx - 8, sy - 3.5, sx + 8, sy + 8)), radius=px(3), outline=glyph, width=px(1.5))
            ellipse(canvas, (sx, sy + 1.7), 1.7, fill=glyph)
        else:  # settings gear
            ellipse(canvas, (sx, sy), 5.6, outline=glyph, width=1.6)
            for k in range(8):
                a = math.radians(k * 45)
                line(d, [(sx + math.cos(a) * 7, sy + math.sin(a) * 7),
                          (sx + math.cos(a) * 10, sy + math.sin(a) * 10)], fill=glyph, width=1.7, joint=None)
            ellipse(canvas, (sx, sy), 2.0, fill=glyph)
    # Notification belongs to the envelope, not to the settings gear.
    ellipse(canvas, (1155, 185), 4.1, fill=(239, 91, 105, 255), outline=(255, 238, 196, 255), width=1.0)


def draw_ability_button(canvas: Image.Image, icon: Path, cx: float, cy: float, hotkey: str,
                        cooldown: str | None = None) -> None:
    d = ImageDraw.Draw(canvas, "RGBA")
    add_rounded_shadow(canvas, (cx - 36, cy - 34, cx + 36, cy + 38), 36, blur=5, offset=(0, 3), opacity=135)
    add_gradient_round(canvas, (cx - 36, cy - 36, cx + 36, cy + 36), 36, (255, 238, 177), (173, 111, 45),
                       outline=(62, 39, 19, 255), border=1.4)
    add_gradient_round(canvas, (cx - 32, cy - 32, cx + 32, cy + 32), 32, (255, 246, 214), (197, 145, 74),
                       outline=(255, 245, 205, 235), border=1.0)
    ellipse(canvas, (cx, cy), 29.5, fill=(10, 37, 51, 255))
    paste_circle_icon(canvas, icon, cx, cy, 59.0)
    ellipse(canvas, (cx, cy), 29.5, outline=(38, 212, 211, 210), width=1.15)
    ellipse(canvas, (cx, cy), 33.2, outline=(92, 58, 25, 180), width=0.8)
    if cooldown:
        d.pieslice(coords((cx - 29.5, cy - 29.5, cx + 29.5, cy + 29.5)), start=-90, end=18,
                   fill=(7, 23, 39, 155))
    # Hotkey badge overlapping the upper-right rim.
    hx, hy = cx + 25.5, cy - 25.5
    ellipse(canvas, (hx, hy), 11.5, fill=DEEP_INK, outline=GOLD_HI, width=1.4)
    txt(d, hx, hy + 0.4, hotkey, 11.5, (255, 240, 187, 255), F_BOLD, anchor="mm")
    if cooldown:
        txt(d, cx, cy + 1, cooldown, 25, (255, 248, 217, 255), F_BOLD, anchor="mm",
            stroke=0.9, stroke_fill=(7, 29, 43, 220))


def sword_art(size: int = 168) -> Image.Image:
    """Original simplified golden sword emblem, drawn locally then rotated."""
    s = SS
    w = size * s
    layer = Image.new("RGBA", (w, w), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer, "RGBA")
    k = w / 168.0

    def pt(x: float, y: float) -> tuple[int, int]:
        return int(x * k), int(y * k)

    # Blade and highlights.
    blade = [pt(84, 10), pt(97, 34), pt(95, 105), pt(84, 119), pt(73, 105), pt(71, 34)]
    d.polygon(blade, fill=(255, 241, 184, 255), outline=(112, 72, 30, 255), width=max(1, int(1.6 * k)))
    d.polygon([pt(84, 13), pt(84, 110), pt(74, 103), pt(73, 34)], fill=(255, 250, 217, 255))
    d.polygon([pt(84, 13), pt(95, 35), pt(94, 104), pt(84, 115)], fill=(233, 175, 82, 255))
    d.line([pt(84, 21), pt(84, 108)], fill=(143, 94, 39, 255), width=max(1, int(1.3 * k)))
    # Warm shadow on lower blade.
    d.line([pt(76, 40), pt(75, 100)], fill=(255, 255, 255, 125), width=max(1, int(1.2 * k)))
    # Winged guard.
    guard = [pt(83, 111), pt(58, 116), pt(45, 107), pt(55, 123), pt(68, 131), pt(100, 131), pt(113, 123), pt(123, 107), pt(110, 116)]
    d.polygon(guard, fill=(245, 193, 88, 255), outline=(106, 67, 32, 255), width=max(1, int(1.9 * k)))
    d.line([pt(53, 114), pt(68, 124), pt(100, 124), pt(115, 114)], fill=(255, 238, 168, 255), width=max(1, int(2.1 * k)))
    # Grip, wrapping and pommel.
    d.rounded_rectangle((pt(78, 128)[0], pt(78, 128)[1], pt(90, 157)[0], pt(90, 157)[1]), radius=int(4 * k),
                        fill=(27, 91, 103, 255), outline=(84, 52, 28, 255), width=max(1, int(1.5 * k)))
    for yy in (134, 141, 148):
        d.line([pt(79, yy), pt(89, yy + 3)], fill=(255, 213, 115, 255), width=max(1, int(1.5 * k)))
    d.ellipse((*pt(76, 154), *pt(92, 168)), fill=(246, 192, 88, 255), outline=(105, 65, 30, 255), width=max(1, int(1.7 * k)))
    d.ellipse((*pt(81, 158), *pt(87, 164)), fill=(66, 206, 203, 255))
    # Aquamarine heart in the guard.
    d.ellipse((*pt(76, 117), *pt(92, 128)), fill=(41, 202, 199, 255), outline=(93, 61, 28, 255), width=max(1, int(1.3 * k)))
    d.ellipse((*pt(79, 119), *pt(84, 122)), fill=(208, 255, 243, 230))
    # Moustache-like curls add a readable fantasy silhouette.
    d.arc((*pt(42, 111), *pt(61, 132)), start=190, end=330, fill=(255, 228, 146, 255), width=max(1, int(1.8 * k)))
    d.arc((*pt(107, 111), *pt(126, 132)), start=210, end=350, fill=(255, 228, 146, 255), width=max(1, int(1.8 * k)))
    return layer.rotate(-36, resample=Image.Resampling.BICUBIC, expand=False)


def draw_attack_button(canvas: Image.Image) -> None:
    cx, cy = 1163.0, 622.0
    d = ImageDraw.Draw(canvas, "RGBA")
    add_rounded_shadow(canvas, (cx - 65, cy - 62, cx + 65, cy + 69), 65, blur=7, offset=(0, 4), opacity=155)
    ellipse(canvas, (cx, cy), 67.5, fill=None, outline=(113, 243, 233, 105), width=1.6)
    add_gradient_round(canvas, (cx - 65, cy - 65, cx + 65, cy + 65), 65, (255, 242, 181), (153, 94, 37),
                       outline=(56, 36, 17, 255), border=1.8)
    ellipse(canvas, (cx, cy), 59.3, fill=None, outline=(255, 249, 212, 225), width=1.4)
    add_gradient_round(canvas, (cx - 56, cy - 56, cx + 56, cy + 56), 56, (255, 249, 224), (234, 196, 119),
                       outline=(135, 88, 38, 255), border=1.2)
    ellipse(canvas, (cx, cy), 49.0, fill=None, outline=(255, 250, 225, 220), width=1.0)
    # Fine ornamental rays around the inner bevel.
    for k in range(24):
        a = math.radians(k * 15)
        r0, r1 = 50.0, 55.0 if k % 2 == 0 else 53.3
        line(d, [(cx + math.cos(a) * r0, cy + math.sin(a) * r0),
                  (cx + math.cos(a) * r1, cy + math.sin(a) * r1)],
             fill=(255, 238, 178, 200) if k % 2 == 0 else (150, 101, 44, 170), width=1.05, joint=None)
    # Tiny turquoise jewels on diagonal settings.
    for a in (45, 135, 225, 315):
        angle = math.radians(a)
        ellipse(canvas, (cx + math.cos(angle) * 53.3, cy + math.sin(angle) * 53.3), 3.1,
                fill=(39, 187, 191), outline=(255, 242, 185), width=0.9)
    sword = sword_art(168)
    # Resize in supersampled space to about 105 final pixels.
    target = px(108)
    sword = sword.resize((target, target), Image.Resampling.LANCZOS)
    # Subtle dark drop shadow of the emblem.
    shadow = Image.new("RGBA", sword.size, (84, 48, 21, 0))
    shadow.putalpha(sword.getchannel("A").point(lambda a: int(a * 0.30)))
    shadow = shadow.filter(ImageFilter.GaussianBlur(px(1.7)))
    canvas.alpha_composite(shadow, (px(cx) - target // 2 + px(1.5), px(cy) - target // 2 + px(2.2)))
    canvas.alpha_composite(sword, (px(cx) - target // 2, px(cy) - target // 2 - px(0.5)))
    # Attached label below the medallion remains within the 720 frame.
    add_rounded_shadow(canvas, (cx - 42, 682, cx + 42, 706), 11, blur=3, offset=(0, 2), opacity=100)
    add_gradient_round(canvas, (cx - 42, 682, cx + 42, 706), 11, (32, 108, 117), (11, 49, 65),
                       outline=(255, 220, 141), border=1.2)
    txt(d, cx, 694.2, "АТАКА", 11.0, (255, 239, 189, 255), F_BOLD, anchor="mm")


def draw_ability_arc(canvas: Image.Image) -> None:
    cx, cy = 1163.0, 622.0
    # Order deliberately alternates hues around the arc.
    entries = [
        ("teleport", 65, None),
        ("primary_magic", 95, None),
        ("shield", 125, None),
        ("lightning", 155, "3"),
        ("healing", 185, None),
    ]
    for (key, angle_deg, cooldown), hotkey in zip(entries, HOTKEYS):
        a = math.radians(angle_deg)
        bx, by = cx + math.cos(a) * 150.0, cy - math.sin(a) * 150.0
        icon = PRIMARY_ICON if key == "primary_magic" else Path(SOURCE_BY_ID[ICON_IDS[key]])
        draw_ability_button(canvas, icon, bx, by, hotkey, cooldown)


def draw_joystick(canvas: Image.Image) -> None:
    d = ImageDraw.Draw(canvas, "RGBA")
    cx, cy = 149.0, 610.0
    # A dark outer halo plus a warmer gold ring keeps the translucent joystick
    # bounded over bright turquoise water and multicolour blossom backgrounds.
    ellipse(canvas, (cx, cy + 3), 83, fill=(6, 25, 38, 70))
    ellipse(canvas, (cx, cy), 82.5, fill=None, outline=(5, 35, 50, 165), width=4.5)
    ellipse(canvas, (cx, cy), 81, fill=(16, 59, 76, 110), outline=(255, 236, 184, 235), width=2.4)
    ellipse(canvas, (cx, cy), 75.5, fill=None, outline=(110, 229, 222, 140), width=1.2)
    ellipse(canvas, (cx, cy), 65, fill=(210, 246, 239, 22), outline=(255, 239, 188, 100), width=1.0)
    for k in range(8):
        a = math.radians(k * 45)
        r = 65.0
        tx, ty = cx + math.cos(a) * r, cy + math.sin(a) * r
        # Small outward arrowheads in warm ivory, kept translucent.
        back = 6.8 if k % 2 == 0 else 5.0
        side = 4.1 if k % 2 == 0 else 3.2
        tip = (tx + math.cos(a) * 5.8, ty + math.sin(a) * 5.8)
        p1 = (tx - math.cos(a) * back - math.sin(a) * side, ty - math.sin(a) * back + math.cos(a) * side)
        p2 = (tx - math.cos(a) * back + math.sin(a) * side, ty - math.sin(a) * back - math.cos(a) * side)
        polygon(canvas, [tip, p1, p2], fill=(255, 238, 182, 165))
    # Thumb has been displaced to suggest a movement gesture; still a static image.
    tx, ty = cx + 15.0, cy - 12.0
    ellipse(canvas, (tx, ty + 3), 32, fill=(5, 29, 39, 100))
    ellipse(canvas, (tx, ty), 31, fill=(30, 158, 171, 185), outline=(255, 233, 167, 220), width=2.3)
    ellipse(canvas, (tx, ty), 25.5, fill=None, outline=(155, 244, 232, 165), width=1.3)
    # Original tiny four-point compass/gem glyph, translucent.
    star = []
    for i in range(8):
        ang = math.radians(i * 45 - 90)
        rr = 13.0 if i % 2 == 0 else 4.3
        star.append((tx + math.cos(ang) * rr, ty + math.sin(ang) * rr))
    polygon(canvas, star, fill=(255, 239, 189, 170), outline=(236, 252, 231, 120), width=0.8)
    ellipse(canvas, (tx - 10, ty - 13), 8.2, ry=4.2, fill=(255, 255, 255, 32))


def draw_chat_and_progress(canvas: Image.Image) -> None:
    d = ImageDraw.Draw(canvas, "RGBA")
    # Slim adventure progress ribbon above the chat.
    add_rounded_shadow(canvas, (420, 584, 860, 605), 10.5, blur=4, offset=(0, 2), opacity=100)
    d.rounded_rectangle(coords((420, 584, 860, 605)), radius=px(10.5), fill=(12, 49, 63, 223), outline=(255, 226, 154, 215), width=px(1.2))
    polygon(canvas, [(434, 588.5), (438.5, 594.5), (434, 600.5), (429.5, 594.5)], fill=(255, 224, 136))
    txt(d, 445, 594.5, "ПРОГРЕСС ПРИКЛЮЧЕНИЯ", 9.0, (255, 234, 176, 255), F_BOLD, anchor="lm")
    d.rounded_rectangle(coords((666, 591, 813, 599)), radius=px(4), fill=(5, 26, 38, 220), outline=(157, 198, 191, 110), width=px(0.8))
    add_gradient_round(canvas, (667, 592, 667 + (812 - 667) * 0.68, 598), 3, (121, 243, 214), (39, 170, 196), horizontal=True)
    txt(d, 845, 594.5, "68%", 10.0, (255, 240, 184, 255), F_BOLD, anchor="rm")

    # Compact chat: translucent deep teal glass, not a black desktop panel.
    add_rounded_shadow(canvas, (420, 611, 860, 695), 16, blur=6, offset=(0, 4), opacity=135)
    d.rounded_rectangle(coords((420, 611, 860, 695)), radius=px(16), fill=(14, 52, 69, 218), outline=(248, 212, 133, 235), width=px(1.6))
    d.rounded_rectangle(coords((425, 616, 855, 690)), radius=px(12), outline=(101, 221, 211, 105), width=px(0.9))
    # Header ornament and text.
    polygon(canvas, [(438, 618), (443, 622.5), (438, 627), (433, 622.5)], fill=(255, 224, 136))
    txt(d, 451, 622.5, "ЧАТ", 11.0, (255, 236, 180, 255), F_BOLD, anchor="lm")
    txt(d, 491, 622.5, "·  Общий канал", 9.7, (145, 221, 215, 235), F_REG, anchor="lm")
    d.line(coords((434, 633, 846, 633)), fill=(250, 218, 145, 105), width=px(0.8))
    # Three messages: colour is semantic (guild/group/system) and all are Cyrillic.
    rows = [
        (642.5, "Гильдия", (107, 232, 229, 255), "Аэлин: Встречаемся на площади!", (255, 241, 211, 255)),
        (658.5, "Группа", (255, 210, 125, 255), "Мира: Жду у фонтана.", (213, 243, 233, 255)),
        (674.5, "Система", (255, 173, 150, 255), "Луна достигла 25 уровня!", (255, 231, 173, 255)),
    ]
    for yy, tag, tag_col, message, msg_col in rows:
        txt(d, 438, yy, tag, 10.2, tag_col, F_BOLD, anchor="lm")
        txt(d, 502, yy, message, 10.4, msg_col, F_REG, anchor="lm")
    # Small scroll indicators at right edge, deliberately subtle.
    polygon(canvas, [(842, 635), (848, 640), (842, 645)], fill=(255, 229, 155, 190))
    polygon(canvas, [(842, 654), (848, 659), (842, 664)], fill=(255, 229, 155, 95))


def draw_mockup_badge(canvas: Image.Image) -> None:
    d = ImageDraw.Draw(canvas, "RGBA")
    x0, x1, y0, y1 = 478.0, 802.0, 9.0, 32.0
    add_rounded_shadow(canvas, (x0, y0, x1, y1), 11.5, blur=3, offset=(0, 2), opacity=95)
    d.rounded_rectangle(coords((x0, y0, x1, y1)), radius=px(11.5), fill=(11, 44, 59, 218), outline=(255, 226, 155, 225), width=px(1.2))
    polygon(canvas, [(x0 + 15, 14.8), (x0 + 20.4, 20.5), (x0 + 15, 26.2), (x0 + 9.6, 20.5)], fill=(255, 224, 136))
    polygon(canvas, [(x1 - 15, 14.8), (x1 - 9.6, 20.5), (x1 - 15, 26.2), (x1 - 20.4, 20.5)], fill=(255, 224, 136))
    txt(d, 640, 21.0, "UI MOCKUP  ·  VISUAL DEVELOPMENT LAB 1.0", 10.5, (255, 239, 185, 255), F_BOLD, anchor="mm")


def draw_nameplate(canvas: Image.Image, body_height: float) -> None:
    d = ImageDraw.Draw(canvas, "RGBA")
    cx = HERO_SCREEN_X
    # A nameplate should follow the hero's visible crown, not stay at a fixed
    # absolute y. This keeps the same HUD design valid for the 90/105/120 px
    # scale variants without the plaque covering a larger hero's crown.
    crown_top = HERO_SCREEN_FEET_Y - CHARACTER_FEET_Y_SRC * (body_height / CHARACTER_BODY_HEIGHT_SRC)
    # 13 px clears the soft drop shadow too (not just the plate outline) from
    # the crown silhouette; verified by HUD/NO_HUD alpha-mask pixel difference.
    bottom = crown_top - 13.0
    top = bottom - 43.0
    add_rounded_shadow(canvas, (cx - 83, top, cx + 83, bottom), 18, blur=4, offset=(0, 2), opacity=110)
    d.rounded_rectangle(coords((cx - 83, top, cx + 83, bottom)), radius=px(18), fill=(9, 43, 58, 165), outline=(255, 228, 159, 195), width=px(1.3))
    # Small gold diamonds at both ends of the title line.
    for dx in (-76, 76):
        polygon(canvas, [(cx + dx, top + 12.7), (cx + dx + 3.2, top + 15.6), (cx + dx, top + 18.5), (cx + dx - 3.2, top + 15.6)], fill=(255, 226, 143, 225))
    txt(d, cx, top + 15.3, HERO_TITLE, 9.4, (144, 233, 228, 245), F_SEMI, anchor="mm")
    txt(d, cx, top + 31.5, HERO_NAME, 19.5, (255, 244, 211, 255), F_SERIF, anchor="mm",
        stroke=0.55, stroke_fill=(13, 41, 51, 230))


def render_hud(theme: str, body_height: float = MAIN_BODY_HEIGHT) -> Image.Image:
    canvas = Image.new("RGBA", (WIDTH * SS, HEIGHT * SS), (0, 0, 0, 0))
    draw_hero_panel(canvas)
    draw_quest_panel(canvas)
    draw_minimap(canvas, theme)
    draw_mockup_badge(canvas)
    draw_joystick(canvas)
    draw_chat_and_progress(canvas)
    draw_ability_arc(canvas)
    draw_attack_button(canvas)
    draw_nameplate(canvas, body_height)
    return canvas.resize((WIDTH, HEIGHT), Image.Resampling.LANCZOS)


# ---------------------------------------------------------------------------
# Scene composition (static, no optical camera simulation claimed).
# ---------------------------------------------------------------------------


def environment_1280x720(path: Path) -> Image.Image:
    """Reflect-pad 8 px top/bottom: 1280×704 → 1280×720 with zero stretching."""
    with Image.open(path) as src:
        src.load()
        if src.size != (1280, 704) or src.mode != "RGB":
            raise ValueError(f"expected RGB 1280x704 environment, got {src.mode} {src.size}: {path}")
        arr = np.asarray(src, dtype=np.uint8)
    padded = np.pad(arr, ((8, 8), (0, 0), (0, 0)), mode="reflect")
    return Image.fromarray(padded, "RGB")


def add_contact_shadow(scene_rgba: Image.Image, cx: float, baseline_y: float, scale: float) -> None:
    """Soft oval contact illusion drawn in Pillow; no physical simulation."""
    arr = np.zeros((HEIGHT, WIDTH, 4), dtype=np.uint8)
    yy, xx = np.mgrid[0:HEIGHT, 0:WIDTH].astype(np.float32)
    total = np.zeros((HEIGHT, WIDTH), dtype=np.float32)
    for rx, ry, opacity in [(32.0, 8.3, 0.33), (24.0, 6.3, 0.31), (15.0, 4.4, 0.22)]:
        rr_x, rr_y = rx * scale, ry * scale
        a = opacity * np.exp(-0.5 * (((xx - cx) / rr_x) ** 2 + ((yy - (baseline_y - 0.5)) / rr_y) ** 2))
        total = 1.0 - (1.0 - total) * (1.0 - a)
    arr[..., 0], arr[..., 1], arr[..., 2] = 12, 26, 43
    arr[..., 3] = np.clip(total * 255.0, 0, 255).astype(np.uint8)
    scene_rgba.alpha_composite(Image.fromarray(arr, "RGBA"))


def character_layer(target_body_height: float) -> tuple[Image.Image, dict[str, Any]]:
    """Return resized RGBA cutout and documented anchor mapping for compositing."""
    with Image.open(CUTOUT_PATH) as cut:
        cut.load()
        if cut.mode != "RGBA" or cut.size != (768, 768):
            raise ValueError("expected 768×768 RGBA cutout")
        rgba = cut.copy()
    scale = target_body_height / CHARACTER_BODY_HEIGHT_SRC
    side = int(round(768 * scale))
    resized = rgba.resize((side, side), Image.Resampling.LANCZOS)
    left = int(round(HERO_SCREEN_X - CHARACTER_FEET_X_SRC * scale))
    top = int(round(HERO_SCREEN_FEET_Y - CHARACTER_FEET_Y_SRC * scale))
    actual_scale_x, actual_scale_y = side / 768.0, side / 768.0
    info = {
        "target_body_height_px": target_body_height,
        "source_body_definition": "basic body: top of hair/head y≈47 to lowest boot sole y≈744; excludes crown spike (y≈9), wings, staff and glow",
        "source_body_anchor_bottom_xy": [CHARACTER_FEET_X_SRC, CHARACTER_FEET_Y_SRC],
        "source_body_height_px": CHARACTER_BODY_HEIGHT_SRC,
        "scale": round(scale, 7),
        "resized_rgba_size_px": [side, side],
        "paste_xy_px": [left, top],
        "requested_feet_anchor_screen_xy": [HERO_SCREEN_X, HERO_SCREEN_FEET_Y],
        "actual_feet_anchor_screen_xy": [round(left + CHARACTER_FEET_X_SRC * actual_scale_x, 2),
                                          round(top + CHARACTER_FEET_Y_SRC * actual_scale_y, 2)],
        "feet_y_percent_of_720": round(HERO_SCREEN_FEET_Y / HEIGHT * 100.0, 2),
        "body_center_x_percent_of_1280": round(HERO_SCREEN_X / WIDTH * 100.0, 2),
        "whole_visible_sprite_including_crown_wings_staff_px": {
            "approx_width": round((738 - 27) * actual_scale_x, 1),
            "approx_height": round((745 - 8) * actual_scale_y, 1),
            "note": "Whole cleaned illustration includes tall crown and spread wings; it is intentionally NOT the 90–130 px body metric."},
    }
    return resized, info


def compose_scene(env_path: Path, target_body_height: float, hud_theme: str | None) -> tuple[Image.Image, dict[str, Any]]:
    scene = environment_1280x720(env_path).convert("RGBA")
    char, info = character_layer(target_body_height)
    add_contact_shadow(scene, HERO_SCREEN_X, HERO_SCREEN_FEET_Y, target_body_height / MAIN_BODY_HEIGHT)
    scene.alpha_composite(char, tuple(info["paste_xy_px"]))
    result = scene.convert("RGB")
    if hud_theme is not None:
        overlay = render_hud(hud_theme, target_body_height)
        result = Image.alpha_composite(result.convert("RGBA"), overlay).convert("RGB")
    info["hud_theme"] = hud_theme
    info["environment_source"] = str(env_path)
    return result, info


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def save_jpeg(image: Image.Image, path: Path, quality: int = 92) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    image.convert("RGB").save(path, "JPEG", quality=quality, optimize=True, subsampling=0)


def main() -> int:
    global OUTPUT_DIR, CUTOUT_PATH, SOURCE_BY_ID
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--out-dir", type=Path, default=OUTPUT_DIR)
    ap.add_argument("--manifest", type=Path, default=ROOT / "generated" / "reports" / "visual_lab_01" / "generated_assets.json")
    ap.add_argument("--cutout", type=Path, default=CUTOUT_PATH)
    args = ap.parse_args()
    OUTPUT_DIR = args.out_dir.resolve()
    CUTOUT_PATH = args.cutout.resolve()
    records = json.loads(args.manifest.read_text(encoding="utf-8"))["records"]
    SOURCE_BY_ID = {r["asset_id"]: str((ROOT / r["source_png"]).resolve()) for r in records}
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    report: dict[str, Any] = {
        "stage": "Visual Development Lab 1.0", "status": "MOCKUP",
        "note": "Static Pillow art-direction mockup; not a game render. Pillow-rendered HUD is a frozen visual proposal, not a working UI. Hero shadow is painted, not physics. No Godot project/game code exists.",
        "output_size": [WIDTH, HEIGHT], "environment_preparation": "selected source 1280x704 RGB → reflect-pad 8 px top and 8 px bottom to 1280x720; no stretching",
        "character_cutout": str(CUTOUT_PATH), "cutout_sha256": sha256_file(CUTOUT_PATH),
        "primary_body_height_px": MAIN_BODY_HEIGHT, "hero_screen_anchor_xy": [HERO_SCREEN_X, HERO_SCREEN_FEET_Y],
        "ability_icons_used_in_hud": ["magic_skill_icon_001 (previous original)", "teleport", "shield", "lightning", "healing"],
        "ability_icons_excluded_from_hud": ["fireball", "ice_lance"],
        "exclusion_reason": "Fireball and Ice Lance generations read as orange/blue character illustrations, not isolated readable skill icons; kept as honest CONCEPT rejects, not silently replaced. No generation budget remains for retry.",
        "models": [], "scale_variants": [],
    }
    cache_hud: dict[str, Image.Image] = {}
    for key, (asset_id, theme) in SELECTED.items():
        env_path = Path(SOURCE_BY_ID[asset_id])
        with_hud, info = compose_scene(env_path, MAIN_BODY_HEIGHT, theme)
        no_hud, _ = compose_scene(env_path, MAIN_BODY_HEIGHT, None)
        name_hud = f"MOCKUP_{key}.png"
        name_plain = f"MOCKUP_{key}_NO_HUD.png"
        with_hud.save(OUTPUT_DIR / name_hud, "PNG", optimize=True)
        no_hud.save(OUTPUT_DIR / name_plain, "PNG", optimize=True)
        report["models"].append({"key": key, "environment_asset_id": asset_id, "mockup": name_hud, "no_hud": name_plain,
                                 "mockup_sha256": sha256_file(OUTPUT_DIR / name_hud),
                                 "no_hud_sha256": sha256_file(OUTPUT_DIR / name_plain), "character": info})
        print(f"MOCKUP_OK {name_hud} 1280x720 + {name_plain}")
    # Same best-scene choice is made after the visual audit; B_GREEN is the
    # preliminary recommendation because it has the clearest broad routes and
    # strongest visible gameplay depth. Rebuild only the scale variants if the
    # owner later prefers another key: change BEST_KEY and rerun.
    best_key = "B_GREEN"
    best_asset, best_theme = SELECTED[best_key]
    best_env = Path(SOURCE_BY_ID[best_asset])
    for height in (90, 105, 120):
        image, info = compose_scene(best_env, float(height), best_theme)
        filename = f"MOCKUP_BEST_GREEN_SCALE_{height:03d}.png"
        image.save(OUTPUT_DIR / filename, "PNG", optimize=True)
        report["scale_variants"].append({"body_height_px": height, "file": filename, "sha256": sha256_file(OUTPUT_DIR / filename), "character": info})
        print(f"SCALE_OK {filename} target_body={height}px")
    (OUTPUT_DIR / "mockup_build_report.json").write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n")
    print("MOCKUP_BUILD_COMPLETE")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
