#!/usr/bin/env python3
"""Generate transparent 512x512 PNG math diagrams for Simulasi Ujian SD.

Output keys match ``src/shared/AssetIds.luau`` under ``AssetIds.Images``.
Uses 2x supersampling with Pillow for crisp anti-aliased lines and text.
"""

from __future__ import annotations

import argparse
import math
from pathlib import Path
from typing import TYPE_CHECKING, Callable, Sequence

if TYPE_CHECKING:
    from PIL import Image, ImageDraw, ImageFont

DEFAULT_OUT_DIR = Path("assets/generated_2d/math")
CANVAS_SIZE = 512
SCALE = 2  # Supersampling factor for smooth edges
RENDER_SIZE = CANVAS_SIZE * SCALE

# High-contrast, school-friendly RGBA palette (readable on light & dark UIs)
TRANSPARENT = (0, 0, 0, 0)
INK = (30, 41, 59, 255)  # Slate-800
TEXT_DARK = (15, 23, 42, 255)  # Slate-900
WHITE = (255, 255, 255, 255)
BLUE_FILL = (59, 130, 246, 255)  # Blue-500
BLUE_SOFT = (219, 234, 254, 245)  # Blue-100
AMBER_SOFT = (254, 243, 199, 255)  # Amber-100
AMBER_STROKE = (217, 119, 6, 255)  # Amber-600
RED_ACCENT = (220, 38, 38, 255)  # Red-600
TICK_MUTED = (100, 116, 139, 255)  # Slate-500

FONT_CANDIDATES: tuple[str, ...] = (
    "DejaVuSans-Bold.ttf",
    "LiberationSans-Bold.ttf",
    "Arial Bold.ttf",
    "arialbd.ttf",
    "DejaVuSans.ttf",
    "arial.ttf",
)


def _load_font(size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    from PIL import ImageFont

    scaled = size * SCALE
    for name in FONT_CANDIDATES:
        try:
            return ImageFont.truetype(name, scaled)
        except OSError:
            continue
    try:
        return ImageFont.load_default(size=scaled)
    except TypeError:
        return ImageFont.load_default()


def _new_canvas() -> tuple[Image.Image, ImageDraw.ImageDraw]:
    from PIL import Image, ImageDraw

    img = Image.new("RGBA", (RENDER_SIZE, RENDER_SIZE), TRANSPARENT)
    return img, ImageDraw.Draw(img)


def _finalize(img: Image.Image) -> Image.Image:
    from PIL import Image

    resampling = getattr(Image, "Resampling", Image).LANCZOS
    return img.resize((CANVAS_SIZE, CANVAS_SIZE), resampling)


def _draw_label(
    draw: ImageDraw.ImageDraw,
    xy: tuple[float, float],
    text: str,
    font: ImageFont.FreeTypeFont | ImageFont.ImageFont,
    fill: tuple[int, int, int, int] = TEXT_DARK,
    anchor: str = "mm",
) -> None:
    """Draw centered label with a crisp white halo for transparency readability."""
    draw.text(
        xy,
        text,
        font=font,
        fill=fill,
        anchor=anchor,
        stroke_width=4 * SCALE,
        stroke_fill=WHITE,
    )


def _draw_dashed_line(
    draw: ImageDraw.ImageDraw,
    start: tuple[float, float],
    end: tuple[float, float],
    fill: tuple[int, int, int, int],
    width: int,
    dash_len: float = 14.0,
    gap_len: float = 10.0,
) -> None:
    dx = end[0] - start[0]
    dy = end[1] - start[1]
    dist = math.hypot(dx, dy)
    if dist == 0:
        return
    ux, uy = dx / dist, dy / dist
    dash = dash_len * SCALE
    gap = gap_len * SCALE
    pos = 0.0
    while pos < dist:
        seg_end = min(pos + dash, dist)
        x1, y1 = start[0] + ux * pos, start[1] + uy * pos
        x2, y2 = start[0] + ux * seg_end, start[1] + uy * seg_end
        draw.line([(x1, y1), (x2, y2)], fill=fill, width=width)
        pos += dash + gap


def _draw_arrowhead(
    draw: ImageDraw.ImageDraw,
    tip: tuple[float, float],
    angle_rad: float,
    size: float,
    fill: tuple[int, int, int, int],
) -> None:
    s = size * SCALE
    left = (
        tip[0] - s * math.cos(angle_rad - math.pi / 6),
        tip[1] - s * math.sin(angle_rad - math.pi / 6),
    )
    right = (
        tip[0] - s * math.cos(angle_rad + math.pi / 6),
        tip[1] - s * math.sin(angle_rad + math.pi / 6),
    )
    draw.polygon([tip, left, right], fill=fill)


def _render_fraction_circle(
    numerator: int,
    denominator: int,
    label: str,
) -> Image.Image:
    """Render a circle divided into equal slices with ``numerator`` shaded."""
    img, draw = _new_canvas()
    cx = RENDER_SIZE / 2
    cy = 232 * SCALE
    r = 168 * SCALE
    bbox = (cx - r, cy - r, cx + r, cy + r)
    stroke_w = 7 * SCALE

    # Base white circle so unshaded slices stay legible on dark backgrounds.
    draw.ellipse(bbox, fill=WHITE, outline=INK, width=stroke_w)

    step = 360.0 / denominator
    start_base = -90.0  # 12 o'clock
    for i in range(numerator):
        start_deg = start_base + i * step
        end_deg = start_deg + step
        draw.pieslice(bbox, start=start_deg, end=end_deg, fill=BLUE_FILL, outline=INK, width=stroke_w)

    # Redraw radial dividers cleanly over slice seams.
    for i in range(denominator):
        angle = math.radians(start_base + i * step)
        ex = cx + r * math.cos(angle)
        ey = cy + r * math.sin(angle)
        draw.line([(cx, cy), (ex, ey)], fill=INK, width=stroke_w)

    # Outer border ring to keep outline uniform.
    draw.ellipse(bbox, outline=INK, width=stroke_w)

    font = _load_font(44)
    _draw_label(draw, (cx, 448 * SCALE), label, font)
    return _finalize(img)


def render_fraction_half() -> Image.Image:
    return _render_fraction_circle(1, 2, "1/2")


def render_fraction_quarter() -> Image.Image:
    return _render_fraction_circle(1, 4, "1/4")


def render_fraction_three_quarters() -> Image.Image:
    return _render_fraction_circle(3, 4, "3/4")


def render_angle_right() -> Image.Image:
    """Render a 90° right angle with a square corner marker and label."""
    img, draw = _new_canvas()
    ox, oy = 112 * SCALE, 384 * SCALE
    ray_v_end = (ox, 92 * SCALE)
    ray_h_end = (412 * SCALE, oy)
    sq = 68 * SCALE
    stroke_w = 9 * SCALE

    # Soft square marker in the corner.
    draw.rectangle(
        (ox, oy - sq, ox + sq, oy),
        fill=AMBER_SOFT,
        outline=AMBER_STROKE,
        width=6 * SCALE,
    )

    # Vertical and horizontal rays.
    draw.line([(ox, oy), ray_v_end], fill=INK, width=stroke_w)
    draw.line([(ox, oy), ray_h_end], fill=INK, width=stroke_w)

    # Arrowheads pointing up and right.
    _draw_arrowhead(draw, (ox, ray_v_end[1] - 4 * SCALE), -math.pi / 2, 18, INK)
    _draw_arrowhead(draw, (ray_h_end[0] + 4 * SCALE, oy), 0.0, 18, INK)

    # Vertex dot.
    dot_r = 9 * SCALE
    draw.ellipse((ox - dot_r, oy - dot_r, ox + dot_r, oy + dot_r), fill=BLUE_FILL, outline=INK, width=4 * SCALE)

    font_angle = _load_font(44)
    font_sub = _load_font(30)
    _draw_label(draw, (ox + 132 * SCALE, oy - 112 * SCALE), "90°", font_angle, fill=AMBER_STROKE)
    _draw_label(draw, (RENDER_SIZE / 2, 448 * SCALE), "Sudut Siku-siku", font_sub, fill=TEXT_DARK)
    return _finalize(img)


def render_clock_0730() -> Image.Image:
    """Render an analog clock showing 07:30."""
    img, draw = _new_canvas()
    cx = RENDER_SIZE / 2
    cy = 240 * SCALE
    outer_r = 188 * SCALE
    inner_r = 172 * SCALE

    # Outer bezel and clean white face.
    draw.ellipse(
        (cx - outer_r, cy - outer_r, cx + outer_r, cy + outer_r),
        fill=BLUE_FILL,
        outline=INK,
        width=7 * SCALE,
    )
    draw.ellipse(
        (cx - inner_r, cy - inner_r, cx + inner_r, cy + inner_r),
        fill=WHITE,
        outline=INK,
        width=5 * SCALE,
    )

    # 60 minute ticks and 12 bold hour ticks.
    for m in range(60):
        angle = math.radians(m * 6.0 - 90.0)
        is_hour = m % 5 == 0
        r_start = inner_r - (20 if is_hour else 11) * SCALE
        r_end = inner_r - 4 * SCALE
        x1, y1 = cx + r_start * math.cos(angle), cy + r_start * math.sin(angle)
        x2, y2 = cx + r_end * math.cos(angle), cy + r_end * math.sin(angle)
        draw.line(
            [(x1, y1), (x2, y2)],
            fill=INK if is_hour else TICK_MUTED,
            width=(6 if is_hour else 3) * SCALE,
        )

    # Clock numerals 1..12.
    num_font = _load_font(28)
    num_r = 128 * SCALE
    for h in range(1, 13):
        angle = math.radians(h * 30.0 - 90.0)
        nx = cx + num_r * math.cos(angle)
        ny = cy + num_r * math.sin(angle)
        draw.text((nx, ny), str(h), font=num_font, fill=TEXT_DARK, anchor="mm")

    # 07:30 -> hour hand at 7.5 * 30° = 225°, minute hand at 30 * 6° = 180°.
    hour_angle = math.radians((7 + 30 / 60) * 30.0 - 90.0)
    min_angle = math.radians(30 * 6.0 - 90.0)

    hour_len = 94 * SCALE
    min_len = 136 * SCALE

    hx, hy = cx + hour_len * math.cos(hour_angle), cy + hour_len * math.sin(hour_angle)
    mx, my = cx + min_len * math.cos(min_angle), cy + min_len * math.sin(min_angle)

    draw.line([(cx, cy), (hx, hy)], fill=INK, width=13 * SCALE)
    draw.line([(cx, cy), (mx, my)], fill=RED_ACCENT, width=8 * SCALE)

    # Center cap.
    cap_r = 11 * SCALE
    draw.ellipse((cx - cap_r, cy - cap_r, cx + cap_r, cy + cap_r), fill=INK, outline=WHITE, width=3 * SCALE)

    label_font = _load_font(34)
    _draw_label(draw, (cx, 462 * SCALE), "07:30", label_font)
    return _finalize(img)


def render_triangle_area() -> Image.Image:
    """Render a triangle labeled with base ``a = 8 cm`` and height ``t = 6 cm``."""
    img, draw = _new_canvas()
    left = (72 * SCALE, 384 * SCALE)
    right = (440 * SCALE, 384 * SCALE)
    apex = (232 * SCALE, 112 * SCALE)
    foot = (apex[0], left[1])
    stroke_w = 8 * SCALE

    # Triangle body.
    draw.polygon([left, right, apex], fill=BLUE_SOFT)
    draw.line([left, right, apex, left], fill=INK, width=stroke_w, joint="curve")

    # Right-angle square marker at the foot of the altitude.
    sq = 26 * SCALE
    draw.rectangle(
        (foot[0], foot[1] - sq, foot[0] + sq, foot[1]),
        fill=AMBER_SOFT,
        outline=RED_ACCENT,
        width=4 * SCALE,
    )

    # Dashed vertical height line.
    _draw_dashed_line(draw, apex, foot, fill=RED_ACCENT, width=6 * SCALE)

    # Labels.
    font = _load_font(34)
    _draw_label(draw, ((left[0] + right[0]) / 2, 434 * SCALE), "a = 8 cm", font, fill=TEXT_DARK)
    _draw_label(draw, (foot[0] + 84 * SCALE, (apex[1] + foot[1]) / 2), "t = 6 cm", font, fill=RED_ACCENT)
    return _finalize(img)


def render_rectangle_perimeter() -> Image.Image:
    """Render a rectangle labeled with ``p = 10 cm`` and ``l = 5 cm``."""
    img, draw = _new_canvas()
    # 2:1 aspect ratio matching 10 cm : 5 cm, leaving room for the right label.
    x0, y0 = 48 * SCALE, 170 * SCALE
    x1, y1 = 328 * SCALE, 310 * SCALE
    stroke_w = 8 * SCALE

    draw.rectangle((x0, y0, x1, y1), fill=BLUE_SOFT, outline=INK, width=stroke_w)

    # Subtle matching tick marks for opposite congruent sides.
    tick = 11 * SCALE
    mid_x = (x0 + x1) / 2
    mid_y = (y0 + y1) / 2
    # Single ticks on left/right (width l)
    draw.line([(x0 - tick, mid_y), (x0 + tick, mid_y)], fill=RED_ACCENT, width=5 * SCALE)
    draw.line([(x1 - tick, mid_y), (x1 + tick, mid_y)], fill=RED_ACCENT, width=5 * SCALE)
    # Double ticks on top/bottom (length p)
    for offset in (-8 * SCALE, 8 * SCALE):
        draw.line([(mid_x + offset, y0 - tick), (mid_x + offset, y0 + tick)], fill=BLUE_FILL, width=5 * SCALE)
        draw.line([(mid_x + offset, y1 - tick), (mid_x + offset, y1 + tick)], fill=BLUE_FILL, width=5 * SCALE)

    font = _load_font(30)
    _draw_label(draw, (mid_x, y1 + 48 * SCALE), "p = 10 cm", font, fill=TEXT_DARK)
    _draw_label(draw, (x1 + 18 * SCALE, mid_y), "l = 5 cm", font, fill=RED_ACCENT, anchor="lm")
    return _finalize(img)


DIAGRAMS: dict[str, Callable[[], Image.Image]] = {
    "math_fraction_half": render_fraction_half,
    "math_fraction_quarter": render_fraction_quarter,
    "math_fraction_three_quarters": render_fraction_three_quarters,
    "math_angle_right": render_angle_right,
    "math_clock_0730": render_clock_0730,
    "math_triangle_area": render_triangle_area,
    "math_rectangle_perimeter": render_rectangle_perimeter,
}


def parse_args(argv: Sequence[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Generate transparent 512x512 math diagram PNGs for Simulasi Ujian SD.",
    )
    parser.add_argument(
        "--out-dir",
        type=Path,
        default=DEFAULT_OUT_DIR,
        help=f"Output directory for generated PNGs (default: {DEFAULT_OUT_DIR})",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Print planned output paths without importing Pillow or writing files.",
    )
    return parser.parse_args(argv)


def main(argv: Sequence[str] | None = None) -> int:
    args = parse_args(argv)
    out_dir: Path = args.out_dir

    if args.dry_run:
        for key in DIAGRAMS:
            print(out_dir / f"{key}.png")
        return 0

    try:
        import PIL  # noqa: F401
    except ImportError as exc:
        raise SystemExit("Pillow is required to render PNGs. Install with: pip install Pillow") from exc

    out_dir.mkdir(parents=True, exist_ok=True)
    for key, renderer in DIAGRAMS.items():
        target = out_dir / f"{key}.png"
        image = renderer()
        image.save(target, format="PNG")
        print(f"Generated {target}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
