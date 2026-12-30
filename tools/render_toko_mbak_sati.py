#!/usr/bin/env python3
"""Architectural blueprint & 3D isometric renderer for Toko Mbak Sati.

Generates three high-resolution reference PNGs using locked scale parameters
from data/map/scale_config.json and authentic signage from
assets/generated_2d/banners_dan_papan/papan_toko_mbak_sati.png:

  1. toko_mbak_sati_denah.png
     Top-down plan view (meter & stud), compass, road, kios interior/exterior,
     main house rooms, west side alley, and backyard (gazebo, chicken coop,
     well, clothesline, stepping stones, trees).
  2. toko_mbak_sati_tampak_orthographic.png
     2x2 orthographic elevations: Front (North), Rear (South), East Section,
     and West Side (showing side alley, doors, windows, roof overhangs).
  3. toko_mbak_sati_3d_isometrik.png
     Two-angle shaded 3D isometric render with sun lighting & soft ground
     shadows: Front-East (Kios & House) and Rear-West (Backyard, Gazebo, Coop).

All coordinates in LAYOUT use metric local plot coordinates:
  +X = Timur (East), 0.0 -> lot_w
  +Z = Selatan (South), 0.0 (road edge) -> lot_d (negative Z is road/North)
  +Y = Elevasi / Tinggi (m), 0.0 = ground yard level

Usage:
    python tools/render_toko_mbak_sati.py
"""

from __future__ import annotations

import json
import math
from pathlib import Path
from typing import Any

import matplotlib

matplotlib.use("Agg")
import matplotlib.patches as mpatches
import matplotlib.pyplot as plt
import numpy as np
from matplotlib.gridspec import GridSpec
from matplotlib.offsetbox import AnnotationBbox, OffsetImage
from matplotlib.patches import Circle, FancyBboxPatch, Polygon as MplPolygon, Rectangle
from mpl_toolkits.mplot3d.art3d import Poly3DCollection
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SCALE_CONFIG_PATH = ROOT / "data" / "map" / "scale_config.json"
SIGN_IMAGE_PATH = ROOT / "assets" / "generated_2d" / "banners_dan_papan" / "papan_toko_mbak_sati.png"
OUT_DIR = ROOT / "docs" / "references" / "toko_mbak_sati_preview"


def load_scale_config() -> dict[str, Any]:
    with SCALE_CONFIG_PATH.open("r", encoding="utf-8") as f:
        return json.load(f)


SCALE_CFG = load_scale_config()
STUDS_PER_METER = float(SCALE_CFG["studs_per_meter"])
SCALE_STATUS = str(SCALE_CFG.get("status", "unknown"))


def m2s(m: float) -> float:
    return m * STUDS_PER_METER


def fmt_dim(w: float, d: float, h: float | None = None) -> str:
    if h is None:
        return f"{w:.1f}×{d:.1f} m ({m2s(w):.1f}×{m2s(d):.1f} st)"
    return f"{w:.1f}×{d:.1f}×{h:.1f} m ({m2s(w):.1f}×{m2s(d):.1f}×{m2s(h):.1f} st)"


# ==============================================================================
# PARAMETRIC LAYOUT (edit these values to adjust positions & dimensions easily)
# ==============================================================================
LAYOUT: dict[str, Any] = {
    "plot": {
        "w": 13.0,          # Timur-Barat (m) -> 55.25 studs
        "d": 27.6,          # Utara-Selatan (m) -> 117.30 studs
        "road_y": 0.40,     # Elevasi jalan aspal (scale_config.json)
        "yard_y": 0.00,     # Elevasi tanah halaman belakang
        "apron_y": 0.42,    # Elevasi apron depan / parkir
        "floor_y": 0.55,    # Elevasi lantai Kios & Rumah
    },
    # J1: Jalan desa (pertigaan_cimpon_selatan) di sisi Utara (-Z)
    "road": {"x1": -2.0, "x2": 15.0, "z1": -5.0, "z2": 0.0, "code": "J1"},
    # Apron depan beton/paving antara jalan dan kios
    "front_apron": {"x1": 0.0, "x2": 13.0, "z1": 0.0, "z2": 4.0},
    # P1: Area parkir motor depan timur
    "parking": {"x1": 8.6, "x2": 12.5, "z1": 0.25, "z2": 1.95, "code": "P1"},
    # T1: Teras & kanopi awning kios
    "terrace": {
        "x1": 2.4, "x2": 12.2, "z1": 1.95, "z2": 4.0,
        "eave_front_y": 2.75, "eave_back_y": 3.18, "code": "T1",
    },
    # SN1: Papan nama Toko Mbak Sati di lisplank depan kanopi (rasio autentik ~2:1)
    "sign": {"x1": 5.50, "x2": 9.10, "z": 1.88, "y1": 2.76, "y2": 4.55, "code": "SN1"},
    # K1: Bangunan Kios Toko Mbak Sati
    "kios": {
        "x1": 2.4, "x2": 12.2, "z1": 4.0, "z2": 8.6,
        "wall_h": 3.20, "ridge_rise": 1.60, "overhang": 0.55, "code": "K1",
        "door": {"x1": 6.4, "x2": 8.2, "h": 2.25},
        "etalase": {"x1": 3.1, "x2": 6.0, "z1": 3.30, "z2": 3.98, "h": 1.22, "code": "K1-ET"},
        "utility_rack": {"x1": 9.3, "x2": 11.8, "z1": 3.22, "z2": 3.90, "h": 1.48, "code": "K1-RG"},
        "bench": {"x1": 2.8, "x2": 4.5, "z1": 2.25, "z2": 2.72, "h": 0.45, "code": "K1-BK"},
        "cashier": {"x1": 3.2, "x2": 5.0, "z1": 5.05, "z2": 5.75, "code": "K1-KS"},
        "freezer": {"x1": 10.7, "x2": 11.95, "z1": 4.55, "z2": 6.10, "code": "K1-FZ"},
        "rice_sacks": {"x1": 2.75, "x2": 3.85, "z1": 7.05, "z2": 8.30, "code": "K1-BR"},
        "shelves": [
            {"x1": 2.65, "x2": 3.20, "z1": 5.95, "z2": 6.95, "code": "K1-RK1"},
            {"x1": 6.00, "x2": 8.85, "z1": 6.15, "z2": 6.75, "code": "K1-RK2"},
            {"x1": 11.35, "x2": 11.95, "z1": 6.40, "z2": 8.25, "code": "K1-RK3"},
        ],
    },
    # R1: Bangunan Rumah Utama (menempel di Selatan Kios)
    "house": {
        "x1": 2.4, "x2": 12.2, "z1": 8.6, "z2": 17.6,
        "wall_h": 3.60, "ridge_rise": 2.15, "overhang": 0.65, "code": "R1",
        "rooms": [
            {"code": "R1-RT", "name": "R. Keluarga\n& Tamu", "x1": 2.4, "x2": 7.6, "z1": 8.6, "z2": 13.2},
            {"code": "R1-KT1", "name": "Kamar\nTidur 1", "x1": 7.6, "x2": 12.2, "z1": 8.6, "z2": 12.2},
            {"code": "R1-KT2", "name": "Kamar\nTidur 2", "x1": 7.6, "x2": 12.2, "z1": 12.2, "z2": 15.4},
            {"code": "R1-DP", "name": "Dapur &\nR. Makan", "x1": 2.4, "x2": 7.6, "z1": 13.2, "z2": 17.6},
            {"code": "R1-KM", "name": "KM /\nWC", "x1": 7.6, "x2": 10.0, "z1": 15.4, "z2": 17.6},
            {"code": "R1-GL", "name": "Cuci /\nGudang", "x1": 10.0, "x2": 12.2, "z1": 15.4, "z2": 17.6},
        ],
        "side_door_z": (10.6, 11.6),
        "back_door_x": (5.0, 6.2),
        "west_windows_z": [(9.2, 10.2), (14.4, 16.0)],
        "east_windows_z": [(9.6, 11.2), (13.0, 14.6)],
        "south_windows_x": [(3.1, 4.5), (8.4, 9.3)],
    },
    # TB1: Teras belakang penghubung rumah ke halaman belakang
    "back_terrace": {
        "x1": 3.8, "x2": 7.8, "z1": 17.6, "z2": 19.3,
        "floor_y": 0.42, "roof_front_y": 2.35, "roof_back_y": 2.85, "code": "TB1",
    },
    # L1: Lorong samping Barat (akses langsung Jalan -> Latar Belakang)
    "side_alley": {"x1": 0.0, "x2": 2.4, "z1": 0.0, "z2": 19.3, "code": "L1"},
    "side_gate": {"x1": 0.05, "x2": 2.35, "z": 3.8, "h": 1.65, "code": "PG1"},
    # HB1: Latar / Halaman Belakang (Selatan Rumah)
    "backyard": {"x1": 0.0, "x2": 13.0, "z1": 17.6, "z2": 27.6, "code": "HB1"},
    # G1: Gazebo kayu/bambu beratap limas genteng
    "gazebo": {
        "x1": 1.2, "x2": 4.6, "z1": 20.5, "z2": 23.9,
        "floor_y": 0.50, "eave_y": 2.80, "ridge_y": 4.15, "overhang": 0.55,
        "rail_h": 0.72, "code": "G1",
    },
    # KA1: Kandang ayam panggung kayu/bambu beratap asbes miring
    "coop": {
        "x1": 7.5, "x2": 12.3, "z1": 22.9, "z2": 25.9,
        "floor_y": 0.65, "roof_north_y": 2.55, "roof_south_y": 2.00,
        "overhang": 0.40, "code": "KA1",
        "run": {"x1": 7.1, "x2": 12.5, "z1": 21.1, "z2": 22.9},
        "door_x": (7.75, 8.55),
    },
    # S1: Sumur cicin beton, bak cuci & kran air
    "well": {"cx": 9.3, "cz": 19.0, "r": 0.55, "h": 0.78, "pad_x1": 8.4, "pad_x2": 10.4, "pad_z1": 18.1, "pad_z2": 19.9, "code": "S1"},
    # JM1: Jemuran pakaian
    "clothesline": {"x1": 5.0, "x2": 7.3, "z": 20.2, "h": 1.55, "code": "JM1"},
    # Pohon & vegetasi latar
    "trees": [
        {"code": "PH1", "kind": "banana", "name": "Rumpun Pisang", "x": 1.05, "z": 25.9, "r": 1.05, "h": 3.5},
        {"code": "PH2", "kind": "mango", "name": "Pohon Mangga", "x": 5.95, "z": 26.0, "r": 1.55, "h": 5.2},
        {"code": "PH3", "kind": "coconut", "name": "Pohon Kelapa", "x": 11.75, "z": 19.6, "r": 1.75, "h": 7.8},
    ],
    # Batu pijakan jalur setapak (JS1)
    "stepping_stones": [
        (1.2, 4.7), (1.2, 6.0), (1.2, 7.3), (1.2, 8.6), (1.2, 9.9), (1.2, 11.2),
        (1.2, 12.5), (1.2, 13.8), (1.2, 15.1), (1.2, 16.4), (1.2, 17.7), (1.2, 18.9),
        (2.3, 19.4), (3.4, 19.6), (4.5, 19.5), (5.5, 19.6),
        (5.2, 20.9), (5.1, 22.1),
        (6.4, 21.8), (7.5, 22.0),
        (7.9, 19.1),
    ],
    # Skuter terparkir di P1
    "scooters": [
        {"x": 9.8, "z": 1.05, "color": "#266cb2"},
        {"x": 11.4, "z": 1.05, "color": "#c94038"},
    ],
    # Ayam di dalam kandang & halaman umbaran
    "chickens": [
        (8.4, 23.8, "inside", "#f6f2e8"),
        (9.1, 24.4, "inside", "#b56936"),
        (8.6, 25.0, "inside", "#8c4a26"),
        (10.5, 23.9, "inside", "#f6f2e8"),
        (11.4, 24.6, "inside", "#c97d3a"),
        (10.8, 25.1, "inside", "#4e3b2e"),
        (11.6, 23.7, "inside", "#f6f2e8"),
        (8.9, 21.9, "run", "#b56936"),
        (10.3, 22.1, "run", "#f6f2e8"),
        (11.2, 21.8, "run", "#8c4a26"),
    ],
    # Pagar keliling
    "fence": {"west_h": 1.65, "south_h": 1.80, "east_h": 1.80, "code": "PG2"},
}


# Palette harmonized with src/shared/SchoolPalette.luau + Bantul rural materials
PAL = {
    "asphalt": "#6e6c68",
    "asphalt_line": "#ecece8",
    "apron": "#9e9f9c",
    "plinth": "#484c4f",
    "grass": "#8bb364",
    "grass_dark": "#6f9849",
    "earth": "#b0926d",
    "straw": "#c9b37a",
    "stone": "#b5b7b3",
    "wall_cream": "#f2ecd6",
    "wall_mint": "#a8d0ae",
    "wall_interior": "#ede6d0",
    "wall_outline": "#423930",
    "roof_tile": "#a35238",
    "roof_tile_alt": "#b56045",
    "roof_ridge": "#7d3d29",
    "awning_blue": "#2486c6",
    "awning_green": "#34a862",
    "wood_dark": "#65432a",
    "wood_door": "#764e2e",
    "wood_warm": "#a67549",
    "bamboo": "#a4824d",
    "asbestos": "#7e8482",
    "wire_mesh": "#6b7370",
    "glass": "#a6d2e0",
    "water": "#3d94cf",
    "gallon": "#3092e0",
    "lpg": "#72ba44",
    "fence_wall": "#b2b8b4",
    "iron": "#2c3034",
    "mat_tikar": "#d9be82",
    "foliage_banana": "#629a30",
    "foliage_mango": "#4a803e",
    "foliage_coconut": "#447a36",
    "trunk": "#6c563e",
    "ink": "#202428",
    "muted": "#5a626a",
    "badge_bg": "#1f2937",
    "badge_fg": "#f9fafb",
}


def load_sign_image() -> Image.Image | None:
    if SIGN_IMAGE_PATH.exists():
        return Image.open(SIGN_IMAGE_PATH).convert("RGBA")
    return None


def draw_badge(ax: plt.Axes, x: float, y: float, code: str, fontsize: float = 6.8,
               bg: str = "#1e293b", fg: str = "#ffffff", zorder: int = 30) -> None:
    ax.text(
        x, y, code,
        fontsize=fontsize, fontweight="bold", color=fg,
        ha="center", va="center", zorder=zorder,
        bbox=dict(boxstyle="round,pad=0.18", facecolor=bg, edgecolor="white", linewidth=0.65),
    )


def draw_dim_line_h(ax: plt.Axes, x1: float, x2: float, y: float, label: str,
                    color: str = "#1e293b", fontsize: float = 6.8, offset_y: float = 0.25) -> None:
    ax.annotate("", xy=(x2, y), xytext=(x1, y),
                arrowprops=dict(arrowstyle="<|-|>", color=color, lw=0.95, mutation_scale=8))
    ax.plot([x1, x1], [y - 0.22, y + 0.22], color=color, lw=0.8)
    ax.plot([x2, x2], [y - 0.22, y + 0.22], color=color, lw=0.8)
    ax.text((x1 + x2) / 2, y + offset_y, label, ha="center", va="bottom",
            fontsize=fontsize, fontweight="bold", color=color,
            bbox=dict(boxstyle="round,pad=0.10", facecolor="white", edgecolor="none", alpha=0.85))


def draw_dim_line_v(ax: plt.Axes, x: float, y1: float, y2: float, label: str,
                    color: str = "#1e293b", fontsize: float = 6.8, offset_x: float = -0.30,
                    rotation: float = 90) -> None:
    ax.annotate("", xy=(x, y2), xytext=(x, y1),
                arrowprops=dict(arrowstyle="<|-|>", color=color, lw=0.95, mutation_scale=8))
    ax.plot([x - 0.22, x + 0.22], [y1, y1], color=color, lw=0.8)
    ax.plot([x - 0.22, x + 0.22], [y2, y2], color=color, lw=0.8)
    ax.text(x + offset_x, (y1 + y2) / 2, label, ha="center", va="center",
            rotation=rotation, fontsize=fontsize, fontweight="bold", color=color,
            bbox=dict(boxstyle="round,pad=0.10", facecolor="white", edgecolor="none", alpha=0.85))


def draw_compass(ax: plt.Axes, cx: float, cy: float, r: float = 1.05) -> None:
    c = Circle((cx, cy), r, facecolor="white", edgecolor="#1f2937", lw=1.1, zorder=40, alpha=0.95)
    ax.add_patch(c)
    # North arrow (red)
    ax.add_patch(MplPolygon([(cx, cy + r * 0.85), (cx - r * 0.22, cy), (cx + r * 0.22, cy)],
                            closed=True, facecolor="#b91c1c", edgecolor="#1f2937", lw=0.6, zorder=41))
    # South arrow (light)
    ax.add_patch(MplPolygon([(cx, cy - r * 0.85), (cx - r * 0.22, cy), (cx + r * 0.22, cy)],
                            closed=True, facecolor="#e5e7eb", edgecolor="#1f2937", lw=0.6, zorder=41))
    ax.text(cx, cy + r + 0.35, "U (Utara)", ha="center", va="bottom", fontsize=7.5, fontweight="bold", color="#b91c1c", zorder=42)
    ax.text(cx, cy - r - 0.30, "S", ha="center", va="top", fontsize=6.5, fontweight="bold", color="#374151", zorder=42)
    ax.text(cx + r + 0.24, cy, "T", ha="left", va="center", fontsize=6.5, fontweight="bold", color="#374151", zorder=42)
    ax.text(cx - r - 0.24, cy, "B", ha="right", va="center", fontsize=6.5, fontweight="bold", color="#374151", zorder=42)


def draw_scale_bar(ax: plt.Axes, x0: float, y0: float, length_m: float = 5.0) -> None:
    for i in range(int(length_m)):
        color = "#1f2937" if i % 2 == 0 else "#f8fafc"
        ax.add_patch(Rectangle((x0 + i, y0), 1.0, 0.28, facecolor=color, edgecolor="#1f2937", lw=0.7, zorder=40))
    ax.text(x0, y0 - 0.16, "0", ha="center", va="top", fontsize=6.5, fontweight="bold", color="#1f2937", zorder=40)
    ax.text(x0 + length_m / 2, y0 - 0.16, f"{length_m/2:.1f} m", ha="center", va="top", fontsize=6.5, color="#1f2937", zorder=40)
    ax.text(x0 + length_m, y0 - 0.16, f"{length_m:.0f} m ({m2s(length_m):.2f} studs)",
            ha="center", va="top", fontsize=6.5, fontweight="bold", color="#1f2937", zorder=40)
    ax.text(x0 + length_m / 2, y0 + 0.42, f"Skala: 1 m = {STUDS_PER_METER:.2f} studs",
            ha="center", va="bottom", fontsize=6.5, color="#374151", zorder=40)


def draw_chicken_2d(ax: plt.Axes, x: float, y: float, color: str, angle: float = 0.0, s: float = 0.22) -> None:
    body = mpatches.Ellipse((x, y), s * 1.4, s * 0.95, angle=angle, facecolor=color, edgecolor="#2b2118", lw=0.6, zorder=18)
    ax.add_patch(body)
    dx = math.cos(math.radians(angle)) * s * 0.62
    dy = math.sin(math.radians(angle)) * s * 0.62
    head = Circle((x + dx, y + dy), s * 0.30, facecolor=color, edgecolor="#2b2118", lw=0.5, zorder=19)
    ax.add_patch(head)
    comb = Circle((x + dx * 1.1, y + dy * 1.1 + s * 0.12), s * 0.12, facecolor="#dc2626", edgecolor="none", zorder=20)
    ax.add_patch(comb)


# ==============================================================================
# 1. PLAN VIEW (DENAH TAMPAK ATAS)
# ==============================================================================
def render_denah(sign_img: Image.Image | None) -> Path:
    lot_w = LAYOUT["plot"]["w"]
    lot_d = LAYOUT["plot"]["d"]
    # Convert local z (0..lot_d southwards) to plot Y so North (-Z) is UP
    def zy(z: float) -> float:
        return lot_d - z

    fig = plt.figure(figsize=(15.5, 11.8), dpi=200, facecolor="#f8f6f0")
    gs = GridSpec(1, 2, width_ratios=[1.52, 0.98], wspace=0.06, left=0.04, right=0.97, top=0.90, bottom=0.05)

    ax = fig.add_subplot(gs[0, 0])
    ax_info = fig.add_subplot(gs[0, 1])
    ax.set_facecolor("#eef1e8")
    ax_info.set_facecolor("#ffffff")

    # Title banner
    fig.suptitle(
        "DENAH ARSITEKTURAL — TOKO MBAK SATI, RUMAH UTAMA & LATAR BELAKANG",
        fontsize=15.5, fontweight="bold", color="#1b2430", y=0.965,
    )
    fig.text(
        0.5, 0.933,
        f"Dusun Cimpon, Bantul, Yogyakarta  •  Skala Terkunci {SCALE_STATUS}: 1 m = {STUDS_PER_METER:.2f} studs  •  "
        f"Lahan {lot_w:.1f}×{lot_d:.1f} m ({m2s(lot_w):.1f}×{m2s(lot_d):.1f} studs)  •  +X=Timur, -Z=Utara, +Z=Selatan",
        ha="center", va="center", fontsize=8.8, color="#475569",
    )

    # Subtle metric grid
    for gx in range(-2, 16):
        ax.axvline(gx, color="#cbd5e1", lw=0.35, ls=":", zorder=0)
    for gz in range(-5, 30):
        ax.axhline(zy(gz), color="#cbd5e1", lw=0.35, ls=":", zorder=0)

    # Base yard grass
    ax.add_patch(Rectangle((0, zy(lot_d)), lot_w, lot_d, facecolor=PAL["grass"], edgecolor="#1f2937", lw=1.6, zorder=1))
    # Subtle grass patch variation in backyard
    for px, pz, pr in [(2.5, 22.8, 2.2), (6.0, 23.4, 1.9), (3.8, 25.4, 1.7), (11.2, 20.6, 1.6)]:
        ax.add_patch(Circle((px, zy(pz)), pr, facecolor=PAL["grass_dark"], alpha=0.22, edgecolor="none", zorder=2))

    # J1: Road (North, z = -5..0)
    rd = LAYOUT["road"]
    ax.add_patch(Rectangle((rd["x1"], zy(rd["z2"])), rd["x2"] - rd["x1"], rd["z2"] - rd["z1"],
                           facecolor=PAL["asphalt"], edgecolor="#334155", lw=1.0, zorder=2))
    # Road centerline dashes
    for dx in np.arange(rd["x1"] + 0.5, rd["x2"] - 0.5, 2.2):
        ax.plot([dx, dx + 1.1], [zy(-2.5), zy(-2.5)], color=PAL["asphalt_line"], lw=1.8, zorder=3)
    ax.text((rd["x1"] + rd["x2"]) / 2, zy(-3.35), "JALAN DESA — PERTIGAAN CIMPON TIMUR (Y=+0.40 m)",
            ha="center", va="center", fontsize=8.0, fontweight="bold", color="#f8fafc", zorder=4)
    draw_badge(ax, -0.7, zy(-1.4), rd["code"], bg="#334155")

    # Road shoulder / curb
    ax.add_patch(Rectangle((0, zy(0.25)), lot_w, 0.25, facecolor="#8b8e8a", edgecolor="none", zorder=3))

    # Front Apron (z = 0..4)
    ap = LAYOUT["front_apron"]
    ax.add_patch(Rectangle((ap["x1"], zy(ap["z2"])), ap["x2"] - ap["x1"], ap["z2"] - ap["z1"],
                           facecolor=PAL["apron"], edgecolor="#64748b", lw=0.7, zorder=3))

    # West Side Alley (L1) ground strip
    al = LAYOUT["side_alley"]
    ax.add_patch(Rectangle((al["x1"], zy(al["z2"])), al["x2"] - al["x1"], al["z2"] - al["z1"],
                           facecolor="#c8cfb8", edgecolor="#64748b", lw=0.6, zorder=4))
    # Side gate (PG1)
    sg = LAYOUT["side_gate"]
    ax.plot([sg["x1"], sg["x2"]], [zy(sg["z"]), zy(sg["z"])], color=PAL["iron"], lw=2.6, ls="--", zorder=12)
    ax.text(1.2, zy(sg["z"] - 0.62), "Pintu\nSamping", ha="center", va="center", fontsize=5.3, fontweight="bold", color="#1e293b", zorder=13)
    draw_badge(ax, 1.2, zy(sg["z"] + 0.45), sg["code"], fontsize=5.8)
    ax.text(1.2, zy(13.2), "LORONG\nSAMPING\nBARAT\n(2.4 m)", ha="center", va="center",
            fontsize=6.3, fontweight="bold", color="#334155", alpha=0.88, zorder=6)
    draw_badge(ax, 1.2, zy(16.6), al["code"], fontsize=6.2)

    # Stepping stones (JS1)
    for sx, sz in LAYOUT["stepping_stones"]:
        ax.add_patch(FancyBboxPatch((sx - 0.30, zy(sz) - 0.22), 0.60, 0.44,
                                    boxstyle="round,pad=0.05", facecolor=PAL["stone"],
                                    edgecolor="#6b7280", lw=0.7, zorder=5))
    draw_badge(ax, 3.4, zy(19.6) - 0.62, "JS1", fontsize=5.8, bg="#4b5563")

    # P1: Scooter parking area
    pk = LAYOUT["parking"]
    ax.add_patch(Rectangle((pk["x1"], zy(pk["z2"])), pk["x2"] - pk["x1"], pk["z2"] - pk["z1"],
                           facecolor="#cbd5e1", edgecolor="#334155", lw=1.0, ls="--", zorder=5))
    for sc in LAYOUT["scooters"]:
        ax.add_patch(FancyBboxPatch((sc["x"] - 0.35, zy(sc["z"]) - 0.62), 0.70, 1.24,
                                    boxstyle="round,pad=0.05", facecolor=sc["color"],
                                    edgecolor="#1f2937", lw=0.8, zorder=8))
        ax.add_patch(Rectangle((sc["x"] - 0.28, zy(sc["z"]) + 0.32), 0.56, 0.14,
                               facecolor="#1f2937", edgecolor="none", zorder=9))
    ax.text((pk["x1"] + pk["x2"]) / 2, zy(0.02) + 0.08, "Parkir Motor", ha="center", va="bottom",
            fontsize=5.8, fontweight="bold", color="#1e293b", zorder=10)
    draw_badge(ax, pk["x1"] + 0.35, zy(pk["z1"]) - 0.18, pk["code"], fontsize=5.9)

    # T1: Terrace & awning dashed footprint
    tr = LAYOUT["terrace"]
    ax.add_patch(Rectangle((tr["x1"], zy(tr["z2"])), tr["x2"] - tr["x1"], tr["z2"] - tr["z1"],
                           facecolor="#dbeafe", edgecolor=PAL["awning_blue"], lw=1.3, ls="-", alpha=0.55, zorder=5))
    # Awning stripes subtle
    for sx in np.arange(tr["x1"], tr["x2"], 0.85):
        ax.plot([sx, sx], [zy(tr["z1"]), zy(tr["z2"])], color=PAL["awning_blue"], lw=0.35, alpha=0.35, zorder=6)
    # Awning front valence
    ax.add_patch(Rectangle((tr["x1"], zy(tr["z1"] + 0.12)), tr["x2"] - tr["x1"], 0.12,
                           facecolor=PAL["awning_green"], edgecolor="#166534", lw=0.7, zorder=7))
    # Awning posts
    for px in [tr["x1"] + 0.18, (tr["x1"] + tr["x2"]) / 2 - 1.2, (tr["x1"] + tr["x2"]) / 2 + 1.2, tr["x2"] - 0.18]:
        ax.add_patch(Rectangle((px - 0.08, zy(tr["z1"] + 0.22)), 0.16, 0.16,
                               facecolor=PAL["iron"], edgecolor="white", lw=0.4, zorder=9))
    draw_badge(ax, tr["x2"] - 0.65, zy(tr["z1"] + 0.55), tr["code"], fontsize=6.0, bg="#0369a1")

    # SN1: Signboard bar indicator on awning edge
    sn = LAYOUT["sign"]
    ax.add_patch(Rectangle((sn["x1"], zy(sn["z"] + 0.16)), sn["x2"] - sn["x1"], 0.24,
                           facecolor="#f5cf63", edgecolor="#991b1b", lw=1.1, zorder=12))
    ax.text((sn["x1"] + sn["x2"]) / 2, zy(sn["z"] + 0.04), "PAPAN TOKO MBAK SATI",
            ha="center", va="center", fontsize=5.0, fontweight="bold", color="#991b1b", zorder=13)
    draw_badge(ax, sn["x1"] - 0.48, zy(sn["z"] - 0.18), sn["code"], fontsize=5.2, bg="#991b1b")

    # K1: Kios main footprint & interior fixtures
    ki = LAYOUT["kios"]
    ax.add_patch(Rectangle((ki["x1"], zy(ki["z2"])), ki["x2"] - ki["x1"], ki["z2"] - ki["z1"],
                           facecolor="#faf4e3", edgecolor=PAL["wall_outline"], lw=2.2, zorder=7))
    # Subtle tiled floor grid inside kios
    for tx in np.arange(ki["x1"] + 0.8, ki["x2"], 0.8):
        ax.plot([tx, tx], [zy(ki["z2"]), zy(ki["z1"])], color="#e5dcc2", lw=0.4, zorder=7.5)
    for tz in np.arange(ki["z1"] + 0.8, ki["z2"], 0.8):
        ax.plot([ki["x1"], ki["x2"]], [zy(tz), zy(tz)], color="#e5dcc2", lw=0.4, zorder=7.5)

    # Kios fixtures
    et = ki["etalase"]
    ax.add_patch(Rectangle((et["x1"], zy(et["z2"])), et["x2"] - et["x1"], et["z2"] - et["z1"],
                           facecolor=PAL["glass"], edgecolor="#0f766e", lw=1.1, zorder=10))
    ax.text((et["x1"] + et["x2"]) / 2, zy((et["z1"] + et["z2"]) / 2), "Etalase Kaca",
            ha="center", va="center", fontsize=5.5, fontweight="bold", color="#134e4a", zorder=11)
    draw_badge(ax, et["x1"] + 0.45, zy(et["z1"] - 0.30), et["code"], fontsize=5.0, bg="#0f766e")

    ur = ki["utility_rack"]
    ax.add_patch(Rectangle((ur["x1"], zy(ur["z2"])), ur["x2"] - ur["x1"], ur["z2"] - ur["z1"],
                           facecolor="#cbd5e1", edgecolor="#334155", lw=0.9, zorder=10))
    for i in range(3):
        ax.add_patch(Circle((ur["x1"] + 0.38 + i * 0.42, zy((ur["z1"] + ur["z2"]) / 2)), 0.16,
                            facecolor=PAL["gallon"], edgecolor="#1e3a8a", lw=0.5, zorder=11))
    for i in range(2):
        ax.add_patch(Circle((ur["x1"] + 1.68 + i * 0.44, zy((ur["z1"] + ur["z2"]) / 2)), 0.16,
                            facecolor=PAL["lpg"], edgecolor="#14532d", lw=0.5, zorder=11))
    draw_badge(ax, (ur["x1"] + ur["x2"]) / 2, zy(ur["z1"] - 0.30), ur["code"], fontsize=5.0, bg="#334155")

    bk = ki["bench"]
    ax.add_patch(Rectangle((bk["x1"], zy(bk["z2"])), bk["x2"] - bk["x1"], bk["z2"] - bk["z1"],
                           facecolor=PAL["wood_warm"], edgecolor=PAL["wood_dark"], lw=0.9, zorder=10))
    ax.text((bk["x1"] + bk["x2"]) / 2 + 0.22, zy((bk["z1"] + bk["z2"]) / 2), "Bangku",
            ha="center", va="center", fontsize=4.8, fontweight="bold", color="#fefce8", zorder=11)
    draw_badge(ax, bk["x1"] - 0.02, zy(bk["z1"] - 0.28), bk["code"], fontsize=4.6, bg="#7c2d12")

    ks = ki["cashier"]
    ax.add_patch(Rectangle((ks["x1"], zy(ks["z2"])), ks["x2"] - ks["x1"], ks["z2"] - ks["z1"],
                           facecolor="#d99a5b", edgecolor=PAL["wood_dark"], lw=1.0, zorder=10))
    ax.text((ks["x1"] + ks["x2"]) / 2, zy((ks["z1"] + ks["z2"]) / 2), "Kasir",
            ha="center", va="center", fontsize=5.6, fontweight="bold", color="#2d1d10", zorder=11)

    fz = ki["freezer"]
    ax.add_patch(Rectangle((fz["x1"], zy(fz["z2"])), fz["x2"] - fz["x1"], fz["z2"] - fz["z1"],
                           facecolor="#bae6fd", edgecolor="#0284c7", lw=1.0, zorder=10))
    ax.text((fz["x1"] + fz["x2"]) / 2, zy((fz["z1"] + fz["z2"]) / 2), "Freezer\nEs/Minum",
            ha="center", va="center", fontsize=5.0, fontweight="bold", color="#0c4a6e", zorder=11)

    br = ki["rice_sacks"]
    ax.add_patch(Rectangle((br["x1"], zy(br["z2"])), br["x2"] - br["x1"], br["z2"] - br["z1"],
                           facecolor="#e6d2a2", edgecolor="#78350f", lw=0.9, zorder=10))
    ax.text((br["x1"] + br["x2"]) / 2, zy((br["z1"] + br["z2"]) / 2), "Karung\nBeras",
            ha="center", va="center", fontsize=4.9, fontweight="bold", color="#451a03", zorder=11)

    for sh in ki["shelves"]:
        ax.add_patch(Rectangle((sh["x1"], zy(sh["z2"])), sh["x2"] - sh["x1"], sh["z2"] - sh["z1"],
                               facecolor="#d6b48c", edgecolor=PAL["wood_dark"], lw=0.9, zorder=10))
        rot = 90 if (sh["z2"] - sh["z1"]) > (sh["x2"] - sh["x1"]) else 0
        ax.text((sh["x1"] + sh["x2"]) / 2, zy((sh["z1"] + sh["z2"]) / 2), "Rak",
                ha="center", va="center", rotation=rot, fontsize=5.0, fontweight="bold", color="#3f2715", zorder=11)

    # Kios front double door opening
    kd = ki["door"]
    ax.plot([kd["x1"], kd["x2"]], [zy(ki["z1"]), zy(ki["z1"])], color="#faf4e3", lw=4.0, zorder=9)
    ax.plot([kd["x1"], kd["x1"] + 0.65], [zy(ki["z1"]), zy(ki["z1"] + 0.60)], color=PAL["wood_door"], lw=1.6, zorder=11)
    ax.plot([kd["x2"], kd["x2"] - 0.65], [zy(ki["z1"]), zy(ki["z1"] + 0.60)], color=PAL["wood_door"], lw=1.6, zorder=11)

    # Door Kios -> House
    ax.plot([6.5, 7.3], [zy(ki["z2"]), zy(ki["z2"])], color="#faf4e3", lw=4.0, zorder=12)
    ax.plot([6.5, 6.5], [zy(ki["z2"]), zy(ki["z2"] + 0.72)], color=PAL["wood_door"], lw=1.5, zorder=13)

    ax.text((ki["x1"] + ki["x2"]) / 2 + 0.55, zy(5.38), "KIOS TOKO MBAK SATI\n(9.8×4.6 m)",
            ha="center", va="center", fontsize=6.8, fontweight="bold", color="#7c2d12", zorder=14,
            bbox=dict(boxstyle="round,pad=0.16", facecolor="#faf4e3", edgecolor="none", alpha=0.88))
    draw_badge(ax, 9.7, zy(7.65), ki["code"], fontsize=7.2, bg="#b45309")

    # R1: Main House & interior rooms
    ho = LAYOUT["house"]
    ax.add_patch(Rectangle((ho["x1"], zy(ho["z2"])), ho["x2"] - ho["x1"], ho["z2"] - ho["z1"],
                           facecolor=PAL["wall_interior"], edgecolor=PAL["wall_outline"], lw=2.4, zorder=7))
    room_tints = {
        "R1-RT": "#f6eed8",
        "R1-KT1": "#eef4e8",
        "R1-KT2": "#eef4e8",
        "R1-DP": "#f9f0e1",
        "R1-KM": "#e0f2fe",
        "R1-GL": "#e5e7eb",
    }
    for rm in ho["rooms"]:
        ax.add_patch(Rectangle((rm["x1"], zy(rm["z2"])), rm["x2"] - rm["x1"], rm["z2"] - rm["z1"],
                               facecolor=room_tints.get(rm["code"], "#f3f4f6"),
                               edgecolor=PAL["wall_outline"], lw=1.35, zorder=8))
        cx = (rm["x1"] + rm["x2"]) / 2
        cy = zy((rm["z1"] + rm["z2"]) / 2)
        small = (rm["x2"] - rm["x1"]) <= 2.6
        if small:
            ax.text(cx, cy - 0.14, rm["name"], ha="center", va="center",
                    fontsize=5.8, fontweight="bold", color="#1f2937", zorder=12)
            ax.text(cx, cy - 0.78, f"{rm['x2']-rm['x1']:.1f}×{rm['z2']-rm['z1']:.1f} m",
                    ha="center", va="center", fontsize=4.9, color="#475569", zorder=12)
            draw_badge(ax, rm["x1"] + 0.62, zy(rm["z1"] + 0.34), rm["code"], fontsize=4.6, bg="#475569")
        else:
            ax.text(cx, cy + 0.25, rm["name"], ha="center", va="center",
                    fontsize=6.5, fontweight="bold", color="#1f2937", zorder=12)
            ax.text(cx, cy - 0.62, f"{rm['x2']-rm['x1']:.1f}×{rm['z2']-rm['z1']:.1f} m",
                    ha="center", va="center", fontsize=5.3, color="#475569", zorder=12)
            draw_badge(ax, rm["x1"] + 0.68, zy(rm["z1"] + 0.45), rm["code"], fontsize=5.0, bg="#475569")

    # House doors & windows
    sd1, sd2 = ho["side_door_z"]
    ax.plot([ho["x1"], ho["x1"]], [zy(sd1), zy(sd2)], color="#f6eed8", lw=4.0, zorder=12)
    ax.plot([ho["x1"], ho["x1"] - 0.72], [zy(sd1), zy(sd1)], color=PAL["wood_door"], lw=1.8, zorder=13)
    bd1, bd2 = ho["back_door_x"]
    ax.plot([bd1, bd2], [zy(ho["z2"]), zy(ho["z2"])], color="#f9f0e1", lw=4.0, zorder=12)
    ax.plot([bd1, bd1], [zy(ho["z2"]), zy(ho["z2"] + 0.78)], color=PAL["wood_door"], lw=1.8, zorder=13)
    for wz1, wz2 in ho["west_windows_z"]:
        ax.plot([ho["x1"], ho["x1"]], [zy(wz1), zy(wz2)], color="#0284c7", lw=3.8, zorder=13)
    for wz1, wz2 in ho["east_windows_z"]:
        ax.plot([ho["x2"], ho["x2"]], [zy(wz1), zy(wz2)], color="#0284c7", lw=3.8, zorder=13)
    for wx1, wx2 in ho["south_windows_x"]:
        ax.plot([wx1, wx2], [zy(ho["z2"]), zy(ho["z2"])], color="#0284c7", lw=3.8, zorder=13)

    # Dashed roof overhang line around Kios & House
    ax.add_patch(Rectangle((ho["x1"] - ho["overhang"], zy(ho["z2"] + ho["overhang"])),
                           (ho["x2"] - ho["x1"]) + 2 * ho["overhang"],
                           (ho["z2"] - ho["z1"]) + 2 * ho["overhang"],
                           facecolor="none", edgecolor=PAL["roof_tile"], lw=1.0, ls="--", zorder=11))
    draw_badge(ax, 5.1, zy(12.2), ho["code"], fontsize=7.2, bg="#9a3412")

    # Back Terrace (TB1)
    bt = LAYOUT["back_terrace"]
    ax.add_patch(Rectangle((bt["x1"], zy(bt["z2"])), bt["x2"] - bt["x1"], bt["z2"] - bt["z1"],
                           facecolor="#d6d3d1", edgecolor="#57534e", lw=1.1, zorder=6))
    ax.text((bt["x1"] + bt["x2"]) / 2, zy((bt["z1"] + bt["z2"]) / 2), "Teras Belakang",
            ha="center", va="center", fontsize=5.9, fontweight="bold", color="#292524", zorder=7)
    draw_badge(ax, bt["x1"] + 0.55, zy(bt["z2"] - 0.35), bt["code"], fontsize=5.2, bg="#57534e")

    # S1: Well & Washing Pad
    wl = LAYOUT["well"]
    ax.add_patch(Rectangle((wl["pad_x1"], zy(wl["pad_z2"])), wl["pad_x2"] - wl["pad_x1"], wl["pad_z2"] - wl["pad_z1"],
                           facecolor="#cbd5e1", edgecolor="#475569", lw=0.9, zorder=5))
    ax.add_patch(Circle((wl["cx"], zy(wl["cz"])), wl["r"], facecolor="#94a3b8", edgecolor="#334155", lw=1.2, zorder=8))
    ax.add_patch(Circle((wl["cx"], zy(wl["cz"])), wl["r"] * 0.68, facecolor=PAL["water"], edgecolor="#1e3a8a", lw=0.8, zorder=9))
    ax.text(wl["cx"] - 0.05, zy(wl["cz"]) - 0.68, "Sumur & Kran", ha="center", va="top", fontsize=5.0, fontweight="bold", color="#1e293b", zorder=12,
            bbox=dict(boxstyle="round,pad=0.08", facecolor="white", edgecolor="none", alpha=0.82))
    draw_badge(ax, wl["pad_x2"] - 0.25, zy(wl["pad_z1"] + 0.32), wl["code"], fontsize=5.4, bg="#0369a1")

    # JM1: Clothesline
    cl = LAYOUT["clothesline"]
    ax.plot([cl["x1"], cl["x2"]], [zy(cl["z"]), zy(cl["z"])], color="#475569", lw=1.5, ls="-", zorder=10)
    for lx in [cl["x1"], cl["x2"]]:
        ax.add_patch(Circle((lx, zy(cl["z"])), 0.10, facecolor=PAL["iron"], zorder=11))
    cloth_cols = ["#ef4444", "#3b82f6", "#facc15", "#f8fafc", "#ec4899"]
    for i, cc in enumerate(cloth_cols):
        cx = cl["x1"] + 0.22 + i * 0.40
        ax.add_patch(Rectangle((cx, zy(cl["z"]) - 0.12), 0.28, 0.24, facecolor=cc, edgecolor="#334155", lw=0.4, zorder=11))
    ax.text((cl["x1"] + cl["x2"]) / 2, zy(cl["z"] - 0.34), "Jemuran", ha="center", va="center", fontsize=5.2, fontweight="bold", color="#334155", zorder=12)
    draw_badge(ax, cl["x2"] + 0.45, zy(cl["z"]), cl["code"], fontsize=5.1, bg="#64748b")

    # G1: Gazebo
    gz = LAYOUT["gazebo"]
    # Roof overhang outline
    ax.add_patch(Rectangle((gz["x1"] - gz["overhang"], zy(gz["z2"] + gz["overhang"])),
                           (gz["x2"] - gz["x1"]) + 2 * gz["overhang"],
                           (gz["z2"] - gz["z1"]) + 2 * gz["overhang"],
                           facecolor="#c97d5e", alpha=0.32, edgecolor=PAL["roof_tile"], lw=1.2, ls="--", zorder=8))
    # Wooden stage deck
    ax.add_patch(Rectangle((gz["x1"], zy(gz["z2"])), gz["x2"] - gz["x1"], gz["z2"] - gz["z1"],
                           facecolor="#b88450", edgecolor=PAL["wood_dark"], lw=2.0, zorder=9))
    # Tikar woven mat
    ax.add_patch(Rectangle((gz["x1"] + 0.65, zy(gz["z2"] - 0.65)),
                           gz["x2"] - gz["x1"] - 1.30, gz["z2"] - gz["z1"] - 1.30,
                           facecolor=PAL["mat_tikar"], edgecolor="#8c6d38", lw=0.9, zorder=10))
    # Low central table
    gcx, gcz = (gz["x1"] + gz["x2"]) / 2, (gz["z1"] + gz["z2"]) / 2
    ax.add_patch(Rectangle((gcx - 0.50, zy(gcz + 0.38)), 1.00, 0.76,
                           facecolor=PAL["wood_dark"], edgecolor="#2d1d10", lw=0.8, zorder=11))
    # 4 corner posts
    for px in [gz["x1"] + 0.14, gz["x2"] - 0.14]:
        for pz in [gz["z1"] + 0.14, gz["z2"] - 0.14]:
            ax.add_patch(Rectangle((px - 0.11, zy(pz) - 0.11), 0.22, 0.22,
                                   facecolor="#4a2e19", edgecolor="white", lw=0.45, zorder=13))
    # Steps on East side
    ax.add_patch(Rectangle((gz["x2"], zy(gcz + 0.55)), 0.45, 1.10,
                           facecolor="#a67549", edgecolor=PAL["wood_dark"], lw=0.9, zorder=9))
    # Roof hip diagonal lines (architectural convention)
    ax.plot([gz["x1"] - gz["overhang"], gcx], [zy(gz["z1"] - gz["overhang"]), zy(gcz)], color=PAL["roof_ridge"], lw=0.8, ls=":", zorder=12)
    ax.plot([gz["x2"] + gz["overhang"], gcx], [zy(gz["z1"] - gz["overhang"]), zy(gcz)], color=PAL["roof_ridge"], lw=0.8, ls=":", zorder=12)
    ax.plot([gz["x1"] - gz["overhang"], gcx], [zy(gz["z2"] + gz["overhang"]), zy(gcz)], color=PAL["roof_ridge"], lw=0.8, ls=":", zorder=12)
    ax.plot([gz["x2"] + gz["overhang"], gcx], [zy(gz["z2"] + gz["overhang"]), zy(gcz)], color=PAL["roof_ridge"], lw=0.8, ls=":", zorder=12)
    ax.text(gcx, zy(gz["z1"] + 0.35), "GAZEBO (3.4×3.4 m)", ha="center", va="center",
            fontsize=5.2, fontweight="bold", color="#3f2310", zorder=14,
            bbox=dict(boxstyle="round,pad=0.10", facecolor="#f8efe0", edgecolor="none", alpha=0.86))
    draw_badge(ax, gcx, zy(gz["z2"] - 0.36), gz["code"], fontsize=6.6, bg="#92400e")

    # KA1: Chicken Coop & dirt run
    cp = LAYOUT["coop"]
    rn = cp["run"]
    ax.add_patch(Rectangle((rn["x1"], zy(rn["z2"])), rn["x2"] - rn["x1"], rn["z2"] - rn["z1"],
                           facecolor=PAL["earth"], edgecolor="#785e3e", lw=1.0, ls="--", zorder=5))
    ax.text((rn["x1"] + rn["x2"]) / 2, zy(rn["z1"] + 0.32), "Area Umbaran / Tanah Sekam",
            ha="center", va="center", fontsize=5.1, fontweight="bold", color="#fef3c7", zorder=6)
    # Main elevated coop body
    ax.add_patch(Rectangle((cp["x1"], zy(cp["z2"])), cp["x2"] - cp["x1"], cp["z2"] - cp["z1"],
                           facecolor=PAL["straw"], edgecolor=PAL["wood_dark"], lw=2.0, zorder=8))
    # Partition in middle
    mid_x = (cp["x1"] + cp["x2"]) / 2
    ax.plot([mid_x, mid_x], [zy(cp["z2"]), zy(cp["z1"])], color=PAL["wood_dark"], lw=1.6, ls="-", zorder=10)
    # Nest boxes along South wall
    for nx in np.arange(cp["x1"] + 0.35, cp["x2"] - 0.55, 0.90):
        ax.add_patch(Rectangle((nx, zy(cp["z2"] - 0.08)), 0.72, 0.42,
                               facecolor="#a47c48", edgecolor=PAL["wood_dark"], lw=0.7, zorder=10))
    # Feeders & drinkers
    for fx in [cp["x1"] + 0.85, mid_x + 0.85]:
        ax.add_patch(Rectangle((fx, zy(cp["z1"] + 0.65)), 0.75, 0.24, facecolor="#d97706", edgecolor="#78350f", lw=0.6, zorder=11))
        ax.add_patch(Circle((fx + 1.15, zy(cp["z1"] + 0.55)), 0.16, facecolor="#ef4444", edgecolor="#7f1d1d", lw=0.6, zorder=11))
    # Roof overhang outline (asbestos shed roof)
    ax.add_patch(Rectangle((cp["x1"] - cp["overhang"], zy(cp["z2"] + cp["overhang"])),
                           (cp["x2"] - cp["x1"]) + 2 * cp["overhang"],
                           (cp["z2"] - cp["z1"]) + 2 * cp["overhang"],
                           facecolor="none", edgecolor="#475569", lw=1.1, ls="--", zorder=11))
    # Coop door
    dx1, dx2 = cp["door_x"]
    ax.plot([dx1, dx2], [zy(cp["z1"]), zy(cp["z1"])], color="#fef3c7", lw=3.8, zorder=12)
    ax.plot([dx1, dx1], [zy(cp["z1"]), zy(cp["z1"] - 0.65)], color=PAL["bamboo"], lw=1.8, zorder=13)
    # Chickens 2D
    for idx, (cx, cz, zone_kind, ccol) in enumerate(LAYOUT["chickens"]):
        draw_chicken_2d(ax, cx, zy(cz), ccol, angle=(idx * 53) % 360)
    ax.text(mid_x, zy(cp["z1"] + 0.24), "KANDANG AYAM (4.8×3.0 m)",
            ha="center", va="bottom", fontsize=5.3, fontweight="bold", color="#3f2d18", zorder=15,
            bbox=dict(boxstyle="round,pad=0.10", facecolor="#fef3c7", edgecolor="none", alpha=0.90))
    draw_badge(ax, mid_x, zy(cp["z2"] - 0.78), cp["code"], fontsize=6.6, bg="#475569")

    # Trees (PH1, PH2, PH3)
    for tr_item in LAYOUT["trees"]:
        tx, ty = tr_item["x"], zy(tr_item["z"])
        if tr_item["kind"] == "banana":
            for ox, oy, sr in [(0, 0, 0.85), (0.65, -0.35, 0.65), (-0.45, -0.55, 0.60)]:
                ax.add_patch(Circle((tx + ox, ty + oy), sr, facecolor=PAL["foliage_banana"],
                                    alpha=0.80, edgecolor="#2d5a12", lw=0.8, zorder=14))
        elif tr_item["kind"] == "mango":
            ax.add_patch(Circle((tx, ty), tr_item["r"], facecolor=PAL["foliage_mango"],
                                alpha=0.82, edgecolor="#1f4219", lw=1.0, zorder=14))
            ax.add_patch(Circle((tx, ty), 0.18, facecolor=PAL["trunk"], zorder=15))
        elif tr_item["kind"] == "coconut":
            for ang in range(0, 360, 45):
                rad = math.radians(ang)
                ax.add_patch(mpatches.Ellipse((tx + math.cos(rad) * 0.9, ty + math.sin(rad) * 0.9),
                                              1.7, 0.42, angle=ang, facecolor=PAL["foliage_coconut"],
                                              alpha=0.88, edgecolor="#1e4016", lw=0.6, zorder=14))
            ax.add_patch(Circle((tx, ty), 0.22, facecolor=PAL["trunk"], edgecolor="#2b2118", lw=0.7, zorder=15))
        draw_badge(ax, tx, ty + 0.15, tr_item["code"], fontsize=5.6, bg="#166534", zorder=32)

    # Boundary Fence / Walls (PG2)
    ax.plot([0, 0], [zy(lot_d), zy(0)], color="#3f3f46", lw=3.2, zorder=16)
    ax.plot([0, lot_w], [zy(lot_d), zy(lot_d)], color="#3f3f46", lw=3.2, zorder=16)
    ax.plot([lot_w, lot_w], [zy(lot_d), zy(0)], color="#3f3f46", lw=3.2, zorder=16)
    draw_badge(ax, 12.6, zy(26.9), LAYOUT["fence"]["code"], fontsize=5.3, bg="#3f3f46")

    # Dimension lines
    draw_dim_line_h(ax, 0.0, lot_w, zy(-5.75), f"Lebar Lahan: {lot_w:.1f} m ({m2s(lot_w):.1f} studs)")
    draw_dim_line_h(ax, ki["x1"], ki["x2"], zy(8.46), f"Lebar Kios & Rumah: {ki['x2']-ki['x1']:.1f} m ({m2s(ki['x2']-ki['x1']):.1f} st)",
                    color="#9a3412", fontsize=5.2, offset_y=0.10)
    draw_dim_line_v(ax, -1.05, zy(lot_d), zy(0.0), f"Panjang Lahan: {lot_d:.1f} m ({m2s(lot_d):.1f} studs)")
    draw_dim_line_v(ax, lot_w + 0.72, zy(8.6), zy(4.0), f"Kios {ki['z2']-ki['z1']:.1f} m", color="#9a3412", fontsize=5.8, offset_x=0.35, rotation=270)
    draw_dim_line_v(ax, lot_w + 0.72, zy(17.6), zy(8.6), f"Rumah {ho['z2']-ho['z1']:.1f} m", color="#1e293b", fontsize=5.8, offset_x=0.35, rotation=270)
    draw_dim_line_v(ax, lot_w + 0.72, zy(27.6), zy(17.6), f"Latar {27.6-17.6:.1f} m", color="#166534", fontsize=5.8, offset_x=0.35, rotation=270)

    # Compass & scale bar inside clean road/margin space
    draw_compass(ax, 14.3, zy(2.2), r=0.92)
    draw_scale_bar(ax, 0.2, zy(29.05), length_m=5.0)

    ax.set_xlim(-2.3, 15.8)
    ax.set_ylim(zy(30.1), zy(-6.6))
    ax.set_aspect("equal")
    ax.axis("off")

    # Right info panel: authentic signboard + component table + color legend
    ax_info.set_xlim(0, 10)
    ax_info.set_ylim(0, 14)
    ax_info.axis("off")
    ax_info.add_patch(FancyBboxPatch((0.1, 0.1), 9.8, 13.8, boxstyle="round,pad=0.12",
                                     facecolor="#ffffff", edgecolor="#cbd5e1", lw=1.2))

    # Signboard preview image
    ax_info.text(5.0, 13.48, "PREVIEW PAPAN NAMA AUTENTIK (SN1)", ha="center", va="center",
                 fontsize=8.6, fontweight="bold", color="#7c2d12")
    if sign_img is not None:
        oi = OffsetImage(sign_img, zoom=0.255)
        ab = AnnotationBbox(oi, (5.0, 12.18), frameon=True,
                            bboxprops=dict(edgecolor="#991b1b", lw=1.2, facecolor="#f5cf63"))
        ax_info.add_artist(ab)
    else:
        ax_info.text(5.0, 12.18, "[papan_toko_mbak_sati.png tidak ditemukan]", ha="center", va="center", fontsize=7.5)
    ax_info.text(5.0, 10.95, "Ukuran di kanopi: 3.6×1.8 m (15.3×7.6 studs) • menghadap Utara (-Z)",
                 ha="center", va="center", fontsize=6.8, color="#475569")

    # Summary Table of Zones
    ax_info.text(0.45, 10.30, "KODE KOMPONEN & DIMENSI (meter & studs)", fontsize=8.4,
                 fontweight="bold", color="#1e293b", va="center")
    rows = [
        ("J1", "Jalan Desa (Utara)", "17.0×5.0 m", "72.3×21.3 st", "+0.40 m"),
        ("P1", "Parkir Motor (2 skuter)", "3.9×1.7 m", "16.6×7.2 st", "+0.42 m"),
        ("T1", "Teras & Kanopi Awning", "9.8×2.1 m", "41.7×8.7 st", "+0.55 m"),
        ("SN1", "Papan Nama Toko", "3.6×1.8 m", "15.3×7.6 st", "+2.76 m"),
        ("K1", "Kios Toko Mbak Sati", "9.8×4.6×3.2 m", "41.7×19.6×13.6 st", "+0.55 m"),
        ("R1", "Rumah Utama (6 ruang)", "9.8×9.0×3.6 m", "41.7×38.3×15.3 st", "+0.55 m"),
        ("L1", "Lorong Samping Barat", "2.4×19.3 m", "10.2×82.0 st", "+0.10 m"),
        ("PG1", "Pintu Samping Lorong", "2.3×1.7 m", "9.8×7.0 st", "+0.10 m"),
        ("TB1", "Teras Belakang Rumah", "4.0×1.7 m", "17.0×7.2 st", "+0.42 m"),
        ("HB1", "Latar / Halaman Belakang", "13.0×10.0 m", "55.3×42.5 st", "0.00 m"),
        ("G1", "Gazebo Limas Kayu", "3.4×3.4×4.2 m", "14.5×14.5×17.6 st", "+0.50 m"),
        ("KA1", "Kandang Ayam Panggung", "4.8×3.0×2.6 m", "20.4×12.8×10.8 st", "+0.65 m"),
        ("S1", "Sumur Cincin & Kran", "2.0×1.8 m", "8.5×7.7 st", "0.00 m"),
        ("JM1", "Jemuran Pakaian", "2.3×1.6 m", "9.8×6.6 st", "0.00 m"),
        ("JS1", "Jalur Setapak Batu", "0.6×0.44 m/batu", "2.6×1.9 st/batu", "0.02 m"),
        ("PH1", "Rumpun Pohon Pisang", "Ø2.1×3.5 m", "Ø8.9×14.9 st", "0.00 m"),
        ("PH2", "Pohon Mangga", "Ø3.1×5.2 m", "Ø13.2×22.1 st", "0.00 m"),
        ("PH3", "Pohon Kelapa", "Ø3.5×7.8 m", "Ø14.9×33.2 st", "0.00 m"),
        ("PG2", "Pagar Keliling Lahan", "h=1.65–1.80 m", "h=7.0–7.7 st", "0.00 m"),
    ]
    y_top = 9.75
    row_h = 0.37
    # Header
    ax_info.add_patch(Rectangle((0.35, y_top - 0.16), 9.3, 0.36, facecolor="#1e293b", edgecolor="none"))
    cols = [(0.45, "Kode"), (1.15, "Komponen"), (4.70, "Dimensi (m)"), (6.75, "Dimensi (studs)"), (8.80, "Elev.")]
    for cx, label in cols:
        ax_info.text(cx, y_top + 0.02, label, fontsize=5.8, fontweight="bold", color="white", va="center")
    for idx, r in enumerate(rows):
        ry = y_top - (idx + 1) * row_h
        bg = "#f8fafc" if idx % 2 == 0 else "#ffffff"
        ax_info.add_patch(Rectangle((0.35, ry - 0.16), 9.3, row_h, facecolor=bg, edgecolor="#e2e8f0", lw=0.45))
        ax_info.text(0.45, ry + 0.02, r[0], fontsize=5.7, fontweight="bold", color="#9a3412", va="center")
        ax_info.text(1.15, ry + 0.02, r[1], fontsize=5.6, color="#1f2937", va="center")
        ax_info.text(4.70, ry + 0.02, r[2], fontsize=5.5, color="#334155", va="center")
        ax_info.text(6.75, ry + 0.02, r[3], fontsize=5.3, color="#475569", va="center")
        ax_info.text(8.80, ry + 0.02, r[4], fontsize=5.4, color="#334155", va="center")

    # Legend swatches
    ly = 2.15
    ax_info.text(0.45, ly + 0.25, "LEGENDA WARNA & SIMBOL", fontsize=7.6, fontweight="bold", color="#1e293b")
    swatches = [
        (PAL["asphalt"], "Jalan Aspal"), (PAL["apron"], "Beton / Paving"),
        (PAL["wall_cream"], "Dinding Kios/Rumah"), (PAL["awning_blue"], "Kanopi Awning Biru"),
        (PAL["roof_tile"], "Atap Genteng (garis putus)"), (PAL["glass"], "Etalase / Jendela Kaca"),
        (PAL["wood_warm"], "Kayu / Gazebo / Bambu"), (PAL["straw"], "Kandang Ayam / Sekam"),
        (PAL["earth"], "Tanah Umbaran"), (PAL["grass"], "Rumput Latar"),
        (PAL["foliage_mango"], "Vegetasi / Pohon"), (PAL["water"], "Air Sumur"),
    ]
    for i, (col, txt) in enumerate(swatches):
        c = i % 2
        r = i // 2
        sx = 0.45 + c * 4.7
        sy = ly - 0.12 - r * 0.29
        ax_info.add_patch(Rectangle((sx, sy - 0.09), 0.36, 0.20, facecolor=col, edgecolor="#334155", lw=0.6))
        ax_info.text(sx + 0.48, sy, txt, fontsize=5.9, color="#334155", va="center")

    ax_info.text(5.0, 0.30,
                 "Catatan revisi: sebutkan kode komponen (mis. \"geser KA1 ke barat 1.5 m\" atau \"besarkan G1 jadi 4x4 m\")",
                 ha="center", va="center", fontsize=6.0, style="italic", color="#64748b")

    out_path = OUT_DIR / "toko_mbak_sati_denah.png"
    fig.savefig(out_path, dpi=200)
    plt.close(fig)
    return out_path


# ==============================================================================
# 2. ORTHOGRAPHIC MULTI-VIEW (2x2 GRID)
# ==============================================================================
def draw_elev_tree(ax: plt.Axes, x: float, kind: str, h: float, r: float, base_y: float = 0.0, zorder: int = 4) -> None:
    if kind == "banana":
        for ox, sh in [(-0.35, 0.85), (0.0, 1.0), (0.4, 0.78)]:
            ax.add_patch(Rectangle((x + ox - 0.08, base_y), 0.16, sh * h * 0.68, facecolor="#5a7a32", edgecolor="#2d3f18", lw=0.6, zorder=zorder))
            for ang in [25, -25, 60, -60, 0]:
                rad = math.radians(ang)
                ax.add_patch(mpatches.Ellipse((x + ox + math.sin(rad) * 0.55, base_y + sh * h * 0.72 + math.cos(rad) * 0.18),
                                              1.15, 0.28, angle=-ang, facecolor=PAL["foliage_banana"], edgecolor="#2d5a12", lw=0.5, zorder=zorder + 1))
    elif kind == "mango":
        ax.add_patch(Rectangle((x - 0.18, base_y), 0.36, h * 0.50, facecolor=PAL["trunk"], edgecolor="#2b2118", lw=0.7, zorder=zorder))
        for ox, oy, cr in [(0, h * 0.72, r * 0.78), (-r * 0.45, h * 0.62, r * 0.55), (r * 0.45, h * 0.64, r * 0.52)]:
            ax.add_patch(Circle((x + ox, base_y + oy), cr, facecolor=PAL["foliage_mango"], edgecolor="#1f4219", lw=0.7, zorder=zorder + 1))
    elif kind == "coconut":
        xs = [x, x + 0.18, x + 0.30, x + 0.34]
        ys = [base_y, base_y + h * 0.32, base_y + h * 0.64, base_y + h * 0.90]
        ax.plot(xs, ys, color=PAL["trunk"], lw=6.5, solid_capstyle="round", zorder=zorder)
        top_x, top_y = xs[-1], ys[-1]
        for ang in [-75, -45, -15, 15, 45, 75, 105, -105]:
            rad = math.radians(ang)
            ax.add_patch(mpatches.Ellipse((top_x + math.sin(rad) * 1.1, top_y + math.cos(rad) * 0.35 - 0.15),
                                          2.0, 0.32, angle=-ang + 90, facecolor=PAL["foliage_coconut"], edgecolor="#1e4016", lw=0.5, zorder=zorder + 1))


def draw_chicken_elev(ax: plt.Axes, x: float, y: float, color: str = "#f6f2e8", flip: float = 1.0, zorder: int = 12) -> None:
    ax.add_patch(mpatches.Ellipse((x, y + 0.18), 0.30, 0.22, facecolor=color, edgecolor="#2b2118", lw=0.5, zorder=zorder))
    ax.add_patch(Circle((x + 0.14 * flip, y + 0.30), 0.08, facecolor=color, edgecolor="#2b2118", lw=0.5, zorder=zorder + 1))
    ax.add_patch(Circle((x + 0.15 * flip, y + 0.38), 0.035, facecolor="#dc2626", edgecolor="none", zorder=zorder + 2))
    ax.plot([x - 0.05, x - 0.05], [y, y + 0.09], color="#d97706", lw=0.8, zorder=zorder)
    ax.plot([x + 0.05, x + 0.05], [y, y + 0.09], color="#d97706", lw=0.8, zorder=zorder)


def render_orthographic(sign_img: Image.Image | None) -> Path:
    fig, axes = plt.subplots(2, 2, figsize=(16.0, 10.6), dpi=200, facecolor="#f8f6f0")
    fig.subplots_adjust(left=0.05, right=0.97, top=0.89, bottom=0.06, wspace=0.14, hspace=0.28)
    fig.suptitle(
        "TAMPAK ORTHOGRAPHIC 4 SISI — TOKO MBAK SATI, RUMAH & LATAR BELAKANG",
        fontsize=15.0, fontweight="bold", color="#1b2430", y=0.96,
    )
    fig.text(
        0.5, 0.927,
        f"Skala 1 m = {STUDS_PER_METER:.2f} studs ({SCALE_STATUS})  •  Elevasi Y=0.0 m (tanah), Y=+0.40 m (jalan), Y=+0.55 m (lantai kios & rumah)",
        ha="center", va="center", fontsize=8.8, color="#475569",
    )

    ki = LAYOUT["kios"]
    ho = LAYOUT["house"]
    tr = LAYOUT["terrace"]
    gz = LAYOUT["gazebo"]
    cp = LAYOUT["coop"]
    bt = LAYOUT["back_terrace"]
    sn = LAYOUT["sign"]
    fy = LAYOUT["plot"]["floor_y"]
    lot_w = LAYOUT["plot"]["w"]
    lot_d = LAYOUT["plot"]["d"]

    def setup_elev_ax(ax: plt.Axes, title: str, xlim: tuple[float, float], ylim: tuple[float, float], xlabel: str) -> None:
        ax.set_facecolor("#e7f0f7")
        # Soft sky band gradient
        for i in range(6):
            frac = i / 6
            ax.axhspan(ylim[1] * frac, ylim[1] * (frac + 1 / 6), color=plt.cm.Blues(0.06 + 0.14 * frac), zorder=0)
        # Ground earth strip
        ax.axhspan(ylim[0], 0.0, color="#8f7856", zorder=1)
        ax.axhline(0.0, color="#3f2e1e", lw=1.2, zorder=2)
        ax.axhline(fy, color="#64748b", lw=0.45, ls=":", zorder=1)
        ax.set_xlim(*xlim)
        ax.set_ylim(*ylim)
        ax.set_aspect("equal")
        ax.set_title(title, fontsize=10.5, fontweight="bold", color="#1e293b", pad=8)
        ax.set_xlabel(xlabel, fontsize=7.8, color="#334155")
        ax.set_ylabel("Tinggi Y (m)", fontsize=7.8, color="#334155")
        ax.tick_params(labelsize=7.0, colors="#334155")
        ax.grid(axis="y", color="#cbd5e1", lw=0.4, ls=":", alpha=0.7)

    # ------------------------------------------------------------------
    # PANEL 1: TAMPAK DEPAN (UTARA -> SELATAN, looking at Kios Front)
    # Viewer stands on road (north), looking south: Left=East (X=13), Right=West (X=0)
    # To keep X intuitive we note East/West explicitly: Left=Barat(0), Right=Timur(13) with mirrored note OR standard West->East label.
    # Use standard architectural convention: Left = Barat (0), Right = Timur (13) labeled clearly.
    # ------------------------------------------------------------------
    ax = axes[0, 0]
    setup_elev_ax(ax, "1. TAMPAK DEPAN (UTARA / DARI JALAN KE KIOS)", (-1.0, 14.0), (-0.5, 8.6), "Barat X=0 m  →  Timur X=13.0 m")
    # Background coconut palm visible behind right side
    draw_elev_tree(ax, 11.75, "coconut", 7.8, 1.75, base_y=0.0, zorder=2)
    # House roof peaking above Kios roof
    ax.add_patch(Rectangle((ho["x1"], fy + ho["wall_h"]), ho["x2"] - ho["x1"], ho["ridge_rise"] * 0.45,
                           facecolor=PAL["wall_cream"], edgecolor=PAL["wall_outline"], lw=0.9, zorder=3))
    ax.add_patch(MplPolygon([
        (ho["x1"] - ho["overhang"], fy + ho["wall_h"]),
        (ho["x2"] + ho["overhang"], fy + ho["wall_h"]),
        (ho["x2"] - 0.3, fy + ho["wall_h"] + ho["ridge_rise"]),
        (ho["x1"] + 0.3, fy + ho["wall_h"] + ho["ridge_rise"]),
    ], closed=True, facecolor="#944730", edgecolor=PAL["roof_ridge"], lw=1.1, zorder=4))
    # Road / apron plinth
    ax.add_patch(Rectangle((0, 0.0), lot_w, LAYOUT["plot"]["apron_y"], facecolor=PAL["apron"], edgecolor="#475569", lw=0.9, zorder=5))
    ax.add_patch(Rectangle((ki["x1"], 0.0), ki["x2"] - ki["x1"], fy, facecolor=PAL["plinth"], edgecolor="#1f2937", lw=0.9, zorder=5))
    # West alley fence & side gate (PG1)
    ax.add_patch(Rectangle((0.0, 0.0), 0.25, 1.65, facecolor=PAL["fence_wall"], edgecolor="#334155", lw=0.8, zorder=7))
    ax.add_patch(Rectangle((0.25, 0.42), 2.15, 1.25, facecolor=PAL["iron"], alpha=0.22, edgecolor=PAL["iron"], lw=1.2, zorder=7))
    for gx in np.arange(0.45, 2.35, 0.25):
        ax.plot([gx, gx], [0.42, 1.67], color=PAL["iron"], lw=0.9, zorder=7)
    draw_badge(ax, 1.3, 1.05, "PG1", fontsize=5.8)
    # Kios walls & mint wainscot
    ax.add_patch(Rectangle((ki["x1"], fy), ki["x2"] - ki["x1"], ki["wall_h"], facecolor=PAL["wall_cream"], edgecolor=PAL["wall_outline"], lw=1.3, zorder=6))
    ax.add_patch(Rectangle((ki["x1"], fy), ki["x2"] - ki["x1"], 1.05, facecolor=PAL["wall_mint"], edgecolor="#527d5a", lw=0.8, zorder=7))
    # Kios door
    kd = ki["door"]
    ax.add_patch(Rectangle((kd["x1"], fy), kd["x2"] - kd["x1"], kd["h"], facecolor=PAL["wood_door"], edgecolor="#3b2310", lw=1.0, zorder=8))
    ax.plot([(kd["x1"] + kd["x2"]) / 2] * 2, [fy, fy + kd["h"]], color="#3b2310", lw=0.9, zorder=8)
    # Etalase glass
    et = ki["etalase"]
    ax.add_patch(Rectangle((et["x1"], fy), et["x2"] - et["x1"], 0.45, facecolor=PAL["wood_dark"], edgecolor="#2b1b10", lw=0.8, zorder=9))
    ax.add_patch(Rectangle((et["x1"], fy + 0.45), et["x2"] - et["x1"], 0.72, facecolor=PAL["glass"], alpha=0.82, edgecolor="#0f766e", lw=0.9, zorder=9))
    # Rack with gallons & LPG
    ur = ki["utility_rack"]
    ax.add_patch(Rectangle((ur["x1"], fy), ur["x2"] - ur["x1"], 1.48, facecolor="none", edgecolor="#334155", lw=1.0, zorder=9))
    ax.plot([ur["x1"], ur["x2"]], [fy + 0.72, fy + 0.72], color="#334155", lw=1.0, zorder=9)
    for i in range(3):
        ax.add_patch(Rectangle((ur["x1"] + 0.25 + i * 0.44, fy + 0.74), 0.30, 0.44, facecolor=PAL["gallon"], edgecolor="#1e3a8a", lw=0.6, zorder=10))
    for i in range(2):
        ax.add_patch(Rectangle((ur["x1"] + 1.56 + i * 0.44, fy + 0.04), 0.32, 0.40, facecolor=PAL["lpg"], edgecolor="#14532d", lw=0.6, zorder=10))
    # Kios Gable Roof
    ax.add_patch(MplPolygon([
        (ki["x1"] - ki["overhang"], fy + ki["wall_h"]),
        (ki["x2"] + ki["overhang"], fy + ki["wall_h"]),
        (ki["x2"] + ki["overhang"] - 0.15, fy + ki["wall_h"] + ki["ridge_rise"]),
        (ki["x1"] - ki["overhang"] + 0.15, fy + ki["wall_h"] + ki["ridge_rise"]),
    ], closed=True, facecolor=PAL["roof_tile"], edgecolor=PAL["roof_ridge"], lw=1.2, zorder=8))
    # Awning & posts
    ax.add_patch(MplPolygon([
        (tr["x1"], tr["eave_front_y"]), (tr["x2"], tr["eave_front_y"]),
        (tr["x2"], tr["eave_back_y"]), (tr["x1"], tr["eave_back_y"]),
    ], closed=True, facecolor=PAL["awning_blue"], edgecolor="#1e3a8a", lw=1.0, zorder=10))
    ax.add_patch(Rectangle((tr["x1"], tr["eave_front_y"] - 0.24), tr["x2"] - tr["x1"], 0.24,
                           facecolor=PAL["awning_green"], edgecolor="#166534", lw=0.8, zorder=11))
    for px in [tr["x1"] + 0.18, (tr["x1"] + tr["x2"]) / 2 - 1.2, (tr["x1"] + tr["x2"]) / 2 + 1.2, tr["x2"] - 0.18]:
        ax.add_patch(Rectangle((px - 0.06, fy), 0.12, tr["eave_front_y"] - fy, facecolor=PAL["iron"], zorder=9))
    # Authentic Signboard Image (SN1)
    if sign_img is not None:
        arr = np.asarray(sign_img)
        ax.imshow(arr, extent=(sn["x1"], sn["x2"], sn["y1"], sn["y2"]), aspect="auto", zorder=13)
        ax.add_patch(Rectangle((sn["x1"], sn["y1"]), sn["x2"] - sn["x1"], sn["y2"] - sn["y1"],
                               facecolor="none", edgecolor="#991b1b", lw=1.0, zorder=14))
    else:
        ax.add_patch(Rectangle((sn["x1"], sn["y1"]), sn["x2"] - sn["x1"], sn["y2"] - sn["y1"],
                               facecolor="#f5cf63", edgecolor="#991b1b", lw=1.0, zorder=13))
        ax.text((sn["x1"] + sn["x2"]) / 2, (sn["y1"] + sn["y2"]) / 2, "TOKO MBAK SATI",
                ha="center", va="center", fontsize=8, fontweight="bold", color="#991b1b", zorder=14)
    # Parked scooters silhouettes
    for sc in LAYOUT["scooters"]:
        ax.add_patch(Circle((sc["x"] - 0.35, 0.64), 0.22, facecolor="#1f2937", zorder=12))
        ax.add_patch(Circle((sc["x"] + 0.35, 0.64), 0.22, facecolor="#1f2937", zorder=12))
        ax.add_patch(Rectangle((sc["x"] - 0.42, 0.66), 0.84, 0.45, facecolor=sc["color"], edgecolor="#1f2937", lw=0.7, zorder=12))
    draw_badge(ax, 7.3, 6.75, "R1", fontsize=6.0, bg="#9a3412")
    draw_badge(ax, 3.0, 4.95, "K1", fontsize=6.0, bg="#b45309")
    draw_badge(ax, sn["x1"] - 0.48, 3.65, "SN1", fontsize=5.3, bg="#991b1b")
    draw_badge(ax, 10.6, 2.28, "P1", fontsize=5.4, bg="#334155")
    draw_dim_line_v(ax, -0.45, 0.0, fy + ho["wall_h"] + ho["ridge_rise"], f"{fy+ho['wall_h']+ho['ridge_rise']:.1f} m", fontsize=5.8, offset_x=-0.32)

    # ------------------------------------------------------------------
    # PANEL 2: TAMPAK BELAKANG (SELATAN -> UTARA, looking at Backyard)
    # ------------------------------------------------------------------
    ax = axes[0, 1]
    setup_elev_ax(ax, "2. TAMPAK BELAKANG (SELATAN — KANDANG AYAM, GAZEBO & RUMAH)", (-1.0, 14.0), (-0.5, 8.6), "Barat X=0 m  →  Timur X=13.0 m")
    # Background trees
    draw_elev_tree(ax, 1.05, "banana", 3.5, 1.05, base_y=0.0, zorder=3)
    draw_elev_tree(ax, 11.75, "coconut", 7.8, 1.75, base_y=0.0, zorder=3)
    # House rear elevation
    ax.add_patch(Rectangle((ho["x1"], 0.0), ho["x2"] - ho["x1"], fy, facecolor=PAL["plinth"], edgecolor="#1f2937", lw=0.9, zorder=4))
    ax.add_patch(Rectangle((ho["x1"], fy), ho["x2"] - ho["x1"], ho["wall_h"], facecolor=PAL["wall_cream"], edgecolor=PAL["wall_outline"], lw=1.3, zorder=4))
    ax.add_patch(MplPolygon([
        (ho["x1"] - ho["overhang"], fy + ho["wall_h"]),
        (ho["x2"] + ho["overhang"], fy + ho["wall_h"]),
        (ho["x2"] - 0.3, fy + ho["wall_h"] + ho["ridge_rise"]),
        (ho["x1"] + 0.3, fy + ho["wall_h"] + ho["ridge_rise"]),
    ], closed=True, facecolor=PAL["roof_tile"], edgecolor=PAL["roof_ridge"], lw=1.2, zorder=5))
    # Rear door & windows
    bd1, bd2 = ho["back_door_x"]
    ax.add_patch(Rectangle((bd1, fy), bd2 - bd1, 2.15, facecolor=PAL["wood_door"], edgecolor="#3b2310", lw=0.9, zorder=6))
    for wx1, wx2 in ho["south_windows_x"]:
        ax.add_patch(Rectangle((wx1, fy + 1.05), wx2 - wx1, 1.15, facecolor=PAL["glass"], edgecolor=PAL["wood_dark"], lw=1.0, zorder=6))
    # Back terrace lean-to roof
    ax.add_patch(MplPolygon([(bt["x1"], bt["roof_front_y"]), (bt["x2"], bt["roof_front_y"]),
                             (bt["x2"], bt["roof_back_y"]), (bt["x1"], bt["roof_back_y"])],
                            closed=True, facecolor=PAL["asbestos"], edgecolor="#475569", lw=0.9, zorder=6))
    # Mango tree between gazebo and coop
    draw_elev_tree(ax, 5.95, "mango", 5.2, 1.55, base_y=0.0, zorder=7)
    # Gazebo (G1)
    ax.add_patch(Rectangle((gz["x1"], 0.0), gz["x2"] - gz["x1"], gz["floor_y"], facecolor=PAL["wood_dark"], edgecolor="#2b1b10", lw=0.9, zorder=8))
    ax.add_patch(Rectangle((gz["x1"] - 0.08, gz["floor_y"]), gz["x2"] - gz["x1"] + 0.16, 0.12, facecolor=PAL["wood_warm"], edgecolor="#2b1b10", lw=0.8, zorder=9))
    for px in [gz["x1"] + 0.14, gz["x2"] - 0.14]:
        ax.add_patch(Rectangle((px - 0.08, gz["floor_y"]), 0.16, gz["eave_y"] - gz["floor_y"], facecolor=PAL["wood_dark"], zorder=9))
    ax.add_patch(Rectangle((gz["x1"] + 0.14, gz["floor_y"] + 0.12), gz["x2"] - gz["x1"] - 0.28, gz["rail_h"],
                           facecolor="none", edgecolor=PAL["wood_warm"], lw=1.2, zorder=10))
    for rx in np.arange(gz["x1"] + 0.45, gz["x2"] - 0.35, 0.36):
        ax.plot([rx, rx], [gz["floor_y"] + 0.12, gz["floor_y"] + 0.12 + gz["rail_h"]], color=PAL["wood_warm"], lw=0.8, zorder=10)
    # Gazebo hip roof
    ax.add_patch(MplPolygon([
        (gz["x1"] - gz["overhang"], gz["eave_y"]),
        (gz["x2"] + gz["overhang"], gz["eave_y"]),
        ((gz["x1"] + gz["x2"]) / 2 + 0.35, gz["ridge_y"]),
        ((gz["x1"] + gz["x2"]) / 2 - 0.35, gz["ridge_y"]),
    ], closed=True, facecolor=PAL["roof_tile_alt"], edgecolor=PAL["roof_ridge"], lw=1.1, zorder=11))
    # Chicken Coop (KA1)
    for px in [cp["x1"] + 0.15, (cp["x1"] + cp["x2"]) / 2, cp["x2"] - 0.15]:
        ax.add_patch(Rectangle((px - 0.07, 0.0), 0.14, cp["floor_y"], facecolor=PAL["wood_dark"], zorder=8))
    ax.add_patch(Rectangle((cp["x1"], cp["floor_y"]), cp["x2"] - cp["x1"], 0.48, facecolor="#9c7344", edgecolor=PAL["wood_dark"], lw=0.9, zorder=9))
    ax.add_patch(Rectangle((cp["x1"], cp["floor_y"] + 0.48), cp["x2"] - cp["x1"], cp["roof_south_y"] - (cp["floor_y"] + 0.48),
                           facecolor="#d4d8d2", alpha=0.72, edgecolor=PAL["wire_mesh"], lw=0.9, hatch="xxx", zorder=9))
    ax.add_patch(MplPolygon([
        (cp["x1"] - cp["overhang"], cp["roof_south_y"]),
        (cp["x2"] + cp["overhang"], cp["roof_south_y"]),
        (cp["x2"] + cp["overhang"], cp["roof_north_y"]),
        (cp["x1"] - cp["overhang"], cp["roof_north_y"]),
    ], closed=True, facecolor=PAL["asbestos"], edgecolor="#475569", lw=1.1, zorder=11))
    draw_chicken_elev(ax, 8.7, cp["floor_y"] + 0.05, "#f6f2e8", zorder=10)
    draw_chicken_elev(ax, 10.6, cp["floor_y"] + 0.05, "#b56936", flip=-1, zorder=10)
    # Dashed rear fence (so structures remain visible!)
    ax.plot([0, lot_w], [LAYOUT["fence"]["south_h"], LAYOUT["fence"]["south_h"]], color="#3f3f46", lw=1.2, ls="--", zorder=13)
    ax.text(13.05, LAYOUT["fence"]["south_h"], "pagar\n1.8 m", ha="left", va="center",
            fontsize=5.0, color="#3f3f46", zorder=14,
            bbox=dict(boxstyle="round,pad=0.10", facecolor="white", edgecolor="#cbd5e1", lw=0.5, alpha=0.9))
    draw_badge(ax, (gz["x1"] + gz["x2"]) / 2, 4.45, "G1", fontsize=6.0, bg="#92400e")
    draw_badge(ax, (cp["x1"] + cp["x2"]) / 2, 2.95, "KA1", fontsize=6.0, bg="#475569")
    draw_badge(ax, 7.3, 6.85, "R1", fontsize=6.0, bg="#9a3412")
    draw_badge(ax, 5.95, 5.55, "PH2", fontsize=5.3, bg="#166534")
    draw_badge(ax, 11.75, 8.05, "PH3", fontsize=5.3, bg="#166534")

    # ------------------------------------------------------------------
    # PANEL 3: TAMPAK SAMPING TIMUR (Potongan Memanjang Jalan -> Belakang)
    # Horizontal axis = Z (Utara/Jalan -5 -> Selatan/Latar 28)
    # ------------------------------------------------------------------
    ax = axes[1, 0]
    setup_elev_ax(ax, "3. TAMPAK SAMPING TIMUR (JALAN → KIOS → RUMAH → LATAR)", (-5.5, 29.0), (-0.5, 8.6), "Utara / Jalan Z=-5 m  →  Selatan / Latar Z=28 m")
    # Road
    ax.add_patch(Rectangle((-5.0, 0.0), 5.0, LAYOUT["plot"]["road_y"], facecolor=PAL["asphalt"], edgecolor="#334155", lw=0.8, zorder=4))
    # Front apron
    ax.add_patch(Rectangle((0.0, 0.0), 4.0, LAYOUT["plot"]["apron_y"], facecolor=PAL["apron"], edgecolor="#475569", lw=0.8, zorder=4))
    # Awning side profile
    ax.add_patch(MplPolygon([(tr["z1"], tr["eave_front_y"]), (tr["z2"], tr["eave_back_y"]),
                             (tr["z2"], tr["eave_back_y"] - 0.14), (tr["z1"], tr["eave_front_y"] - 0.14)],
                            closed=True, facecolor=PAL["awning_blue"], edgecolor="#1e3a8a", lw=0.9, zorder=7))
    ax.add_patch(Rectangle((tr["z1"] + 0.15, fy), 0.12, tr["eave_front_y"] - fy, facecolor=PAL["iron"], zorder=6))
    # Kios side profile + gable roof
    ax.add_patch(Rectangle((ki["z1"], 0.0), ki["z2"] - ki["z1"], fy, facecolor=PAL["plinth"], edgecolor="#1f2937", lw=0.8, zorder=5))
    ax.add_patch(Rectangle((ki["z1"], fy), ki["z2"] - ki["z1"], ki["wall_h"], facecolor=PAL["wall_cream"], edgecolor=PAL["wall_outline"], lw=1.2, zorder=5))
    kmid = (ki["z1"] + ki["z2"]) / 2
    ax.add_patch(MplPolygon([
        (ki["z1"] - ki["overhang"], fy + ki["wall_h"]),
        (kmid, fy + ki["wall_h"] + ki["ridge_rise"]),
        (ki["z2"] + ki["overhang"], fy + ki["wall_h"]),
    ], closed=True, facecolor=PAL["roof_tile"], edgecolor=PAL["roof_ridge"], lw=1.1, zorder=6))
    # House side profile + gable roof + east windows
    ax.add_patch(Rectangle((ho["z1"], 0.0), ho["z2"] - ho["z1"], fy, facecolor=PAL["plinth"], edgecolor="#1f2937", lw=0.8, zorder=5))
    ax.add_patch(Rectangle((ho["z1"], fy), ho["z2"] - ho["z1"], ho["wall_h"], facecolor=PAL["wall_cream"], edgecolor=PAL["wall_outline"], lw=1.2, zorder=5))
    for wz1, wz2 in ho["east_windows_z"]:
        ax.add_patch(Rectangle((wz1, fy + 1.05), wz2 - wz1, 1.15, facecolor=PAL["glass"], edgecolor=PAL["wood_dark"], lw=0.9, zorder=7))
    hmid = (ho["z1"] + ho["z2"]) / 2
    ax.add_patch(MplPolygon([
        (ho["z1"] - ho["overhang"], fy + ho["wall_h"]),
        (hmid, fy + ho["wall_h"] + ho["ridge_rise"]),
        (ho["z2"] + ho["overhang"], fy + ho["wall_h"]),
    ], closed=True, facecolor=PAL["roof_tile"], edgecolor=PAL["roof_ridge"], lw=1.1, zorder=6))
    # Back terrace
    ax.add_patch(Rectangle((bt["z1"], 0.0), bt["z2"] - bt["z1"], bt["floor_y"], facecolor=PAL["apron"], edgecolor="#475569", lw=0.8, zorder=4))
    ax.add_patch(MplPolygon([(bt["z1"], bt["roof_back_y"]), (bt["z2"], bt["roof_front_y"]),
                             (bt["z2"], bt["roof_front_y"] - 0.12), (bt["z1"], bt["roof_back_y"] - 0.12)],
                            closed=True, facecolor=PAL["asbestos"], edgecolor="#475569", lw=0.8, zorder=6))
    # Sumur (S1)
    wl = LAYOUT["well"]
    ax.add_patch(Rectangle((wl["cz"] - wl["r"], 0.0), wl["r"] * 2, wl["h"], facecolor="#94a3b8", edgecolor="#334155", lw=0.9, zorder=7))
    # Coconut palm behind well
    draw_elev_tree(ax, 19.6, "coconut", 7.8, 1.75, base_y=0.0, zorder=3)
    # Gazebo behind coop (shown in background)
    ax.add_patch(Rectangle((gz["z1"], gz["floor_y"]), gz["z2"] - gz["z1"], 0.12, facecolor=PAL["wood_warm"], edgecolor=PAL["wood_dark"], lw=0.7, zorder=4))
    ax.add_patch(MplPolygon([(gz["z1"] - gz["overhang"], gz["eave_y"]), (gz["z2"] + gz["overhang"], gz["eave_y"]),
                             ((gz["z1"] + gz["z2"]) / 2, gz["ridge_y"])],
                            closed=True, facecolor=PAL["roof_tile_alt"], alpha=0.8, edgecolor=PAL["roof_ridge"], lw=0.9, zorder=4))
    # Chicken Coop (KA1) foreground
    for pz in [cp["z1"] + 0.15, cp["z2"] - 0.15]:
        ax.add_patch(Rectangle((pz - 0.07, 0.0), 0.14, cp["floor_y"], facecolor=PAL["wood_dark"], zorder=8))
    ax.add_patch(Rectangle((cp["z1"], cp["floor_y"]), cp["z2"] - cp["z1"], 0.48, facecolor="#9c7344", edgecolor=PAL["wood_dark"], lw=0.9, zorder=9))
    ax.add_patch(MplPolygon([
        (cp["z1"], cp["floor_y"] + 0.48), (cp["z2"], cp["floor_y"] + 0.48),
        (cp["z2"], cp["roof_south_y"]), (cp["z1"], cp["roof_north_y"]),
    ], closed=True, facecolor="#d4d8d2", alpha=0.72, edgecolor=PAL["wire_mesh"], lw=0.9, hatch="xxx", zorder=9))
    ax.add_patch(MplPolygon([
        (cp["z1"] - cp["overhang"], cp["roof_north_y"] + 0.05),
        (cp["z2"] + cp["overhang"], cp["roof_south_y"] - 0.05),
        (cp["z2"] + cp["overhang"], cp["roof_south_y"] - 0.16),
        (cp["z1"] - cp["overhang"], cp["roof_north_y"] - 0.06),
    ], closed=True, facecolor=PAL["asbestos"], edgecolor="#475569", lw=1.0, zorder=10))
    draw_chicken_elev(ax, 22.0, 0.0, "#b56936", zorder=11)
    # Dashed east boundary fence height
    ax.plot([0, lot_d], [LAYOUT["fence"]["east_h"], LAYOUT["fence"]["east_h"]], color="#3f3f46", lw=1.0, ls="--", zorder=12)
    draw_badge(ax, -2.5, 1.0, "J1", fontsize=5.6, bg="#334155")
    draw_badge(ax, 6.3, 5.95, "K1", fontsize=5.8, bg="#b45309")
    draw_badge(ax, 13.1, 6.90, "R1", fontsize=5.8, bg="#9a3412")
    draw_badge(ax, 22.2, 4.55, "G1", fontsize=5.5, bg="#92400e")
    draw_badge(ax, 24.4, 3.05, "KA1", fontsize=5.6, bg="#475569")
    draw_badge(ax, 19.0, 1.35, "S1", fontsize=5.1, bg="#0369a1")

    # ------------------------------------------------------------------
    # PANEL 4: TAMPAK SAMPING BARAT (Memperlihatkan Lorong, Jendela, Gazebo)
    # Horizontal axis = Z (Selatan 29 -> Utara -5.5, natural left-to-right when facing East)
    # ------------------------------------------------------------------
    ax = axes[1, 1]
    setup_elev_ax(ax, "4. TAMPAK SAMPING BARAT (LORONG, PINTU SAMPING, JENDELA & GAZEBO)", (29.0, -5.5), (-0.5, 8.6), "Selatan / Latar Z=28 m  →  Utara / Jalan Z=-5 m")
    # Background mango & banana trees
    draw_elev_tree(ax, 26.0, "mango", 5.2, 1.55, base_y=0.0, zorder=3)
    draw_elev_tree(ax, 25.9, "banana", 3.5, 1.05, base_y=0.0, zorder=4)
    # Road & apron
    ax.add_patch(Rectangle((-5.0, 0.0), 5.0, LAYOUT["plot"]["road_y"], facecolor=PAL["asphalt"], edgecolor="#334155", lw=0.8, zorder=4))
    ax.add_patch(Rectangle((0.0, 0.0), 4.0, LAYOUT["plot"]["apron_y"], facecolor=PAL["apron"], edgecolor="#475569", lw=0.8, zorder=4))
    # Kios west wall
    ax.add_patch(Rectangle((ki["z1"], 0.0), ki["z2"] - ki["z1"], fy, facecolor=PAL["plinth"], edgecolor="#1f2937", lw=0.8, zorder=5))
    ax.add_patch(Rectangle((ki["z1"], fy), ki["z2"] - ki["z1"], ki["wall_h"], facecolor=PAL["wall_cream"], edgecolor=PAL["wall_outline"], lw=1.2, zorder=5))
    ax.add_patch(MplPolygon([
        (ki["z1"] - ki["overhang"], fy + ki["wall_h"]),
        (kmid, fy + ki["wall_h"] + ki["ridge_rise"]),
        (ki["z2"] + ki["overhang"], fy + ki["wall_h"]),
    ], closed=True, facecolor=PAL["roof_tile"], edgecolor=PAL["roof_ridge"], lw=1.1, zorder=6))
    # House west wall with side door, small door canopy & windows
    ax.add_patch(Rectangle((ho["z1"], 0.0), ho["z2"] - ho["z1"], fy, facecolor=PAL["plinth"], edgecolor="#1f2937", lw=0.8, zorder=5))
    ax.add_patch(Rectangle((ho["z1"], fy), ho["z2"] - ho["z1"], ho["wall_h"], facecolor=PAL["wall_cream"], edgecolor=PAL["wall_outline"], lw=1.2, zorder=5))
    sd1, sd2 = ho["side_door_z"]
    ax.add_patch(Rectangle((sd1, fy), sd2 - sd1, 2.15, facecolor=PAL["wood_door"], edgecolor="#3b2310", lw=1.0, zorder=7))
    # Small canopy over side door
    ax.add_patch(Rectangle((sd1 - 0.35, fy + 2.30), (sd2 - sd1) + 0.70, 0.14, facecolor=PAL["awning_blue"], edgecolor="#1e3a8a", lw=0.7, zorder=8))
    for wz1, wz2 in ho["west_windows_z"]:
        ax.add_patch(Rectangle((wz1, fy + 1.05), wz2 - wz1, 1.15, facecolor=PAL["glass"], edgecolor=PAL["wood_dark"], lw=0.9, zorder=7))
    ax.add_patch(MplPolygon([
        (ho["z1"] - ho["overhang"], fy + ho["wall_h"]),
        (hmid, fy + ho["wall_h"] + ho["ridge_rise"]),
        (ho["z2"] + ho["overhang"], fy + ho["wall_h"]),
    ], closed=True, facecolor=PAL["roof_tile"], edgecolor=PAL["roof_ridge"], lw=1.1, zorder=6))
    # Coop visible behind gazebo
    ax.add_patch(MplPolygon([
        (cp["z1"] - cp["overhang"], cp["roof_north_y"] + 0.05),
        (cp["z2"] + cp["overhang"], cp["roof_south_y"] - 0.05),
        (cp["z2"] + cp["overhang"], cp["roof_south_y"] - 0.16),
        (cp["z1"] - cp["overhang"], cp["roof_north_y"] - 0.06),
    ], closed=True, facecolor=PAL["asbestos"], alpha=0.8, edgecolor="#475569", lw=0.9, zorder=4))
    # Gazebo foreground (G1)
    ax.add_patch(Rectangle((gz["z1"], 0.0), gz["z2"] - gz["z1"], gz["floor_y"], facecolor=PAL["wood_dark"], edgecolor="#2b1b10", lw=0.9, zorder=8))
    ax.add_patch(Rectangle((gz["z1"] - 0.08, gz["floor_y"]), gz["z2"] - gz["z1"] + 0.16, 0.12, facecolor=PAL["wood_warm"], edgecolor="#2b1b10", lw=0.8, zorder=9))
    for pz in [gz["z1"] + 0.14, gz["z2"] - 0.14]:
        ax.add_patch(Rectangle((pz - 0.08, gz["floor_y"]), 0.16, gz["eave_y"] - gz["floor_y"], facecolor=PAL["wood_dark"], zorder=9))
    ax.add_patch(Rectangle((gz["z1"] + 0.14, gz["floor_y"] + 0.12), gz["z2"] - gz["z1"] - 0.28, gz["rail_h"],
                           facecolor="none", edgecolor=PAL["wood_warm"], lw=1.2, zorder=10))
    for rz in np.arange(gz["z1"] + 0.45, gz["z2"] - 0.35, 0.36):
        ax.plot([rz, rz], [gz["floor_y"] + 0.12, gz["floor_y"] + 0.12 + gz["rail_h"]], color=PAL["wood_warm"], lw=0.8, zorder=10)
    ax.add_patch(MplPolygon([
        (gz["z1"] - gz["overhang"], gz["eave_y"]),
        (gz["z2"] + gz["overhang"], gz["eave_y"]),
        ((gz["z1"] + gz["z2"]) / 2 + 0.35, gz["ridge_y"]),
        ((gz["z1"] + gz["z2"]) / 2 - 0.35, gz["ridge_y"]),
    ], closed=True, facecolor=PAL["roof_tile_alt"], edgecolor=PAL["roof_ridge"], lw=1.1, zorder=11))
    # Awning profile
    ax.add_patch(MplPolygon([(tr["z1"], tr["eave_front_y"]), (tr["z2"], tr["eave_back_y"]),
                             (tr["z2"], tr["eave_back_y"] - 0.14), (tr["z1"], tr["eave_front_y"] - 0.14)],
                            closed=True, facecolor=PAL["awning_blue"], edgecolor="#1e3a8a", lw=0.9, zorder=7))
    # Side gate profile + 2 concrete steps under side door
    sd1, _sd2 = ho["side_door_z"]
    ax.add_patch(Rectangle((sd1 - 0.05, 0.0), 1.10, 0.24, facecolor=PAL["apron"], edgecolor="#475569", lw=0.7, zorder=6))
    ax.add_patch(Rectangle((sd1 + 0.05, 0.24), 0.90, 0.26, facecolor=PAL["plinth"], edgecolor="#1f2937", lw=0.7, zorder=6))
    sg = LAYOUT["side_gate"]
    ax.plot([sg["z"], sg["z"]], [0.42, 0.42 + sg["h"]], color=PAL["iron"], lw=2.0, zorder=9)
    # Dashed west fence reference
    ax.plot([0, lot_d], [LAYOUT["fence"]["west_h"], LAYOUT["fence"]["west_h"]], color="#3f3f46", lw=1.0, ls="--", zorder=12)
    draw_badge(ax, 22.2, 4.55, "G1", fontsize=5.8, bg="#92400e")
    draw_badge(ax, 13.1, 6.90, "R1", fontsize=5.8, bg="#9a3412")
    draw_badge(ax, 6.3, 5.95, "K1", fontsize=5.8, bg="#b45309")
    draw_badge(ax, 11.1, 3.32, "Pintu", fontsize=5.0, bg="#1e3a8a")
    draw_badge(ax, 1.5, 1.18, "L1", fontsize=5.2, bg="#475569")

    out_path = OUT_DIR / "toko_mbak_sati_tampak_orthographic.png"
    fig.savefig(out_path, dpi=200)
    plt.close(fig)
    return out_path


# ==============================================================================
# 3. 3D ISOMETRIC RENDER (POLY3DCOLLECTION + LAMBERTIAN SUN SHADING + SHADOWS)
# ==============================================================================
def hex_to_rgb(h: str) -> np.ndarray:
    h = h.lstrip("#")
    return np.array([int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)], dtype=float) / 255.0


class Scene3D:
    """Right-handed world space: x=East, y=North (lot_d - z_south), z=Elevation."""

    def __init__(self, lot_d: float) -> None:
        self.lot_d = lot_d
        self.faces: list[tuple[np.ndarray, np.ndarray, str | None, float, float, int]] = []
        # Sun from North-East-High (gives bright front/east & warm shadow south/west)
        sun = np.array([0.52, 0.42, 0.74])
        self.sun_dir = sun / np.linalg.norm(sun)

    def wy(self, z_south: float) -> float:
        return self.lot_d - z_south

    def add_poly(self, pts: list[tuple[float, float, float]], color_hex: str,
                 edge_hex: str | None = None, lw: float = 0.35, alpha: float = 1.0,
                 layer: int = 1, shade: bool = True) -> None:
        arr = np.asarray(pts, dtype=float)
        rgb = hex_to_rgb(color_hex)
        if shade and len(arr) >= 3:
            v1 = arr[1] - arr[0]
            v2 = arr[2] - arr[0]
            n = np.cross(v1, v2)
            norm = np.linalg.norm(n)
            if norm > 1e-8:
                n = n / norm
                # Light both sides reasonably for roofs/planes
                dot = float(abs(np.dot(n, self.sun_dir))) if layer >= 2 else float(np.dot(n, self.sun_dir))
                if layer < 2:
                    dot = max(0.0, dot)
                # Warm sun ambient + directional shading
                intensity = 0.62 + 0.38 * dot
                rgb = np.clip(rgb * intensity, 0.0, 1.0)
        self.faces.append((arr, rgb, edge_hex, lw, alpha, layer))

    def add_box(self, x1: float, x2: float, z1_s: float, z2_s: float,
                h1: float, h2: float, color: str, edge: str | None = "#2f2a24",
                lw: float = 0.3, alpha: float = 1.0, layer: int = 1, top_color: str | None = None) -> None:
        ya = self.wy(z2_s)  # South (smaller Y)
        yb = self.wy(z1_s)  # North (larger Y)
        xa, xb = min(x1, x2), max(x1, x2)
        p000, p100, p110, p010 = (xa, ya, h1), (xb, ya, h1), (xb, yb, h1), (xa, yb, h1)
        p001, p101, p111, p011 = (xa, ya, h2), (xb, ya, h2), (xb, yb, h2), (xa, yb, h2)
        # 5 visible exterior faces (skip bottom face for performance)
        self.add_poly([p000, p100, p101, p001], color, edge, lw, alpha, layer)  # South
        self.add_poly([p110, p010, p011, p111], color, edge, lw, alpha, layer)  # North
        self.add_poly([p100, p110, p111, p101], color, edge, lw, alpha, layer)  # East
        self.add_poly([p010, p000, p001, p011], color, edge, lw, alpha, layer)  # West
        self.add_poly([p001, p101, p111, p011], top_color or color, edge, lw, alpha, layer)  # Top

    def add_shadow_rect(self, x1: float, x2: float, z1_s: float, z2_s: float, h: float, base_z: float = 0.025) -> None:
        # Project opposite sun vector onto ground
        dx = -self.sun_dir[0] / self.sun_dir[2] * h * 0.42
        dy = -self.sun_dir[1] / self.sun_dir[2] * h * 0.42
        ya, yb = self.wy(z2_s), self.wy(z1_s)
        pts = [(x1 + dx, ya + dy, base_z), (x2 + dx, ya + dy, base_z),
               (x2 + dx, yb + dy, base_z), (x1 + dx, yb + dy, base_z)]
        self.add_poly(pts, "#1e293b", None, 0.0, alpha=0.17, layer=0, shade=False)

    def add_gable_roof_ew(self, x1: float, x2: float, z1_s: float, z2_s: float,
                          eave_z: float, ridge_z: float, overhang: float,
                          color: str, ridge_color: str) -> None:
        xa, xb = x1 - overhang, x2 + overhang
        ya = self.wy(z2_s + overhang)
        yb = self.wy(z1_s - overhang)
        ym = (ya + yb) / 2
        # North & South slopes
        self.add_poly([(xa, yb, eave_z), (xb, yb, eave_z), (xb, ym, ridge_z), (xa, ym, ridge_z)],
                      color, ridge_color, 0.45, layer=2)
        self.add_poly([(xa, ya, eave_z), (xa, ym, ridge_z), (xb, ym, ridge_z), (xb, ya, eave_z)],
                      color, ridge_color, 0.45, layer=2)
        # Gable end triangles (East & West)
        self.add_poly([(xa, ya, eave_z), (xa, yb, eave_z), (xa, ym, ridge_z)],
                      PAL["wall_cream"], PAL["wall_outline"], 0.4, layer=1)
        self.add_poly([(xb, yb, eave_z), (xb, ya, eave_z), (xb, ym, ridge_z)],
                      PAL["wall_cream"], PAL["wall_outline"], 0.4, layer=1)
        # Ridge cap strip
        self.add_box(xa, xb, (z1_s + z2_s) / 2 - 0.14, (z1_s + z2_s) / 2 + 0.14,
                     ridge_z - 0.02, ridge_z + 0.14, ridge_color, ridge_color, 0.2, layer=2)

    def add_hip_roof(self, x1: float, x2: float, z1_s: float, z2_s: float,
                     eave_z: float, ridge_z: float, overhang: float,
                     color: str, ridge_color: str) -> None:
        xa, xb = x1 - overhang, x2 + overhang
        ya = self.wy(z2_s + overhang)
        yb = self.wy(z1_s - overhang)
        cx, cy = (xa + xb) / 2, (ya + yb) / 2
        # Pyramidal / joglo top
        self.add_poly([(xa, ya, eave_z), (xb, ya, eave_z), (cx + 0.2, cy - 0.15, ridge_z), (cx - 0.2, cy - 0.15, ridge_z)],
                      color, ridge_color, 0.4, layer=2)
        self.add_poly([(xb, yb, eave_z), (xa, yb, eave_z), (cx - 0.2, cy + 0.15, ridge_z), (cx + 0.2, cy + 0.15, ridge_z)],
                      color, ridge_color, 0.4, layer=2)
        self.add_poly([(xb, ya, eave_z), (xb, yb, eave_z), (cx + 0.2, cy + 0.15, ridge_z), (cx + 0.2, cy - 0.15, ridge_z)],
                      color, ridge_color, 0.4, layer=2)
        self.add_poly([(xa, yb, eave_z), (xa, ya, eave_z), (cx - 0.2, cy - 0.15, ridge_z), (cx - 0.2, cy + 0.15, ridge_z)],
                      color, ridge_color, 0.4, layer=2)

    def add_shed_roof(self, x1: float, x2: float, z1_s: float, z2_s: float,
                      z1_h: float, z2_h: float, overhang: float, color: str, edge: str) -> None:
        xa, xb = x1 - overhang, x2 + overhang
        ya = self.wy(z2_s + overhang)
        yb = self.wy(z1_s - overhang)
        t = 0.09
        self.add_poly([(xa, ya, z2_h), (xb, ya, z2_h), (xb, yb, z1_h), (xa, yb, z1_h)],
                      color, edge, 0.45, layer=2)
        self.add_poly([(xa, ya, z2_h - t), (xb, ya, z2_h - t), (xb, yb, z1_h - t), (xa, yb, z1_h - t)],
                      "#58605f", edge, 0.3, layer=2)
        self.add_poly([(xa, ya, z2_h - t), (xb, ya, z2_h - t), (xb, ya, z2_h), (xa, ya, z2_h)],
                      "#58605f", edge, 0.3, layer=2)
        self.add_poly([(xb, yb, z1_h - t), (xa, yb, z1_h - t), (xa, yb, z1_h), (xb, yb, z1_h)],
                      "#58605f", edge, 0.3, layer=2)

    def add_cylinder_approx(self, cx: float, cz_s: float, r: float, h1: float, h2: float,
                            color: str, segs: int = 10, layer: int = 1) -> None:
        cy = self.wy(cz_s)
        ring1 = [(cx + math.cos(2 * math.pi * i / segs) * r, cy + math.sin(2 * math.pi * i / segs) * r, h1) for i in range(segs)]
        ring2 = [(cx + math.cos(2 * math.pi * i / segs) * r, cy + math.sin(2 * math.pi * i / segs) * r, h2) for i in range(segs)]
        for i in range(segs):
            j = (i + 1) % segs
            self.add_poly([ring1[i], ring1[j], ring2[j], ring2[i]], color, None, 0.0, layer=layer)
        self.add_poly(ring2, color, "#334155", 0.25, layer=layer)

    def add_tree(self, x: float, z_s: float, kind: str, h: float, r: float) -> None:
        if kind == "banana":
            for ox, oz, sh in [(0, 0, 1.0), (0.55, 0.25, 0.8), (-0.42, 0.35, 0.72)]:
                self.add_cylinder_approx(x + ox, z_s + oz, 0.13, 0.0, sh * h * 0.65, "#5a7a32", segs=6, layer=2)
                for ang in range(0, 360, 60):
                    rad = math.radians(ang)
                    cy = self.wy(z_s + oz)
                    tx, ty, tz = x + ox, cy, sh * h * 0.66
                    dx, dy = math.cos(rad) * 1.15, math.sin(rad) * 1.15
                    px, py = -math.sin(rad) * 0.20, math.cos(rad) * 0.20
                    self.add_poly([
                        (tx, ty, tz),
                        (tx + dx * 0.5 + px, ty + dy * 0.5 + py, tz + 0.30),
                        (tx + dx, ty + dy, tz - 0.15),
                        (tx + dx * 0.5 - px, ty + dy * 0.5 - py, tz + 0.30),
                    ], PAL["foliage_banana"], "#2d5a12", 0.25, layer=2)
        elif kind == "mango":
            self.add_cylinder_approx(x, z_s, 0.22, 0.0, h * 0.52, PAL["trunk"], segs=8, layer=2)
            # Layered faceted canopy
            for ox, oz, oz_h, rr in [(0, 0, h * 0.68, r * 0.88), (0.4, -0.3, h * 0.78, r * 0.65), (-0.35, 0.35, h * 0.75, r * 0.60)]:
                self.add_cylinder_approx(x + ox, z_s + oz, rr, oz_h - 0.45, oz_h + 0.55, PAL["foliage_mango"], segs=9, layer=2)
            self.add_shadow_rect(x - r * 0.8, x + r * 0.8, z_s - r * 0.8, z_s + r * 0.8, h * 0.7)
        elif kind == "coconut":
            segs_t = 5
            for s in range(segs_t):
                f0, f1 = s / segs_t, (s + 1) / segs_t
                self.add_cylinder_approx(x + f0 * 0.32, z_s + f0 * 0.22, 0.18 - f0 * 0.04,
                                         f0 * h * 0.88, f1 * h * 0.88, PAL["trunk"], segs=7, layer=2)
            tx, ty, tz = x + 0.32, self.wy(z_s + 0.22), h * 0.88
            for ang in range(0, 360, 45):
                rad = math.radians(ang)
                dx, dy = math.cos(rad) * 1.95, math.sin(rad) * 1.95
                px, py = -math.sin(rad) * 0.24, math.cos(rad) * 0.24
                self.add_poly([
                    (tx, ty, tz),
                    (tx + dx * 0.5 + px, ty + dy * 0.5 + py, tz + 0.35),
                    (tx + dx, ty + dy, tz - 0.55),
                    (tx + dx * 0.5 - px, ty + dy * 0.5 - py, tz + 0.35),
                ], PAL["foliage_coconut"], "#1e4016", 0.25, layer=2)

    def render_to_ax(self, ax: plt.Axes, elev: float, azim: float, title: str,
                     label_points: list[tuple[float, float, float, str, str]]) -> None:
        # Compute camera direction vector in world coords for manual painter's sort
        el, az = math.radians(elev), math.radians(azim)
        cam_dir = np.array([
            math.cos(el) * math.cos(az),
            math.cos(el) * math.sin(az),
            math.sin(el),
        ])

        def sort_key(item: tuple[np.ndarray, np.ndarray, str | None, float, float, int]) -> tuple[int, float]:
            pts = item[0]
            layer = item[5]
            center = pts.mean(axis=0)
            depth = float(np.dot(center, cam_dir))
            # Lower layer drawn first, within layer farthest drawn first
            return (layer, depth)

        sorted_faces = sorted(self.faces, key=sort_key)
        # Render flat ground/shadows via computed_zorder=False exact order
        ax.computed_zorder = False
        ax.set_facecolor("#dfeaf4")

        for idx, (pts, rgb, edge, lw, alpha, _layer) in enumerate(sorted_faces):
            pc = Poly3DCollection(
                [pts],
                facecolors=[rgb],
                edgecolors=[edge] if edge else ["none"],
                linewidths=lw,
                alpha=alpha,
                zorder=idx + 1,
            )
            ax.add_collection3d(pc)

        ax.view_init(elev=elev, azim=azim)
        ax.set_xlim(-1.2, 14.2)
        ax.set_ylim(-0.6, self.lot_d + 4.8)
        ax.set_zlim(0.0, 8.8)
        ax.set_box_aspect((15.4, self.lot_d + 5.4, 8.8), zoom=1.24)
        ax.set_axis_off()
        ax.set_title(title, fontsize=10.8, fontweight="bold", color="#1e293b", pad=4)

        # Callout labels floating neatly above objects
        top_z = len(sorted_faces) + 50
        for x, z_s, h, code, bg in label_points:
            ax.text(x, self.wy(z_s), h, code, ha="center", va="center",
                    fontsize=6.5, fontweight="bold", color="white", zorder=top_z,
                    bbox=dict(boxstyle="round,pad=0.20", facecolor=bg, edgecolor="white", lw=0.7))


def build_scene() -> Scene3D:
    lot_w = LAYOUT["plot"]["w"]
    lot_d = LAYOUT["plot"]["d"]
    fy = LAYOUT["plot"]["floor_y"]
    sc = Scene3D(lot_d)

    # Ground tiles (layer 0, avoids huge polygon depth artifacts)
    rd = LAYOUT["road"]
    sc.add_box(rd["x1"], rd["x2"], rd["z1"], rd["z2"], 0.0, LAYOUT["plot"]["road_y"],
               PAL["asphalt"], "#475569", 0.25, layer=0, top_color=PAL["asphalt"])
    for dx in np.arange(rd["x1"] + 0.6, rd["x2"] - 0.6, 2.2):
        sc.add_box(dx, dx + 1.0, -2.62, -2.38, LAYOUT["plot"]["road_y"], LAYOUT["plot"]["road_y"] + 0.02,
                   PAL["asphalt_line"], None, 0.0, layer=0)
    # Tiled lawn base
    for gx in np.arange(0, lot_w, 3.25):
        for gz in np.arange(4.0, lot_d, 3.93):
            col = PAL["grass"] if (int(gx / 3.25) + int(gz / 3.93)) % 2 == 0 else "#81a95b"
            sc.add_box(gx, min(lot_w, gx + 3.25), gz, min(lot_d, gz + 3.93), 0.0, 0.01,
                       col, None, 0.0, layer=0)
    # Front apron
    sc.add_box(0.0, lot_w, 0.0, 4.0, 0.0, LAYOUT["plot"]["apron_y"],
               PAL["apron"], "#64748b", 0.2, layer=0)
    # West side alley strip
    sc.add_box(0.0, 2.4, 4.0, 19.3, 0.0, 0.08, "#c2c9b4", "#64748b", 0.15, layer=0)
    # Stepping stones
    for sx, sz in LAYOUT["stepping_stones"]:
        sc.add_box(sx - 0.28, sx + 0.28, sz - 0.20, sz + 0.20, 0.08, 0.13,
                   PAL["stone"], "#6b7280", 0.15, layer=0)
    # Chicken run earth patch
    rn = LAYOUT["coop"]["run"]
    sc.add_box(rn["x1"], rn["x2"], rn["z1"], rn["z2"], 0.0, 0.04,
               PAL["earth"], "#785e3e", 0.2, layer=0)

    # Kios & House soft ground shadows
    ki = LAYOUT["kios"]
    ho = LAYOUT["house"]
    tr = LAYOUT["terrace"]
    gz = LAYOUT["gazebo"]
    cp = LAYOUT["coop"]
    bt = LAYOUT["back_terrace"]
    sc.add_shadow_rect(ki["x1"], ki["x2"], ki["z1"], ki["z2"], fy + ki["wall_h"])
    sc.add_shadow_rect(ho["x1"], ho["x2"], ho["z1"], ho["z2"], fy + ho["wall_h"])
    sc.add_shadow_rect(gz["x1"], gz["x2"], gz["z1"], gz["z2"], gz["eave_y"])
    sc.add_shadow_rect(cp["x1"], cp["x2"], cp["z1"], cp["z2"], cp["roof_north_y"])

    # Perimeter fences (low & clean so interior backyard stays visible!)
    sc.add_box(-0.18, 0.0, 0.0, 3.7, 0.0, 1.35, PAL["fence_wall"], "#475569", 0.25, layer=1)
    sc.add_box(-0.18, 0.0, 3.9, lot_d, 0.0, 1.45, PAL["fence_wall"], "#475569", 0.25, layer=1)
    sc.add_box(0.0, lot_w, lot_d, lot_d + 0.18, 0.0, 1.50, PAL["fence_wall"], "#475569", 0.25, layer=1)
    sc.add_box(lot_w, lot_w + 0.18, 0.0, lot_d, 0.0, 1.50, PAL["fence_wall"], "#475569", 0.25, layer=1)
    # Side gate (PG1)
    sg = LAYOUT["side_gate"]
    sc.add_box(sg["x1"], sg["x2"], sg["z"] - 0.06, sg["z"] + 0.06, 0.42, 1.55,
               PAL["iron"], "#111827", 0.3, alpha=0.55, layer=1)

    # Kios K1
    sc.add_box(ki["x1"], ki["x2"], ki["z1"], ki["z2"], 0.0, fy, PAL["plinth"], "#1f2937", 0.25, layer=1)
    sc.add_box(ki["x1"], ki["x2"], ki["z1"], ki["z2"], fy, fy + ki["wall_h"], PAL["wall_cream"], PAL["wall_outline"], 0.35, layer=1)
    # Mint wainscot front
    sc.add_box(ki["x1"] - 0.04, ki["x2"] + 0.04, ki["z1"] - 0.06, ki["z1"] + 0.04, fy, fy + 1.05, PAL["wall_mint"], "#4b7552", 0.25, layer=1)
    # Door & etalase & rack
    kd = ki["door"]
    sc.add_box(kd["x1"], kd["x2"], ki["z1"] - 0.08, ki["z1"] + 0.02, fy, fy + kd["h"], PAL["wood_door"], "#3b2310", 0.25, layer=1)
    et = ki["etalase"]
    sc.add_box(et["x1"], et["x2"], et["z1"], et["z2"], fy, fy + 0.45, PAL["wood_dark"], "#2b1b10", 0.25, layer=1)
    sc.add_box(et["x1"], et["x2"], et["z1"], et["z2"], fy + 0.45, fy + 1.18, PAL["glass"], "#0f766e", 0.3, alpha=0.72, layer=1)
    ur = ki["utility_rack"]
    sc.add_box(ur["x1"], ur["x2"], ur["z1"], ur["z2"], fy, fy + 0.08, PAL["iron"], None, 0.0, layer=1)
    sc.add_box(ur["x1"], ur["x2"], ur["z1"], ur["z2"], fy + 0.72, fy + 0.78, PAL["iron"], None, 0.0, layer=1)
    for i in range(3):
        sc.add_cylinder_approx(ur["x1"] + 0.40 + i * 0.44, (ur["z1"] + ur["z2"]) / 2, 0.16, fy + 0.78, fy + 1.24, PAL["gallon"], segs=8)
    for i in range(2):
        sc.add_cylinder_approx(ur["x1"] + 1.72 + i * 0.44, (ur["z1"] + ur["z2"]) / 2, 0.16, fy + 0.08, fy + 0.48, PAL["lpg"], segs=8)
    # Front awning + green valence + signboard + posts
    sc.add_shed_roof(tr["x1"], tr["x2"], tr["z1"], tr["z2"], tr["eave_front_y"], tr["eave_back_y"], 0.0, PAL["awning_blue"], "#1e3a8a")
    sc.add_box(tr["x1"], tr["x2"], tr["z1"] - 0.05, tr["z1"] + 0.05, tr["eave_front_y"] - 0.22, tr["eave_front_y"], PAL["awning_green"], "#166534", 0.25, layer=2)
    for px in [tr["x1"] + 0.18, (tr["x1"] + tr["x2"]) / 2 - 1.2, (tr["x1"] + tr["x2"]) / 2 + 1.2, tr["x2"] - 0.18]:
        sc.add_box(px - 0.06, px + 0.06, tr["z1"] + 0.12, tr["z1"] + 0.24, fy, tr["eave_front_y"] - 0.05, PAL["iron"], None, 0.0, layer=1)
    sn = LAYOUT["sign"]
    sc.add_box(sn["x1"], sn["x2"], sn["z"] - 0.08, sn["z"] + 0.06, sn["y1"], sn["y2"], "#f5cf63", "#991b1b", 0.55, layer=2)
    sc.add_box(sn["x1"] + 0.28, sn["x2"] - 0.28, sn["z"] - 0.10, sn["z"] - 0.07, sn["y1"] + 0.88, sn["y2"] - 0.34, "#b92b27", "#7f1d1d", 0.2, layer=2)
    sc.add_box(sn["x1"] + 0.65, sn["x2"] - 0.65, sn["z"] - 0.10, sn["z"] - 0.07, sn["y1"] + 0.38, sn["y1"] + 0.62, "#4a2e19", None, 0.0, layer=2)
    # Scooters
    for sco in LAYOUT["scooters"]:
        sc.add_box(sco["x"] - 0.25, sco["x"] + 0.25, sco["z"] - 0.58, sco["z"] + 0.58, 0.45, 1.05, sco["color"], "#1f2937", 0.25, layer=1)
    # Kios gable roof
    sc.add_gable_roof_ew(ki["x1"], ki["x2"], ki["z1"], ki["z2"],
                         fy + ki["wall_h"], fy + ki["wall_h"] + ki["ridge_rise"],
                         ki["overhang"], PAL["roof_tile"], PAL["roof_ridge"])

    # House R1
    sc.add_box(ho["x1"], ho["x2"], ho["z1"], ho["z2"], 0.0, fy, PAL["plinth"], "#1f2937", 0.25, layer=1)
    sc.add_box(ho["x1"], ho["x2"], ho["z1"], ho["z2"], fy, fy + ho["wall_h"], PAL["wall_cream"], PAL["wall_outline"], 0.35, layer=1)
    # Side door + small canopy + windows
    sd1, sd2 = ho["side_door_z"]
    sc.add_box(ho["x1"] - 0.08, ho["x1"] + 0.04, sd1, sd2, fy, fy + 2.15, PAL["wood_door"], "#3b2310", 0.25, layer=1)
    sc.add_box(ho["x1"] - 0.85, ho["x1"], sd1 - 0.25, sd2 + 0.25, fy + 2.28, fy + 2.40, PAL["awning_blue"], "#1e3a8a", 0.25, layer=2)
    for wz1, wz2 in ho["west_windows_z"]:
        sc.add_box(ho["x1"] - 0.06, ho["x1"] + 0.02, wz1, wz2, fy + 1.05, fy + 2.20, PAL["glass"], PAL["wood_dark"], 0.25, layer=1)
    for wz1, wz2 in ho["east_windows_z"]:
        sc.add_box(ho["x2"] - 0.02, ho["x2"] + 0.06, wz1, wz2, fy + 1.05, fy + 2.20, PAL["glass"], PAL["wood_dark"], 0.25, layer=1)
    bd1, bd2 = ho["back_door_x"]
    sc.add_box(bd1, bd2, ho["z2"] - 0.02, ho["z2"] + 0.08, fy, fy + 2.15, PAL["wood_door"], "#3b2310", 0.25, layer=1)
    for wx1, wx2 in ho["south_windows_x"]:
        sc.add_box(wx1, wx2, ho["z2"] - 0.02, ho["z2"] + 0.06, fy + 1.05, fy + 2.20, PAL["glass"], PAL["wood_dark"], 0.25, layer=1)
    sc.add_gable_roof_ew(ho["x1"], ho["x2"], ho["z1"], ho["z2"],
                         fy + ho["wall_h"], fy + ho["wall_h"] + ho["ridge_rise"],
                         ho["overhang"], PAL["roof_tile"], PAL["roof_ridge"])

    # Back Terrace TB1
    sc.add_box(bt["x1"], bt["x2"], bt["z1"], bt["z2"], 0.0, bt["floor_y"], PAL["apron"], "#475569", 0.25, layer=1)
    sc.add_shed_roof(bt["x1"], bt["x2"], bt["z1"], bt["z2"], bt["roof_back_y"], bt["roof_front_y"], 0.10, PAL["asbestos"], "#475569")

    # Well S1
    wl = LAYOUT["well"]
    sc.add_box(wl["pad_x1"], wl["pad_x2"], wl["pad_z1"], wl["pad_z2"], 0.0, 0.10, "#cbd5e1", "#475569", 0.2, layer=1)
    sc.add_cylinder_approx(wl["cx"], wl["cz"], wl["r"], 0.10, wl["h"], "#94a3b8", segs=12, layer=1)
    sc.add_cylinder_approx(wl["cx"], wl["cz"], wl["r"] * 0.72, wl["h"] - 0.04, wl["h"] + 0.02, PAL["water"], segs=10, layer=1)

    # Clothesline JM1
    cl = LAYOUT["clothesline"]
    sc.add_box(cl["x1"] - 0.05, cl["x1"] + 0.05, cl["z"] - 0.05, cl["z"] + 0.05, 0.0, cl["h"], PAL["iron"], None, 0.0, layer=1)
    sc.add_box(cl["x2"] - 0.05, cl["x2"] + 0.05, cl["z"] - 0.05, cl["z"] + 0.05, 0.0, cl["h"], PAL["iron"], None, 0.0, layer=1)
    for i, cc in enumerate(["#ef4444", "#3b82f6", "#facc15", "#f8fafc"]):
        cx = cl["x1"] + 0.28 + i * 0.48
        sc.add_box(cx, cx + 0.34, cl["z"] - 0.03, cl["z"] + 0.03, 0.90, cl["h"] - 0.04, cc, "#334155", 0.18, layer=1)

    # Gazebo G1
    sc.add_box(gz["x1"], gz["x2"], gz["z1"], gz["z2"], 0.0, gz["floor_y"], PAL["wood_dark"], "#2b1b10", 0.3, layer=1)
    sc.add_box(gz["x1"] - 0.08, gz["x2"] + 0.08, gz["z1"] - 0.08, gz["z2"] + 0.08,
               gz["floor_y"], gz["floor_y"] + 0.12, PAL["wood_warm"], "#2b1b10", 0.25, layer=1)
    # Mat & low table
    sc.add_box(gz["x1"] + 0.65, gz["x2"] - 0.65, gz["z1"] + 0.65, gz["z2"] - 0.65,
               gz["floor_y"] + 0.12, gz["floor_y"] + 0.15, PAL["mat_tikar"], "#8c6d38", 0.2, layer=1)
    gcx, gcz = (gz["x1"] + gz["x2"]) / 2, (gz["z1"] + gz["z2"]) / 2
    sc.add_box(gcx - 0.48, gcx + 0.48, gcz - 0.36, gcz + 0.36,
               gz["floor_y"] + 0.15, gz["floor_y"] + 0.48, PAL["wood_dark"], "#2b1b10", 0.2, layer=1)
    # 4 posts
    for px in [gz["x1"] + 0.14, gz["x2"] - 0.14]:
        for pz in [gz["z1"] + 0.14, gz["z2"] - 0.14]:
            sc.add_box(px - 0.09, px + 0.09, pz - 0.09, pz + 0.09, gz["floor_y"] + 0.12, gz["eave_y"], PAL["wood_dark"], "#2b1b10", 0.2, layer=1)
    # Low backrest railings (W, S, N)
    sc.add_box(gz["x1"] + 0.12, gz["x1"] + 0.22, gz["z1"] + 0.14, gz["z2"] - 0.14, gz["floor_y"] + 0.65, gz["floor_y"] + 0.78, PAL["wood_warm"], PAL["wood_dark"], 0.2, layer=1)
    sc.add_box(gz["x1"] + 0.14, gz["x2"] - 0.14, gz["z2"] - 0.22, gz["z2"] - 0.12, gz["floor_y"] + 0.65, gz["floor_y"] + 0.78, PAL["wood_warm"], PAL["wood_dark"], 0.2, layer=1)
    sc.add_box(gz["x1"] + 0.14, gz["x2"] - 0.14, gz["z1"] + 0.12, gz["z1"] + 0.22, gz["floor_y"] + 0.65, gz["floor_y"] + 0.78, PAL["wood_warm"], PAL["wood_dark"], 0.2, layer=1)
    # Gazebo hip roof
    sc.add_hip_roof(gz["x1"], gz["x2"], gz["z1"], gz["z2"], gz["eave_y"], gz["ridge_y"], gz["overhang"], PAL["roof_tile_alt"], PAL["roof_ridge"])

    # Chicken Coop KA1
    for px in [cp["x1"] + 0.15, (cp["x1"] + cp["x2"]) / 2, cp["x2"] - 0.15]:
        for pz in [cp["z1"] + 0.15, cp["z2"] - 0.15]:
            sc.add_box(px - 0.08, px + 0.08, pz - 0.08, pz + 0.08, 0.0, cp["floor_y"], PAL["wood_dark"], "#2b1b10", 0.2, layer=1)
    # Slatted floor
    sc.add_box(cp["x1"], cp["x2"], cp["z1"], cp["z2"], cp["floor_y"], cp["floor_y"] + 0.10, PAL["straw"], PAL["wood_dark"], 0.25, layer=1)
    # Lower plank wall
    sc.add_box(cp["x1"], cp["x2"], cp["z1"], cp["z2"], cp["floor_y"] + 0.10, cp["floor_y"] + 0.56, "#a47c48", PAL["wood_dark"], 0.25, layer=1)
    # Upper wire mesh translucent enclosure
    sc.add_box(cp["x1"] + 0.04, cp["x2"] - 0.04, cp["z1"] + 0.04, cp["z2"] - 0.04,
               cp["floor_y"] + 0.56, cp["roof_south_y"] - 0.04, "#cbd5e1", PAL["wire_mesh"], 0.35, alpha=0.45, layer=1)
    # Shed asbestos roof sloping south
    sc.add_shed_roof(cp["x1"], cp["x2"], cp["z1"], cp["z2"], cp["roof_north_y"], cp["roof_south_y"], cp["overhang"], PAL["asbestos"], "#475569")
    # Small chickens in run
    for cx, cz, zkind, ccol in LAYOUT["chickens"]:
        base = cp["floor_y"] + 0.10 if zkind == "inside" else 0.04
        sc.add_box(cx - 0.14, cx + 0.14, cz - 0.10, cz + 0.10, base + 0.04, base + 0.28, ccol, "#2b2118", 0.15, layer=1)

    # Trees
    for tr_item in LAYOUT["trees"]:
        sc.add_tree(tr_item["x"], tr_item["z"], tr_item["kind"], tr_item["h"], tr_item["r"])

    return sc


def render_3d_isometric() -> Path:
    sc = build_scene()
    fig = plt.figure(figsize=(16.0, 8.6), dpi=200, facecolor="#f8f6f0")
    fig.subplots_adjust(left=0.01, right=0.99, top=0.87, bottom=0.04, wspace=0.02)
    fig.suptitle(
        "RENDER 3D ISOMETRIK — TOKO MBAK SATI, RUMAH UTAMA & LATAR BELAKANG",
        fontsize=15.0, fontweight="bold", color="#1b2430", y=0.955,
    )
    fig.text(
        0.5, 0.916,
        f"Skala proporsional 1 m = {STUDS_PER_METER:.2f} studs  •  Pencahayaan matahari arah Timur-Laut  •  "
        f"Warna selaras SchoolPalette.luau (Dusun Cimpon, Bantul)",
        ha="center", va="center", fontsize=8.8, color="#475569",
    )

    ax1 = fig.add_subplot(1, 2, 1, projection="3d")
    ax2 = fig.add_subplot(1, 2, 2, projection="3d")

    labels_front = [
        (7.3, 1.88, 5.45, "SN1 Papan", "#991b1b"),
        (3.5, 3.0, 3.50, "T1 Kanopi", "#0369a1"),
        (7.3, 6.2, 6.5, "K1 Kios", "#b45309"),
        (7.3, 13.0, 7.7, "R1 Rumah", "#9a3412"),
        (10.6, 1.0, 1.9, "P1 Parkir", "#334155"),
        (1.2, 8.8, 2.4, "L1", "#475569"),
        (2.9, 22.2, 5.3, "G1 Gazebo", "#92400e"),
        (9.9, 24.4, 3.9, "KA1 Ayam", "#475569"),
        (11.8, 19.6, 8.7, "PH3", "#166534"),
    ]
    labels_back = [
        (2.9, 22.2, 5.1, "G1 Gazebo", "#92400e"),
        (10.5, 25.0, 3.3, "KA1 Kandang Ayam", "#475569"),
        (9.3, 19.0, 2.2, "S1 Sumur", "#0369a1"),
        (5.6, 19.8, 1.8, "JM1", "#64748b"),
        (7.3, 13.0, 7.4, "R1 Rumah", "#9a3412"),
        (7.3, 6.2, 6.3, "K1 Kios", "#b45309"),
        (1.2, 11.2, 2.8, "L1 Lorong Barat", "#475569"),
        (5.8, 26.2, 6.4, "PH2 Mangga", "#166534"),
        (1.0, 25.9, 4.1, "PH1 Pisang", "#166534"),
    ]

    # View 1: Front-East (from North-East looking at Kios, Road, Parking & House)
    sc.render_to_ax(ax1, elev=24, azim=50, title="1. SUDUT DEPAN-TIMUR (JALAN → KIOS & RUMAH)", label_points=labels_front)
    # View 2: Rear-West (from South-West looking at Gazebo, Chicken Coop, Back Terrace & Side Alley)
    sc.render_to_ax(ax2, elev=24, azim=-128, title="2. SUDUT BELAKANG-BARAT (GAZEBO, KANDANG AYAM & LORONG)", label_points=labels_back)

    fig.text(
        0.5, 0.020,
        "Koreksi posisi/ukuran dapat langsung diubah pada dictionary LAYOUT di tools/render_toko_mbak_sati.py.",
        ha="center", va="center", fontsize=7.6, style="italic", color="#64748b",
    )

    out_path = OUT_DIR / "toko_mbak_sati_3d_isometrik.png"
    fig.savefig(out_path, dpi=200)
    plt.close(fig)
    return out_path


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    sign_img = load_sign_image()
    p1 = render_denah(sign_img)
    p2 = render_orthographic(sign_img)
    p3 = render_3d_isometric()
    print(f"Generated:\n  {p1}\n  {p2}\n  {p3}")


if __name__ == "__main__":
    main()
