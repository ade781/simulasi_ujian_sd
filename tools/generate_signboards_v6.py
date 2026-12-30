#!/usr/bin/env python3
"""Generate 5 crisp Indonesian signboard PNGs for Batch v2 Phase 6.

Outputs to `assets/generated_2d/banners_dan_papan_v6/`:
- papan_proyek_toko_sati.png
- papan_masjid_darussalam.png
- papan_mie_ayam_merapi.png
- papan_toko_putra_cell.png
- rambu_jl_samas_kretek.png

Supports `--dry-run` to list target output paths without requiring Pillow.
"""

from __future__ import annotations

import argparse
from dataclasses import dataclass
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_OUT_DIR = REPO_ROOT / "assets" / "generated_2d" / "banners_dan_papan_v6"

BOLD_FONTS = (
    "C:/Windows/Fonts/segoeuib.ttf",
    "C:/Windows/Fonts/arialbd.ttf",
    "C:/Windows/Fonts/verdanab.ttf",
    "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
)
REGULAR_FONTS = (
    "C:/Windows/Fonts/segoeui.ttf",
    "C:/Windows/Fonts/arial.ttf",
    "C:/Windows/Fonts/verdana.ttf",
    "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
)


@dataclass(frozen=True)
class SignboardSpec:
    key: str
    width: int
    height: int
    title: str
    subtitle: str
    bg_hex: str
    border_hex: str
    accent_hex: str
    title_hex: str
    subtitle_hex: str
    style: str
    description: str


SIGNBOARD_SPECS: tuple[SignboardSpec, ...] = (
    SignboardSpec(
        key="papan_proyek_toko_sati",
        width=1024,
        height=384,
        title="TOKO MBAK SATI",
        subtitle="SEDANG DALAM PEMBANGUNAN (SEGERA HADIR)",
        bg_hex="#1E293B",
        border_hex="#FACC15",
        accent_hex="#F59E0B",
        title_hex="#FDE047",
        subtitle_hex="#FFFFFF",
        style="project",
        description="TOKO MBAK SATI — SEDANG DALAM PEMBANGUNAN (SEGERA HADIR)",
    ),
    SignboardSpec(
        key="papan_masjid_darussalam",
        width=1024,
        height=320,
        title="MASJID DARUSSALAM",
        subtitle="Dusun Cimpon",
        bg_hex="#065F46",
        border_hex="#FDE68A",
        accent_hex="#10B981",
        title_hex="#FFFFFF",
        subtitle_hex="#FEF08A",
        style="mosque",
        description="MASJID DARUSSALAM — Dusun Cimpon",
    ),
    SignboardSpec(
        key="papan_mie_ayam_merapi",
        width=1024,
        height=320,
        title="MIE AYAM & BAKSO MERAPI 2",
        subtitle="Buka Setiap Hari  •  Pedas Gurih Mantap",
        bg_hex="#991B1B",
        border_hex="#FACC15",
        accent_hex="#EA580C",
        title_hex="#FEF08A",
        subtitle_hex="#FFFFFF",
        style="warung",
        description="MIE AYAM & BAKSO MERAPI 2",
    ),
    SignboardSpec(
        key="papan_toko_putra_cell",
        width=1024,
        height=320,
        title="TOKO PUTRA CELL",
        subtitle="Pulsa & Aksesoris",
        bg_hex="#1D4ED8",
        border_hex="#FFFFFF",
        accent_hex="#38BDF8",
        title_hex="#FFFFFF",
        subtitle_hex="#BAE6FD",
        style="cell",
        description="TOKO PUTRA CELL — Pulsa & Aksesoris",
    ),
    SignboardSpec(
        key="rambu_jl_samas_kretek",
        width=1024,
        height=320,
        title="SDN Cimpon / Utara",
        subtitle="Toko Mbak Sati (Proyek) / Nana Pancing",
        bg_hex="#006B3C",
        border_hex="#FFFFFF",
        accent_hex="#059669",
        title_hex="#FFFFFF",
        subtitle_hex="#FFFFFF",
        style="road_sign",
        description="← SDN Cimpon / Utara | → Toko Mbak Sati (Proyek) / Nana Pancing",
    ),
)


def hex_to_rgb(value: str) -> tuple[int, int, int]:
    cleaned = value.lstrip("#")
    return (
        int(cleaned[0:2], 16),
        int(cleaned[2:4], 16),
        int(cleaned[4:6], 16),
    )


def load_font(image_font_mod: Any, candidates: tuple[str, ...], size: int) -> Any:
    for candidate in candidates:
        if Path(candidate).exists():
            try:
                return image_font_mod.truetype(candidate, size=size)
            except OSError:
                continue
    return image_font_mod.load_default()


def fit_font(
    draw: Any,
    image_font_mod: Any,
    text: str,
    candidates: tuple[str, ...],
    max_width: int,
    start_size: int,
    min_size: int = 20,
) -> Any:
    size = start_size
    while size >= min_size:
        font = load_font(image_font_mod, candidates, size)
        if draw.textlength(text, font=font) <= max_width:
            return font
        size -= 2
    return load_font(image_font_mod, candidates, min_size)


def draw_hazard_stripe_bar(
    draw: Any,
    x0: int,
    y0: int,
    x1: int,
    y1: int,
    stripe_w: int,
    color_a: tuple[int, int, int],
    color_b: tuple[int, int, int],
) -> None:
    draw.rectangle((x0, y0, x1, y1), fill=color_a)
    height = y1 - y0
    x = x0 - height
    while x < x1:
        poly = [
            (max(x0, x), y1),
            (min(x1, x + stripe_w), y1),
            (min(x1, x + stripe_w + height), y0),
            (max(x0, x + height), y0),
        ]
        draw.polygon(poly, fill=color_b)
        x += stripe_w * 2


def draw_direction_arrow(
    draw: Any,
    cx: int,
    cy: int,
    direction: str,
    color: tuple[int, int, int],
    scale: int = 26,
) -> None:
    s = scale
    if direction == "left":
        pts = [
            (cx - s, cy),
            (cx - s // 4, cy - int(s * 0.65)),
            (cx - s // 4, cy - int(s * 0.25)),
            (cx + s, cy - int(s * 0.25)),
            (cx + s, cy + int(s * 0.25)),
            (cx - s // 4, cy + int(s * 0.25)),
            (cx - s // 4, cy + int(s * 0.65)),
        ]
    else:
        pts = [
            (cx + s, cy),
            (cx + s // 4, cy - int(s * 0.65)),
            (cx + s // 4, cy - int(s * 0.25)),
            (cx - s, cy - int(s * 0.25)),
            (cx - s, cy + int(s * 0.25)),
            (cx + s // 4, cy + int(s * 0.25)),
            (cx + s // 4, cy + int(s * 0.65)),
        ]
    draw.polygon(pts, fill=color)


def render_signboard(spec: SignboardSpec) -> Any:
    from PIL import Image, ImageDraw, ImageFont

    w, h = spec.width, spec.height
    bg = hex_to_rgb(spec.bg_hex)
    border = hex_to_rgb(spec.border_hex)
    accent = hex_to_rgb(spec.accent_hex)
    title_rgb = hex_to_rgb(spec.title_hex)
    sub_rgb = hex_to_rgb(spec.subtitle_hex)

    img = Image.new("RGB", (w, h), bg)
    draw = ImageDraw.Draw(img)

    # Outer frame
    pad = 14
    draw.rounded_rectangle(
        (pad, pad, w - pad, h - pad),
        radius=18,
        fill=bg,
        outline=border,
        width=8,
    )

    if spec.style == "project":
        bar_h = 34
        draw_hazard_stripe_bar(draw, pad + 8, pad + 8, w - pad - 8, pad + 8 + bar_h, 30, border, (15, 23, 42))
        draw_hazard_stripe_bar(draw, pad + 8, h - pad - 8 - bar_h, w - pad - 8, h - pad - 8, 30, border, (15, 23, 42))

        title_font = fit_font(draw, ImageFont, spec.title, BOLD_FONTS, w - 120, 74)
        sub_font = fit_font(draw, ImageFont, spec.subtitle, BOLD_FONTS, w - 120, 34)
        tw = draw.textlength(spec.title, font=title_font)
        sw = draw.textlength(spec.subtitle, font=sub_font)
        draw.text(((w - tw) / 2 + 2, 108 + 2), spec.title, font=title_font, fill=(15, 23, 42))
        draw.text(((w - tw) / 2, 108), spec.title, font=title_font, fill=title_rgb)

        pill_y0, pill_y1 = 224, 294
        pill_pad = 30
        draw.rounded_rectangle(
            ((w - sw) / 2 - pill_pad, pill_y0, (w + sw) / 2 + pill_pad, pill_y1),
            radius=12,
            fill=accent,
            outline=border,
            width=3,
        )
        draw.text(((w - sw) / 2, pill_y0 + 16), spec.subtitle, font=sub_font, fill=(15, 23, 42))

    elif spec.style == "mosque":
        # Subtle inner decorative border and crescent-like accent medallions
        draw.rounded_rectangle((30, 30, w - 30, h - 30), radius=12, outline=accent, width=3)
        for cx in (88, w - 88):
            draw.ellipse((cx - 28, h // 2 - 28, cx + 28, h // 2 + 28), fill=border)
            draw.ellipse((cx - 16, h // 2 - 26, cx + 32, h // 2 + 22), fill=bg)
            draw.ellipse((cx + 4, h // 2 - 8, cx + 16, h // 2 + 4), fill=border)

        title_font = fit_font(draw, ImageFont, spec.title, BOLD_FONTS, w - 260, 62)
        sub_font = fit_font(draw, ImageFont, spec.subtitle, REGULAR_FONTS, w - 260, 34)
        tw = draw.textlength(spec.title, font=title_font)
        sw = draw.textlength(spec.subtitle, font=sub_font)
        draw.text(((w - tw) / 2, 92), spec.title, font=title_font, fill=title_rgb)
        draw.line((w // 2 - 140, 182, w // 2 + 140, 182), fill=border, width=3)
        draw.text(((w - sw) / 2, 198), spec.subtitle, font=sub_font, fill=sub_rgb)

    elif spec.style == "warung":
        # Top & bottom warm accent bands
        draw.rectangle((pad + 6, pad + 6, w - pad - 6, pad + 26), fill=accent)
        draw.rectangle((pad + 6, h - pad - 26, w - pad - 6, h - pad - 6), fill=accent)
        title_font = fit_font(draw, ImageFont, spec.title, BOLD_FONTS, w - 110, 58)
        sub_font = fit_font(draw, ImageFont, spec.subtitle, BOLD_FONTS, w - 140, 28)
        tw = draw.textlength(spec.title, font=title_font)
        sw = draw.textlength(spec.subtitle, font=sub_font)
        draw.text(((w - tw) / 2 + 2, 98 + 2), spec.title, font=title_font, fill=(69, 10, 10))
        draw.text(((w - tw) / 2, 98), spec.title, font=title_font, fill=title_rgb)
        draw.rounded_rectangle((w // 2 - sw // 2 - 26, 198, w // 2 + sw // 2 + 26, 250), radius=24, fill=border)
        draw.text(((w - sw) / 2, 207), spec.subtitle, font=sub_font, fill=(127, 29, 29))

    elif spec.style == "cell":
        # Signal bars emblem on right
        bx = w - 122
        by = h // 2 + 34
        for idx in range(4):
            bh = 18 + idx * 16
            x0 = bx + idx * 18
            draw.rounded_rectangle((x0, by - bh, x0 + 12, by), radius=3, fill=accent if idx < 3 else border)

        title_font = fit_font(draw, ImageFont, spec.title, BOLD_FONTS, w - 220, 62)
        sub_font = fit_font(draw, ImageFont, spec.subtitle, BOLD_FONTS, w - 220, 34)
        draw.text((64, 90), spec.title, font=title_font, fill=title_rgb)
        draw.line((64, 178, w - 168, 178), fill=accent, width=4)
        draw.text((64, 198), spec.subtitle, font=sub_font, fill=sub_rgb)

    else:  # road_sign
        mid_y = h // 2
        draw.line((44, mid_y, w - 44, mid_y), fill=border, width=5)

        left_text = spec.title
        right_text = spec.subtitle
        top_font = fit_font(draw, ImageFont, left_text, BOLD_FONTS, w - 200, 48)
        bot_font = fit_font(draw, ImageFont, right_text, BOLD_FONTS, w - 200, 40)

        draw_direction_arrow(draw, 84, (pad + mid_y) // 2 + 4, "left", border, scale=28)
        draw.text((138, (pad + mid_y) // 2 - 26), left_text, font=top_font, fill=title_rgb)

        bot_cy = (mid_y + h - pad) // 2 - 4
        draw_direction_arrow(draw, w - 84, bot_cy, "right", border, scale=28)
        rw = draw.textlength(right_text, font=bot_font)
        draw.text((w - 138 - rw, bot_cy - 24), right_text, font=bot_font, fill=sub_rgb)

    return img.quantize(colors=64, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)


def main() -> None:
    parser = argparse.ArgumentParser(description="Generate Indonesian signboard PNGs for Batch v2 Phase 6.")
    parser.add_argument("--out-dir", type=Path, default=DEFAULT_OUT_DIR, help="Output directory for PNG signboards.")
    parser.add_argument("--dry-run", action="store_true", help="Print target output paths without importing Pillow.")
    args = parser.parse_args()

    out_dir: Path = args.out_dir
    if args.dry_run:
        for spec in SIGNBOARD_SPECS:
            target = out_dir / f"{spec.key}.png"
            print(f"[DRY-RUN] {target.as_posix()} ({spec.width}x{spec.height}) :: {spec.description}")
        return

    out_dir.mkdir(parents=True, exist_ok=True)
    for spec in SIGNBOARD_SPECS:
        rendered = render_signboard(spec)
        out_path = out_dir / f"{spec.key}.png"
        rendered.save(out_path, format="PNG", optimize=True)
        size_kb = out_path.stat().st_size / 1024
        print(f"{out_path.name}: {size_kb:.2f} KB ({spec.width}x{spec.height}, 8-bit 64 colors)")


if __name__ == "__main__":
    main()
