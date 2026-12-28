#!/usr/bin/env python3
"""Generate 12 compressed 8-bit PNG book covers from data/books/library_books.json.

Outputs to `assets/generated_2d/book_covers/<cover_key>.png` at 360x500 px,
quantized to 64 colors with optimize=True.
"""

from __future__ import annotations

import argparse
import json
import math
from pathlib import Path
from typing import Any

from PIL import Image, ImageDraw, ImageFont

REPO_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_BOOKS_JSON = REPO_ROOT / "data" / "books" / "library_books.json"
DEFAULT_OUT_DIR = REPO_ROOT / "assets" / "generated_2d" / "book_covers"

WIDTH = 360
HEIGHT = 500

BOLD_FONTS = (
    "C:/Windows/Fonts/georgiab.ttf",
    "C:/Windows/Fonts/segoeuib.ttf",
    "C:/Windows/Fonts/arialbd.ttf",
    "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
)
SANS_BOLD_FONTS = (
    "C:/Windows/Fonts/segoeuib.ttf",
    "C:/Windows/Fonts/arialbd.ttf",
    "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
)
REGULAR_FONTS = (
    "C:/Windows/Fonts/segoeui.ttf",
    "C:/Windows/Fonts/arial.ttf",
    "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
)


def load_font(candidates: tuple[str, ...], size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    for candidate in candidates:
        if Path(candidate).exists():
            try:
                return ImageFont.truetype(candidate, size=size)
            except OSError:
                continue
    return ImageFont.load_default()


def hex_to_rgb(value: str) -> tuple[int, int, int]:
    value = value.lstrip("#")
    return (int(value[0:2], 16), int(value[2:4], 16), int(value[4:6], 16))


def mix(c1: tuple[int, int, int], c2: tuple[int, int, int], t: float) -> tuple[int, int, int]:
    return (
        int(c1[0] + (c2[0] - c1[0]) * t),
        int(c1[1] + (c2[1] - c1[1]) * t),
        int(c1[2] + (c2[2] - c1[2]) * t),
    )


def wrap_text(draw: ImageDraw.ImageDraw, text: str, font: ImageFont.ImageFont, max_width: int) -> list[str]:
    words = text.split()
    lines: list[str] = []
    cur = ""
    for word in words:
        cand = word if not cur else f"{cur} {word}"
        if draw.textlength(cand, font=font) <= max_width:
            cur = cand
        else:
            if cur:
                lines.append(cur)
            cur = word
    if cur:
        lines.append(cur)
    return lines


def draw_star(
    draw: ImageDraw.ImageDraw,
    cx: float,
    cy: float,
    ro: float,
    ri: float,
    fill: tuple[int, int, int],
) -> None:
    pts: list[tuple[float, float]] = []
    for i in range(10):
        ang = -math.pi / 2 + i * math.pi / 5
        r = ro if i % 2 == 0 else ri
        pts.append((cx + math.cos(ang) * r, cy + math.sin(ang) * r))
    draw.polygon(pts, fill=fill)


def draw_illustration(
    draw: ImageDraw.ImageDraw,
    book_id: str,
    box: tuple[int, int, int, int],
    accent: tuple[int, int, int],
) -> None:
    x0, y0, x1, y1 = box
    w = x1 - x0
    h = y1 - y0
    cx = (x0 + x1) // 2
    cy = (y0 + y1) // 2

    cream = (255, 252, 244)
    gold = (250, 204, 21)
    sky = mix(accent, cream, 0.72)

    draw.rounded_rectangle(box, radius=16, fill=sky, outline=cream, width=3)

    if book_id == "rawa_pening":
        draw.ellipse((cx - 34, y0 + 20, cx + 34, y0 + 88), fill=(254, 240, 138))
        draw.polygon([(x0 + 8, y0 + 118), (cx - 45, y0 + 48), (cx + 30, y0 + 118)], fill=(15, 118, 110))
        draw.polygon([(cx - 10, y0 + 118), (cx + 58, y0 + 58), (x1 - 8, y0 + 118)], fill=(17, 94, 89))
        draw.rectangle((x0 + 4, y0 + 116, x1 - 4, y1 - 4), fill=(13, 148, 136))
        for ry in (132, 152, 172):
            draw.line((x0 + 24, y0 + ry, x1 - 24, y0 + ry), fill=(153, 246, 228), width=3)
        # Lotus flower
        draw.ellipse((cx - 26, y0 + 134, cx + 26, y0 + 152), fill=(21, 128, 61))
        draw.polygon([(cx, y0 + 116), (cx - 12, y0 + 138), (cx + 12, y0 + 138)], fill=(251, 113, 133))
        draw.polygon([(cx - 18, y0 + 126), (cx - 4, y0 + 140), (cx - 12, y0 + 142)], fill=(253, 164, 175))
        draw.polygon([(cx + 18, y0 + 126), (cx + 4, y0 + 140), (cx + 12, y0 + 142)], fill=(253, 164, 175))

    elif book_id == "kancil_opak":
        draw.rectangle((x0 + 4, y0 + 96, x1 - 4, y1 - 4), fill=(14, 165, 233))
        for sx in (x0 + 48, cx, x1 - 48):
            draw.ellipse((sx - 24, y0 + 122, sx + 24, y0 + 148), fill=(120, 113, 108), outline=(231, 229, 228), width=2)
        draw.ellipse((cx - 65, y0 + 30, cx + 65, y0 + 98), fill=(22, 163, 74))
        for fx, fy in ((cx - 28, y0 + 54), (cx + 16, y0 + 62), (cx - 4, y0 + 78)):
            draw.ellipse((fx - 7, fy - 7, fx + 7, fy + 7), fill=(225, 29, 72))
        # Cute geometric kancil head silhouette
        draw.ellipse((cx - 18, y0 + 72, cx + 18, y0 + 106), fill=(180, 83, 9))
        draw.polygon([(cx - 14, y0 + 78), (cx - 26, y0 + 48), (cx - 4, y0 + 72)], fill=(146, 64, 14))
        draw.polygon([(cx + 14, y0 + 78), (cx + 26, y0 + 48), (cx + 4, y0 + 72)], fill=(146, 64, 14))
        draw.ellipse((cx - 8, y0 + 82, cx - 3, y0 + 87), fill=cream)
        draw.ellipse((cx + 3, y0 + 82, cx + 8, y0 + 87), fill=cream)

    elif book_id == "parangtritis":
        draw.rectangle((x0 + 4, y0 + 4, x1 - 4, y0 + 106), fill=(254, 215, 170))
        draw.ellipse((cx - 32, y0 + 44, cx + 32, y0 + 108), fill=(249, 115, 22))
        draw.rectangle((x0 + 4, y0 + 96, x1 - 4, y1 - 48), fill=(3, 105, 161))
        for wy in (110, 128):
            draw.line((x0 + 20, y0 + wy, x1 - 20, y0 + wy), fill=(186, 230, 253), width=3)
        draw.chord((x0 - 30, y0 + 124, x1 + 30, y1 + 48), start=180, end=360, fill=(217, 119, 6))
        # Kite
        draw.polygon([(cx + 52, y0 + 22), (cx + 76, y0 + 46), (cx + 52, y0 + 70), (cx + 28, y0 + 46)], fill=(225, 29, 72), outline=cream, width=2)
        draw.line((cx + 52, y0 + 70, cx + 22, y0 + 140), fill=cream, width=2)

    elif book_id == "diponegoro":
        draw.rounded_rectangle((x0 + 4, y0 + 4, x1 - 4, y1 - 4), radius=12, fill=(127, 29, 29))
        draw.ellipse((cx - 64, cy - 64, cx + 64, cy + 64), fill=(153, 27, 27), outline=gold, width=4)
        # Turban / warrior crest geometric emblem
        draw.polygon([(cx, y0 + 26), (cx + 42, cy), (cx, y1 - 26), (cx - 42, cy)], fill=(185, 28, 28), outline=gold, width=3)
        draw_star(draw, cx, cy, 28, 12, fill=gold)
        draw.ellipse((cx - 10, cy - 10, cx + 10, cy + 10), fill=(127, 29, 29))

    elif book_id == "rara_cimpon":
        draw.ellipse((x1 - 76, y0 + 20, x1 - 24, y0 + 72), fill=gold)
        draw.chord((x0 - 20, y0 + 78, x1 + 20, y1 + 30), start=180, end=360, fill=(22, 163, 74))
        draw.chord((x0 - 20, y0 + 106, x1 + 20, y1 + 52), start=180, end=360, fill=(21, 128, 61))
        draw.chord((x0 - 20, y0 + 134, x1 + 20, y1 + 78), start=180, end=360, fill=(20, 83, 45))
        # Caping (bamboo farmer hat) centered
        draw.polygon([(cx - 48, y0 + 124), (cx, y0 + 68), (cx + 48, y0 + 124)], fill=(253, 224, 71), outline=(146, 64, 14), width=3)
        draw.line((cx - 42, y0 + 116, cx + 42, y0 + 116), fill=(180, 83, 9), width=3)

    elif book_id == "proses_hujan":
        draw.ellipse((x0 + 24, y0 + 18, x0 + 78, y0 + 72), fill=gold)
        # Cloud cluster
        for dx, dy, r in ((-34, 62, 28), (0, 48, 34), (36, 62, 28), (-10, 68, 28), (18, 68, 26)):
            draw.ellipse((cx + dx - r, y0 + dy - r, cx + dx + r, y0 + dy + r), fill=cream)
        # Raindrops
        for i in range(6):
            rx = x0 + 44 + i * 34
            ry = y0 + 116 + (i % 2) * 18
            draw.line((rx, ry, rx - 8, ry + 26), fill=(29, 78, 216), width=4)

    elif book_id == "tata_surya":
        draw.rounded_rectangle((x0 + 4, y0 + 4, x1 - 4, y1 - 4), radius=12, fill=(15, 23, 42))
        for rx, ry in ((x0 + 32, y0 + 30), (x1 - 38, y0 + 38), (x0 + 50, y1 - 28), (x1 - 52, y1 - 24)):
            draw_star(draw, rx, ry, 7, 3, fill=(226, 232, 240))
        for rad in (40, 66, 92):
            draw.ellipse((cx - rad, cy - rad * 0.72, cx + rad, cy + rad * 0.72), outline=(99, 102, 241), width=2)
        draw.ellipse((cx - 22, cy - 22, cx + 22, cy + 22), fill=gold)
        draw.ellipse((cx + 28, cy - 28, cx + 46, cy - 10), fill=(56, 189, 248))
        draw.ellipse((cx - 72, cy + 12, cx - 44, cy + 40), fill=(251, 146, 60))
        draw.arc((cx - 84, cy + 20, cx - 32, cy + 34), start=0, end=360, fill=(254, 240, 138), width=3)
        draw.ellipse((cx + 68, cy + 14, cx + 92, cy + 38), fill=(239, 68, 68))

    elif book_id == "kelas_3_bersih":
        draw.rounded_rectangle((x0 + 4, y0 + 4, x1 - 4, y1 - 4), radius=12, fill=(209, 250, 229))
        # Broom angled across circle
        draw.ellipse((cx - 64, cy - 64, cx + 64, cy + 64), fill=(16, 185, 129), outline=cream, width=4)
        draw.line((cx - 28, cy - 42, cx + 20, cy + 16), fill=(120, 53, 15), width=7)
        draw.polygon([(cx + 6, cy + 16), (cx + 34, cy - 4), (cx + 50, cy + 34), (cx + 20, cy + 46)], fill=(250, 204, 21))
        for sx, sy, ro in ((cx - 42, cy - 16, 14), (cx + 38, cy - 36, 11), (cx - 28, cy + 36, 10)):
            draw_star(draw, sx, sy, ro, ro * 0.35, fill=cream)

    elif book_id == "biji_mangga":
        draw.rectangle((x0 + 4, y0 + 114, x1 - 4, y1 - 4), fill=(120, 53, 15))
        draw.ellipse((x1 - 74, y0 + 18, x1 - 24, y0 + 68), fill=gold)
        # Sprout stem & leaves
        draw.line((cx, y0 + 118, cx, y0 + 62), fill=(22, 163, 74), width=7)
        draw.polygon([(cx, y0 + 82), (cx - 42, y0 + 52), (cx - 20, y0 + 96)], fill=(34, 197, 94))
        draw.polygon([(cx, y0 + 76), (cx + 42, y0 + 46), (cx + 20, y0 + 90)], fill=(21, 128, 61))
        # Seed inside soil
        draw.ellipse((cx - 24, y0 + 124, cx + 24, y0 + 164), fill=(253, 186, 116), outline=(251, 146, 60), width=3)

    elif book_id == "unggah_ungguh":
        draw.rounded_rectangle((x0 + 4, y0 + 4, x1 - 4, y1 - 4), radius=12, fill=(254, 243, 199))
        # Stylized gunungan diamond motif
        draw.polygon([(cx, y0 + 18), (cx + 60, cy + 34), (cx + 36, y1 - 22), (cx - 36, y1 - 22), (cx - 60, cy + 34)], fill=(120, 53, 15), outline=(217, 119, 6), width=4)
        draw.polygon([(cx, y0 + 42), (cx + 36, cy + 28), (cx + 20, y1 - 36), (cx - 20, y1 - 36), (cx - 36, cy + 28)], fill=(180, 83, 9))
        draw_star(draw, cx, cy + 6, 18, 8, fill=(253, 224, 71))

    elif book_id == "gizi_seimbang":
        draw.rounded_rectangle((x0 + 4, y0 + 4, x1 - 4, y1 - 4), radius=12, fill=(255, 228, 230))
        r = 66
        draw.ellipse((cx - r, cy - r, cx + r, cy + r), fill=cream, outline=(190, 18, 60), width=4)
        # Isi Piringku quadrants
        draw.pieslice((cx - r + 10, cy - r + 10, cx + r - 10, cy + r - 10), start=180, end=270, fill=(34, 197, 94))   # veggies
        draw.pieslice((cx - r + 10, cy - r + 10, cx + r - 10, cy + r - 10), start=90, end=180, fill=(244, 63, 94))    # fruit
        draw.pieslice((cx - r + 10, cy - r + 10, cx + r - 10, cy + r - 10), start=270, end=360, fill=(250, 204, 21))  # staple
        draw.pieslice((cx - r + 10, cy - r + 10, cx + r - 10, cy + r - 10), start=0, end=90, fill=(249, 115, 22))     # protein
        draw.ellipse((cx - 10, cy - 10, cx + 10, cy + 10), fill=cream)

    else:  # batik_parang
        draw.rounded_rectangle((x0 + 4, y0 + 4, x1 - 4, y1 - 4), radius=12, fill=(30, 27, 75))
        # Clipped corner Parang-inspired diagonal accent stripes
        draw.line((x0 + 10, y0 + 62, x0 + 62, y0 + 10), fill=(67, 56, 202), width=10)
        draw.line((x0 + 10, y0 + 62, x0 + 62, y0 + 10), fill=(251, 191, 36), width=2)
        draw.line((x1 - 62, y1 - 10, x1 - 10, y1 - 62), fill=(67, 56, 202), width=10)
        draw.line((x1 - 62, y1 - 10, x1 - 10, y1 - 62), fill=(251, 191, 36), width=2)
        # Centered Kawung 4-petal medallion grid (3x3 crisp symmetry)
        xs = (cx - 72, cx, cx + 72)
        ys = (cy - 48, cy, cy + 48)
        for gy in ys:
            for gx in xs:
                draw.ellipse((gx - 22, gy - 22, gx + 22, gy + 22), fill=(30, 27, 75))
                for dx, dy in ((-9, -9), (9, -9), (-9, 9), (9, 9)):
                    draw.ellipse((gx + dx - 8, gy + dy - 8, gx + dx + 8, gy + dy + 8), fill=(253, 224, 71), outline=(146, 64, 14), width=2)
                draw.ellipse((gx - 4, gy - 4, gx + 4, gy + 4), fill=(67, 56, 202))

    # Crisp inner corner ticks
    for tx, ty in ((x0 + 10, y0 + 10), (x1 - 10, y0 + 10), (x0 + 10, y1 - 10), (x1 - 10, y1 - 10)):
        draw.ellipse((tx - 2, ty - 2, tx + 2, ty + 2), fill=cream)


def render_cover(book: dict[str, Any]) -> Image.Image:
    accent = hex_to_rgb(book["accent_color"])
    dark_accent = mix(accent, (15, 23, 42), 0.38)
    light_accent = mix(accent, (255, 255, 255), 0.84)
    cream = (255, 252, 245)

    img = Image.new("RGB", (WIDTH, HEIGHT), accent)
    draw = ImageDraw.Draw(img)

    # Subtle spine shadow on left edge
    draw.rectangle((0, 0, 22, HEIGHT), fill=dark_accent)
    draw.line((22, 0, 22, HEIGHT), fill=mix(accent, (255, 255, 255), 0.25), width=2)

    # Decorative geometric border panel
    draw.rounded_rectangle((30, 18, WIDTH - 16, HEIGHT - 18), radius=14, outline=light_accent, width=2)
    draw.rounded_rectangle((36, 24, WIDTH - 22, HEIGHT - 24), radius=10, outline=mix(accent, (255, 255, 255), 0.35), width=1)

    # Top category pill
    cat_font = load_font(SANS_BOLD_FONTS, 13)
    cat_text = book["category"].upper()
    cw = draw.textlength(cat_text, font=cat_font)
    px0 = 46
    py0 = 36
    draw.rounded_rectangle((px0, py0, px0 + cw + 20, py0 + 26), radius=13, fill=cream)
    draw.text((px0 + 10, py0 + 5), cat_text, font=cat_font, fill=dark_accent)

    # Grade badge on top right
    grade_text = book["grade_range"]
    gw = draw.textlength(grade_text, font=cat_font)
    gx1 = WIDTH - 32
    draw.rounded_rectangle((gx1 - gw - 18, py0, gx1, py0 + 26), radius=13, fill=dark_accent, outline=light_accent, width=1)
    draw.text((gx1 - gw - 9, py0 + 5), grade_text, font=cat_font, fill=(254, 240, 138))

    # Central illustration frame
    ill_box = (46, 78, WIDTH - 32, 266)
    draw_illustration(draw, book["id"], ill_box, accent)

    # Title (auto-fit font size so it never overflows 3 lines)
    max_title_w = WIDTH - 94
    title_font = load_font(BOLD_FONTS, 27)
    lines = wrap_text(draw, book["title"], title_font, max_title_w)
    if len(lines) > 3:
        title_font = load_font(BOLD_FONTS, 22)
        lines = wrap_text(draw, book["title"], title_font, max_title_w)
    if len(lines) > 3:
        title_font = load_font(BOLD_FONTS, 19)
        lines = wrap_text(draw, book["title"], title_font, max_title_w)

    title_y = 288 if len(lines) <= 2 else 280
    line_step = 34 if len(lines) <= 2 else 27
    content_cx = (36 + (WIDTH - 22)) / 2
    for line in lines[:3]:
        lw = draw.textlength(line, font=title_font)
        draw.text((content_cx - lw / 2 + 1, title_y + 2), line, font=title_font, fill=dark_accent)
        draw.text((content_cx - lw / 2, title_y), line, font=title_font, fill=cream)
        title_y += line_step

    # Ornament divider
    div_y = 394
    draw.line((76, div_y, content_cx - 16, div_y), fill=light_accent, width=2)
    draw.line((content_cx + 16, div_y, WIDTH - 62, div_y), fill=light_accent, width=2)
    draw_star(draw, content_cx, div_y, 7, 3, fill=(254, 240, 138))

    # Author & footer
    author_font = load_font(SANS_BOLD_FONTS, 16)
    author_text = f"Oleh {book['author']}"
    aw = draw.textlength(author_text, font=author_font)
    draw.text((content_cx - aw / 2, 412), author_text, font=author_font, fill=(254, 240, 138))

    school_font = load_font(REGULAR_FONTS, 12)
    school_text = "PERPUSTAKAAN SDN CIMPON"
    sw = draw.textlength(school_text, font=school_font)
    draw.text((content_cx - sw / 2, 444), school_text, font=school_font, fill=light_accent)

    return img.quantize(colors=64, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)


def main() -> None:
    parser = argparse.ArgumentParser(description="Generate compressed 8-bit PNG book covers.")
    parser.add_argument("--books-json", type=Path, default=DEFAULT_BOOKS_JSON, help="Path to library_books.json.")
    parser.add_argument("--out-dir", type=Path, default=DEFAULT_OUT_DIR, help="Output directory for cover PNGs.")
    args = parser.parse_args()

    books: list[dict[str, Any]] = json.loads(args.books_json.read_text(encoding="utf-8"))
    out_dir: Path = args.out_dir
    out_dir.mkdir(parents=True, exist_ok=True)

    for book in books:
        cover_key = book["cover_key"]
        quantized = render_cover(book)
        out_path = out_dir / f"{cover_key}.png"
        quantized.save(out_path, format="PNG", optimize=True)
        size_kb = out_path.stat().st_size / 1024
        print(f"{out_path.name}: {size_kb:.2f} KB ({WIDTH}x{HEIGHT}, 8-bit 64 colors)")


if __name__ == "__main__":
    main()
