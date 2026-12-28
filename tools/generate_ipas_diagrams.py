#!/usr/bin/env python3
"""Generate transparent 512x512 IPAS and school map PNG diagrams for Simulasi Ujian SD.

Outputs match the exact image keys in `src/shared/AssetIds.luau`:
- ipas_compass_directions.png
- ipas_food_chain.png
- ipas_water_cycle.png
- map_sdn_cimpon_denah.png
"""

from __future__ import annotations

import argparse
import json
import math
from pathlib import Path
from typing import TYPE_CHECKING, Any, Callable

if TYPE_CHECKING:
    from PIL import Image, ImageDraw, ImageFont

REPO_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_OUT_DIR = REPO_ROOT / "assets" / "generated_2d" / "ipas"
DEFAULT_MAP_JSON = REPO_ROOT / "data" / "map" / "sdn_cimpon_denah.json"

CANVAS_SIZE = 512
TRANSPARENT = (0, 0, 0, 0)
NAVY = (15, 23, 42, 255)
SLATE = (71, 85, 105, 255)
WHITE = (255, 255, 255, 255)
CARD_BG = (248, 250, 252, 235)
CARD_BORDER = (148, 163, 184, 255)

FONT_CANDIDATES = (
    "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
    "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
    "C:/Windows/Fonts/arialbd.ttf",
    "C:/Windows/Fonts/arial.ttf",
)

SHORT_MAP_LABELS: dict[str, str] = {
    "ruang_alat_olahraga": "Alat OR",
    "kelas_1": "Kls 1",
    "kelas_2": "Kls 2",
    "kelas_3": "Kls 3",
    "kelas_4": "Kls 4",
    "kelas_5": "Kls 5",
    "kelas_6": "Kls 6",
    "selasar_tengah": "Selasar",
    "ruang_guru": "R. Guru",
    "dapur": "Dapur",
    "kantin": "Kantin",
    "toilet_belakang": "WC",
    "bangunan_utara": "R. Warga",
    "mushola": "Mushola",
    "sayap_selatan": "Perpus",
    "parkiran_sepeda": "Parkir",
    "halaman": "Halaman\nUpacara",
    "gerbang_utama": "Gerbang",
    "jalan_depan": "Jalan",
    "lahan_kosong_selatan": "Lahan",
    "seberang_kanopi_galvalum": "R. Warga",
    "seberang_rumah_2": "R. Warga",
    "seberang_rumah_1": "Kios",
    "suro_garage": "Garage",
    "sawah_barat": "Sawah",
}


def load_font(size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    """Load a crisp sans-serif font, falling back to Pillow's default font."""
    from PIL import ImageFont

    for candidate in FONT_CANDIDATES:
        if Path(candidate).exists():
            try:
                return ImageFont.truetype(candidate, size=size)
            except OSError:
                continue
    return ImageFont.load_default()


def hex_to_rgba(color: str, alpha: int = 255) -> tuple[int, int, int, int]:
    """Convert a #RRGGBB hex string into an RGBA tuple."""
    clean = color.lstrip("#")
    if len(clean) != 6:
        return (148, 163, 184, alpha)
    return (int(clean[0:2], 16), int(clean[2:4], 16), int(clean[4:6], 16), alpha)


def draw_centered_text(
    draw: ImageDraw.ImageDraw,
    xy: tuple[float, float],
    text: str,
    font: ImageFont.FreeTypeFont | ImageFont.ImageFont,
    fill: tuple[int, int, int, int] = NAVY,
) -> None:
    """Draw single or multi-line text centered at xy."""
    draw.multiline_text(xy, text, font=font, fill=fill, anchor="mm", align="center", spacing=2)


def draw_arrow(
    draw: ImageDraw.ImageDraw,
    start: tuple[float, float],
    end: tuple[float, float],
    color: tuple[int, int, int, int],
    width: int = 5,
    head_len: float = 14.0,
    head_angle_deg: float = 28.0,
) -> None:
    """Draw a straight line with a filled triangular arrowhead at end."""
    draw.line([start, end], fill=color, width=width)
    dx = end[0] - start[0]
    dy = end[1] - start[1]
    angle = math.atan2(dy, dx)
    spread = math.radians(head_angle_deg)
    left = (
        end[0] - head_len * math.cos(angle - spread),
        end[1] - head_len * math.sin(angle - spread),
    )
    right = (
        end[0] - head_len * math.cos(angle + spread),
        end[1] - head_len * math.sin(angle + spread),
    )
    draw.polygon([end, left, right], fill=color)


def draw_title(draw: ImageDraw.ImageDraw, text: str) -> None:
    """Draw a subtle rounded title pill at the top of the diagram."""
    font = load_font(20)
    bbox = draw.textbbox((0, 0), text, font=font)
    tw = bbox[2] - bbox[0]
    pad_x = 18
    x0 = (CANVAS_SIZE - tw) / 2 - pad_x
    x1 = (CANVAS_SIZE + tw) / 2 + pad_x
    draw.rounded_rectangle([x0, 14, x1, 50], radius=14, fill=CARD_BG, outline=CARD_BORDER, width=2)
    draw_centered_text(draw, (CANVAS_SIZE / 2, 32), text, font, fill=NAVY)


def render_compass_directions() -> Image.Image:
    """Render an 8-point compass diagram (Utara, Timur, Selatan, Barat + NE/SE/SW/NW)."""
    from PIL import Image, ImageDraw

    img = Image.new("RGBA", (CANVAS_SIZE, CANVAS_SIZE), TRANSPARENT)
    draw = ImageDraw.Draw(img)
    draw_title(draw, "8 Arah Mata Angin")

    cx, cy = 256.0, 274.0
    outer_r = 152.0
    inner_r = 46.0
    inter_r = 112.0
    cardinal_tip_r = 148.0

    # Backdrop rings
    draw.ellipse(
        [cx - outer_r, cy - outer_r, cx + outer_r, cy + outer_r],
        fill=(248, 250, 252, 232),
        outline=NAVY,
        width=4,
    )
    draw.ellipse(
        [cx - (outer_r - 12), cy - (outer_r - 12), cx + (outer_r - 12), cy + (outer_r - 12)],
        outline=(203, 213, 225, 255),
        width=2,
    )

    # Tick marks every 45 degrees
    for deg in range(0, 360, 45):
        rad = math.radians(deg - 90)
        p0 = (cx + (outer_r - 12) * math.cos(rad), cy + (outer_r - 12) * math.sin(rad))
        p1 = (cx + outer_r * math.cos(rad), cy + outer_r * math.sin(rad))
        draw.line([p0, p1], fill=SLATE, width=3)

    # Intercardinal points (NE, SE, SW, NW)
    for deg in (45, 135, 225, 315):
        rad = math.radians(deg - 90)
        tip = (cx + inter_r * math.cos(rad), cy + inter_r * math.sin(rad))
        left = (cx + inner_r * 0.65 * math.cos(rad - 0.55), cy + inner_r * 0.65 * math.sin(rad - 0.55))
        right = (cx + inner_r * 0.65 * math.cos(rad + 0.55), cy + inner_r * 0.65 * math.sin(rad + 0.55))
        draw.polygon([(cx, cy), left, tip], fill=(56, 189, 248, 255), outline=NAVY)
        draw.polygon([(cx, cy), tip, right], fill=(2, 132, 199, 255), outline=NAVY)

    # Cardinal points (N, E, S, W)
    for deg in (0, 90, 180, 270):
        rad = math.radians(deg - 90)
        tip = (cx + cardinal_tip_r * math.cos(rad), cy + cardinal_tip_r * math.sin(rad))
        left = (cx + inner_r * math.cos(rad - 0.58), cy + inner_r * math.sin(rad - 0.58))
        right = (cx + inner_r * math.cos(rad + 0.58), cy + inner_r * math.sin(rad + 0.58))
        is_north = deg == 0
        light_col = (239, 68, 68, 255) if is_north else (241, 245, 249, 255)
        dark_col = (185, 28, 28, 255) if is_north else (30, 41, 59, 255)
        draw.polygon([(cx, cy), left, tip], fill=light_col, outline=NAVY)
        draw.polygon([(cx, cy), tip, right], fill=dark_col, outline=NAVY)

    # Center cap
    draw.ellipse([cx - 14, cy - 14, cx + 14, cy + 14], fill=(250, 204, 21, 255), outline=NAVY, width=3)

    # Labels
    font_main = load_font(18)
    font_sub = load_font(13)
    cardinal_labels = [
        (0, "Utara (U)", (185, 28, 28, 255), 184),
        (90, "Timur (T)", NAVY, 196),
        (180, "Selatan (S)", NAVY, 184),
        (270, "Barat (B)", NAVY, 196),
    ]
    for deg, label, color, dist in cardinal_labels:
        rad = math.radians(deg - 90)
        lx = cx + dist * math.cos(rad)
        ly = cy + dist * math.sin(rad)
        draw.rounded_rectangle([lx - 48, ly - 15, lx + 48, ly + 15], radius=8, fill=CARD_BG, outline=CARD_BORDER, width=2)
        draw_centered_text(draw, (lx, ly), label, font_main if deg in (0, 180) else load_font(16), fill=color)

    inter_labels = [
        (45, "TL\n(NE)"),
        (135, "TG\n(SE)"),
        (225, "BD\n(SW)"),
        (315, "BL\n(NW)"),
    ]
    for deg, label in inter_labels:
        rad = math.radians(deg - 90)
        lx = cx + 178 * math.cos(rad)
        ly = cy + 178 * math.sin(rad)
        draw.rounded_rectangle([lx - 26, ly - 19, lx + 26, ly + 19], radius=8, fill=(224, 242, 254, 235), outline=(2, 132, 199, 255), width=2)
        draw_centered_text(draw, (lx, ly), label, font_sub, fill=NAVY)

    return img


def render_food_chain() -> Image.Image:
    """Render a 5-step food chain: Padi -> Belalang -> Katak -> Ular -> Elang."""
    from PIL import Image, ImageDraw

    img = Image.new("RGBA", (CANVAS_SIZE, CANVAS_SIZE), TRANSPARENT)
    draw = ImageDraw.Draw(img)
    draw_title(draw, "Rantai Makanan Ekosistem Sawah")

    nodes: list[tuple[str, str, tuple[int, int, int, int], float, float]] = [
        ("Padi", "Produsen", (34, 197, 94, 255), 98.0, 168.0),
        ("Belalang", "Konsumen I", (132, 204, 22, 255), 256.0, 168.0),
        ("Katak", "Konsumen II", (20, 184, 166, 255), 414.0, 168.0),
        ("Ular", "Konsumen III", (245, 158, 11, 255), 177.0, 344.0),
        ("Elang", "Konsumen IV", (239, 68, 68, 255), 335.0, 344.0),
    ]

    box_w, box_h = 114.0, 106.0
    font_name = load_font(17)
    font_role = load_font(12)

    for name, role, accent, cx, cy in nodes:
        x0, y0 = cx - box_w / 2, cy - box_h / 2
        x1, y1 = cx + box_w / 2, cy + box_h / 2
        draw.rounded_rectangle([x0, y0, x1, y1], radius=16, fill=CARD_BG, outline=accent, width=4)
        # Icon circle
        icon_y = cy - 16
        draw.ellipse([cx - 24, icon_y - 24, cx + 24, icon_y + 24], fill=accent, outline=NAVY, width=2)
        _draw_food_chain_glyph(draw, name, cx, icon_y)
        draw_centered_text(draw, (cx, cy + 20), name, font_name, fill=NAVY)
        draw_centered_text(draw, (cx, cy + 39), role, font_role, fill=SLATE)

    arrow_color = (30, 41, 59, 255)
    # Row 1: Padi -> Belalang -> Katak
    draw_arrow(draw, (158, 168), (196, 168), arrow_color, width=5)
    draw_arrow(draw, (316, 168), (354, 168), arrow_color, width=5)
    # Connector: Katak down-left to Ular
    draw.line([(414, 224), (414, 258), (177, 258)], fill=arrow_color, width=5)
    draw_arrow(draw, (177, 258), (177, 288), arrow_color, width=5)
    # Row 2: Ular -> Elang
    draw_arrow(draw, (237, 344), (275, 344), arrow_color, width=5)

    # Footer note
    footer_font = load_font(13)
    draw.rounded_rectangle([86, 434, 426, 470], radius=12, fill=CARD_BG, outline=CARD_BORDER, width=2)
    draw_centered_text(draw, (256, 452), "Energi mengalir dari produsen menuju puncak", footer_font, fill=SLATE)

    return img


def _draw_food_chain_glyph(draw: ImageDraw.ImageDraw, name: str, cx: float, cy: float) -> None:
    """Draw a minimal geometric icon for a food chain node."""
    if name == "Padi":
        draw.line([(cx, cy + 14), (cx, cy - 12)], fill=WHITE, width=3)
        for dy in (-6, 0, 6):
            draw.line([(cx, cy + dy), (cx - 10, cy + dy - 6)], fill=WHITE, width=3)
            draw.line([(cx, cy + dy), (cx + 10, cy + dy - 6)], fill=WHITE, width=3)
    elif name == "Belalang":
        draw.ellipse([cx - 11, cy - 5, cx + 11, cy + 5], fill=WHITE)
        draw.line([(cx - 4, cy + 2), (cx - 12, cy + 12)], fill=WHITE, width=3)
        draw.line([(cx + 6, cy - 4), (cx + 13, cy - 12)], fill=WHITE, width=2)
    elif name == "Katak":
        draw.ellipse([cx - 11, cy - 6, cx + 11, cy + 10], fill=WHITE)
        draw.ellipse([cx - 9, cy - 11, cx - 2, cy - 4], fill=WHITE)
        draw.ellipse([cx + 2, cy - 11, cx + 9, cy - 4], fill=WHITE)
    elif name == "Ular":
        draw.line(
            [(cx - 12, cy + 9), (cx - 4, cy + 2), (cx + 5, cy - 2), (cx + 2, cy - 9), (cx + 11, cy - 11)],
            fill=WHITE,
            width=4,
        )
    elif name == "Elang":
        draw.arc([cx - 15, cy - 10, cx + 1, cy + 10], start=190, end=350, fill=WHITE, width=4)
        draw.arc([cx - 1, cy - 10, cx + 15, cy + 10], start=190, end=350, fill=WHITE, width=4)


def render_water_cycle() -> Image.Image:
    """Render a water cycle schematic: Evaporasi -> Kondensasi -> Presipitasi -> Koleksi."""
    from PIL import Image, ImageDraw

    img = Image.new("RGBA", (CANVAS_SIZE, CANVAS_SIZE), TRANSPARENT)
    draw = ImageDraw.Draw(img)
    draw_title(draw, "Siklus Air (Daur Air)")

    # Backdrop card
    draw.rounded_rectangle([24, 64, 488, 482], radius=22, fill=(240, 249, 255, 232), outline=(56, 189, 248, 255), width=3)

    # Sun (top left)
    draw.ellipse([54, 92, 114, 152], fill=(250, 204, 21, 255), outline=(217, 119, 6, 255), width=3)
    for deg in range(0, 360, 45):
        rad = math.radians(deg)
        p0 = (84 + 34 * math.cos(rad), 122 + 34 * math.sin(rad))
        p1 = (84 + 44 * math.cos(rad), 122 + 44 * math.sin(rad))
        draw.line([p0, p1], fill=(217, 119, 6, 255), width=3)

    # Cloud (top right / center-right)
    _draw_cloud(draw, 336, 128, (255, 255, 255, 255), (100, 116, 139, 255))

    # Raindrops (precipitation)
    for rx, ry in ((298, 178), (326, 194), (354, 178), (376, 196), (312, 224), (344, 234), (372, 226)):
        draw.line([(rx, ry), (rx - 4, ry + 14)], fill=(2, 132, 199, 255), width=4)

    # Mountain / land (right) and sea / lake (left-bottom)
    draw.polygon([(232, 390), (356, 256), (484, 390)], fill=(120, 113, 108, 255), outline=NAVY)
    draw.polygon([(316, 300), (356, 256), (396, 300)], fill=(226, 232, 240, 255), outline=NAVY)
    draw.rectangle([28, 390, 484, 478], fill=(14, 165, 233, 255), outline=NAVY, width=2)
    draw.polygon([(264, 390), (332, 330), (484, 330), (484, 478), (264, 478)], fill=(34, 197, 94, 255), outline=NAVY)

    # Cycle arrows
    evap_col = (234, 88, 12, 255)
    cond_col = (51, 65, 85, 255)
    prec_col = (2, 132, 199, 255)
    coll_col = (15, 118, 110, 255)

    draw_arrow(draw, (112, 368), (112, 210), evap_col, width=5)
    draw_arrow(draw, (148, 164), (244, 132), cond_col, width=5)
    draw_arrow(draw, (336, 200), (336, 252), prec_col, width=5)
    draw_arrow(draw, (292, 418), (186, 418), coll_col, width=5)

    # Stage label badges
    badge_font = load_font(14)
    badges = [
        (112, 286, "1. Evaporasi\n(Penguapan)", evap_col),
        (256, 86, "2. Kondensasi\n(Awan)", cond_col),
        (410, 218, "3. Presipitasi\n(Hujan)", prec_col),
        (178, 444, "4. Koleksi (Laut/Sungai)", coll_col),
    ]
    for bx, by, text, border_col in badges:
        half_w = 96 if "4." in text else 66
        half_h = 18 if "4." in text else 24
        draw.rounded_rectangle(
            [bx - half_w, by - half_h, bx + half_w, by + half_h],
            radius=10,
            fill=CARD_BG,
            outline=border_col,
            width=2,
        )
        draw_centered_text(draw, (bx, by), text, badge_font, fill=NAVY)

    return img


def _draw_cloud(
    draw: ImageDraw.ImageDraw,
    cx: float,
    cy: float,
    fill: tuple[int, int, int, int],
    outline: tuple[int, int, int, int],
) -> None:
    """Draw a simple multi-lobe cloud centered near (cx, cy)."""
    lobes = [
        (cx - 48, cy - 12, cx - 4, cy + 32),
        (cx - 26, cy - 32, cx + 26, cy + 20),
        (cx + 2, cy - 22, cx + 52, cy + 28),
        (cx - 60, cy + 2, cx + 60, cy + 36),
    ]
    for box in lobes:
        draw.ellipse(box, fill=fill, outline=outline, width=2)
    draw.rectangle([cx - 44, cy + 2, cx + 44, cy + 32], fill=fill)


def load_map_data(map_json: Path) -> dict[str, Any]:
    """Load and validate the minimal fields of `sdn_cimpon_denah.json`."""
    data = json.loads(map_json.read_text(encoding="utf-8"))
    if not isinstance(data, dict) or not isinstance(data.get("zones"), list):
        raise ValueError(f"Invalid denah JSON format: {map_json}")
    return data


def render_sdn_cimpon_denah(map_json: Path = DEFAULT_MAP_JSON) -> Image.Image:
    """Render a clean labeled schematic map of SDN Cimpon from `sdn_cimpon_denah.json`."""
    from PIL import Image, ImageDraw

    data = load_map_data(map_json)
    zones: list[dict[str, Any]] = data["zones"]
    school_name = str(data.get("school", "SD Negeri Cimpon"))

    img = Image.new("RGBA", (CANVAS_SIZE, CANVAS_SIZE), TRANSPARENT)
    draw = ImageDraw.Draw(img)
    draw_title(draw, f"Denah {school_name}")

    # Map frame
    frame = (24.0, 62.0, 488.0, 488.0)
    draw.rounded_rectangle(frame, radius=18, fill=CARD_BG, outline=CARD_BORDER, width=3)

    x_mins = [float(z["meters"]["x_min"]) for z in zones]
    x_maxs = [float(z["meters"]["x_max"]) for z in zones]
    z_mins = [float(z["meters"]["z_min"]) for z in zones]
    z_maxs = [float(z["meters"]["z_max"]) for z in zones]
    min_x, max_x = min(x_mins), max(x_maxs)
    min_z, max_z = min(z_mins), max(z_maxs)

    pad = 18.0
    avail_w = (frame[2] - frame[0]) - 2 * pad
    avail_h = (frame[3] - frame[1]) - 2 * pad
    world_w = max(max_x - min_x, 1.0)
    world_h = max(max_z - min_z, 1.0)
    scale = min(avail_w / world_w, avail_h / world_h)

    offset_x = frame[0] + pad + (avail_w - world_w * scale) / 2
    offset_y = frame[1] + pad + (avail_h - world_h * scale) / 2

    def to_px(xm: float, zm: float) -> tuple[float, float]:
        return (offset_x + (xm - min_x) * scale, offset_y + (zm - min_z) * scale)

    ground_categories = {"sawah", "halaman", "jalan"}
    ordered_zones = [z for z in zones if z.get("category") in ground_categories] + [
        z for z in zones if z.get("category") not in ground_categories
    ]

    font_small = load_font(9)
    font_med = load_font(11)

    for zone in ordered_zones:
        m = zone["meters"]
        x0, y0 = to_px(float(m["x_min"]), float(m["z_min"]))
        x1, y1 = to_px(float(m["x_max"]), float(m["z_max"]))
        cat = str(zone.get("category", ""))
        fill_alpha = 200 if cat in ground_categories else 235
        fill = hex_to_rgba(str(zone.get("color", "#94a3b8")), alpha=fill_alpha)
        outline = NAVY if cat not in ground_categories else (71, 85, 105, 220)
        draw.rectangle([x0, y0, x1, y1], fill=fill, outline=outline, width=2 if cat != "jalan" else 1)

        zid = str(zone.get("id", ""))
        label = SHORT_MAP_LABELS.get(zid, str(zone.get("label", zid)))
        bw = x1 - x0
        bh = y1 - y0
        cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
        if cat == "jalan":
            # Vertical road indicator near center
            draw_centered_text(draw, (cx, cy), "J\nA\nL\nA\nN", font_small, fill=WHITE)
        elif bw >= 26 and bh >= 16:
            text_color = WHITE if cat in {"kantor", "perpustakaan", "mushola", "gerbang", "rumah_warga", "warung", "gudang", "toilet"} else NAVY
            draw_centered_text(draw, (cx, cy), label, font_med if bw >= 48 and bh >= 30 else font_small, fill=text_color)

    # Compact North arrow (top-right inside map frame)
    nx, ny = 456.0, 98.0
    draw.ellipse([nx - 20, ny - 20, nx + 20, ny + 20], fill=WHITE, outline=NAVY, width=2)
    draw.polygon([(nx, ny - 14), (nx - 6, ny + 2), (nx + 6, ny + 2)], fill=(185, 28, 28, 255))
    draw.polygon([(nx, ny + 14), (nx - 6, ny + 2), (nx + 6, ny + 2)], fill=NAVY)
    draw_centered_text(draw, (nx, ny + 29), "U", load_font(12), fill=NAVY)

    return img


GENERATORS: dict[str, Callable[[], Image.Image]] = {
    "ipas_compass_directions.png": render_compass_directions,
    "ipas_food_chain.png": render_food_chain,
    "ipas_water_cycle.png": render_water_cycle,
    "map_sdn_cimpon_denah.png": render_sdn_cimpon_denah,
}


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Generate transparent 512x512 IPAS and SDN Cimpon map PNG diagrams."
    )
    parser.add_argument(
        "--out-dir",
        type=Path,
        default=DEFAULT_OUT_DIR,
        help=f"Output directory for generated PNGs (default: {DEFAULT_OUT_DIR})",
    )
    parser.add_argument(
        "--map-json",
        type=Path,
        default=DEFAULT_MAP_JSON,
        help=f"Path to sdn_cimpon_denah.json (default: {DEFAULT_MAP_JSON})",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Print planned output paths without importing Pillow or writing files.",
    )
    return parser


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    out_dir: Path = args.out_dir
    map_json: Path = args.map_json

    if args.dry_run:
        for filename in GENERATORS:
            print(f"[dry-run] {out_dir / filename}")
        return 0

    try:
        from PIL import Image  # noqa: F401
    except ImportError as exc:
        raise SystemExit(
            "Pillow is required to render PNGs. Install with `pip install pillow` or use --dry-run."
        ) from exc

    out_dir.mkdir(parents=True, exist_ok=True)
    for filename, renderer in GENERATORS.items():
        img = render_sdn_cimpon_denah(map_json) if filename == "map_sdn_cimpon_denah.png" else renderer()
        target = out_dir / filename
        img.save(target, format="PNG")
        print(f"Wrote {target}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
