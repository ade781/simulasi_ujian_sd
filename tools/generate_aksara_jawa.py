#!/usr/bin/env python3
"""Generate transparent 512x512 PNG sprites for the 20 Aksara Jawa nglegena glyphs.

Keys match `src/shared/AssetIds.luau`. When no Javanese TTF font (such as
`NotoSansJavanese-Regular.ttf`) is found, the script renders clean styled
placeholder cards showing the transliteration and Unicode codepoint.
"""

from __future__ import annotations

import argparse
from dataclasses import dataclass
from pathlib import Path
import sys
from typing import TYPE_CHECKING, Sequence

if TYPE_CHECKING:
    from PIL import Image, ImageFont

CANVAS_SIZE = 512
DEFAULT_OUT_DIR = Path("assets/generated_2d/aksara_jawa")
NOTO_DOWNLOAD_URL = "https://fonts.google.com/noto/specimen/Noto+Sans+Javanese"


@dataclass(frozen=True)
class AksaraGlyph:
    key: str
    latin: str
    codepoint: int

    @property
    def char(self) -> str:
        return chr(self.codepoint)

    @property
    def codepoint_label(self) -> str:
        return f"U+{self.codepoint:04X}"


AKSARA_NGLEGENA: tuple[AksaraGlyph, ...] = (
    AksaraGlyph("aksara_ha", "ha", 0xA9B2),
    AksaraGlyph("aksara_na", "na", 0xA9A4),
    AksaraGlyph("aksara_ca", "ca", 0xA995),
    AksaraGlyph("aksara_ra", "ra", 0xA9AB),
    AksaraGlyph("aksara_ka", "ka", 0xA98F),
    AksaraGlyph("aksara_da", "da", 0xA9A2),
    AksaraGlyph("aksara_ta", "ta", 0xA9A0),
    AksaraGlyph("aksara_sa", "sa", 0xA9B1),
    AksaraGlyph("aksara_wa", "wa", 0xA9AE),
    AksaraGlyph("aksara_la", "la", 0xA9AD),
    AksaraGlyph("aksara_pa", "pa", 0xA9A5),
    AksaraGlyph("aksara_dha", "dha", 0xA99D),
    AksaraGlyph("aksara_ja", "ja", 0xA997),
    AksaraGlyph("aksara_ya", "ya", 0xA9AA),
    AksaraGlyph("aksara_nya", "nya", 0xA99A),
    AksaraGlyph("aksara_ma", "ma", 0xA9A9),
    AksaraGlyph("aksara_ga", "ga", 0xA992),
    AksaraGlyph("aksara_ba", "ba", 0xA9A7),
    AksaraGlyph("aksara_tha", "tha", 0xA99B),
    AksaraGlyph("aksara_nga", "nga", 0xA994),
)

DEFAULT_JAVANESE_FONT_PATHS: tuple[Path, ...] = (
    Path("assets/fonts/NotoSansJavanese-Regular.ttf"),
    Path("assets/fonts/NotoSansJavanese-Bold.ttf"),
    Path("NotoSansJavanese-Regular.ttf"),
    Path("/usr/share/fonts/truetype/noto/NotoSansJavanese-Regular.ttf"),
    Path("/usr/share/fonts/opentype/noto/NotoSansJavanese-Regular.otf"),
    Path("/usr/local/share/fonts/NotoSansJavanese-Regular.ttf"),
    Path("C:/Windows/Fonts/NotoSansJavanese-Regular.ttf"),
    Path("C:/Windows/Fonts/javatext.ttf"),
)

UI_FONT_CANDIDATES: tuple[str, ...] = (
    "DejaVuSans-Bold.ttf",
    "LiberationSans-Bold.ttf",
    "arialbd.ttf",
    "arial.ttf",
    "SegoeUI.ttf",
    "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
    "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf",
    "C:/Windows/Fonts/arialbd.ttf",
    "C:/Windows/Fonts/arial.ttf",
)


def _find_javanese_font(explicit_path: Path | None) -> Path | None:
    if explicit_path is not None:
        if not explicit_path.is_file():
            raise FileNotFoundError(f"Font file not found: {explicit_path}")
        return explicit_path

    for candidate in DEFAULT_JAVANESE_FONT_PATHS:
        if candidate.is_file():
            return candidate
    return None


def _load_ui_font(
    image_font_mod: object,
    size: int,
) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    truetype = getattr(image_font_mod, "truetype")
    load_default = getattr(image_font_mod, "load_default")

    for name in UI_FONT_CANDIDATES:
        try:
            return truetype(name, size=size)
        except OSError:
            continue
    return load_default()


def _draw_centered_text(
    draw: object,
    box: tuple[int, int, int, int],
    text: str,
    font: ImageFont.FreeTypeFont | ImageFont.ImageFont,
    fill: tuple[int, int, int, int],
) -> None:
    left, top, right, bottom = box
    textbbox = getattr(draw, "textbbox")
    draw_text = getattr(draw, "text")

    bbox = textbbox((0, 0), text, font=font)
    text_w = bbox[2] - bbox[0]
    text_h = bbox[3] - bbox[1]
    x = left + (right - left - text_w) / 2 - bbox[0]
    y = top + (bottom - top - text_h) / 2 - bbox[1]
    draw_text((x, y), text, font=font, fill=fill)


def _render_glyph_image(
    glyph: AksaraGlyph,
    javanese_font: ImageFont.FreeTypeFont | None,
    image_mod: object,
    image_draw_mod: object,
    image_font_mod: object,
    size: int = CANVAS_SIZE,
) -> Image.Image:
    new_image = getattr(image_mod, "new")
    draw_factory = getattr(image_draw_mod, "Draw")

    img: Image.Image = new_image("RGBA", (size, size), (0, 0, 0, 0))
    draw = draw_factory(img)

    if javanese_font is not None:
        _draw_centered_text(
            draw,
            (32, 32, size - 32, size - 32),
            glyph.char,
            javanese_font,
            (28, 36, 48, 255),
        )
        return img

    # Fallback styled placeholder card when no Javanese TTF font is installed.
    pad = 28
    card_box = (pad, pad, size - pad, size - pad)
    draw.rounded_rectangle(
        card_box,
        radius=36,
        fill=(255, 251, 240, 245),
        outline=(180, 128, 60, 255),
        width=6,
    )
    draw.rounded_rectangle(
        (pad + 20, pad + 20, size - pad - 20, pad + 88),
        radius=16,
        fill=(180, 128, 60, 255),
    )

    label_font = _load_ui_font(image_font_mod, size=28)
    main_font = _load_ui_font(image_font_mod, size=144)
    code_font = _load_ui_font(image_font_mod, size=34)
    hint_font = _load_ui_font(image_font_mod, size=22)

    _draw_centered_text(
        draw,
        (pad + 20, pad + 20, size - pad - 20, pad + 88),
        "AKSARA JAWA",
        label_font,
        (255, 251, 240, 255),
    )
    _draw_centered_text(
        draw,
        (pad + 24, 128, size - pad - 24, 336),
        glyph.latin,
        main_font,
        (45, 35, 24, 255),
    )
    _draw_centered_text(
        draw,
        (pad + 24, 344, size - pad - 24, 404),
        glyph.codepoint_label,
        code_font,
        (120, 82, 36, 255),
    )
    _draw_centered_text(
        draw,
        (pad + 24, 412, size - pad - 24, size - pad - 20),
        "PLACEHOLDER - NO FONT",
        hint_font,
        (150, 110, 65, 230),
    )
    return img


def _build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Render 512x512 transparent PNG sprites for Aksara Jawa nglegena.",
    )
    parser.add_argument(
        "--out-dir",
        type=Path,
        default=DEFAULT_OUT_DIR,
        help=f"Output directory for PNG files (default: {DEFAULT_OUT_DIR}).",
    )
    parser.add_argument(
        "--font",
        type=Path,
        default=None,
        help="Path to a Javanese TTF/OTF font (e.g. NotoSansJavanese-Regular.ttf).",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Print planned output paths without importing Pillow or writing files.",
    )
    return parser


def main(argv: Sequence[str] | None = None) -> int:
    args = _build_parser().parse_args(argv)
    out_dir: Path = args.out_dir

    if args.dry_run:
        print(f"Dry run: would generate {len(AKSARA_NGLEGENA)} PNG(s) in {out_dir}")
        for glyph in AKSARA_NGLEGENA:
            target = out_dir / f"{glyph.key}.png"
            print(f"  {target}  ({glyph.latin}, {glyph.codepoint_label})")
        return 0

    try:
        from PIL import Image, ImageDraw, ImageFont
    except ImportError:
        print(
            "Error: Pillow is required to generate PNGs. Install it with: pip install Pillow",
            file=sys.stderr,
        )
        return 1

    try:
        font_path = _find_javanese_font(args.font)
    except FileNotFoundError as exc:
        print(f"Error: {exc}", file=sys.stderr)
        return 1

    javanese_font: ImageFont.FreeTypeFont | None = None
    if font_path is not None:
        javanese_font = ImageFont.truetype(str(font_path), size=280)
        print(f"Using Javanese font: {font_path}")
    else:
        print(
            "Warning: No Javanese font (e.g. NotoSansJavanese-Regular.ttf) found. "
            "Generating styled placeholder cards.\n"
            f"  1. Download Noto Sans Javanese from: {NOTO_DOWNLOAD_URL}\n"
            "  2. Re-run with: python3 tools/generate_aksara_jawa.py "
            "--font /path/to/NotoSansJavanese-Regular.ttf",
            file=sys.stderr,
        )

    out_dir.mkdir(parents=True, exist_ok=True)
    for glyph in AKSARA_NGLEGENA:
        target = out_dir / f"{glyph.key}.png"
        image = _render_glyph_image(
            glyph=glyph,
            javanese_font=javanese_font,
            image_mod=Image,
            image_draw_mod=ImageDraw,
            image_font_mod=ImageFont,
        )
        image.save(target, format="PNG")

    mode = "glyphs" if javanese_font is not None else "placeholder cards"
    print(f"Generated {len(AKSARA_NGLEGENA)} Aksara Jawa {mode} in {out_dir}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
