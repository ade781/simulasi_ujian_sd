#!/usr/bin/env python3
"""Architectural blueprint, satellite comparison & 3D isometric renderer
for Masjid Darussalam (Dusun Cimpon, Bantul, Yogyakarta).

Revised to faithfully match the real Google Street View & interior thumbnail
(media_1798546230563_f9132d47.jpg) while preserving exact +7.5 deg clockwise
alignment with 01_satelit_google_maps.jpg.

Generates 4 high-resolution reference PNGs in
docs/references/rencana_map_cimpon/:

  1. masjid_darussalam_vs_satelit.png
     Zoom comparison of original Google Maps satellite imagery (7.0 px/m)
     vs our updated roof/diamond-dome/serambi/pendopo/courtyard overlay
     aligned to +7.5 deg clockwise tilt, plus extended satellite view.
  2. masjid_darussalam_denah.png
     Complete top-down plan view (meters & studs @ 4.25), compass U/S/T/B,
     Qibla direction, interior prayer hall (shaf carpets, mihrab, mimbar,
     4 soko guru), glossy white-cream ceramic L-serambi, SW brown clay-tile
     wooden pendopo, wudhu & WC, parking, slender white toa mast, open gate
     (no gapura roof), cross-bar white iron fence, banana & coconut palms.
  3. masjid_darussalam_tampak_orthographic.png
     2x2 orthographic elevations (East, South, West, North) + bottom detail
     strip showing (A) teak window & 3 vertical vents, (B) teak main door
     with arched green-gold calligraphy/rooster ornament, (C) white X-cross
     iron fence & hip-capped pillars, (D) emerald-white diamond onion dome.
  4. masjid_darussalam_3d_isometrik.png
     Shaded 3D isometric render (Poly3DCollection, Lambertian sun shading,
     glazed green-white ceramic limas roof, emerald-white diamond onion dome
     on white octagonal drum, classical stepped cornice, SW brown clay-tile
     gable pendopo with exposed truss, cross-bar white fence, banana trees,
     and slender white toa pole) from Southeast (Street View angle) and
     Northwest (Mihrab/Qibla).

Local plot coordinates inside MASJID:
  +X = Timur (East, front-facing direction), 0.0 -> lot_w (19.6 m)
  -X = Barat (West, Qibla direction)
  +Z = Selatan (South, Gang Masjid & street access), 0.0 -> lot_d (21.0 m)
  +Y = Elevasi / Tinggi (m), 0.0 = courtyard gravel/concrete level

Usage:
    python tools/render_masjid_darussalam.py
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
from matplotlib.patches import Circle, FancyBboxPatch, Polygon as MplPolygon, Rectangle, Wedge
from mpl_toolkits.mplot3d.art3d import Poly3DCollection
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SCALE_CONFIG_PATH = ROOT / "data" / "map" / "scale_config.json"
SAT_REF_PATH = ROOT / "raw_photos_private" / "sdn_cimpon" / "01_satelit_google_maps.jpg"
SAT_REG_PATH = ROOT / "docs" / "references" / "rencana_map_cimpon" / "satelit_registration.json"
OUT_DIR = ROOT / "docs" / "references" / "rencana_map_cimpon"


def load_scale_config() -> dict[str, Any]:
    with SCALE_CONFIG_PATH.open("r", encoding="utf-8") as f:
        return json.load(f)


SCALE_CFG = load_scale_config()
STUDS_PER_METER = float(SCALE_CFG["studs_per_meter"])
PIXELS_PER_METER = float(SCALE_CFG["pixels_per_meter"])
SCALE_STATUS = str(SCALE_CFG.get("status", "unknown"))


def m2s(m: float) -> float:
    return m * STUDS_PER_METER


# ==============================================================================
# PARAMETRIC CONFIGURATION (MASJID DARUSSALAM — Street View + Satelit Aligned)
# ==============================================================================
MASJID: dict[str, Any] = {
    "name": "MASJID DARUSSALAM",
    "subtitle": "Dusun Cimpon / Kretek, Bantul, Yogyakarta",
    # Exact satellite alignment (world meters relative to Gerbang Utama SDN Cimpon)
    "satellite": {
        "anchor_local": (7.4, 6.8),      # center of main prayer hall & onion dome
        "anchor_world": (55.55, 44.05),  # world (X, Z) of dome center on 7 px/m photo
        "rotation_deg": 7.5,             # clockwise tilt seen on Google Maps satellite
        "crop_world": (43.0, 69.0, 35.0, 61.0),  # x1, x2, z1, z2
    },
    # Courtyard / plot bounds (local m)
    "plot": {
        "w": 19.6,            # Timur-Barat
        "d": 21.0,            # Utara-Selatan (incl. outer gravel forecourt)
        "fence_z": 17.2,      # Garis pagar besi putih depan (di depan pendopo & serambi)
        "yard_y": 0.00,       # Elevasi halaman kerikil/beton abu-abu
        "floor_y": 0.60,      # Elevasi lantai utama ruang shalat
        "serambi_y": 0.45,    # Elevasi serambi keramik putih-krem glossy
        "pendopo_y": 0.25,    # Elevasi lantai pendopo pelana kayu
        "wudhu_y": 0.15,      # Elevasi lantai area wudhu & WC
        "gang_y": -0.05,      # Elevasi Gang Masjid / jalan depan
    },
    # M1: Bangunan Utama Ruang Shalat (10.4 x 10.0 m)
    # Single-tier glazed green-white ceramic limas roof + white octagonal drum + diamond onion dome
    "main_hall": {
        "code": "M1",
        "x1": 2.2, "x2": 12.6,
        "z1": 1.8, "z2": 11.8,
        "wall_h": 3.65,              # Tinggi dinding dari floor_y -> top Y = 4.25 m
        "cornice_bot_y": 3.65,       # Bawah cornice/lisplank klasik bertingkat
        "roof_eave_y": 4.10,         # Tepi bawah atap limas genteng keramik hijau-putih
        "roof_overhang": 0.90,       # Overhang atap (footprint 12.2 x 11.8 m)
        "roof_top_y": 6.42,          # Puncak lereng atap menuju leher oktagonal
        "drum_r": 2.15,              # Radius leher kubah oktagonal putih
        "drum_base_y": 6.28,
        "drum_top_y": 7.58,          # Tinggi leher oktagonal (~1.30 m)
        "dome_neck_r": 2.02,         # Radius leher kubah bawang
        "dome_r": 2.28,              # Radius maksimum perut kubah bawang (Ø 4.56 m)
        "dome_h": 2.72,              # Tinggi kubah bawang (puncak Y = 10.30 m)
        "finial_top_y": 11.50,       # Puncak tiang finial / bulan sabit emas
        "shaf_count": 8,
        "soko_guru_offset": 2.35,
        "soko_guru_size": 0.40,
        "east_door_z": (5.95, 7.65),   # Pintu ganda kayu jati + ornamen kaligrafi hijau-emas
        "south_door_x": (7.45, 9.15),  # Pintu ganda kayu jati selatan (menghadap serambi)
        "north_windows_x": [(3.3, 5.1), (6.5, 8.3), (9.7, 11.5)],
        "south_windows_x": [(3.2, 5.0), (10.0, 11.8)],
        "east_windows_z": [(2.8, 4.9), (8.7, 10.8)],
        "west_windows_z": [(2.7, 4.5), (9.1, 10.9)],
    },
    # MH1: Mihrab menjorok ke Barat (-X / Kiblat)
    "mihrab": {
        "code": "MH1",
        "x1": 0.8, "x2": 2.2,
        "z1": 5.0, "z2": 8.6,
        "wall_h": 3.05,
        "roof_top_y": 3.98,
        "mimbar": {"x1": 1.10, "x2": 2.05, "z1": 5.25, "z2": 6.45},
    },
    # SR1: Serambi Beton Putih Klasik Timur (lantai keramik putih-krem glossy)
    "serambi_east": {
        "code": "SR1",
        "x1": 12.6, "x2": 15.0,
        "z1": 1.8, "z2": 11.8,
        "roof_y": 3.40,
        "roof_top_y": 4.00,          # Cornice/lisplank putih bertingkat
        "pillars_z": [2.05, 5.10, 8.50, 11.55],
        "steps_z": (5.5, 8.1),
        "shoe_rack": {"code": "RS1", "x1": 14.32, "x2": 14.84, "z1": 2.6, "z2": 4.5},
    },
    # SR2: Serambi Beton Putih Klasik Selatan (berdampingan dengan Pendopo PD1)
    "serambi_south": {
        "code": "SR2",
        "x1": 6.0, "x2": 15.0,
        "z1": 11.8, "z2": 15.4,
        "roof_y": 3.40,
        "roof_top_y": 4.00,          # Cornice/lisplank putih bertingkat
        "pillars_x": [6.30, 9.10, 11.95, 14.70],
        "steps_x": (11.5, 14.2),     # Tangga menuju halaman gerbang terbuka
        "shoe_rack": {"code": "RS2", "x1": 7.1, "x2": 9.3, "z1": 14.75, "z2": 15.28},
    },
    # PD1: Pendopo / Serambi Pelana Kayu (CIRI KHAS SANGAT JELAS di Street View!)
    # Atap genteng tanah liat cokelat, rangka kuda-kuda kayu ekspos, dinding samping rendah hijau-abu
    "pendopo": {
        "code": "PD1",
        "x1": 1.9, "x2": 6.0,
        "z1": 11.8, "z2": 16.9,      # Menjorok maju ke depan/selatan mendekati pagar
        "eave_y": 2.38,
        "ridge_y": 4.18,
        "overhang_x": 0.42,
        "overhang_z": 0.45,
        "side_wall_h": 1.05,         # Dinding samping rendah hijau-abu (sisi Barat)
        "back_jade_z": (11.8, 13.7), # Panel tembok hijau-toska/jade di belakang samping
        "posts_z": [12.15, 14.35, 16.55],
    },
    # SB1: Selasar / apron Barat
    "west_apron": {
        "code": "SB1",
        "x1": 1.0, "x2": 2.2,
        "z1": 1.8, "z2": 16.8,
        "floor_y": 0.20,
    },
    # W1: Tempat Wudhu & 2 KM/WC (Timur-Utara)
    "wudhu": {
        "code": "W1",
        "x1": 16.0, "x2": 19.2,
        "z1": 0.8, "z2": 6.6,
        "wall_h": 2.45,
        "roof_west_y": 2.88,
        "roof_east_y": 2.45,
        "overhang": 0.35,
        "wc_split_z": 3.4,
        "wc_mid_x": 17.6,
        "faucet_count": 5,
    },
    # P1: Area Parkir Motor (Timur halaman dalam)
    "parking": {
        "code": "P1",
        "x1": 16.0, "x2": 19.1,
        "z1": 10.6, "z2": 15.2,
        "scooters": [
            {"x": 17.55, "z": 11.40, "color": "#266cb2"},
            {"x": 17.55, "z": 12.60, "color": "#c94038"},
            {"x": 17.55, "z": 13.80, "color": "#374151"},
            {"x": 17.55, "z": 14.85, "color": "#d97706"},
        ],
    },
    # MN1: Tiang Toa Ramping Putih di kejauhan Barat-Utara (sesuai foto Street View!)
    "minaret": {
        "code": "MN1",
        "cx": 1.35, "cz": 1.25,
        "base_w": 0.48,
        "shaft_h": 8.45,
        "top_y": 9.35,
    },
    # GB1: Bukaan Gerbang Masuk Terbuka TANPA atap gapura besar (pagar besi putih terbuka)
    "gate": {
        "code": "GB1",
        "x1": 11.6, "x2": 15.2,
        "z": 17.2,
        "pillar_w": 0.42,
        "pillar_h": 1.80,
    },
    # SN1: Papan Nama sederhana di sisi timur gerbang terbuka
    "sign": {
        "code": "SN1",
        "x1": 16.2, "x2": 18.4,
        "z": 17.75,
        "board_y1": 1.15, "board_y2": 2.05,
    },
    # PG1: Pagar Besi Putih motif garis silang geometris + Pilar Beton Putih bertopi limas
    "fence": {
        "code": "PG1",
        "plinth_h": 0.34,
        "rail_bot_y": 0.42,
        "rail_top_y": 1.28,
        "pillar_h": 1.56,
        "cap_h": 0.20,
        "south_pillars_x": [6.15, 8.85, 11.6, 15.2, 17.4, 19.6],
        "east_pillars_z": [0.0, 4.3, 8.6, 12.9, 17.2],
        "west_pillars_z": [0.0, 4.3, 8.6, 12.9, 17.2],
        "north_pillars_x": [0.0, 4.9, 9.8, 14.7, 19.6],
    },
    # Gang Masjid / Jalan Akses Depan (Selatan)
    "gang": {
        "code": "GM1",
        "x1": 11.0, "x2": 16.6,
        "z1": 21.0, "z2": 23.4,
    },
    # Vegetasi sesuai foto: Pohon Pisang (kiri/Barat-Selatan), Kelapa, & Pohon Rindang
    "trees": [
        {"code": "PH1", "kind": "coconut", "name": "Pohon Kelapa 1", "x": 3.0, "z": 18.4, "r": 1.65, "h": 8.0},
        {"code": "PH2", "kind": "coconut", "name": "Pohon Kelapa 2", "x": 6.1, "z": 19.0, "r": 1.55, "h": 7.5},
        {"code": "PH3", "kind": "coconut", "name": "Pohon Kelapa 3", "x": 8.9, "z": 18.5, "r": 1.60, "h": 8.3},
        {"code": "PS1", "kind": "banana", "name": "Pohon Pisang 1", "x": 1.0, "z": 14.2, "r": 1.15, "h": 3.4},
        {"code": "PS2", "kind": "banana", "name": "Pohon Pisang 2", "x": 1.1, "z": 16.4, "r": 1.25, "h": 3.7},
        {"code": "PS3", "kind": "banana", "name": "Pohon Pisang 3", "x": 1.6, "z": 17.8, "r": 1.05, "h": 3.1},
        {"code": "PH4", "kind": "shade", "name": "Pohon Rindang NW", "x": 0.9, "z": 3.3, "r": 1.20, "h": 5.2},
        {"code": "PH5", "kind": "shade", "name": "Pohon Rindang NE", "x": 18.6, "z": 19.3, "r": 1.35, "h": 5.4},
    ],
    "shrubs": [
        (0.7, 11.8, 0.45), (0.7, 13.0, 0.42), (4.4, 19.6, 0.48),
        (7.5, 19.8, 0.46), (10.3, 19.5, 0.40), (17.2, 19.7, 0.46),
        (0.6, 9.6, 0.40),
    ],
}

# Palette sampled directly from media_1798546230563_f9132d47.jpg + interior thumbnail
PAL: dict[str, str] = {
    "wall_white": "#f4f1e9",         # Dinding plester putih-krem bersih
    "wall_pure": "#fafaf7",          # Cornice/pilar beton putih klasik
    "wall_shade": "#dfdcd3",         # Bayangan lisplank bertingkat
    "wall_outline": "#424a44",
    "roof_glazed_g1": "#588967",     # Genteng keramik berglasur hijau sage
    "roof_glazed_g2": "#6c9c7a",     # Variasi genteng hijau muda mengilap
    "roof_glazed_g3": "#80ad8c",     # Hijau celadon terang berglasur
    "roof_glazed_w": "#d6e1d7",      # Aksen genteng keramik putih-hijau lembut
    "roof_glazed_edge": "#3f6049",
    "roof_ridge": "#f5f7f3",         # Nok/wuwung keramik putih
    "dome_emerald": "#1f7f50",       # Kubah bawang keramik diamond hijau emerald
    "dome_emerald_lt": "#2d9a64",    # Variasi hijau emerald terang
    "dome_white": "#f2f6f2",         # Keramik diamond putih bersih
    "dome_edge": "#175e3b",
    "drum_white": "#f2f2ec",         # Leher kubah oktagonal putih
    "drum_panel": "#dde2dc",
    "pendopo_tile_1": "#6e4430",     # Genteng tanah liat cokelat pendopo
    "pendopo_tile_2": "#82523a",
    "pendopo_tile_3": "#5c3726",
    "pendopo_edge": "#3e2418",
    "pendopo_wood": "#5d432e",       # Rangka kuda-kuda kayu ekspos & tiang
    "pendopo_wood_lt": "#75553b",
    "pendopo_wall_gray": "#838d7f",  # Dinding samping rendah hijau-abu
    "pendopo_wall_jade": "#459469",  # Dinding hijau-toska di sisi barat-belakang
    "serambi_floor": "#efece4",      # Lantai keramik putih-krem glossy
    "serambi_grout": "#d4d0c6",
    "hall_floor": "#f0ede5",
    "carpet_green": "#1e7a52",
    "carpet_gold": "#d8b44c",
    "teak_frame": "#8a4a24",         # Kusen kayu jati cokelat hangat
    "teak_door": "#783f1d",          # Pintu besar kayu jati
    "teak_dark": "#4e2812",
    "window_glass": "#4b5f63",       # Kaca jendela persegi gelap reflektif
    "window_glint": "#8ca6ab",
    "ornament_green": "#217a4d",     # Ornamen kaligrafi/rooster hijau-emas
    "ornament_gold": "#d9a932",
    "trim_green": "#2d6a4f",
    "gold": "#d9a932",
    "silver": "#d1d7dc",
    "plinth_conc": "#a8aba7",        # Plinth beton rendah pagar
    "fence_wood_sill": "#8c6342",    # List bawah cokelat hangat di pagar
    "fence_white": "#f6f7f4",        # Pagar besi putih motif silang
    "fence_cap": "#dcdfd9",          # Topi limas pilar beton putih
    "gravel_yard": "#bbbeb9",        # Halaman kerikil/beton abu-abu
    "gravel_alt": "#b0b4ae",
    "gang_asphalt": "#878a85",
    "step_concrete": "#c7cac4",
    "wudhu_tile": "#cbe0e2",
    "water": "#3b92cc",
    "grass": "#7fa65a",
    "coconut_trunk": "#6c563e",
    "coconut_frond": "#3f7a32",
    "banana_leaf": "#4ea03c",        # Daun pisang hijau segar
    "banana_leaf_dk": "#367829",
    "shade_foliage": "#457a39",
    "shrub": "#4d863f",
    "ink": "#1e293b",
}


# ==============================================================================
# SHARED 2D HELPERS
# ==============================================================================
def local_to_world_2d(lx: float, lz: float) -> tuple[float, float]:
    """Transform local masjid (x, z) into satellite world (X, Z) meters."""
    sat = MASJID["satellite"]
    ax_l, az_l = sat["anchor_local"]
    ax_w, az_w = sat["anchor_world"]
    th = math.radians(sat["rotation_deg"])
    c, s = math.cos(th), math.sin(th)
    dx, dz = lx - ax_l, lz - az_l
    wx = ax_w + dx * c - dz * s
    wz = az_w + dx * s + dz * c
    return wx, wz


def rect_to_world_poly(x1: float, x2: float, z1: float, z2: float) -> list[tuple[float, float]]:
    return [
        local_to_world_2d(x1, z1),
        local_to_world_2d(x2, z1),
        local_to_world_2d(x2, z2),
        local_to_world_2d(x1, z2),
    ]


def draw_badge(ax: plt.Axes, x: float, y: float, code: str, fontsize: float = 6.2,
               bg: str = "#1b4332", fg: str = "#ffffff", zorder: int = 35) -> None:
    ax.text(
        x, y, code,
        fontsize=fontsize, fontweight="bold", color=fg,
        ha="center", va="center", zorder=zorder,
        bbox=dict(boxstyle="round,pad=0.17", facecolor=bg, edgecolor="white", linewidth=0.65),
    )


def draw_dim_line_h(ax: plt.Axes, x1: float, x2: float, y: float, label: str,
                    color: str = "#1e293b", fontsize: float = 6.2, offset_y: float = 0.25) -> None:
    ax.annotate("", xy=(x2, y), xytext=(x1, y),
                arrowprops=dict(arrowstyle="<|-|>", color=color, lw=0.95, mutation_scale=8))
    ax.plot([x1, x1], [y - 0.20, y + 0.20], color=color, lw=0.8)
    ax.plot([x2, x2], [y - 0.20, y + 0.20], color=color, lw=0.8)
    ax.text((x1 + x2) / 2, y + offset_y, label, ha="center", va="bottom",
            fontsize=fontsize, fontweight="bold", color=color,
            bbox=dict(boxstyle="round,pad=0.09", facecolor="white", edgecolor="none", alpha=0.88))


def draw_dim_line_v(ax: plt.Axes, x: float, y1: float, y2: float, label: str,
                    color: str = "#1e293b", fontsize: float = 6.2, offset_x: float = -0.32,
                    rotation: float = 90) -> None:
    ax.annotate("", xy=(x, y2), xytext=(x, y1),
                arrowprops=dict(arrowstyle="<|-|>", color=color, lw=0.95, mutation_scale=8))
    ax.plot([x - 0.20, x + 0.20], [y1, y1], color=color, lw=0.8)
    ax.plot([x - 0.20, x + 0.20], [y2, y2], color=color, lw=0.8)
    ax.text(x + offset_x, (y1 + y2) / 2, label, ha="center", va="center",
            rotation=rotation, fontsize=fontsize, fontweight="bold", color=color,
            bbox=dict(boxstyle="round,pad=0.09", facecolor="white", edgecolor="none", alpha=0.88))


def draw_compass(ax: plt.Axes, cx: float, cy: float, r: float = 0.80) -> None:
    ax.add_patch(Circle((cx, cy), r, facecolor="white", edgecolor="#1e293b", lw=1.1, zorder=40, alpha=0.96))
    ax.add_patch(MplPolygon([(cx, cy + r * 0.84), (cx - r * 0.21, cy), (cx + r * 0.21, cy)],
                            closed=True, facecolor="#b91c1c", edgecolor="#1e293b", lw=0.6, zorder=41))
    ax.add_patch(MplPolygon([(cx, cy - r * 0.84), (cx - r * 0.21, cy), (cx + r * 0.21, cy)],
                            closed=True, facecolor="#e2e8f0", edgecolor="#1e293b", lw=0.6, zorder=41))
    ax.text(cx, cy + r + 0.28, "U", ha="center", va="bottom", fontsize=7.6, fontweight="bold", color="#b91c1c", zorder=42)
    ax.text(cx, cy - r - 0.24, "S", ha="center", va="top", fontsize=6.8, fontweight="bold", color="#334155", zorder=42)
    ax.text(cx + r + 0.22, cy, "T", ha="left", va="center", fontsize=6.8, fontweight="bold", color="#334155", zorder=42)
    ax.text(cx - r - 0.22, cy, "B", ha="right", va="center", fontsize=6.8, fontweight="bold", color="#334155", zorder=42)


def draw_scale_bar(ax: plt.Axes, x0: float, y0: float, length_m: float = 5.0) -> None:
    for i in range(int(length_m)):
        col = "#1e293b" if i % 2 == 0 else "#f8fafc"
        ax.add_patch(Rectangle((x0 + i, y0), 1.0, 0.28, facecolor=col, edgecolor="#1e293b", lw=0.7, zorder=40))
    ax.text(x0, y0 - 0.16, "0", ha="center", va="top", fontsize=6.2, fontweight="bold", color="#1e293b", zorder=40)
    ax.text(x0 + length_m / 2, y0 - 0.16, f"{length_m/2:.1f} m", ha="center", va="top", fontsize=6.2, color="#1e293b", zorder=40)
    ax.text(x0 + length_m, y0 - 0.16, f"{length_m:.0f} m ({m2s(length_m):.2f} st)",
            ha="center", va="top", fontsize=6.2, fontweight="bold", color="#1e293b", zorder=40)
    ax.text(x0 + length_m / 2, y0 + 0.40, f"Skala: 1 m = {STUDS_PER_METER:.2f} studs",
            ha="center", va="bottom", fontsize=6.2, color="#334155", zorder=40)


# ==============================================================================
# 1. SATELLITE COMPARISON (masjid_darussalam_vs_satelit.png)
# ==============================================================================
def load_satellite_crops() -> tuple[np.ndarray, np.ndarray | None, tuple[float, float, float, float]]:
    ox, oy = SCALE_CFG["origin_px"]
    ppm = PIXELS_PER_METER
    x1, x2, z1, z2 = MASJID["satellite"]["crop_world"]
    ref_img = np.array(Image.open(SAT_REF_PATH).convert("RGB"))
    rx1, rx2 = int(round(ox + x1 * ppm)), int(round(ox + x2 * ppm))
    ry1, ry2 = int(round(oy + z1 * ppm)), int(round(oy + z2 * ppm))
    crop_ref = ref_img[ry1:ry2, rx1:rx2]

    crop_ext: np.ndarray | None = None
    if SAT_REG_PATH.exists():
        try:
            reg = json.loads(SAT_REG_PATH.read_text(encoding="utf-8"))
            new_path = Path(reg["new_image"])
            if new_path.exists():
                img_new = np.array(Image.open(new_path).convert("RGB"))
                M = np.array(reg["affine_new_to_ref"], dtype=float)
                A_inv = np.linalg.inv(M[:, :2])
                b = M[:, 2]
                h_out = int(round((z2 - z1) * ppm))
                w_out = int(round((x2 - x1) * ppm))
                xs = np.linspace(x1, x2, w_out, endpoint=False)
                zs = np.linspace(z1, z2, h_out, endpoint=False)
                Xg, Zg = np.meshgrid(ox + xs * ppm, oy + zs * ppm)
                pts_ref = np.stack([Xg - b[0], Zg - b[1]], axis=-1)
                pts_new = pts_ref @ A_inv.T
                nx = np.clip(np.round(pts_new[..., 0]).astype(int), 0, img_new.shape[1] - 1)
                ny = np.clip(np.round(pts_new[..., 1]).astype(int), 0, img_new.shape[0] - 1)
                crop_ext = img_new[ny, nx]
        except Exception:
            crop_ext = None

    return crop_ref, crop_ext, (x1, x2, z1, z2)


def draw_world_overlay(ax: plt.Axes) -> None:
    mh = MASJID["main_hall"]
    sr1 = MASJID["serambi_east"]
    sr2 = MASJID["serambi_south"]
    pd = MASJID["pendopo"]
    mr = MASJID["mihrab"]
    sb = MASJID["west_apron"]
    wu = MASJID["wudhu"]
    pl = MASJID["plot"]
    gt = MASJID["gate"]
    mn = MASJID["minaret"]

    # Outer plot boundary (orange dotted)
    ax.add_patch(MplPolygon(rect_to_world_poly(0.0, pl["w"], 0.0, pl["d"]),
                            closed=True, facecolor="none", edgecolor="#f59e0b",
                            lw=1.6, ls=":", zorder=12, label="Halaman 19.6×21.0 m"))

    # White cross-bar iron fence line on South (z=17.2) with open gate gap
    fz = pl["fence_z"]
    for fx1, fx2 in [(pd["x2"], gt["x1"]), (gt["x2"], pl["w"])]:
        p1, p2 = local_to_world_2d(fx1, fz), local_to_world_2d(fx2, fz)
        ax.plot([p1[0], p2[0]], [p1[1], p2[1]], color="#f8fafc", lw=2.4, zorder=17)
        ax.plot([p1[0], p2[0]], [p1[1], p2[1]], color="#334155", lw=0.8, ls="--", zorder=18)

    # West white apron
    ax.add_patch(MplPolygon(rect_to_world_poly(sb["x1"], sb["x2"], sb["z1"], sb["z2"]),
                            closed=True, facecolor="#f8fafc", alpha=0.32,
                            edgecolor="#f8fafc", lw=0.9, zorder=13))

    # Classical white serambi (SR1 East + SR2 South)
    ax.add_patch(MplPolygon(rect_to_world_poly(sr1["x1"], sr1["x2"], sr1["z1"], sr1["z2"]),
                            closed=True, facecolor="#fafaf7", alpha=0.45,
                            edgecolor="#38bdf8", lw=1.6, zorder=14, label="Serambi Putih Klasik (SR1+SR2)"))
    ax.add_patch(MplPolygon(rect_to_world_poly(sr2["x1"], sr2["x2"], sr2["z1"], sr2["z2"]),
                            closed=True, facecolor="#fafaf7", alpha=0.45,
                            edgecolor="#38bdf8", lw=1.6, zorder=14))

    # SW Wooden Pendopo / Pelana Genteng Cokelat (PD1)
    ax.add_patch(MplPolygon(rect_to_world_poly(pd["x1"] - pd["overhang_x"], pd["x2"] + 0.15,
                                               pd["z1"], pd["z2"] + pd["overhang_z"]),
                            closed=True, facecolor="#9a5b3c", alpha=0.52,
                            edgecolor="#fdba74", lw=1.9, zorder=15, label="Pendopo Pelana Genteng Cokelat (PD1)"))
    pcx = (pd["x1"] + pd["x2"]) / 2
    pr1, pr2 = local_to_world_2d(pcx, pd["z1"]), local_to_world_2d(pcx, pd["z2"] + pd["overhang_z"])
    ax.plot([pr1[0], pr2[0]], [pr1[1], pr2[1]], color="#fed7aa", lw=1.4, ls="--", zorder=16)

    # Mihrab MH1 (West)
    ax.add_patch(MplPolygon(rect_to_world_poly(mr["x1"], mr["x2"], mr["z1"], mr["z2"]),
                            closed=True, facecolor="#e2e8f0", alpha=0.45,
                            edgecolor="#e879f9", lw=1.4, zorder=14, label="Mihrab MH1 (Barat)"))

    # Single-tier glazed green-white ceramic limas roof
    ov = mh["roof_overhang"]
    r1x1, r1x2 = mh["x1"] - ov, mh["x2"] + ov
    r1z1, r1z2 = mh["z1"] - ov, mh["z2"] + ov
    ax.add_patch(MplPolygon(rect_to_world_poly(r1x1, r1x2, r1z1, r1z2),
                            closed=True, facecolor="#5b9b73", alpha=0.36,
                            edgecolor="#ecfccb", lw=2.0, zorder=15,
                            label="Atap Limas Keramik Hijau-Putih"))

    # Octagonal drum & hip diagonals
    cx, cz = (mh["x1"] + mh["x2"]) / 2, (mh["z1"] + mh["z2"]) / 2
    dr = mh["drum_r"]
    oct_pts = [local_to_world_2d(cx + dr * math.cos(math.pi / 8 + i * math.pi / 4),
                                 cz + dr * math.sin(math.pi / 8 + i * math.pi / 4))
               for i in range(8)]
    ax.add_patch(MplPolygon(oct_pts, closed=True, facecolor="#f4f7f2", alpha=0.50,
                            edgecolor="#ffffff", lw=1.3, zorder=16))
    for lx1, lz1, lx2, lz2 in [
        (r1x1, r1z1, cx - dr * 0.72, cz - dr * 0.72),
        (r1x2, r1z1, cx + dr * 0.72, cz - dr * 0.72),
        (r1x2, r1z2, cx + dr * 0.72, cz + dr * 0.72),
        (r1x1, r1z2, cx - dr * 0.72, cz + dr * 0.72),
    ]:
        p1, p2 = local_to_world_2d(lx1, lz1), local_to_world_2d(lx2, lz2)
        ax.plot([p1[0], p2[0]], [p1[1], p2[1]], color="#f8fafc", lw=1.1, ls=":", zorder=16)

    # Emerald-white diamond onion dome footprint
    dc = local_to_world_2d(cx, cz)
    ax.add_patch(Circle(dc, mh["dome_r"], facecolor="#1f7f50", alpha=0.50,
                        edgecolor="#d1fae5", lw=2.0, zorder=18,
                        label=f"Kubah Bawang Diamond Ø{mh['dome_r']*2:.1f} m"))
    # Subtle white diamond motif hint on satellite overlay
    for off in [-0.95, 0.0, 0.95]:
        p_a = local_to_world_2d(cx - mh["dome_r"] * 0.55 + off * 0.45, cz - mh["dome_r"] * 0.55)
        p_b = local_to_world_2d(cx + mh["dome_r"] * 0.55 + off * 0.45, cz + mh["dome_r"] * 0.55)
        ax.plot([p_a[0], p_b[0]], [p_a[1], p_b[1]], color="#ffffff", lw=0.65, alpha=0.75, zorder=19)
    ax.plot(dc[0], dc[1], marker="+", color="#fef08a", ms=8, mew=1.6, zorder=20)

    # Wudhu/WC footprint
    ax.add_patch(MplPolygon(rect_to_world_poly(wu["x1"], wu["x2"], wu["z1"], wu["z2"]),
                            closed=True, facecolor="#38bdf8", alpha=0.28,
                            edgecolor="#7dd3fc", lw=1.3, zorder=14, label="Wudhu & WC (W1)"))

    # Slender toa mast MN1 (NW)
    mc_w = local_to_world_2d(mn["cx"], mn["cz"])
    ax.plot(mc_w[0], mc_w[1], marker="^", color="#fef08a", mec="#1e293b", ms=7.0, zorder=21, label="Tiang Toa Putih (MN1)")

    # Open gate marker (NO roof gapura!)
    gp_c = local_to_world_2d((gt["x1"] + gt["x2"]) / 2, gt["z"])
    ax.add_patch(MplPolygon(rect_to_world_poly(gt["x1"], gt["x2"], gt["z"] - 0.30, gt["z"] + 0.30),
                            closed=True, facecolor="#4ade80", alpha=0.80,
                            edgecolor="#14532d", lw=1.1, zorder=18))
    ax.text(gp_c[0], gp_c[1] + 0.85, "Gerbang Terbuka\n(Tanpa Atap)", ha="center", va="top",
            fontsize=5.4, fontweight="bold", color="#fef08a", zorder=22,
            bbox=dict(boxstyle="round,pad=0.14", facecolor="#14532d", edgecolor="white", lw=0.5, alpha=0.88))

    # Coconut palms & banana trees
    for tr in MASJID["trees"]:
        tc = local_to_world_2d(tr["x"], tr["z"])
        if tr["kind"] == "coconut":
            ax.add_patch(Circle(tc, 0.95, facecolor="none", edgecolor="#86efac", lw=1.1, ls="--", zorder=17))
            ax.plot(tc[0], tc[1], marker="o", color="#4ade80", ms=4.2, zorder=18)
        elif tr["kind"] == "banana":
            ax.plot(tc[0], tc[1], marker="s", color="#a3e635", mec="#14532d", ms=4.0, zorder=18)


def render_vs_satelit() -> Path:
    crop_ref, crop_ext, (x1, x2, z1, z2) = load_satellite_crops()
    sat = MASJID["satellite"]

    ncols = 3 if crop_ext is not None else 2
    fig, axes = plt.subplots(1, ncols, figsize=(6.2 * ncols, 7.1), dpi=200, facecolor="#f8f6f0")
    fig.subplots_adjust(left=0.04, right=0.98, top=0.84, bottom=0.155, wspace=0.13)

    fig.suptitle(
        "VERIFIKASI AKURASI — DENAH MASJID DARUSSALAM (REVISI STREET VIEW) vs CITRA SATELIT",
        fontsize=13.4, fontweight="bold", color="#1b2430", y=0.955,
    )
    fig.text(
        0.5, 0.912,
        f"Sumber: 01_satelit_google_maps.jpg ({PIXELS_PER_METER:.1f} px/m) + Street View Kretek  •  "
        f"Skala Roblox {SCALE_STATUS}: 1 m = {STUDS_PER_METER:.2f} studs  •  "
        f"Orientasi asli bangunan: +{sat['rotation_deg']:.1f}° searah jarum jam",
        ha="center", va="center", fontsize=8.1, color="#475569",
    )

    def setup_sat_ax(ax: plt.Axes, img: np.ndarray, title: str) -> None:
        ax.imshow(img, extent=[x1, x2, z2, z1], interpolation="nearest")
        ax.set_xticks(np.arange(44, 70, 2))
        ax.set_yticks(np.arange(36, 62, 2))
        ax.grid(color="cyan", alpha=0.33, lw=0.45)
        for t in np.arange(45, 70, 5):
            ax.axvline(t, color="yellow", alpha=0.60, lw=0.70)
        for t in np.arange(35, 62, 5):
            ax.axhline(t, color="yellow", alpha=0.60, lw=0.70)
        ax.set_title(title, fontsize=9.6, fontweight="bold", color="#1e293b", pad=7)
        ax.set_xlabel("X dunia (m dari Gerbang SDN Cimpon, +X=Timur)", fontsize=7.5, color="#334155")
        ax.set_ylabel("Z dunia (m, +Z=Selatan)", fontsize=7.5, color="#334155")
        ax.tick_params(labelsize=6.7, colors="#334155")
        ax.set_xlim(x1, x2)
        ax.set_ylim(z2, z1)

    setup_sat_ax(axes[0], crop_ref, "1. Citra Satelit Asli (7.0 px/m)\n(Zoom Area Masjid Darussalam)")
    axes[0].annotate("Kubah diamond\nhijau-putih (Ø4.5 m)", xy=(55.55, 43.35), xytext=(44.4, 37.5),
                     color="#fef08a", fontsize=5.9, fontweight="bold",
                     bbox=dict(boxstyle="round,pad=0.14", facecolor="#14532d", edgecolor="white", lw=0.5, alpha=0.88),
                     arrowprops=dict(arrowstyle="->", color="#fef08a", lw=1.0))
    axes[0].annotate("Pendopo cokelat\n(Barat-Selatan)", xy=(49.8, 52.0), xytext=(43.8, 56.5),
                     color="#ffedd5", fontsize=5.8, fontweight="bold",
                     bbox=dict(boxstyle="round,pad=0.14", facecolor="#7c2d12", edgecolor="white", lw=0.5, alpha=0.88),
                     arrowprops=dict(arrowstyle="->", color="#fdba74", lw=1.0))
    axes[0].annotate("Serambi putih\nklasik selatan", xy=(55.0, 52.5), xytext=(59.0, 58.9),
                     color="#ffffff", fontsize=5.8, fontweight="bold",
                     bbox=dict(boxstyle="round,pad=0.14", facecolor="#0369a1", edgecolor="white", lw=0.5, alpha=0.88),
                     arrowprops=dict(arrowstyle="->", color="#7dd3fc", lw=1.0))

    setup_sat_ax(axes[1], crop_ref, "2. Overlay Denah Revisi (+7.5°)\n(Tepat di Atas 01_satelit_google_maps.jpg)")
    draw_world_overlay(axes[1])

    if crop_ext is not None:
        setup_sat_ax(axes[2], crop_ext, "3. Overlay Citra Diperluas (4.37 px/m)\n(Kubah & Atap Hijau-Putih Terlihat Utuh)")
        draw_world_overlay(axes[2])

    handles, labels = axes[1].get_legend_handles_labels()
    fig.legend(handles, labels, loc="lower center", ncol=4, frameon=True,
               facecolor="#ffffff", edgecolor="#cbd5e1", fontsize=7.0,
               bbox_to_anchor=(0.5, 0.012))

    out_path = OUT_DIR / "masjid_darussalam_vs_satelit.png"
    fig.savefig(out_path, dpi=200)
    plt.close(fig)
    return out_path


# ==============================================================================
# 2. TOP-DOWN ARCHITECTURAL PLAN (masjid_darussalam_denah.png)
# ==============================================================================
def render_denah() -> Path:
    pl = MASJID["plot"]
    mh = MASJID["main_hall"]
    mr = MASJID["mihrab"]
    sr1 = MASJID["serambi_east"]
    sr2 = MASJID["serambi_south"]
    pd = MASJID["pendopo"]
    sb = MASJID["west_apron"]
    wu = MASJID["wudhu"]
    pk = MASJID["parking"]
    mn = MASJID["minaret"]
    gt = MASJID["gate"]
    sn = MASJID["sign"]
    gm = MASJID["gang"]
    fc = MASJID["fence"]

    lot_w, lot_d = pl["w"], pl["d"]
    fz = pl["fence_z"]

    def zy(z: float) -> float:
        return lot_d - z

    fig = plt.figure(figsize=(16.4, 11.6), dpi=200, facecolor="#f8f6f0")
    gs = GridSpec(1, 2, width_ratios=[1.48, 1.02], wspace=0.05, left=0.032, right=0.976, top=0.895, bottom=0.048)

    ax = fig.add_subplot(gs[0, 0])
    ax_info = fig.add_subplot(gs[0, 1])
    ax.set_facecolor("#eef2eb")
    ax_info.set_facecolor("#ffffff")

    fig.suptitle(
        "DENAH ARSITEKTURAL — MASJID DARUSSALAM (REVISI SESUAI FOTO STREET VIEW)",
        fontsize=14.6, fontweight="bold", color="#1b2430", y=0.962,
    )
    fig.text(
        0.5, 0.928,
        f"{MASJID['subtitle']}  •  Skala Terkunci {SCALE_STATUS}: 1 m = {STUDS_PER_METER:.2f} studs  •  "
        f"Lantai Keramik Putih-Krem Glossy  •  Kusen Jati  •  Kiblat: Barat (-X)",
        ha="center", va="center", fontsize=8.5, color="#475569",
    )

    for gx in range(-2, 22):
        ax.axvline(gx, color="#cbd5e1", lw=0.35, ls=":", zorder=0)
    for gz in range(-2, 25):
        ax.axhline(zy(gz), color="#cbd5e1", lw=0.35, ls=":", zorder=0)

    # Outer surround
    ax.add_patch(Rectangle((-2.0, zy(24.0)), 24.0, 26.0, facecolor="#dce4d4", edgecolor="none", zorder=0.5))

    # Gravel/concrete forecourt & yard H1
    ax.add_patch(Rectangle((0, zy(lot_d)), lot_w, lot_d, facecolor=PAL["gravel_yard"], edgecolor="#475569", lw=1.4, zorder=1))
    for gx in np.arange(0.0, lot_w, 2.0):
        ax.plot([gx, gx], [zy(lot_d), zy(0)], color="#a2a6a0", lw=0.35, alpha=0.55, zorder=1.4)
    for gz in np.arange(0.0, lot_d, 2.0):
        ax.plot([0, lot_w], [zy(gz), zy(gz)], color="#a2a6a0", lw=0.35, alpha=0.55, zorder=1.4)

    # Gang Masjid / road access
    ax.add_patch(Rectangle((gm["x1"], zy(gm["z2"])), gm["x2"] - gm["x1"], gm["z2"] - gm["z1"],
                           facecolor=PAL["gang_asphalt"], edgecolor="#334155", lw=1.0, zorder=2))
    ax.annotate("AKSES JALAN / GANG MASJID\n(Halaman Kerikil Terbuka)", xy=((gm["x1"] + gm["x2"]) / 2, zy(gm["z2"] - 0.15)),
                xytext=((gm["x1"] + gm["x2"]) / 2, zy(gm["z1"] + 0.72)),
                ha="center", va="center", fontsize=5.3, fontweight="bold", color="#f8fafc",
                arrowprops=dict(arrowstyle="->", color="#fef08a", lw=1.2), zorder=4)

    # Garden beds (West & South-West banana zone)
    ax.add_patch(Rectangle((0.15, zy(20.8)), 10.6, 3.3, facecolor="#bdd1a6", edgecolor="#6b8f4e", lw=0.6, alpha=0.75, zorder=2))
    ax.add_patch(Rectangle((0.15, zy(17.2)), 1.45, 17.0, facecolor="#bdd1a6", edgecolor="#6b8f4e", lw=0.6, alpha=0.65, zorder=2))
    ax.add_patch(Rectangle((16.0, zy(20.8)), 3.4, 3.3, facecolor="#bdd1a6", edgecolor="#6b8f4e", lw=0.6, alpha=0.65, zorder=2))

    # West concrete walkway SB1
    ax.add_patch(Rectangle((sb["x1"], zy(sb["z2"])), sb["x2"] - sb["x1"], sb["z2"] - sb["z1"],
                           facecolor="#e8e9e4", edgecolor="#64748b", lw=0.8, zorder=4))
    ax.text((sb["x1"] + sb["x2"]) / 2, zy(10.0), "Selasar Barat", ha="center", va="center",
            rotation=90, fontsize=4.8, color="#475569", fontweight="bold", zorder=6)
    draw_badge(ax, 1.55, zy(3.0), sb["code"], fontsize=4.6, bg="#475569")

    # Serambi Timur SR1 & Selatan SR2 — glossy white-cream ceramic tiles
    ax.add_patch(Rectangle((sr1["x1"], zy(sr1["z2"])), sr1["x2"] - sr1["x1"], sr1["z2"] - sr1["z1"],
                           facecolor=PAL["serambi_floor"], edgecolor=PAL["wall_outline"], lw=1.4, zorder=5))
    ax.add_patch(Rectangle((sr2["x1"], zy(sr2["z2"])), sr2["x2"] - sr2["x1"], sr2["z2"] - sr2["z1"],
                           facecolor=PAL["serambi_floor"], edgecolor=PAL["wall_outline"], lw=1.4, zorder=5))
    # Large glossy ceramic tile grid (0.60–0.75 m)
    for tx in np.arange(sr2["x1"], sr2["x2"], 0.65):
        ax.plot([tx, tx], [zy(sr2["z2"]), zy(sr2["z1"])], color=PAL["serambi_grout"], lw=0.45, zorder=5.2)
    for tz in np.arange(sr2["z1"], sr2["z2"], 0.65):
        ax.plot([sr2["x1"], sr2["x2"]], [zy(tz), zy(tz)], color=PAL["serambi_grout"], lw=0.45, zorder=5.2)
    for tz in np.arange(sr1["z1"], sr1["z2"], 0.65):
        ax.plot([sr1["x1"], sr1["x2"]], [zy(tz), zy(tz)], color=PAL["serambi_grout"], lw=0.45, zorder=5.2)
    for tx in np.arange(sr1["x1"], sr1["x2"], 0.65):
        ax.plot([tx, tx], [zy(sr1["z2"]), zy(sr1["z1"])], color=PAL["serambi_grout"], lw=0.45, zorder=5.2)

    # Classical white square pillars
    for pz in sr1["pillars_z"]:
        ax.add_patch(Rectangle((sr1["x2"] - 0.34, zy(pz) - 0.17), 0.34, 0.34,
                               facecolor="#ffffff", edgecolor="#475569", lw=1.0, zorder=10))
    for px in sr2["pillars_x"]:
        ax.add_patch(Rectangle((px - 0.17, zy(sr2["z2"]) + 0.02), 0.34, 0.34,
                               facecolor="#ffffff", edgecolor="#475569", lw=1.0, zorder=10))

    # Serambi steps
    st1_z1, st1_z2 = sr1["steps_z"]
    for i in range(3):
        ax.add_patch(Rectangle((sr1["x2"] + i * 0.28, zy(st1_z2)), 0.28, st1_z2 - st1_z1,
                               facecolor=PAL["step_concrete"], edgecolor="#475569", lw=0.6, zorder=4))
    st2_x1, st2_x2 = sr2["steps_x"]
    for i in range(3):
        ax.add_patch(Rectangle((st2_x1, zy(sr2["z2"] + (i + 1) * 0.28)), st2_x2 - st2_x1, 0.28,
                               facecolor=PAL["step_concrete"], edgecolor="#475569", lw=0.6, zorder=4))

    # Shoe racks RS1 & RS2
    for rack in [sr1["shoe_rack"], sr2["shoe_rack"]]:
        ax.add_patch(Rectangle((rack["x1"], zy(rack["z2"])), rack["x2"] - rack["x1"], rack["z2"] - rack["z1"],
                               facecolor=PAL["pendopo_wood_lt"], edgecolor=PAL["teak_dark"], lw=0.8, zorder=9))
        rot = 90 if (rack["z2"] - rack["z1"]) > (rack["x2"] - rack["x1"]) else 0
        ax.text((rack["x1"] + rack["x2"]) / 2, zy((rack["z1"] + rack["z2"]) / 2), "Rak Sandal",
                ha="center", va="center", rotation=rot, fontsize=4.0, color="#fffbeb", fontweight="bold", zorder=10)
    draw_badge(ax, sr1["shoe_rack"]["x1"] - 0.36, zy(3.55), "RS1", fontsize=4.1, bg="#78350f")
    draw_badge(ax, sr2["shoe_rack"]["x1"] - 0.42, zy(15.0), "RS2", fontsize=4.1, bg="#78350f")

    ax.text((sr1["x1"] + sr1["x2"]) / 2 - 0.08, zy(6.8), "SERAMBI TIMUR\nKeramik Putih-Krem Glossy",
            ha="center", va="center", rotation=90, fontsize=5.1, fontweight="bold", color="#334155", zorder=16,
            bbox=dict(boxstyle="round,pad=0.12", facecolor=PAL["serambi_floor"], edgecolor="none", alpha=0.92))
    ax.text(10.5, zy(13.55), "SERAMBI SELATAN KLASIK\n(Beton Putih Cornice • 9.0×3.6 m)",
            ha="center", va="center", fontsize=5.8, fontweight="bold", color="#334155", zorder=16,
            bbox=dict(boxstyle="round,pad=0.12", facecolor=PAL["serambi_floor"], edgecolor="none", alpha=0.90))
    draw_badge(ax, 13.7, zy(10.65), sr1["code"], fontsize=5.3, bg="#2d6a4f")
    draw_badge(ax, 6.85, zy(12.45), sr2["code"], fontsize=5.3, bg="#2d6a4f")

    # PD1: SW Pendopo Pelana Kayu — Atap Genteng Tanah Liat Cokelat!
    ax.add_patch(Rectangle((pd["x1"], zy(pd["z2"])), pd["x2"] - pd["x1"], pd["z2"] - pd["z1"],
                           facecolor="#e8dfd6", edgecolor=PAL["pendopo_edge"], lw=1.6, zorder=6))
    # Translucent clay-tile roof overhang projection + ridge line
    ax.add_patch(Rectangle((pd["x1"] - pd["overhang_x"], zy(pd["z2"] + pd["overhang_z"])),
                           (pd["x2"] - pd["x1"]) + pd["overhang_x"] + 0.15,
                           (pd["z2"] - pd["z1"]) + pd["overhang_z"],
                           facecolor=PAL["pendopo_tile_1"], alpha=0.22,
                           edgecolor=PAL["pendopo_tile_1"], lw=1.4, ls="-.", zorder=7))
    pcx = (pd["x1"] + pd["x2"]) / 2
    ax.plot([pcx, pcx], [zy(pd["z1"]), zy(pd["z2"] + pd["overhang_z"])],
            color=PAL["pendopo_tile_1"], lw=2.0, ls="--", zorder=8)
    # Subtle clay-tile hatch lines
    for hy in np.arange(pd["z1"] + 0.5, pd["z2"] + pd["overhang_z"], 0.65):
        ax.plot([pd["x1"] - pd["overhang_x"], pd["x2"] + 0.15], [zy(hy), zy(hy)],
                color=PAL["pendopo_tile_1"], lw=0.45, alpha=0.45, zorder=7.2)
    # Low green-gray side wall on West of pendopo
    ax.add_patch(Rectangle((pd["x1"], zy(pd["z2"] - 0.15)), 0.22, pd["z2"] - pd["z1"] - 0.15,
                           facecolor=PAL["pendopo_wall_gray"], edgecolor="#334155", lw=0.8, zorder=9))
    ax.add_patch(Rectangle((pd["x1"], zy(pd["back_jade_z"][1])), 0.24, pd["back_jade_z"][1] - pd["back_jade_z"][0],
                           facecolor=PAL["pendopo_wall_jade"], edgecolor="#14532d", lw=0.8, zorder=9.2))
    # Timber posts
    for pz in pd["posts_z"]:
        ax.add_patch(Rectangle((pd["x1"] + 0.04, zy(pz) - 0.11), 0.22, 0.22,
                               facecolor=PAL["pendopo_wood"], edgecolor=PAL["teak_dark"], lw=0.7, zorder=10))
        ax.add_patch(Rectangle((pd["x2"] - 0.26, zy(pz) - 0.11), 0.22, 0.22,
                               facecolor=PAL["pendopo_wood"], edgecolor=PAL["teak_dark"], lw=0.7, zorder=10))
    ax.text(pcx, zy(14.35), "PENDOPO PELANA\nGenteng Tanah Liat\nCokelat (4.1×5.1 m)\n+ Kuda-kuda Ekspos",
            ha="center", va="center", fontsize=5.0, fontweight="bold", color="#5c2b16", zorder=16,
            bbox=dict(boxstyle="round,pad=0.14", facecolor="#fff7ed", edgecolor="#9a5b3c", lw=0.7, alpha=0.92))
    draw_badge(ax, 5.25, zy(16.25), pd["code"], fontsize=5.4, bg="#9a3412")

    # Main prayer hall M1
    ax.add_patch(Rectangle((mh["x1"], zy(mh["z2"])), mh["x2"] - mh["x1"], mh["z2"] - mh["z1"],
                           facecolor=PAL["hall_floor"], edgecolor=PAL["wall_outline"], lw=2.2, zorder=6))
    shaf_n = mh["shaf_count"]
    pad_e, pad_w, pad_ns = 0.55, 0.70, 0.55
    usable_w = (mh["x2"] - mh["x1"]) - pad_e - pad_w
    pitch = usable_w / shaf_n
    for i in range(shaf_n):
        sx = mh["x1"] + pad_w + i * pitch
        ax.add_patch(Rectangle((sx + 0.08, zy(mh["z2"] - pad_ns)), pitch - 0.16,
                               (mh["z2"] - mh["z1"]) - 2 * pad_ns,
                               facecolor=PAL["carpet_green"], edgecolor="#14532d", lw=0.45, alpha=0.88, zorder=7))
        ax.plot([sx + 0.14, sx + 0.14], [zy(mh["z2"] - pad_ns - 0.08), zy(mh["z1"] + pad_ns + 0.08)],
                color=PAL["carpet_gold"], lw=0.95, zorder=7.5)

    # 4 Soko guru
    mcx, mcz = (mh["x1"] + mh["x2"]) / 2, (mh["z1"] + mh["z2"]) / 2
    so, ss = mh["soko_guru_offset"], mh["soko_guru_size"]
    for sx in [mcx - so, mcx + so]:
        for sz in [mcz - so, mcz + so]:
            ax.add_patch(Rectangle((sx - ss / 2, zy(sz) - ss / 2), ss, ss,
                                   facecolor="#ffffff", edgecolor=PAL["trim_green"], lw=1.3, zorder=12))
            ax.add_patch(Rectangle((sx - ss / 4, zy(sz) - ss / 4), ss / 2, ss / 2,
                                   facecolor=PAL["trim_green"], edgecolor="none", zorder=13))

    # Octagonal drum & diamond onion dome projection
    dr = mh["drum_r"]
    oct_pts = [(mcx + dr * math.cos(math.pi / 8 + i * math.pi / 4),
                zy(mcz) + dr * math.sin(math.pi / 8 + i * math.pi / 4)) for i in range(8)]
    ax.add_patch(MplPolygon(oct_pts, closed=True, facecolor="#f4f7f2", edgecolor="#475569",
                            alpha=0.28, lw=1.2, ls="-", zorder=13.5))
    ax.add_patch(Circle((mcx, zy(mcz)), mh["dome_r"], facecolor="none", edgecolor=PAL["dome_emerald"],
                        lw=1.45, ls="--", zorder=14))
    ax.text(mcx, zy(mcz) + 0.05, "Kubah Bawang\nDiamond H-P\nØ4.56 m", ha="center", va="center",
            fontsize=5.2, fontweight="bold", color="#065f46", zorder=15,
            bbox=dict(boxstyle="round,pad=0.14", facecolor="#ffffff", edgecolor=PAL["dome_emerald"], lw=0.7, alpha=0.90))

    # Dashed roof overhang (glazed green-white ceramic limas)
    ov = mh["roof_overhang"]
    ax.add_patch(Rectangle((mh["x1"] - ov, zy(mh["z2"] + ov)),
                           (mh["x2"] - mh["x1"]) + 2 * ov, (mh["z2"] - mh["z1"]) + 2 * ov,
                           facecolor="none", edgecolor=PAL["roof_glazed_g1"], lw=1.3, ls="-.", zorder=11))

    # Mihrab MH1 + Mimbar
    ax.add_patch(Rectangle((mr["x1"], zy(mr["z2"])), mr["x2"] - mr["x1"], mr["z2"] - mr["z1"],
                           facecolor="#e6f2ea", edgecolor=PAL["wall_outline"], lw=2.0, zorder=8))
    ax.plot([mh["x1"], mh["x1"]], [zy(mr["z2"] - 0.15), zy(mr["z1"] + 0.15)], color="#e6f2ea", lw=3.8, zorder=9)
    ax.add_patch(Rectangle((mr["x1"] + 0.15, zy(mr["z2"] - 0.35)), (mr["x2"] - mr["x1"]) - 0.2,
                           (mr["z2"] - mr["z1"]) - 0.70, facecolor=PAL["carpet_green"], edgecolor=PAL["carpet_gold"], lw=0.9, zorder=9))
    mb = mr["mimbar"]
    ax.add_patch(Rectangle((mb["x1"], zy(mb["z2"])), mb["x2"] - mb["x1"], mb["z2"] - mb["z1"],
                           facecolor=PAL["pendopo_wood_lt"], edgecolor=PAL["teak_dark"], lw=0.9, zorder=11))
    ax.text((mb["x1"] + mb["x2"]) / 2, zy((mb["z1"] + mb["z2"]) / 2), "Mimbar",
            ha="center", va="center", rotation=90, fontsize=4.2, fontweight="bold", color="#fefce8", zorder=12)
    draw_badge(ax, 1.5, zy(7.95), mr["code"], fontsize=4.8, bg="#0f766e")

    # Teak-framed doors & rectangular windows (brown, NOT blue!)
    ed1, ed2 = mh["east_door_z"]
    ax.plot([mh["x2"], mh["x2"]], [zy(ed1), zy(ed2)], color=PAL["hall_floor"], lw=4.2, zorder=10)
    ax.plot([mh["x2"], mh["x2"] - 0.80], [zy(ed1), zy(ed1 + 0.42)], color=PAL["teak_door"], lw=1.8, zorder=12)
    ax.plot([mh["x2"], mh["x2"] - 0.80], [zy(ed2), zy(ed2 - 0.42)], color=PAL["teak_door"], lw=1.8, zorder=12)
    sd1, sd2 = mh["south_door_x"]
    ax.plot([sd1, sd2], [zy(mh["z2"]), zy(mh["z2"])], color=PAL["hall_floor"], lw=4.2, zorder=10)
    ax.plot([sd1, sd1 + 0.40], [zy(mh["z2"]), zy(mh["z2"] - 0.78)], color=PAL["teak_door"], lw=1.8, zorder=12)
    ax.plot([sd2, sd2 - 0.40], [zy(mh["z2"]), zy(mh["z2"] - 0.78)], color=PAL["teak_door"], lw=1.8, zorder=12)

    for wx1, wx2 in mh["north_windows_x"]:
        ax.plot([wx1, wx2], [zy(mh["z1"]), zy(mh["z1"])], color=PAL["teak_frame"], lw=4.0, zorder=12)
        ax.plot([wx1 + 0.08, wx2 - 0.08], [zy(mh["z1"]), zy(mh["z1"])], color=PAL["window_glint"], lw=1.4, zorder=12.5)
    for wx1, wx2 in mh["south_windows_x"]:
        ax.plot([wx1, wx2], [zy(mh["z2"]), zy(mh["z2"])], color=PAL["teak_frame"], lw=4.0, zorder=12)
        ax.plot([wx1 + 0.08, wx2 - 0.08], [zy(mh["z2"]), zy(mh["z2"])], color=PAL["window_glint"], lw=1.4, zorder=12.5)
    for wz1, wz2 in mh["east_windows_z"]:
        ax.plot([mh["x2"], mh["x2"]], [zy(wz1), zy(wz2)], color=PAL["teak_frame"], lw=4.0, zorder=12)
        ax.plot([mh["x2"], mh["x2"]], [zy(wz1 + 0.08), zy(wz2 - 0.08)], color=PAL["window_glint"], lw=1.4, zorder=12.5)
    for wz1, wz2 in mh["west_windows_z"]:
        ax.plot([mh["x1"], mh["x1"]], [zy(wz1), zy(wz2)], color=PAL["teak_frame"], lw=4.0, zorder=12)
        ax.plot([mh["x1"], mh["x1"]], [zy(wz1 + 0.08), zy(wz2 - 0.08)], color=PAL["window_glint"], lw=1.4, zorder=12.5)

    ax.text(mcx, zy(2.55), "RUANG SHALAT UTAMA (10.4×10.0 m • 8 Shaf • Kusen Jati)",
            ha="center", va="center", fontsize=5.8, fontweight="bold", color="#fefce8", zorder=15,
            bbox=dict(boxstyle="round,pad=0.14", facecolor="#14532d", edgecolor="none", alpha=0.88))
    draw_badge(ax, 11.45, zy(10.85), mh["code"], fontsize=6.4, bg="#14532d")

    # Qibla Arrow
    ax.annotate("", xy=(0.35, zy(6.8)), xytext=(2.80, zy(6.8)),
                arrowprops=dict(arrowstyle="-|>", color="#b91c1c", lw=2.2, mutation_scale=13), zorder=25)
    ax.text(-0.60, zy(6.8), "KIBLAT\n(Barat)", ha="center", va="center",
            fontsize=6.2, fontweight="bold", color="#b91c1c", zorder=26,
            bbox=dict(boxstyle="round,pad=0.16", facecolor="#fef2f2", edgecolor="#b91c1c", lw=0.8))

    # W1: Wudhu & 2 WC
    ax.add_patch(Rectangle((wu["x1"], zy(wu["z2"])), wu["x2"] - wu["x1"], wu["z2"] - wu["z1"],
                           facecolor=PAL["wudhu_tile"], edgecolor=PAL["wall_outline"], lw=1.6, zorder=6))
    ax.plot([wu["x1"], wu["x2"]], [zy(wu["wc_split_z"]), zy(wu["wc_split_z"])], color=PAL["wall_outline"], lw=1.4, zorder=8)
    ax.plot([wu["wc_mid_x"], wu["wc_mid_x"]], [zy(wu["wc_split_z"]), zy(wu["z1"])], color=PAL["wall_outline"], lw=1.3, zorder=8)
    ax.text((wu["x1"] + wu["wc_mid_x"]) / 2, zy(2.1), "WC\n1", ha="center", va="center", fontsize=5.0, fontweight="bold", color="#1e293b", zorder=9)
    ax.text((wu["wc_mid_x"] + wu["x2"]) / 2, zy(2.1), "WC\n2", ha="center", va="center", fontsize=5.0, fontweight="bold", color="#1e293b", zorder=9)
    for i in range(wu["faucet_count"]):
        fz_f = wu["wc_split_z"] + 0.42 + i * 0.59
        ax.add_patch(Circle((wu["x2"] - 0.35, zy(fz_f)), 0.14, facecolor=PAL["water"], edgecolor="#0c4a6e", lw=0.7, zorder=9))
    ax.text(wu["x1"] + 1.05, zy(5.0), "WUDHU\n5 Kran", ha="center", va="center", fontsize=4.9, fontweight="bold", color="#0c4a6e", zorder=9)
    draw_badge(ax, wu["x1"] + 0.50, zy(wu["z2"] - 0.42), wu["code"], fontsize=5.5, bg="#0369a1")

    # P1: Scooter parking
    ax.add_patch(Rectangle((pk["x1"], zy(pk["z2"])), pk["x2"] - pk["x1"], pk["z2"] - pk["z1"],
                           facecolor="#cbd5e1", edgecolor="#334155", lw=1.0, ls="--", zorder=4))
    for sc in pk["scooters"]:
        ax.add_patch(FancyBboxPatch((sc["x"] - 0.68, zy(sc["z"]) - 0.25), 1.36, 0.50,
                                    boxstyle="round,pad=0.05", facecolor=sc["color"],
                                    edgecolor="#1e293b", lw=0.7, zorder=8))
    ax.text((pk["x1"] + pk["x2"]) / 2, zy(pk["z1"] - 0.30), "Parkir Motor", ha="center", va="bottom",
            fontsize=5.2, fontweight="bold", color="#334155", zorder=9)
    draw_badge(ax, pk["x1"] + 0.42, zy(pk["z1"] + 0.35), pk["code"], fontsize=5.1, bg="#475569")

    # MN1: Slender white toa speaker pole (NW)
    ax.add_patch(Rectangle((mn["cx"] - mn["base_w"] / 2, zy(mn["cz"]) - mn["base_w"] / 2),
                           mn["base_w"], mn["base_w"], facecolor="#ffffff", edgecolor="#334155", lw=1.2, zorder=12))
    ax.add_patch(Circle((mn["cx"], zy(mn["cz"])), 0.14, facecolor=PAL["silver"], edgecolor="#334155", lw=0.8, zorder=13))
    draw_badge(ax, mn["cx"] + 1.05, zy(mn["cz"]), f"{mn['code']}: Toa", fontsize=4.6, bg="#475569")

    # SN1: Papan Nama sederhana
    ax.add_patch(Rectangle((sn["x1"], zy(sn["z"] + 0.18)), sn["x2"] - sn["x1"], 0.36,
                           facecolor=PAL["trim_green"], edgecolor=PAL["gold"], lw=1.0, zorder=12))
    ax.text((sn["x1"] + sn["x2"]) / 2, zy(sn["z"]), "PAPAN NAMA", ha="center", va="center",
            fontsize=3.8, fontweight="bold", color="#fef9c3", zorder=13)

    # Perimeter Fence PG1: white X-cross iron railing + hip-capped white concrete pillars!
    def draw_fence_seg(xa: float, za: float, xb: float, zb: float) -> None:
        ax.plot([xa, xb], [zy(za), zy(zb)], color="#475569", lw=3.0, zorder=14)
        ax.plot([xa, xb], [zy(za), zy(zb)], color="#f8fafc", lw=1.6, ls="--", zorder=15)

    draw_fence_seg(0, 0, lot_w, 0)
    draw_fence_seg(0, 0, 0, fz)
    draw_fence_seg(lot_w, 0, lot_w, fz)
    draw_fence_seg(0, fz, pd["x1"], fz)
    draw_fence_seg(pd["x2"], fz, gt["x1"], fz)
    draw_fence_seg(gt["x2"], fz, lot_w, fz)
    for px in fc["south_pillars_x"]:
        ax.add_patch(Rectangle((px - 0.19, zy(fz) - 0.19), 0.38, 0.38,
                               facecolor="#ffffff", edgecolor="#334155", lw=0.9, zorder=16))
    for pz in fc["east_pillars_z"]:
        ax.add_patch(Rectangle((lot_w - 0.19, zy(pz) - 0.19), 0.38, 0.38,
                               facecolor="#ffffff", edgecolor="#334155", lw=0.9, zorder=16))
    for pz in fc["west_pillars_z"]:
        ax.add_patch(Rectangle((-0.19, zy(pz) - 0.19), 0.38, 0.38,
                               facecolor="#ffffff", edgecolor="#334155", lw=0.9, zorder=16))
    draw_badge(ax, 18.4, zy(16.55), fc["code"], fontsize=4.6, bg="#475569")

    # Open Gate GB1 (NO gapura roof!)
    ax.plot([gt["x1"], gt["x2"]], [zy(fz), zy(fz)], color="#15803d", lw=1.4, ls=":", zorder=16)
    ax.text((gt["x1"] + gt["x2"]) / 2, zy(fz + 0.58), "GERBANG TERBUKA\n(Tanpa Atap Gapura)",
            ha="center", va="top", fontsize=4.7, fontweight="bold", color="#14532d", zorder=17,
            bbox=dict(boxstyle="round,pad=0.10", facecolor="#f0fdf4", edgecolor="#16a34a", lw=0.6))
    draw_badge(ax, (gt["x1"] + gt["x2"]) / 2, zy(fz - 0.48), gt["code"], fontsize=4.8, bg="#15803d")

    # Trees & shrubs (Banana, Coconut, Shade)
    for sx, sz, sr in MASJID["shrubs"]:
        ax.add_patch(Circle((sx, zy(sz)), sr, facecolor=PAL["shrub"], edgecolor="#1f4219", lw=0.5, alpha=0.80, zorder=10))
    for tr in MASJID["trees"]:
        tx, ty = tr["x"], zy(tr["z"])
        if tr["kind"] == "coconut":
            for ang in range(0, 360, 45):
                rad = math.radians(ang)
                ax.add_patch(mpatches.Ellipse((tx + math.cos(rad) * 0.80, ty + math.sin(rad) * 0.80),
                                              1.55, 0.36, angle=ang, facecolor=PAL["coconut_frond"],
                                              alpha=0.82, edgecolor="#1e4016", lw=0.5, zorder=14))
            ax.add_patch(Circle((tx, ty), 0.18, facecolor=PAL["coconut_trunk"], edgecolor="#2b2118", lw=0.7, zorder=15))
            draw_badge(ax, tx, ty + 0.05, tr["code"], fontsize=4.4, bg="#166534", zorder=32)
        elif tr["kind"] == "banana":
            for ang in range(0, 360, 60):
                rad = math.radians(ang)
                ax.add_patch(mpatches.Ellipse((tx + math.cos(rad) * 0.56, ty + math.sin(rad) * 0.56),
                                              1.05, 0.42, angle=ang, facecolor=PAL["banana_leaf"],
                                              alpha=0.86, edgecolor=PAL["banana_leaf_dk"], lw=0.55, zorder=14))
            ax.add_patch(Circle((tx, ty), 0.14, facecolor="#628c3a", zorder=15))
            draw_badge(ax, tx, ty + 0.05, tr["code"], fontsize=4.2, bg="#3f6212", zorder=32)
        else:
            ax.add_patch(Circle((tx, ty), tr["r"], facecolor=PAL["shade_foliage"], alpha=0.80,
                                edgecolor="#1f4219", lw=0.75, zorder=14))
            ax.add_patch(Circle((tx, ty), 0.15, facecolor=PAL["coconut_trunk"], zorder=15))
            draw_badge(ax, tx, ty + 0.05, tr["code"], fontsize=4.4, bg="#166534", zorder=32)

    # Dimension lines
    draw_dim_line_h(ax, 0.0, lot_w, zy(-1.62), f"Lebar Halaman: {lot_w:.1f} m ({m2s(lot_w):.1f} studs)")
    draw_dim_line_h(ax, mr["x1"], sr1["x2"], zy(-0.62),
                    f"Bangunan+Mihrab+Serambi: {sr1['x2']-mr['x1']:.1f} m ({m2s(sr1['x2']-mr['x1']):.1f} st)",
                    color="#14532d", fontsize=5.6, offset_y=0.18)
    draw_dim_line_v(ax, -1.42, zy(lot_d), zy(0.0), f"Panjang Plot: {lot_d:.1f} m ({m2s(lot_d):.1f} studs)")
    draw_dim_line_v(ax, lot_w + 0.72, zy(11.8), zy(1.8), "R.Shalat 10.0 m", color="#14532d", fontsize=5.4, offset_x=0.34, rotation=270)
    draw_dim_line_v(ax, lot_w + 0.72, zy(17.2), zy(11.8), "Serambi/Pendopo 5.4 m", color="#9a3412", fontsize=5.2, offset_x=0.34, rotation=270)

    draw_compass(ax, 20.85, zy(1.45), r=0.76)
    draw_scale_bar(ax, 0.2, zy(22.6), length_m=5.0)

    ax.set_xlim(-2.5, 22.35)
    ax.set_ylim(zy(23.7), zy(-2.55))
    ax.set_aspect("equal")
    ax.axis("off")

    # Right info panel
    ax_info.set_xlim(0, 10)
    ax_info.set_ylim(0, 14)
    ax_info.axis("off")
    ax_info.add_patch(FancyBboxPatch((0.1, 0.1), 9.8, 13.8, boxstyle="round,pad=0.12",
                                     facecolor="#ffffff", edgecolor="#cbd5e1", lw=1.2))
    ax_info.add_patch(FancyBboxPatch((0.4, 12.15), 9.2, 1.30, boxstyle="round,pad=0.08",
                                     facecolor=PAL["trim_green"], edgecolor=PAL["gold"], lw=1.5))
    ax_info.text(5.0, 13.00, "MASJID DARUSSALAM", ha="center", va="center",
                 fontsize=13.0, fontweight="bold", color="#fefce8")
    ax_info.text(5.0, 12.46, "Revisi Identik Street View • Kubah Diamond Hijau-Putih • Pendopo Genteng Cokelat",
                 ha="center", va="center", fontsize=6.0, color="#d1fae5")

    ax_info.text(0.42, 11.68, "TABEL KODE KOMPONEN & DIMENSI (meter & studs @ 4.25)", fontsize=7.8,
                 fontweight="bold", color="#1e293b", va="center")

    rows = [
        ("M1", "Ruang Shalat Utama (8 shaf)", "10.4×10.0×3.65 m", "44.2×42.5×15.5 st", "+0.60 m"),
        ("AT1", "Atap Limas Keramik Hijau-Putih", "12.2×11.8 m", "51.9×50.2 st", "+4.10–6.42"),
        ("DR1", "Leher Kubah Oktagonal Putih", "Ø4.3×1.30 m", "Ø18.3×5.5 st", "+6.28–7.58"),
        ("KB1", "Kubah Bawang Diamond H-P + Finial", "Ø4.56×2.72 m", "Ø19.4×11.6 st", "puncak 11.5"),
        ("MH1", "Mihrab & Mimbar Kayu", "1.4×3.6×3.05 m", "6.0×15.3×13.0 st", "+0.60 m"),
        ("SR1", "Serambi Timur (Keramik Glossy)", "2.4×10.0 m", "10.2×42.5 st", "+0.45 m"),
        ("SR2", "Serambi Selatan Klasik (Cornice)", "9.0×3.6 m", "38.3×15.3 st", "+0.45 m"),
        ("PD1", "Pendopo Pelana Genteng Cokelat", "4.1×5.1×4.18 m", "17.4×21.7×17.8 st", "+0.25 m"),
        ("SB1", "Selasar / Apron Barat", "1.2×15.0 m", "5.1×63.8 st", "+0.20 m"),
        ("W1", "Tempat Wudhu (5 kran) + 2 WC", "3.2×5.8×2.45 m", "13.6×24.7×10.4 st", "+0.15 m"),
        ("P1", "Parkir Motor (muat 4 unit)", "3.1×4.6 m", "13.2×19.6 st", "0.00 m"),
        ("MN1", "Tiang Toa Ramping Putih (NW)", "0.48×0.48×9.35 m", "2.0×2.0×39.7 st", "0.00 m"),
        ("GB1", "Gerbang Terbuka (Tanpa Gapura)", "lebar 3.6×1.8 m", "lebar 15.3×7.7 st", "0.00 m"),
        ("PG1", "Pagar Besi Putih Silang + Pilar", "h=1.28–1.76 m", "h=5.4–7.5 st", "0.00 m"),
        ("PS1–3", "3 Pohon Pisang (SW Pendopo)", "Ø2.3×3.1–3.7 m", "Ø9.8×13.2–15.7 st", "0.00 m"),
        ("PH1–3", "3 Pohon Kelapa Selatan", "Ø3.2×7.5–8.3 m", "Ø13.6×31.9–35.3 st", "0.00 m"),
        ("PH4–5", "Pohon Rindang NW & NE", "Ø2.4–2.7×5.3 m", "Ø10.2–11.5×22.5 st", "0.00 m"),
    ]
    y_top = 11.20
    row_h = 0.415
    ax_info.add_patch(Rectangle((0.35, y_top - 0.17), 9.3, 0.36, facecolor="#1b4332", edgecolor="none"))
    for cx, label in [(0.45, "Kode"), (1.28, "Komponen"), (4.76, "Dimensi (m)"), (6.80, "Dimensi (studs)"), (8.68, "Elevasi")]:
        ax_info.text(cx, y_top + 0.01, label, fontsize=5.6, fontweight="bold", color="white", va="center")
    for idx, r in enumerate(rows):
        ry = y_top - (idx + 1) * row_h
        bg = "#f8fafc" if idx % 2 == 0 else "#ffffff"
        ax_info.add_patch(Rectangle((0.35, ry - 0.19), 9.3, row_h, facecolor=bg, edgecolor="#e2e8f0", lw=0.45))
        ax_info.text(0.45, ry + 0.02, r[0], fontsize=5.3, fontweight="bold", color="#14532d", va="center")
        ax_info.text(1.28, ry + 0.02, r[1], fontsize=5.2, color="#1f2937", va="center")
        ax_info.text(4.76, ry + 0.02, r[2], fontsize=5.1, color="#334155", va="center")
        ax_info.text(6.80, ry + 0.02, r[3], fontsize=4.9, color="#475569", va="center")
        ax_info.text(8.68, ry + 0.02, r[4], fontsize=4.9, color="#334155", va="center")

    ly = 3.35
    ax_info.text(0.42, ly + 0.25, "LEGENDA MATERIAL & DETAIL FOTO ASLI", fontsize=7.4, fontweight="bold", color="#1e293b")
    swatches = [
        (PAL["serambi_floor"], "Keramik Putih-Krem Glossy Besar"),
        (PAL["carpet_green"], "Karpet Shaf Hijau (Kiblat -X)"),
        (PAL["roof_glazed_g1"], "Genteng Keramik Hijau-Putih"),
        (PAL["dome_emerald"], "Kubah Diamond Hijau Emerald & Putih"),
        (PAL["pendopo_tile_1"], "Genteng Tanah Liat Cokelat (PD1)"),
        (PAL["pendopo_wall_gray"], "Dinding Samping Rendah Hijau-Abu"),
        (PAL["teak_frame"], "Kusen & Pintu Kayu Jati Cokelat"),
        (PAL["ornament_gold"], "Ornamen Kaligrafi Hijau-Emas"),
        (PAL["fence_white"], "Pagar Besi Putih Silang + Pilar Limas"),
        (PAL["gravel_yard"], "Halaman Kerikil / Beton Abu-abu"),
        (PAL["banana_leaf"], "Pohon Pisang & Kelapa"),
        (PAL["wudhu_tile"], "Area Wudhu & WC"),
    ]
    for i, (col, txt) in enumerate(swatches):
        c, r = i % 2, i // 2
        sx = 0.45 + c * 4.70
        sy = ly - 0.12 - r * 0.34
        ax_info.add_patch(Rectangle((sx, sy - 0.10), 0.36, 0.21, facecolor=col, edgecolor="#334155", lw=0.6))
        ax_info.text(sx + 0.48, sy, txt, fontsize=5.45, color="#334155", va="center")

    ax_info.add_patch(FancyBboxPatch((0.40, 0.30), 9.2, 0.78, boxstyle="round,pad=0.06",
                                     facecolor="#f0fdf4", edgecolor="#86efac", lw=0.8))
    ax_info.text(5.0, 0.69,
                 "Ciri Khas Interior & Eksterior (Thumbnail Street View): setiap panel jendela persegi tinggi berkusen\n"
                 "kayu jati cokelat memiliki 3 lubang ventilasi vertikal sempit di atasnya, dan pintu utama memakai\n"
                 "ornamen kaligrafi/rooster lengkung hijau-emas. Gerbang halaman terbuka tanpa atap gapura besar.",
                 ha="center", va="center", fontsize=5.35, color="#14532d")

    out_path = OUT_DIR / "masjid_darussalam_denah.png"
    fig.savefig(out_path, dpi=200)
    plt.close(fig)
    return out_path


# ==============================================================================
# 3. ORTHOGRAPHIC MULTI-VIEW + DETAIL STRIP (masjid_darussalam_tampak_orthographic.png)
# ==============================================================================
def draw_teak_window_2d(ax: plt.Axes, x: float, y: float, w: float, h: float,
                        vents: bool = True, zorder: int = 8) -> None:
    """Tall rectangular glass window with warm teak-brown frame + 3 narrow vertical vents above."""
    # Outer teak frame
    ax.add_patch(Rectangle((x, y), w, h, facecolor=PAL["teak_frame"], edgecolor=PAL["teak_dark"], lw=0.9, zorder=zorder))
    pad = min(0.10, w * 0.06)
    ax.add_patch(Rectangle((x + pad, y + pad), w - 2 * pad, h - 2 * pad,
                           facecolor=PAL["window_glass"], edgecolor=PAL["teak_dark"], lw=0.6, zorder=zorder + 0.2))
    # Subtle glass glint diagonal
    ax.add_patch(MplPolygon([
        (x + pad, y + pad + (h - 2 * pad) * 0.25),
        (x + pad + (w - 2 * pad) * 0.35, y + h - pad),
        (x + pad + (w - 2 * pad) * 0.50, y + h - pad),
        (x + pad, y + pad + (h - 2 * pad) * 0.05),
    ], closed=True, facecolor=PAL["window_glint"], alpha=0.35, edgecolor="none", zorder=zorder + 0.3))
    # 3-panel teak mullions
    for frac in [1 / 3, 2 / 3]:
        mx = x + w * frac
        ax.plot([mx, mx], [y, y + h], color=PAL["teak_frame"], lw=1.6, zorder=zorder + 0.5)
        ax.plot([mx, mx], [y, y + h], color=PAL["teak_dark"], lw=0.45, zorder=zorder + 0.6)
    # 3 narrow vertical ventilation slots above the window panel
    if vents:
        vw = w * 0.085
        vh = 0.34
        vy = y + h + 0.22
        for frac in [1 / 6, 0.5, 5 / 6]:
            vx = x + w * frac - vw / 2
            ax.add_patch(Rectangle((vx, vy), vw, vh, facecolor="#302c28", edgecolor="#807c75", lw=0.45, zorder=zorder))


def draw_main_door_2d(ax: plt.Axes, x: float, y: float, w: float, h: float, zorder: int = 8) -> None:
    """Large teak double door + arched green-gold calligraphy/rooster transom above."""
    # Teak double door
    ax.add_patch(Rectangle((x, y), w, h, facecolor=PAL["teak_door"], edgecolor=PAL["teak_dark"], lw=1.0, zorder=zorder))
    mid = x + w / 2
    ax.plot([mid, mid], [y, y + h], color=PAL["teak_dark"], lw=1.0, zorder=zorder + 0.5)
    # Raised wood door panels
    for side in [0, 1]:
        px = x + 0.10 + side * (w / 2 - 0.04)
        pw = w / 2 - 0.18
        ax.add_patch(Rectangle((px, y + 0.18), pw, h * 0.36, facecolor="#6a3618", edgecolor=PAL["teak_dark"], lw=0.5, zorder=zorder + 0.3))
        ax.add_patch(Rectangle((px, y + h * 0.52), pw, h * 0.38, facecolor="#6a3618", edgecolor=PAL["teak_dark"], lw=0.5, zorder=zorder + 0.3))
    # Arched green & gold calligraphy / rooster lattice ornament above door
    r = w / 2
    cy = y + h
    ax.add_patch(Wedge((mid, cy), r + 0.08, 0, 180, facecolor=PAL["ornament_gold"], edgecolor="#92400e", lw=0.8, zorder=zorder + 0.1))
    ax.add_patch(Wedge((mid, cy), r - 0.06, 0, 180, facecolor=PAL["ornament_green"], edgecolor=PAL["ornament_gold"], lw=0.6, zorder=zorder + 0.3))
    # Gold geometric lattice strokes inside arch
    for ang in range(25, 160, 27):
        rad = math.radians(ang)
        ax.plot([mid, mid + math.cos(rad) * (r - 0.09)], [cy + 0.02, cy + math.sin(rad) * (r - 0.09)],
                color=PAL["ornament_gold"], lw=0.65, alpha=0.85, zorder=zorder + 0.5)
    ax.add_patch(Wedge((mid, cy), r * 0.42, 0, 180, facecolor="none", edgecolor=PAL["ornament_gold"], lw=0.8, zorder=zorder + 0.6))


def draw_classical_cornice_2d(ax: plt.Axes, x: float, w: float, y_bot: float, y_top: float, zorder: int = 8.4) -> None:
    """Layered stepped classical white concrete cornice / lisplank bertingkat."""
    h = y_top - y_bot
    ax.add_patch(Rectangle((x, y_bot), w, h * 0.30, facecolor=PAL["wall_shade"], edgecolor="#64748b", lw=0.7, zorder=zorder))
    ax.add_patch(Rectangle((x - 0.08, y_bot + h * 0.30), w + 0.16, h * 0.24, facecolor=PAL["wall_pure"], edgecolor="#64748b", lw=0.65, zorder=zorder + 0.1))
    ax.add_patch(Rectangle((x - 0.14, y_bot + h * 0.54), w + 0.28, h * 0.22, facecolor="#e9e8e2", edgecolor="#64748b", lw=0.55, zorder=zorder + 0.15))
    ax.add_patch(Rectangle((x - 0.20, y_bot + h * 0.76), w + 0.40, h * 0.24, facecolor=PAL["wall_pure"], edgecolor="#475569", lw=0.8, zorder=zorder + 0.2))


def draw_classical_pillar_2d(ax: plt.Axes, cx: float, y_bot: float, y_top: float, w: float = 0.32, zorder: int = 8.2) -> None:
    ax.add_patch(Rectangle((cx - w * 0.68, y_bot), w * 1.36, 0.28, facecolor=PAL["wall_pure"], edgecolor="#64748b", lw=0.65, zorder=zorder))
    ax.add_patch(Rectangle((cx - w / 2, y_bot + 0.28), w, (y_top - y_bot) - 0.54, facecolor=PAL["wall_pure"], edgecolor="#64748b", lw=0.65, zorder=zorder))
    ax.add_patch(Rectangle((cx - w * 0.72, y_top - 0.26), w * 1.44, 0.26, facecolor=PAL["wall_pure"], edgecolor="#64748b", lw=0.65, zorder=zorder))


def draw_onion_dome_2d(ax: plt.Axes, cx: float, drum_bot: float, drum_top: float,
                       drum_r: float, dome_r: float, dome_h: float, zorder: int = 10) -> None:
    """White octagonal drum + bulbous onion dome with emerald green & white diamond tiles + gold finial."""
    # Octagonal white drum with recessed vertical panel lines & cornice rings
    ax.add_patch(Rectangle((cx - drum_r, drum_bot), drum_r * 2, drum_top - drum_bot,
                           facecolor=PAL["drum_white"], edgecolor="#475569", lw=1.0, zorder=zorder - 1))
    for frac in [-0.62, -0.22, 0.22, 0.62]:
        px = cx + drum_r * frac
        ax.plot([px, px], [drum_bot + 0.14, drum_top - 0.22], color="#94a3b8", lw=0.7, zorder=zorder - 0.5)
    # Recessed decorative horizontal band + white molded top cornice on drum
    ax.add_patch(Rectangle((cx - drum_r - 0.08, drum_bot), (drum_r + 0.08) * 2, 0.18,
                           facecolor=PAL["wall_pure"], edgecolor="#64748b", lw=0.65, zorder=zorder))
    ax.add_patch(Rectangle((cx - drum_r - 0.14, drum_top - 0.22), (drum_r + 0.14) * 2, 0.22,
                           facecolor=PAL["wall_pure"], edgecolor="#475569", lw=0.8, zorder=zorder))

    # Onion dome silhouette curve (bulges gently wider than neck, tapers to Islamic point)
    ts = np.linspace(0, 1, 44)
    profile_r = dome_r * (0.87 + 0.16 * np.sin(ts * math.pi * 0.90)) * (np.cos(ts * math.pi / 2) ** 0.78)
    profile_y = drum_top + dome_h * (np.sin(ts * math.pi / 2) ** 0.92)
    poly_pts = list(zip(cx + profile_r, profile_y)) + list(zip(cx - profile_r[::-1], profile_y[::-1]))
    dome_patch = MplPolygon(poly_pts, closed=True, facecolor=PAL["dome_emerald"],
                            edgecolor=PAL["dome_edge"], lw=1.2, zorder=zorder)
    ax.add_patch(dome_patch)

    # Crisp emerald-green & white DIAMOND ceramic pattern clipped strictly inside onion dome!
    n_rows, n_cols = 9, 10
    for r in range(n_rows):
        t0, t1 = r / n_rows, (r + 1) / n_rows
        tm = (t0 + t1) / 2
        y0 = drum_top + dome_h * (math.sin(t0 * math.pi / 2) ** 0.92)
        y1 = drum_top + dome_h * (math.sin(t1 * math.pi / 2) ** 0.92)
        ym = (y0 + y1) / 2
        rad_m = dome_r * (0.87 + 0.16 * math.sin(tm * math.pi * 0.90)) * (math.cos(tm * math.pi / 2) ** 0.78)
        rad_0 = dome_r * (0.87 + 0.16 * math.sin(t0 * math.pi * 0.90)) * (math.cos(t0 * math.pi / 2) ** 0.78)
        rad_1 = dome_r * (0.87 + 0.16 * math.sin(t1 * math.pi * 0.90)) * (math.cos(t1 * math.pi / 2) ** 0.78)
        for c in range(n_cols):
            u0 = -1.0 + 2.0 * c / n_cols
            u1 = -1.0 + 2.0 * (c + 1) / n_cols
            um = (u0 + u1) / 2
            x_a = cx + rad_m * u0
            x_b = cx + rad_0 * um
            x_c = cx + rad_m * u1
            x_d = cx + rad_1 * um
            col = PAL["dome_white"] if (r + c) % 2 == 0 else PAL["dome_emerald_lt"]
            dp = MplPolygon([(x_a, ym), (x_b, y0), (x_c, ym), (x_d, y1)], closed=True,
                            facecolor=col, edgecolor=PAL["dome_edge"], lw=0.35, alpha=0.92, zorder=zorder + 0.3)
            dp.set_clip_path(dome_patch)
            ax.add_patch(dp)

    # Soft daylight specular highlight arc on right/east face
    hl = mpatches.Ellipse((cx + dome_r * 0.28, drum_top + dome_h * 0.50), dome_r * 0.36, dome_h * 0.52,
                          angle=16, facecolor="#ffffff", alpha=0.22, edgecolor="none", zorder=zorder + 0.6)
    hl.set_clip_path(dome_patch)
    ax.add_patch(hl)

    # Gold finial / mustaka + crescent
    top_y = drum_top + dome_h
    ax.plot([cx, cx], [top_y - 0.05, top_y + 1.05], color=PAL["gold"], lw=2.0, zorder=zorder + 1)
    for dy, br in [(0.16, 0.14), (0.44, 0.10), (0.68, 0.07)]:
        ax.add_patch(Circle((cx, top_y + dy), br, facecolor=PAL["gold"], edgecolor="#92400e", lw=0.5, zorder=zorder + 2))
    ax.add_patch(Circle((cx, top_y + 1.06), 0.21, facecolor=PAL["gold"], edgecolor="#92400e", lw=0.5, zorder=zorder + 2))
    ax.add_patch(Circle((cx + 0.08, top_y + 1.11), 0.17, facecolor="#e7f0f7", edgecolor="none", zorder=zorder + 3))


def draw_glazed_limas_roof_2d(ax: plt.Axes, c_pos: float, w_bot: float, zorder: int = 7) -> None:
    """Single-tier glazed green-white ceramic limas roof + onion dome on octagonal drum."""
    mh = MASJID["main_hall"]
    w_top = mh["drum_r"] * 1.92
    y_bot, y_top = mh["roof_eave_y"], mh["roof_top_y"]
    poly = MplPolygon([
        (c_pos - w_bot / 2, y_bot),
        (c_pos + w_bot / 2, y_bot),
        (c_pos + w_top / 2, y_top),
        (c_pos - w_top / 2, y_top),
    ], closed=True, facecolor=PAL["roof_glazed_g1"], edgecolor=PAL["roof_glazed_edge"], lw=1.1, zorder=zorder)
    ax.add_patch(poly)

    # Finer glazed green-white ceramic roof tile courses (matching real glazed tile sheen!)
    n_rows, n_cols = 11, 24
    for r in range(n_rows):
        t0, t1 = r / n_rows, (r + 1) / n_rows
        y0 = y_bot + (y_top - y_bot) * t0
        y1 = y_bot + (y_top - y_bot) * t1
        hw0 = (w_bot + (w_top - w_bot) * t0) / 2
        hw1 = (w_bot + (w_top - w_bot) * t1) / 2
        for c in range(n_cols):
            u0, u1 = -1.0 + 2.0 * c / n_cols, -1.0 + 2.0 * (c + 1) / n_cols
            pat = (r * 3 + c * 2) % 7
            if pat == 0:
                tile_col = PAL["roof_glazed_w"]
            elif r % 3 == 0:
                tile_col = PAL["roof_glazed_g3"]
            elif (r + c) % 2 == 0:
                tile_col = PAL["roof_glazed_g2"]
            else:
                tile_col = PAL["roof_glazed_g1"]
            p = MplPolygon([
                (c_pos + hw0 * u0, y0), (c_pos + hw0 * u1, y0),
                (c_pos + hw1 * u1, y1), (c_pos + hw1 * u0, y1),
            ], closed=True, facecolor=tile_col,
                edgecolor=PAL["roof_glazed_edge"], lw=0.16, alpha=0.92, zorder=zorder + 0.2)
            ax.add_patch(p)

    # Crisp white ceramic hip ridge strips
    ax.plot([c_pos - w_bot / 2, c_pos - w_top / 2], [y_bot, y_top], color=PAL["roof_ridge"], lw=2.2, zorder=zorder + 0.5)
    ax.plot([c_pos + w_bot / 2, c_pos + w_top / 2], [y_bot, y_top], color=PAL["roof_ridge"], lw=2.2, zorder=zorder + 0.5)
    ax.plot([c_pos - w_bot / 2, c_pos + w_bot / 2], [y_bot + 0.04, y_bot + 0.04], color=PAL["roof_ridge"], lw=1.6, zorder=zorder + 0.5)

    draw_onion_dome_2d(ax, c_pos, mh["drum_base_y"], mh["drum_top_y"],
                       mh["drum_r"], mh["dome_r"], mh["dome_h"], zorder=zorder + 2)


def draw_white_cross_fence_2d(ax: plt.Axes, pillars: list[float], gap: tuple[float, float] | None = None,
                              base_y: float = 0.0, zorder: int = 11) -> None:
    """Low concrete plinth + warm brown sill + white geometric X-cross iron railing + hip-capped white pillars."""
    fc = MASJID["fence"]
    for i in range(len(pillars) - 1):
        xa, xb = pillars[i], pillars[i + 1]
        if gap is not None and abs(xa - gap[0]) < 0.05 and abs(xb - gap[1]) < 0.05:
            continue
        ax.add_patch(Rectangle((xa, base_y), xb - xa, fc["plinth_h"], facecolor=PAL["plinth_conc"], edgecolor="#475569", lw=0.6, zorder=zorder))
        ax.add_patch(Rectangle((xa, base_y + fc["plinth_h"]), xb - xa, 0.09, facecolor=PAL["fence_wood_sill"], edgecolor="none", zorder=zorder + 0.1))
        # Outer white steel rails
        yb, yt = base_y + fc["rail_bot_y"], base_y + fc["rail_top_y"]
        ax.plot([xa, xb], [yb, yb], color=PAL["fence_white"], lw=1.7, zorder=zorder + 0.3)
        ax.plot([xa, xb], [yt, yt], color=PAL["fence_white"], lw=1.7, zorder=zorder + 0.3)
        ax.plot([xa, xb], [(yb + yt) / 2, (yb + yt) / 2], color=PAL["fence_white"], lw=1.0, zorder=zorder + 0.25)
        ax.plot([xa, xb], [yb, yb], color="#475569", lw=0.45, zorder=zorder + 0.35)
        ax.plot([xa, xb], [yt, yt], color="#475569", lw=0.45, zorder=zorder + 0.35)
        # Geometric X-cross diagonals in 2 sub-bays
        xm = (xa + xb) / 2
        for s0, s1 in [(xa + 0.16, xm - 0.05), (xm + 0.05, xb - 0.16)]:
            ax.plot([s0, s1], [yb + 0.03, yt - 0.03], color="#475569", lw=1.4, zorder=zorder + 0.2)
            ax.plot([s0, s1], [yt - 0.03, yb + 0.03], color="#475569", lw=1.4, zorder=zorder + 0.2)
            ax.plot([s0, s1], [yb + 0.03, yt - 0.03], color=PAL["fence_white"], lw=0.85, zorder=zorder + 0.3)
            ax.plot([s0, s1], [yt - 0.03, yb + 0.03], color=PAL["fence_white"], lw=0.85, zorder=zorder + 0.3)

    # White capped concrete pillars (topi limas)
    for px in pillars:
        ph = fc["pillar_h"] + (0.20 if gap and (abs(px - gap[0]) < 0.05 or abs(px - gap[1]) < 0.05) else 0.0)
        ax.add_patch(Rectangle((px - 0.19, base_y), 0.38, ph, facecolor=PAL["wall_pure"], edgecolor="#475569", lw=0.75, zorder=zorder + 0.4))
        ax.add_patch(MplPolygon([
            (px - 0.25, base_y + ph), (px + 0.25, base_y + ph), (px, base_y + ph + fc["cap_h"]),
        ], closed=True, facecolor=PAL["fence_cap"], edgecolor="#475569", lw=0.7, zorder=zorder + 0.5))


def draw_elev_toa_pole(ax: plt.Axes, x: float, base_y: float = 0.0, zorder: int = 4) -> None:
    """Slender white toa speaker pole matching background mast in Street View."""
    mn = MASJID["minaret"]
    sh = mn["shaft_h"]
    ax.add_patch(Rectangle((x - 0.22, base_y), 0.44, 0.70, facecolor=PAL["wall_pure"], edgecolor="#475569", lw=0.7, zorder=zorder))
    ax.plot([x - 0.10, x - 0.06], [base_y + 0.70, base_y + sh], color="#ffffff", lw=2.5, zorder=zorder)
    ax.plot([x + 0.10, x + 0.06], [base_y + 0.70, base_y + sh], color="#cbd5e1", lw=1.4, zorder=zorder)
    ax.plot([x, x], [base_y + 0.70, base_y + sh], color="#475569", lw=0.7, zorder=zorder + 0.2)
    # Cross braces
    for hy in np.arange(1.4, sh, 1.3):
        ax.plot([x - 0.12, x + 0.12], [base_y + hy, base_y + hy], color="#64748b", lw=0.65, zorder=zorder + 0.3)
    # Top speaker rack & horns
    ax.add_patch(Rectangle((x - 0.36, base_y + sh), 0.72, 0.18, facecolor="#e2e8f0", edgecolor="#475569", lw=0.6, zorder=zorder + 0.3))
    for dx in [-0.30, 0.30]:
        ax.add_patch(MplPolygon([(x + dx * 0.4, base_y + sh + 0.38), (x + dx * 1.4, base_y + sh + 0.56),
                                 (x + dx * 1.4, base_y + sh + 0.20)], closed=True,
                                facecolor=PAL["silver"], edgecolor="#334155", lw=0.55, zorder=zorder + 0.4))
    ax.plot([x, x], [base_y + sh + 0.18, mn["top_y"]], color="#64748b", lw=1.1, zorder=zorder + 0.2)


def draw_elev_banana(ax: plt.Axes, x: float, h: float, base_y: float = 0.0, zorder: int = 8) -> None:
    ax.plot([x, x], [base_y, base_y + h * 0.60], color="#628c3a", lw=4.5, solid_capstyle="round", zorder=zorder)
    ty = base_y + h * 0.58
    for ang, l, w in [(-65, 1.6, 0.45), (-32, 1.85, 0.50), (0, 1.7, 0.42), (35, 1.9, 0.50), (68, 1.55, 0.44)]:
        rad = math.radians(ang)
        cx_l = x + math.sin(rad) * l * 0.52
        cy_l = ty + math.cos(rad) * l * 0.30
        ax.add_patch(mpatches.Ellipse((cx_l, cy_l), l, w, angle=90 - ang,
                                      facecolor=PAL["banana_leaf"], edgecolor=PAL["banana_leaf_dk"], lw=0.5, alpha=0.88, zorder=zorder + 0.3))


def draw_elev_coconut(ax: plt.Axes, x: float, h: float, lean: float = 0.32, base_y: float = 0.0, zorder: int = 3) -> None:
    xs = [x, x + lean * 0.4, x + lean * 0.8, x + lean]
    ys = [base_y, base_y + h * 0.33, base_y + h * 0.66, base_y + h * 0.92]
    ax.plot(xs, ys, color=PAL["coconut_trunk"], lw=4.8, solid_capstyle="round", zorder=zorder)
    tx, ty = xs[-1], ys[-1]
    for ang in [-78, -48, -18, 12, 42, 72, 102, -108]:
        rad = math.radians(ang)
        ax.add_patch(mpatches.Ellipse((tx + math.sin(rad) * 1.0, ty + math.cos(rad) * 0.28 - 0.12),
                                      1.85, 0.28, angle=-ang + 90, facecolor=PAL["coconut_frond"],
                                      edgecolor="#1e4016", lw=0.45, alpha=0.82, zorder=zorder + 0.5))


def draw_pendopo_front_gable_2d(ax: plt.Axes, x1: float, x2: float, eave_y: float, ridge_y: float,
                                ov: float = 0.42, base_y: float = 0.0, zorder: int = 9) -> None:
    """SW Pendopo South elevation: brown clay-tile gable roof + EXPOSED WOODEN TRUSS (kuda-kuda)!"""
    xc = (x1 + x2) / 2
    # Clay-tile outer gable shell
    ax.add_patch(MplPolygon([
        (x1 - ov, eave_y), (xc, ridge_y), (x2 + ov, eave_y),
        (x2 + ov - 0.16, eave_y - 0.14), (xc, ridge_y - 0.24), (x1 - ov + 0.16, eave_y - 0.14),
    ], closed=True, facecolor=PAL["pendopo_tile_1"], edgecolor=PAL["pendopo_edge"], lw=1.0, zorder=zorder + 0.5))
    # Dark interior shadowed soffit triangle
    ax.add_patch(MplPolygon([
        (x1 - 0.10, eave_y - 0.05), (xc, ridge_y - 0.22), (x2 + 0.10, eave_y - 0.05),
    ], closed=True, facecolor="#3f2d21", edgecolor="none", zorder=zorder))
    # Exposed wooden truss (kuda-kuda kayu ekspos)
    ax.plot([x1 - 0.05, x2 + 0.05], [eave_y, eave_y], color=PAL["pendopo_wood_lt"], lw=2.6, zorder=zorder + 0.6)
    ax.plot([xc, xc], [eave_y, ridge_y - 0.22], color=PAL["pendopo_wood_lt"], lw=2.2, zorder=zorder + 0.6)
    for sx in [x1 + 0.65, x2 - 0.65]:
        ax.plot([xc, sx], [eave_y + 0.02, eave_y + (ridge_y - eave_y) * 0.45], color=PAL["pendopo_wood_lt"], lw=1.6, zorder=zorder + 0.6)
        ax.plot([sx, sx], [eave_y, eave_y + (ridge_y - eave_y) * 0.45], color=PAL["pendopo_wood_lt"], lw=1.3, zorder=zorder + 0.6)
    # Posts + low green-gray side wall visible at left edge
    ax.add_patch(Rectangle((x1, base_y), 0.22, eave_y - base_y, facecolor=PAL["pendopo_wood"], edgecolor=PAL["pendopo_edge"], lw=0.7, zorder=zorder + 0.4))
    ax.add_patch(Rectangle((x2 - 0.22, base_y), 0.22, eave_y - base_y, facecolor=PAL["pendopo_wood"], edgecolor=PAL["pendopo_edge"], lw=0.7, zorder=zorder + 0.4))
    ax.add_patch(Rectangle((x1, base_y), 0.85, 1.05, facecolor=PAL["pendopo_wall_gray"], edgecolor="#334155", lw=0.65, zorder=zorder + 0.2))


def draw_pendopo_side_2d(ax: plt.Axes, z_start: float, z_end: float, eave_y: float, ridge_y: float,
                         base_y: float = 0.0, show_jade: bool = True, zorder: int = 8) -> None:
    """SW Pendopo side elevation (West / East): brown clay-tile roof slope + low green-gray ventilated wall."""
    za, zb = min(z_start, z_end), max(z_start, z_end)
    poly = MplPolygon([
        (za, eave_y), (zb, eave_y), (zb, ridge_y), (za, ridge_y),
    ], closed=True, facecolor=PAL["pendopo_tile_1"], edgecolor=PAL["pendopo_edge"], lw=1.0, zorder=zorder + 0.4)
    ax.add_patch(poly)
    for ry in np.linspace(eave_y + 0.18, ridge_y - 0.12, 8):
        ax.plot([za, zb], [ry, ry], color=PAL["pendopo_tile_3"], lw=0.65, zorder=zorder + 0.5)
    # Low side wall + jade rear accent wall
    ax.add_patch(Rectangle((za + 0.4, base_y), (zb - za) - 0.8, 1.05,
                           facecolor=PAL["pendopo_wall_gray"], edgecolor="#334155", lw=0.7, zorder=zorder + 0.2))
    # Small ventilation slots in low side wall
    for vx in np.linspace(za + 0.85, zb - 1.15, 5):
        ax.add_patch(Rectangle((vx, base_y + 0.55), 0.22, 0.20, facecolor="#363c35", edgecolor="none", zorder=zorder + 0.3))
    if show_jade:
        ax.add_patch(Rectangle((za + 0.4, base_y), 1.8, eave_y - base_y,
                               facecolor=PAL["pendopo_wall_jade"], edgecolor="#14532d", lw=0.7, zorder=zorder + 0.15))
    # Wooden posts
    for pz in np.linspace(za + 0.55, zb - 0.55, 3):
        ax.add_patch(Rectangle((pz - 0.10, base_y), 0.20, eave_y - base_y,
                               facecolor=PAL["pendopo_wood"], edgecolor=PAL["pendopo_edge"], lw=0.6, zorder=zorder + 0.35))


def render_orthographic() -> Path:
    mh = MASJID["main_hall"]
    mr = MASJID["mihrab"]
    sr1 = MASJID["serambi_east"]
    sr2 = MASJID["serambi_south"]
    pd = MASJID["pendopo"]
    wu = MASJID["wudhu"]
    gt = MASJID["gate"]
    pl = MASJID["plot"]
    fc = MASJID["fence"]
    fy = pl["floor_y"]
    sy = pl["serambi_y"]

    fig = plt.figure(figsize=(16.6, 12.6), dpi=200, facecolor="#f8f6f0")
    gs = GridSpec(3, 4, height_ratios=[1.0, 1.0, 0.44], left=0.042, right=0.978,
                  top=0.895, bottom=0.038, wspace=0.14, hspace=0.30)

    fig.suptitle(
        "TAMPAK ORTHOGRAPHIC 4 SISI & DETAIL ARSITEKTURAL — MASJID DARUSSALAM",
        fontsize=14.6, fontweight="bold", color="#1b2430", y=0.962,
    )
    fig.text(
        0.5, 0.928,
        f"Skala 1 m = {STUDS_PER_METER:.2f} studs ({SCALE_STATUS})  •  "
        f"Genteng Keramik Hijau-Putih • Kubah Bawang Diamond • Pendopo Genteng Cokelat • Pagar Besi Putih Silang • Kusen Jati",
        ha="center", va="center", fontsize=8.3, color="#475569",
    )

    def setup_ax(ax: plt.Axes, title: str, xlim: tuple[float, float], xlabel: str) -> None:
        ax.set_facecolor("#e7f0f7")
        for i in range(6):
            frac = i / 6
            ax.axhspan(12.9 * frac, 12.9 * (frac + 1 / 6), color=plt.cm.Blues(0.04 + 0.14 * frac), zorder=0)
        ax.axhspan(-0.55, 0.0, color="#9a9d97", zorder=1)
        ax.axhline(0.0, color="#334155", lw=1.2, zorder=2)
        ax.set_xlim(*xlim)
        ax.set_ylim(-0.55, 12.9)
        ax.set_aspect("equal")
        ax.set_title(title, fontsize=9.8, fontweight="bold", color="#1e293b", pad=6)
        ax.set_xlabel(xlabel, fontsize=7.4, color="#334155")
        ax.set_ylabel("Tinggi Y (m)", fontsize=7.4, color="#334155")
        ax.tick_params(labelsize=6.6, colors="#334155")
        ax.grid(axis="y", color="#cbd5e1", lw=0.4, ls=":", alpha=0.65)

    # ------------------------------------------------------------------
    # 1. TAMPAK TIMUR (Depan)
    # ------------------------------------------------------------------
    ax1 = fig.add_subplot(gs[0, 0:2])
    setup_ax(ax1, "1. TAMPAK TIMUR (SERAMBI PUTIH KLASIK, PENDOPO COKELAT, KUBAH & WUDHU)", (21.6, -0.8),
             "Selatan Z=21 m  →  Utara Z=0 m")
    draw_elev_coconut(ax1, 18.8, 8.0, lean=0.25, zorder=2)
    draw_elev_toa_pole(ax1, MASJID["minaret"]["cz"], base_y=0.0, zorder=3)
    mcz = (mh["z1"] + mh["z2"]) / 2
    draw_glazed_limas_roof_2d(ax1, mcz, (mh["z2"] - mh["z1"]) + 2 * mh["roof_overhang"], zorder=5)
    # Main wall behind serambi
    ax1.add_patch(Rectangle((mh["z1"], sy), mh["z2"] - mh["z1"], mh["wall_h"] + 0.15, facecolor=PAL["wall_white"], edgecolor=PAL["wall_outline"], lw=0.9, zorder=5.8))
    ed1, ed2 = mh["east_door_z"]
    draw_main_door_2d(ax1, ed1, fy, ed2 - ed1, 2.38, zorder=6.2)
    for wz1, wz2 in mh["east_windows_z"]:
        draw_teak_window_2d(ax1, wz1, fy + 0.35, wz2 - wz1, 1.98, vents=True, zorder=6.2)
    # Classical white serambi SR1 + SR2
    ax1.add_patch(Rectangle((sr1["z1"], 0.0), sr2["z2"] - sr1["z1"], sy, facecolor=PAL["plinth_conc"], edgecolor="#475569", lw=0.8, zorder=6.8))
    draw_classical_cornice_2d(ax1, sr1["z1"], sr2["z2"] - sr1["z1"], sr1["roof_y"], sr1["roof_top_y"], zorder=7.5)
    for pz in sr1["pillars_z"] + [sr2["z2"] - 0.18]:
        draw_classical_pillar_2d(ax1, pz, sy, sr1["roof_y"], w=0.30, zorder=7.2)
    # Pendopo side peeking at South (left)
    draw_pendopo_side_2d(ax1, pd["z1"], pd["z2"] + pd["overhang_z"], pd["eave_y"], pd["ridge_y"], base_y=0.0, show_jade=False, zorder=8)
    # Wudhu W1 (north right)
    ax1.add_patch(Rectangle((wu["z1"], 0.0), wu["z2"] - wu["z1"], wu["wall_h"], facecolor=PAL["wall_white"], edgecolor="#475569", lw=1.0, zorder=8.8))
    ax1.add_patch(Rectangle((wu["z1"], 0.0), wu["z2"] - wu["z1"], 0.92, facecolor=PAL["wudhu_tile"], edgecolor="#0284c7", lw=0.6, zorder=9))
    ax1.add_patch(MplPolygon([(wu["z1"] - wu["overhang"], wu["roof_east_y"]), (wu["z2"] + wu["overhang"], wu["roof_east_y"]),
                              (wu["z2"] + wu["overhang"], wu["roof_west_y"]), (wu["z1"] - wu["overhang"], wu["roof_west_y"])],
                             closed=True, facecolor=PAL["pendopo_tile_1"], edgecolor=PAL["pendopo_edge"], lw=0.9, zorder=9.3))
    draw_white_cross_fence_2d(ax1, fc["east_pillars_z"], gap=None, base_y=0.0, zorder=10.5)
    draw_badge(ax1, mcz, 12.15, "KB1 (11.5 m)", fontsize=5.0, bg="#065f46")
    draw_badge(ax1, 14.3, 4.65, "PD1", fontsize=5.0, bg="#9a3412")
    draw_badge(ax1, 3.7, 3.55, "W1", fontsize=5.0, bg="#0369a1")
    draw_badge(ax1, 1.25, 9.85, "MN1", fontsize=4.8, bg="#475569")

    # ------------------------------------------------------------------
    # 2. TAMPAK SELATAN (Street View Match — Pendopo Kiri, Serambi Kanan, Pagar Silang!)
    # ------------------------------------------------------------------
    ax2 = fig.add_subplot(gs[0, 2:4])
    setup_ax(ax2, "2. TAMPAK SELATAN (SUDUT STREET VIEW — PENDOPO, SERAMBI, PAGAR SILANG & GERBANG TERBUKA)",
             (-0.8, 20.6), "Barat X=0 m  →  Timur X=19.6 m")
    draw_elev_toa_pole(ax2, MASJID["minaret"]["cx"], base_y=0.0, zorder=3)
    draw_elev_coconut(ax2, 0.25, 7.8, lean=0.18, zorder=2.5)
    mcx = (mh["x1"] + mh["x2"]) / 2
    draw_glazed_limas_roof_2d(ax2, mcx, (mh["x2"] - mh["x1"]) + 2 * mh["roof_overhang"], zorder=5)
    # Mihrab left
    ax2.add_patch(Rectangle((mr["x1"], 0.0), mr["x2"] - mr["x1"], mr["roof_top_y"], facecolor=PAL["wall_white"], edgecolor="#475569", lw=0.9, zorder=5.2))
    # Main south wall behind serambi (teak door + tall windows + 3 vents!)
    ax2.add_patch(Rectangle((mh["x1"], sy), mh["x2"] - mh["x1"], mh["wall_h"] + 0.15, facecolor=PAL["wall_white"], edgecolor=PAL["wall_outline"], lw=0.9, zorder=5.8))
    sd1, sd2 = mh["south_door_x"]
    draw_main_door_2d(ax2, sd1, fy, sd2 - sd1, 2.38, zorder=6.2)
    for wx1, wx2 in mh["south_windows_x"]:
        draw_teak_window_2d(ax2, wx1, fy + 0.35, wx2 - wx1, 1.98, vents=True, zorder=6.2)
    # Classical white serambi SR2 (right/center)
    ax2.add_patch(Rectangle((sr2["x1"], 0.0), sr2["x2"] - sr2["x1"], sy, facecolor=PAL["plinth_conc"], edgecolor="#475569", lw=0.8, zorder=6.8))
    draw_classical_cornice_2d(ax2, sr2["x1"], sr2["x2"] - sr2["x1"], sr2["roof_y"], sr2["roof_top_y"], zorder=7.5)
    for px in sr2["pillars_x"]:
        draw_classical_pillar_2d(ax2, px, sy, sr2["roof_y"], w=0.32, zorder=7.2)
    # SW Pendopo front gable (exposed kuda-kuda truss!)
    draw_pendopo_front_gable_2d(ax2, pd["x1"], pd["x2"], pd["eave_y"], pd["ridge_y"], ov=pd["overhang_x"], base_y=0.0, zorder=8.2)
    # Banana plants framing SW edge (just like photo!)
    draw_elev_banana(ax2, 0.75, 3.4, zorder=8.6)
    draw_elev_banana(ax2, 1.45, 3.0, zorder=8.6)
    # White X-cross iron fence + hip-capped pillars + OPEN GATE (NO gapura roof!)
    draw_white_cross_fence_2d(ax2, fc["south_pillars_x"], gap=(gt["x1"], gt["x2"]), base_y=0.0, zorder=10.5)
    # Open gate label
    ax2.text((gt["x1"] + gt["x2"]) / 2, 2.35, "Gerbang Terbuka\n(Tanpa Atap)", ha="center", va="bottom",
             fontsize=4.6, fontweight="bold", color="#14532d", zorder=12,
             bbox=dict(boxstyle="round,pad=0.10", facecolor="#f0fdf4", edgecolor="#16a34a", lw=0.6))
    draw_badge(ax2, mcx, 12.15, "KB1", fontsize=5.0, bg="#065f46")
    draw_badge(ax2, (pd["x1"] + pd["x2"]) / 2, 4.70, "PD1: Pendopo", fontsize=4.8, bg="#9a3412")
    draw_badge(ax2, 10.5, 4.60, "SR2", fontsize=5.0, bg="#2d6a4f")
    draw_badge(ax2, 1.25, 9.85, "MN1", fontsize=4.8, bg="#475569")
    draw_dim_line_v(ax2, -0.35, 0.0, mh["finial_top_y"], f"{mh['finial_top_y']:.1f} m", fontsize=5.2, offset_x=-0.26)

    # ------------------------------------------------------------------
    # 3. TAMPAK BARAT (Belakang / Kiblat)
    # ------------------------------------------------------------------
    ax3 = fig.add_subplot(gs[1, 0:2])
    setup_ax(ax3, "3. TAMPAK BARAT (KIBLAT — MIHRAB, DINDING SAMPING PENDOPO HIJAU-ABU & TOA)", (-0.8, 21.6),
             "Utara Z=0 m  →  Selatan Z=21 m")
    draw_elev_toa_pole(ax3, MASJID["minaret"]["cz"], base_y=0.0, zorder=3)
    draw_glazed_limas_roof_2d(ax3, mcz, (mh["z2"] - mh["z1"]) + 2 * mh["roof_overhang"], zorder=5)
    # West main wall + teak windows + 3 vents
    ax3.add_patch(Rectangle((mh["z1"], 0.0), mh["z2"] - mh["z1"], fy, facecolor=PAL["plinth_conc"], edgecolor="#475569", lw=0.8, zorder=5.8))
    ax3.add_patch(Rectangle((mh["z1"], fy), mh["z2"] - mh["z1"], mh["wall_h"], facecolor=PAL["wall_white"], edgecolor=PAL["wall_outline"], lw=1.0, zorder=6))
    draw_classical_cornice_2d(ax3, mh["z1"] - 0.15, (mh["z2"] - mh["z1"]) + 0.30, mh["cornice_bot_y"] + 0.10, mh["roof_eave_y"], zorder=6.4)
    for wz1, wz2 in mh["west_windows_z"]:
        draw_teak_window_2d(ax3, wz1, fy + 0.35, wz2 - wz1, 1.98, vents=True, zorder=6.5)
    # Mihrab projection
    ax3.add_patch(Rectangle((mr["z1"], 0.0), mr["z2"] - mr["z1"], fy, facecolor=PAL["plinth_conc"], edgecolor="#475569", lw=0.8, zorder=7.4))
    ax3.add_patch(Rectangle((mr["z1"], fy), mr["z2"] - mr["z1"], mr["wall_h"], facecolor=PAL["wall_white"], edgecolor="#475569", lw=1.1, zorder=7.5))
    draw_classical_cornice_2d(ax3, mr["z1"] - 0.15, (mr["z2"] - mr["z1"]) + 0.30, mr["roof_top_y"] - 0.38, mr["roof_top_y"], zorder=7.7)
    draw_teak_window_2d(ax3, mcz - 0.60, fy + 0.60, 1.20, 1.65, vents=True, zorder=7.8)
    # Pendopo west side (brown clay-tile slope + low green-gray wall + jade rear panel!)
    draw_pendopo_side_2d(ax3, pd["z1"], pd["z2"] + pd["overhang_z"], pd["eave_y"], pd["ridge_y"], base_y=0.0, show_jade=True, zorder=8)
    draw_elev_banana(ax3, 18.0, 3.3, zorder=8.4)
    draw_white_cross_fence_2d(ax3, fc["west_pillars_z"], gap=None, base_y=0.0, zorder=10.5)
    draw_badge(ax3, mcz, 4.55, "MH1 (Mihrab)", fontsize=5.0, bg="#0f766e")
    draw_badge(ax3, mcz, 12.15, "KB1", fontsize=5.0, bg="#065f46")
    draw_badge(ax3, 14.5, 4.65, "PD1 (Sisi Hijau-Abu)", fontsize=4.6, bg="#9a3412")
    draw_badge(ax3, 1.25, 9.85, "MN1", fontsize=4.8, bg="#475569")

    # ------------------------------------------------------------------
    # 4. TAMPAK UTARA (Samping)
    # ------------------------------------------------------------------
    ax4 = fig.add_subplot(gs[1, 2:4])
    setup_ax(ax4, "4. TAMPAK UTARA (JENDELA KAYU JATI + 3 VENTILASI, SERAMBI & WUDHU)", (20.6, -0.8),
             "Timur X=19.6 m  →  Barat X=0 m")
    draw_elev_coconut(ax4, 3.0, 8.0, lean=-0.18, zorder=2.5)
    draw_elev_toa_pole(ax4, MASJID["minaret"]["cx"], base_y=0.0, zorder=3)
    draw_glazed_limas_roof_2d(ax4, mcx, (mh["x2"] - mh["x1"]) + 2 * mh["roof_overhang"], zorder=5)
    ax4.add_patch(Rectangle((mr["x1"], 0.0), mr["x2"] - mr["x1"], mr["roof_top_y"], facecolor=PAL["wall_white"], edgecolor="#475569", lw=0.9, zorder=5.2))
    ax4.add_patch(Rectangle((mh["x1"], 0.0), mh["x2"] - mh["x1"], fy, facecolor=PAL["plinth_conc"], edgecolor="#475569", lw=0.8, zorder=5.8))
    ax4.add_patch(Rectangle((mh["x1"], fy), mh["x2"] - mh["x1"], mh["wall_h"], facecolor=PAL["wall_white"], edgecolor=PAL["wall_outline"], lw=1.0, zorder=6))
    draw_classical_cornice_2d(ax4, mh["x1"] - 0.15, (mh["x2"] - mh["x1"]) + 0.30, mh["cornice_bot_y"] + 0.10, mh["roof_eave_y"], zorder=6.4)
    for wx1, wx2 in mh["north_windows_x"]:
        draw_teak_window_2d(ax4, wx1, fy + 0.35, wx2 - wx1, 1.98, vents=True, zorder=6.5)
    # East serambi profile (left)
    ax4.add_patch(Rectangle((sr1["x1"], 0.0), sr1["x2"] - sr1["x1"], sy, facecolor=PAL["plinth_conc"], edgecolor="#475569", lw=0.8, zorder=6))
    draw_classical_pillar_2d(ax4, sr1["x2"] - 0.22, sy, sr1["roof_y"], w=0.30, zorder=6.5)
    draw_classical_cornice_2d(ax4, sr1["x1"], sr1["x2"] - sr1["x1"], sr1["roof_y"], sr1["roof_top_y"], zorder=6.8)
    # Wudhu foreground (left)
    ax4.add_patch(Rectangle((wu["x1"], 0.0), wu["x2"] - wu["x1"], wu["wall_h"], facecolor=PAL["wall_white"], edgecolor="#475569", lw=1.0, zorder=7.5))
    ax4.add_patch(MplPolygon([(wu["x1"] - wu["overhang"], wu["roof_west_y"]), (wu["x2"] + wu["overhang"], wu["roof_east_y"]),
                              (wu["x2"] + wu["overhang"], wu["roof_east_y"] - 0.18), (wu["x1"] - wu["overhang"], wu["roof_west_y"] - 0.18)],
                             closed=True, facecolor=PAL["pendopo_tile_1"], edgecolor=PAL["pendopo_edge"], lw=0.9, zorder=7.9))
    draw_white_cross_fence_2d(ax4, fc["north_pillars_x"], gap=None, base_y=0.0, zorder=10.5)
    draw_badge(ax4, mcx, 12.15, "KB1", fontsize=5.0, bg="#065f46")
    draw_badge(ax4, 17.6, 3.45, "W1", fontsize=5.0, bg="#0369a1")
    draw_badge(ax4, 13.8, 4.60, "SR1", fontsize=5.0, bg="#2d6a4f")
    draw_badge(ax4, 1.5, 4.55, "MH1", fontsize=4.8, bg="#0f766e")

    # ------------------------------------------------------------------
    # BOTTOM DETAIL STRIP (4 zoomed architectural details from the photo & interior thumbnail!)
    # ------------------------------------------------------------------
    def detail_box(col_idx: int, title: str) -> plt.Axes:
        dax = fig.add_subplot(gs[2, col_idx])
        dax.set_facecolor("#fbfaf6")
        dax.set_xlim(0, 4.4)
        dax.set_ylim(0, 4.1)
        dax.set_xticks([])
        dax.set_yticks([])
        for sp in dax.spines.values():
            sp.set_edgecolor("#cbd5e1")
            sp.set_linewidth(1.0)
        dax.set_title(title, fontsize=7.8, fontweight="bold", color="#1e293b", pad=4)
        return dax

    # Detail A: Tall teak window + 3 vertical ventilation slots + glossy ceramic floor
    da = detail_box(0, "A. Detail Jendela Jati & 3 Ventilasi")
    da.add_patch(Rectangle((0, 0), 4.4, 0.45, facecolor=PAL["serambi_floor"], edgecolor=PAL["serambi_grout"], lw=0.7))
    da.add_patch(Rectangle((0, 0.45), 4.4, 3.65, facecolor=PAL["wall_white"], edgecolor="none"))
    da.add_patch(Rectangle((0, 0.45), 4.4, 0.22, facecolor="#d6d4cd", edgecolor="none"))
    draw_teak_window_2d(da, 0.85, 0.67, 2.70, 1.95, vents=True, zorder=5)
    da.annotate("3 lubang ventilasi vertikal sempit", xy=(2.20, 3.16), xytext=(2.20, 3.66),
                fontsize=5.2, ha="center", va="center", color="#334155", fontweight="bold",
                arrowprops=dict(arrowstyle="->", color="#475569", lw=0.8),
                bbox=dict(boxstyle="round,pad=0.10", facecolor="#f8fafc", edgecolor="#cbd5e1", lw=0.5))
    da.text(2.20, 0.21, "Lantai Keramik Putih-Krem Glossy", ha="center", va="center", fontsize=5.1, color="#475569", fontweight="bold")

    # Detail B: Teak main door + arched green-gold calligraphy/rooster ornament
    db = detail_box(1, "B. Pintu Jati & Ornamen Hijau-Emas")
    db.add_patch(Rectangle((0, 0), 4.4, 0.45, facecolor=PAL["serambi_floor"], edgecolor=PAL["serambi_grout"], lw=0.7))
    db.add_patch(Rectangle((0, 0.45), 4.4, 3.65, facecolor=PAL["wall_white"], edgecolor="none"))
    draw_main_door_2d(db, 1.35, 0.45, 1.70, 1.85, zorder=5)
    db.text(2.20, 3.66, "Ornamen Kaligrafi / Rooster Melengkung", ha="center", va="center",
            fontsize=5.0, color="#14532d", fontweight="bold",
            bbox=dict(boxstyle="round,pad=0.10", facecolor="#f0fdf4", edgecolor="#86efac", lw=0.5))
    db.text(2.20, 0.21, "Pintu Besar Kayu Jati Cokelat", ha="center", va="center", fontsize=5.1, color="#5c2b16", fontweight="bold")

    # Detail C: White geometric X-cross iron fence + hip-capped concrete pillars
    dc = detail_box(2, "C. Pagar Besi Putih Silang & Pilar")
    dc.add_patch(Rectangle((0, 0), 4.4, 0.68, facecolor=PAL["gravel_yard"], edgecolor="none"))
    draw_white_cross_fence_2d(dc, [0.55, 3.85], gap=None, base_y=0.68, zorder=5)
    dc.text(2.20, 3.40, "Pilar Beton Putih Bertopi Limas\n+ Besi Putih Motif Silang Geometris",
            ha="center", va="center", fontsize=5.1, color="#334155", fontweight="bold")
    dc.text(2.20, 0.31, "Plinth Beton Rendah (Bukan Tembok Tertutup)", ha="center", va="center", fontsize=4.9, color="#334155")

    # Detail D: Onion dome diamond emerald-white ceramic + white octagonal drum
    dd = detail_box(3, "D. Kubah Bawang Diamond & Drum")
    dd.set_facecolor("#e7f0f7")
    draw_onion_dome_2d(dd, 2.20, 0.48, 1.12, 0.90, 0.98, 1.40, zorder=5)
    dd.text(2.20, 0.20, "Leher Oktagonal Putih + Motif Diamond Hijau Emerald & Putih",
            ha="center", va="center", fontsize=4.75, color="#065f46", fontweight="bold")

    out_path = OUT_DIR / "masjid_darussalam_tampak_orthographic.png"
    fig.savefig(out_path, dpi=200)
    plt.close(fig)
    return out_path


# ==============================================================================
# 4. 3D ISOMETRIC RENDER (masjid_darussalam_3d_isometrik.png)
# ==============================================================================
def hex_to_rgb(h: str) -> np.ndarray:
    h = h.lstrip("#")
    return np.array([int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)], dtype=float) / 255.0


class Scene3D:
    """Right-handed world space: x=East, y=North (lot_d - z_south), z=Elevation."""

    def __init__(self, lot_d: float) -> None:
        self.lot_d = lot_d
        self.faces: list[tuple[np.ndarray, np.ndarray, str | None, float, float, int]] = []
        # Sun from South-East-High matching crisp tropical Street View light
        sun = np.array([0.48, -0.46, 0.75])
        self.sun_dir = sun / np.linalg.norm(sun)

    def wy(self, z_south: float) -> float:
        return self.lot_d - z_south

    def add_poly(self, pts: list[tuple[float, float, float]], color_hex: str,
                 edge_hex: str | None = None, lw: float = 0.22, alpha: float = 1.0,
                 layer: int = 1, shade: bool = True, spec_pow: float = 0.0, spec_amt: float = 0.0) -> None:
        arr = np.asarray(pts, dtype=float)
        rgb = hex_to_rgb(color_hex)
        if shade and len(arr) >= 3:
            v1 = arr[1] - arr[0]
            v2 = arr[2] - arr[0]
            n = np.cross(v1, v2)
            norm = np.linalg.norm(n)
            if norm > 1e-8:
                n = n / norm
                dot = float(abs(np.dot(n, self.sun_dir))) if layer == 0 else max(0.0, float(np.dot(n, self.sun_dir)))
                intensity = 0.60 + 0.40 * dot
                rgb = rgb * intensity
                if spec_pow > 0.0 and dot > 0.0:
                    rgb = rgb + (dot ** spec_pow) * spec_amt
                rgb = np.clip(rgb, 0.0, 1.0)
        self.faces.append((arr, rgb, edge_hex, lw, alpha, layer))

    def add_box(self, x1: float, x2: float, z1_s: float, z2_s: float,
                h1: float, h2: float, color: str, edge: str | None = "#475569",
                lw: float = 0.20, alpha: float = 1.0, layer: int = 1,
                top_color: str | None = None) -> None:
        ya = self.wy(z2_s)
        yb = self.wy(z1_s)
        xa, xb = min(x1, x2), max(x1, x2)
        p000, p100, p110, p010 = (xa, ya, h1), (xb, ya, h1), (xb, yb, h1), (xa, yb, h1)
        p001, p101, p111, p011 = (xa, ya, h2), (xb, ya, h2), (xb, yb, h2), (xa, yb, h2)
        self.add_poly([p000, p100, p101, p001], color, edge, lw, alpha, layer)
        self.add_poly([p110, p010, p011, p111], color, edge, lw, alpha, layer)
        self.add_poly([p100, p110, p111, p101], color, edge, lw, alpha, layer)
        self.add_poly([p010, p000, p001, p011], color, edge, lw, alpha, layer)
        self.add_poly([p001, p101, p111, p011], top_color or color, edge, lw, alpha, layer)

    def add_bar(self, p1: tuple[float, float, float], p2: tuple[float, float, float],
                thickness: float, color: str, edge: str | None = "#475569", lw: float = 0.14, layer: int = 1) -> None:
        """Render a slim structural bar between 3D world-space endpoints (x, y_world, z_elev)."""
        a, b = np.asarray(p1, dtype=float), np.asarray(p2, dtype=float)
        d = b - a
        ln = np.linalg.norm(d)
        if ln < 1e-6:
            return
        u = d / ln
        up = np.array([0.0, 0.0, 1.0]) if abs(u[2]) < 0.9 else np.array([1.0, 0.0, 0.0])
        v = np.cross(u, up); v /= np.linalg.norm(v)
        w = np.cross(u, v)
        ht = thickness / 2
        off = [v * ht + w * ht, -v * ht + w * ht, -v * ht - w * ht, v * ht - w * ht]
        for i in range(4):
            j = (i + 1) % 4
            self.add_poly([tuple(a + off[i]), tuple(b + off[i]), tuple(b + off[j]), tuple(a + off[j])],
                          color, edge, lw, layer=layer)

    def add_shadow_rect(self, x1: float, x2: float, z1_s: float, z2_s: float, h: float, base_z: float = 0.02) -> None:
        dx = -self.sun_dir[0] / self.sun_dir[2] * h * 0.42
        dy = -self.sun_dir[1] / self.sun_dir[2] * h * 0.42
        ya, yb = self.wy(z2_s), self.wy(z1_s)
        pts = [(x1 + dx, ya + dy, base_z), (x2 + dx, ya + dy, base_z),
               (x2 + dx, yb + dy, base_z), (x1 + dx, yb + dy, base_z)]
        self.add_poly(pts, "#1e293b", None, 0.0, alpha=0.14, layer=0, shade=False)

    def add_tiled_frustum_roof(self, x1: float, x2: float, z1_s: float, z2_s: float,
                               tx1: float, tx2: float, tz1_s: float, tz2_s: float,
                               eave_h: float, top_h: float, n_rows: int = 7, n_cols: int = 12, layer: int = 1) -> None:
        """Glazed green-white ceramic limas roof subdivided into subtle ceramic tile facets + white ridges."""
        ya, yb = self.wy(z2_s), self.wy(z1_s)
        tya, tyb = self.wy(tz2_s), self.wy(tz1_s)
        b_corners = [(x1, ya, eave_h), (x2, ya, eave_h), (x2, yb, eave_h), (x1, yb, eave_h)]
        t_corners = [(tx1, tya, top_h), (tx2, tya, top_h), (tx2, tyb, top_h), (tx1, tyb, top_h)]

        def lerp3(a, b, t):
            return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t)

        for face_i in range(4):
            fn = (face_i + 1) % 4
            b0, b1 = b_corners[face_i], b_corners[fn]
            t0, t1 = t_corners[face_i], t_corners[fn]
            for r in range(n_rows):
                v0, v1 = r / n_rows, (r + 1) / n_rows
                lb0, lb1 = lerp3(b0, t0, v0), lerp3(b1, t1, v0)
                lt0, lt1 = lerp3(b0, t0, v1), lerp3(b1, t1, v1)
                for c in range(n_cols):
                    u0, u1 = c / n_cols, (c + 1) / n_cols
                    p00, p10 = lerp3(lb0, lb1, u0), lerp3(lb0, lb1, u1)
                    p11, p01 = lerp3(lt0, lt1, u1), lerp3(lt0, lt1, u0)
                    mod = (r * 3 + c * 2 + face_i) % 7
                    if mod == 0:
                        col = PAL["roof_glazed_w"]
                    elif r % 3 == 0:
                        col = PAL["roof_glazed_g3"]
                    elif (r + c) % 2 == 0:
                        col = PAL["roof_glazed_g2"]
                    else:
                        col = PAL["roof_glazed_g1"]
                    self.add_poly([p00, p10, p11, p01], col, PAL["roof_glazed_edge"], 0.09,
                                  layer=layer, spec_pow=10, spec_amt=0.18)

            # White ceramic hip ridge cap
            self.add_bar(b0, t0, 0.17, PAL["roof_ridge"], "#64748b", 0.14, layer=layer)

    def add_octagonal_drum(self, cx: float, cz_s: float, r: float, h1: float, h2: float) -> None:
        cy = self.wy(cz_s)
        segs = 8
        ang_off = math.pi / 8
        ring1 = [(cx + math.cos(ang_off + 2 * math.pi * i / segs) * r,
                  cy + math.sin(ang_off + 2 * math.pi * i / segs) * r, h1) for i in range(segs)]
        ring2 = [(cx + math.cos(ang_off + 2 * math.pi * i / segs) * r,
                  cy + math.sin(ang_off + 2 * math.pi * i / segs) * r, h2) for i in range(segs)]
        for i in range(segs):
            j = (i + 1) % segs
            self.add_poly([ring1[i], ring1[j], ring2[j], ring2[i]],
                          PAL["drum_white"] if i % 2 == 0 else "#e6e7e0", "#475569", 0.22, layer=1)
        # Top cornice collar
        self.add_cylinder(cx, cz_s, r + 0.14, h2 - 0.18, h2 + 0.04, PAL["wall_pure"], segs=8, edge="#475569", layer=1, ang_off=ang_off)
        self.add_cylinder(cx, cz_s, r + 0.08, h1, h1 + 0.16, PAL["wall_pure"], segs=8, edge="#475569", layer=1, ang_off=ang_off)

    def add_cylinder(self, cx: float, cz_s: float, r: float, h1: float, h2: float,
                     color: str, segs: int = 12, edge: str | None = None, layer: int = 1, ang_off: float = 0.0) -> None:
        cy = self.wy(cz_s)
        r1 = [(cx + math.cos(ang_off + 2 * math.pi * i / segs) * r, cy + math.sin(ang_off + 2 * math.pi * i / segs) * r, h1) for i in range(segs)]
        r2 = [(cx + math.cos(ang_off + 2 * math.pi * i / segs) * r, cy + math.sin(ang_off + 2 * math.pi * i / segs) * r, h2) for i in range(segs)]
        for i in range(segs):
            j = (i + 1) % segs
            self.add_poly([r1[i], r1[j], r2[j], r2[i]], color, edge, 0.16 if edge else 0.0, layer=layer)
        self.add_poly(r2, color, edge, 0.16 if edge else 0.0, layer=layer)

    def add_pyramid_cap(self, cx: float, cz_s: float, hw: float, h1: float, h2: float, color: str) -> None:
        cy = self.wy(cz_s)
        b0, b1, b2, b3 = (cx - hw, cy - hw, h1), (cx + hw, cy - hw, h1), (cx + hw, cy + hw, h1), (cx - hw, cy + hw, h1)
        apex = (cx, cy, h2)
        for a, b in [(b0, b1), (b1, b2), (b2, b3), (b3, b0)]:
            self.add_poly([a, b, apex], color, "#475569", 0.20, layer=1)

    def add_diamond_onion_dome_3d(self, cx: float, cz_s: float, base_h: float, r: float, height: float,
                                  n_lat: int = 12, n_lon: int = 24) -> None:
        """Bulbous onion dome with TRUE 4-point diagonal DIAMOND emerald green & white ceramic tiles."""
        cy = self.wy(cz_s)

        def pt_on_dome(t: float, th: float) -> tuple[float, float, float]:
            t_c = max(0.0, min(1.0, t))
            phi = t_c * (math.pi / 2)
            rr = r * (0.87 + 0.16 * math.sin(t_c * math.pi * 0.90)) * (math.cos(phi) ** 0.78)
            zz = base_h + height * (math.sin(phi) ** 0.92)
            return (cx + rr * math.cos(th), cy + rr * math.sin(th), zz)

        # Solid emerald inner shell so zero seams leak between diamond tiles
        rings = [[pt_on_dome(i / n_lat, 2 * math.pi * j / n_lon) for j in range(n_lon)] for i in range(n_lat + 1)]
        for i in range(n_lat):
            for j in range(n_lon):
                jn = (j + 1) % n_lon
                self.add_poly([rings[i][j], rings[i][jn], rings[i + 1][jn], rings[i + 1][j]],
                              PAL["dome_emerald"], PAL["dome_edge"], 0.08, layer=1, spec_pow=8, spec_amt=0.18)

        # Overlay crisp TRUE diagonal white & emerald diamond facets around the bulbous curve!
        d_th = 2 * math.pi / n_lon
        for i in range(n_lat):
            tm = (i + 0.5) / n_lat
            t0 = max(0.0, (i - 0.02) / n_lat)
            t1 = min(1.0, (i + 1.02) / n_lat)
            th_shift = 0.5 * d_th if (i % 2 == 1) else 0.0
            for j in range(n_lon):
                th_m = j * d_th + th_shift
                p_bot = pt_on_dome(t0, th_m)
                p_right = pt_on_dome(tm, th_m + 0.48 * d_th)
                p_top = pt_on_dome(t1, th_m)
                p_left = pt_on_dome(tm, th_m - 0.48 * d_th)
                # Slightly offset outward along radial vector so diamonds render crisply over shell
                def bump(p):
                    dx, dy = p[0] - cx, p[1] - cy
                    rad = math.hypot(dx, dy)
                    if rad > 1e-4:
                        return (p[0] + dx / rad * 0.018, p[1] + dy / rad * 0.018, p[2] + 0.008)
                    return p
                self.add_poly([bump(p_bot), bump(p_right), bump(p_top), bump(p_left)],
                              PAL["dome_white"], PAL["dome_edge"], 0.09,
                              layer=1, spec_pow=10, spec_amt=0.22)

    def add_sphere_3d(self, cx: float, cz_s: float, base_h: float, r: float, h: float, color: str,
                      edge: str, n_lat: int = 5, n_lon: int = 10) -> None:
        cy = self.wy(cz_s)
        rings = []
        for i in range(n_lat + 1):
            phi = (i / n_lat) * math.pi
            rr = r * math.sin(phi)
            zz = base_h + h * (0.5 - 0.5 * math.cos(phi))
            rings.append([(cx + rr * math.cos(2 * math.pi * j / n_lon),
                           cy + rr * math.sin(2 * math.pi * j / n_lon), zz) for j in range(n_lon)])
        for i in range(n_lat):
            for j in range(n_lon):
                jn = (j + 1) % n_lon
                self.add_poly([rings[i][j], rings[i][jn], rings[i + 1][jn], rings[i + 1][j]],
                              color, edge, 0.10, layer=1)

    def add_teak_window_3d(self, face: str, u1: float, u2: float, coord: float, fy: float) -> None:
        """Tall rectangular teak-framed window + 3 narrow dark vertical ventilation slots above."""
        wb, wt = fy + 0.35, fy + 2.33
        if face == "south":
            self.add_box(u1, u2, coord - 0.02, coord + 0.07, wb, wt, PAL["teak_frame"], PAL["teak_dark"], 0.20)
            self.add_box(u1 + 0.10, u2 - 0.10, coord + 0.03, coord + 0.09, wb + 0.10, wt - 0.10, PAL["window_glass"], None, 0.0)
            for frac in [1 / 3, 2 / 3]:
                mx = u1 + (u2 - u1) * frac
                self.add_box(mx - 0.03, mx + 0.03, coord + 0.05, coord + 0.11, wb, wt, PAL["teak_frame"], None, 0.0)
            for frac in [1 / 6, 0.5, 5 / 6]:
                vx = u1 + (u2 - u1) * frac
                self.add_box(vx - 0.07, vx + 0.07, coord - 0.01, coord + 0.06, wt + 0.20, wt + 0.54, "#2f2b27", None, 0.0)
        elif face == "north":
            self.add_box(u1, u2, coord - 0.07, coord + 0.02, wb, wt, PAL["teak_frame"], PAL["teak_dark"], 0.20)
            self.add_box(u1 + 0.10, u2 - 0.10, coord - 0.09, coord - 0.03, wb + 0.10, wt - 0.10, PAL["window_glass"], None, 0.0)
            for frac in [1 / 3, 2 / 3]:
                mx = u1 + (u2 - u1) * frac
                self.add_box(mx - 0.03, mx + 0.03, coord - 0.11, coord - 0.05, wb, wt, PAL["teak_frame"], None, 0.0)
            for frac in [1 / 6, 0.5, 5 / 6]:
                vx = u1 + (u2 - u1) * frac
                self.add_box(vx - 0.07, vx + 0.07, coord - 0.06, coord + 0.01, wt + 0.20, wt + 0.54, "#2f2b27", None, 0.0)
        elif face == "east":
            self.add_box(coord - 0.02, coord + 0.07, u1, u2, wb, wt, PAL["teak_frame"], PAL["teak_dark"], 0.20)
            self.add_box(coord + 0.03, coord + 0.09, u1 + 0.10, u2 - 0.10, wb + 0.10, wt - 0.10, PAL["window_glass"], None, 0.0)
            for frac in [1 / 3, 2 / 3]:
                mz = u1 + (u2 - u1) * frac
                self.add_box(coord + 0.05, coord + 0.11, mz - 0.03, mz + 0.03, wb, wt, PAL["teak_frame"], None, 0.0)
            for frac in [1 / 6, 0.5, 5 / 6]:
                vz = u1 + (u2 - u1) * frac
                self.add_box(coord - 0.01, coord + 0.06, vz - 0.07, vz + 0.07, wt + 0.20, wt + 0.54, "#2f2b27", None, 0.0)
        elif face == "west":
            self.add_box(coord - 0.07, coord + 0.02, u1, u2, wb, wt, PAL["teak_frame"], PAL["teak_dark"], 0.20)
            self.add_box(coord - 0.09, coord - 0.03, u1 + 0.10, u2 - 0.10, wb + 0.10, wt - 0.10, PAL["window_glass"], None, 0.0)
            for frac in [1 / 3, 2 / 3]:
                mz = u1 + (u2 - u1) * frac
                self.add_box(coord - 0.11, coord - 0.05, mz - 0.03, mz + 0.03, wb, wt, PAL["teak_frame"], None, 0.0)
            for frac in [1 / 6, 0.5, 5 / 6]:
                vz = u1 + (u2 - u1) * frac
                self.add_box(coord - 0.06, coord + 0.01, vz - 0.07, vz + 0.07, wt + 0.20, wt + 0.54, "#2f2b27", None, 0.0)

    def add_fence_panel_x(self, xa: float, xb: float, z_s: float) -> None:
        fc = MASJID["fence"]
        self.add_box(xa, xb, z_s - 0.10, z_s + 0.10, 0.0, fc["plinth_h"], PAL["plinth_conc"], "#475569", 0.16)
        self.add_box(xa, xb, z_s - 0.11, z_s + 0.11, fc["plinth_h"], fc["plinth_h"] + 0.08, PAL["fence_wood_sill"], None, 0.0)
        y_w = self.wy(z_s)
        yb, yt = fc["rail_bot_y"], fc["rail_top_y"]
        self.add_bar((xa, y_w, yb), (xb, y_w, yb), 0.065, PAL["fence_white"], "#64748b", 0.10)
        self.add_bar((xa, y_w, yt), (xb, y_w, yt), 0.065, PAL["fence_white"], "#64748b", 0.10)
        self.add_bar((xa, y_w, (yb + yt) / 2), (xb, y_w, (yb + yt) / 2), 0.045, PAL["fence_white"], "#64748b", 0.08)
        xm = (xa + xb) / 2
        for s0, s1 in [(xa + 0.18, xm - 0.04), (xm + 0.04, xb - 0.18)]:
            self.add_bar((s0, y_w, yb), (s1, y_w, yt), 0.042, PAL["fence_white"], "#64748b", 0.08)
            self.add_bar((s0, y_w, yt), (s1, y_w, yb), 0.042, PAL["fence_white"], "#64748b", 0.08)

    def add_fence_panel_z(self, za: float, zb: float, x_w: float) -> None:
        fc = MASJID["fence"]
        self.add_box(x_w - 0.10, x_w + 0.10, za, zb, 0.0, fc["plinth_h"], PAL["plinth_conc"], "#475569", 0.16)
        ya, yb_w = self.wy(za), self.wy(zb)
        rb, rt = fc["rail_bot_y"], fc["rail_top_y"]
        self.add_bar((x_w, ya, rb), (x_w, yb_w, rb), 0.065, PAL["fence_white"], "#64748b", 0.10)
        self.add_bar((x_w, ya, rt), (x_w, yb_w, rt), 0.065, PAL["fence_white"], "#64748b", 0.10)
        ym = (ya + yb_w) / 2
        for s0, s1 in [(ya, ym), (ym, yb_w)]:
            self.add_bar((x_w, s0, rb), (x_w, s1, rt), 0.042, PAL["fence_white"], "#64748b", 0.08)
            self.add_bar((x_w, s0, rt), (x_w, s1, rb), 0.042, PAL["fence_white"], "#64748b", 0.08)

    def add_capped_pillar(self, cx: float, cz_s: float, h: float) -> None:
        self.add_box(cx - 0.19, cx + 0.19, cz_s - 0.19, cz_s + 0.19, 0.0, h, PAL["wall_pure"], "#475569", 0.22)
        self.add_pyramid_cap(cx, cz_s, 0.24, h, h + MASJID["fence"]["cap_h"], PAL["fence_cap"])

    def add_banana_tree(self, x: float, z_s: float, h: float) -> None:
        self.add_cylinder(x, z_s, 0.13, 0.0, h * 0.56, "#628c3a", segs=6, layer=1)
        tx, ty, tz = x, self.wy(z_s), h * 0.56
        for ang in range(0, 360, 52):
            rad = math.radians(ang)
            dx, dy = math.cos(rad) * 1.35, math.sin(rad) * 1.35
            px, py = -math.sin(rad) * 0.34, math.cos(rad) * 0.34
            self.add_poly([
                (tx, ty, tz),
                (tx + dx * 0.45 + px, ty + dy * 0.45 + py, tz + 0.68),
                (tx + dx, ty + dy, tz - 0.18),
                (tx + dx * 0.45 - px, ty + dy * 0.45 - py, tz + 0.68),
            ], PAL["banana_leaf"] if ang % 104 == 0 else PAL["banana_leaf_dk"], "#25571b", 0.16, layer=1)

    def add_coconut_tree(self, x: float, z_s: float, h: float, lean: float = 0.28) -> None:
        segs = 5
        for s in range(segs):
            f0, f1 = s / segs, (s + 1) / segs
            self.add_cylinder(x + f0 * lean, z_s + f0 * 0.18, 0.16 - f0 * 0.04,
                              f0 * h * 0.88, f1 * h * 0.88, PAL["coconut_trunk"], segs=7, layer=1)
        tx, ty, tz = x + lean, self.wy(z_s + 0.18), h * 0.88
        for ang in range(0, 360, 42):
            rad = math.radians(ang)
            dx, dy = math.cos(rad) * 1.75, math.sin(rad) * 1.75
            px, py = -math.sin(rad) * 0.22, math.cos(rad) * 0.22
            self.add_poly([
                (tx, ty, tz),
                (tx + dx * 0.5 + px, ty + dy * 0.5 + py, tz + 0.36),
                (tx + dx, ty + dy, tz - 0.52),
                (tx + dx * 0.5 - px, ty + dy * 0.5 - py, tz + 0.36),
            ], PAL["coconut_frond"], "#1e4016", 0.18, layer=1)

    def render_to_ax(self, ax: plt.Axes, elev: float, azim: float, title: str,
                     labels: list[tuple[float, float, float, str, str]]) -> None:
        el, az = math.radians(elev), math.radians(azim)
        cam_dir = np.array([math.cos(el) * math.cos(az), math.cos(el) * math.sin(az), math.sin(el)])

        def sort_key(item: tuple[np.ndarray, np.ndarray, str | None, float, float, int]) -> tuple[int, float]:
            pts, layer = item[0], item[5]
            return (layer, float(np.dot(pts.mean(axis=0), cam_dir)))

        sorted_faces = sorted(self.faces, key=sort_key)
        ax.computed_zorder = False
        ax.set_facecolor("#dfeaf4")

        for idx, (pts, rgb, edge, lw, alpha, _layer) in enumerate(sorted_faces):
            pc = Poly3DCollection([pts], facecolors=[rgb], edgecolors=[edge] if edge else ["none"],
                                  linewidths=lw, alpha=alpha, zorder=idx + 1)
            ax.add_collection3d(pc)

        ax.view_init(elev=elev, azim=azim)
        ax.set_xlim(-1.0, 20.6)
        ax.set_ylim(-2.6, self.lot_d + 1.2)
        ax.set_zlim(0.0, 12.2)
        ax.set_box_aspect((21.6, self.lot_d + 3.8, 12.2), zoom=1.24)
        ax.set_axis_off()
        ax.set_title(title, fontsize=10.6, fontweight="bold", color="#1e293b", pad=3)

        top_z = len(sorted_faces) + 100
        for x, z_s, h, code, bg in labels:
            ax.text(x, self.wy(z_s), h, code, ha="center", va="center",
                    fontsize=6.1, fontweight="bold", color="white", zorder=top_z,
                    bbox=dict(boxstyle="round,pad=0.18", facecolor=bg, edgecolor="white", lw=0.65))


def build_scene_3d() -> Scene3D:
    pl = MASJID["plot"]
    mh = MASJID["main_hall"]
    mr = MASJID["mihrab"]
    sr1 = MASJID["serambi_east"]
    sr2 = MASJID["serambi_south"]
    pd = MASJID["pendopo"]
    sb = MASJID["west_apron"]
    wu = MASJID["wudhu"]
    pk = MASJID["parking"]
    mn = MASJID["minaret"]
    gt = MASJID["gate"]
    sn = MASJID["sign"]
    gm = MASJID["gang"]
    fc = MASJID["fence"]

    fy = pl["floor_y"]
    sy = pl["serambi_y"]
    fz = pl["fence_z"]
    sc = Scene3D(pl["d"])

    # Pale grey gravel/concrete courtyard (layer 0)
    for gx in np.arange(0.0, pl["w"], 3.27):
        for gz in np.arange(0.0, pl["d"], 3.50):
            col = PAL["gravel_yard"] if (int(gx / 3.27) + int(gz / 3.50)) % 2 == 0 else PAL["gravel_alt"]
            sc.add_box(gx, min(pl["w"], gx + 3.27), gz, min(pl["d"], gz + 3.50), 0.0, 0.01, col, None, 0.0, layer=0)
    # Green garden edges
    sc.add_box(0.15, 10.6, 17.5, 20.8, 0.0, 0.03, PAL["grass"], "#5c7d41", 0.16, layer=0)
    sc.add_box(0.15, 1.5, 0.2, 17.2, 0.0, 0.03, PAL["grass"], "#5c7d41", 0.16, layer=0)
    sc.add_box(gm["x1"], gm["x2"], gm["z1"], gm["z2"], 0.0, 0.02, PAL["gang_asphalt"], "#475569", 0.2, layer=0)

    # Soft ground shadows
    sc.add_shadow_rect(mh["x1"], sr1["x2"], mh["z1"], sr2["z2"], mh["roof_eave_y"])
    sc.add_shadow_rect(pd["x1"], pd["x2"], pd["z1"], pd["z2"], pd["eave_y"])
    sc.add_shadow_rect(wu["x1"], wu["x2"], wu["z1"], wu["z2"], wu["roof_west_y"])

    # White geometric X-cross iron fence + hip-capped white concrete pillars!
    sp = fc["south_pillars_x"]
    sc.add_fence_panel_x(0.0, pd["x1"], fz)
    for i in range(len(sp) - 1):
        xa, xb = sp[i], sp[i + 1]
        if abs(xa - gt["x1"]) < 0.05 and abs(xb - gt["x2"]) < 0.05:
            continue
        sc.add_fence_panel_x(xa, xb, fz)
    for px in sp:
        ph = fc["pillar_h"] + (0.20 if abs(px - gt["x1"]) < 0.05 or abs(px - gt["x2"]) < 0.05 else 0.0)
        sc.add_capped_pillar(px, fz, ph)
    for i in range(len(fc["east_pillars_z"]) - 1):
        sc.add_fence_panel_z(fc["east_pillars_z"][i], fc["east_pillars_z"][i + 1], pl["w"])
    for pz in fc["east_pillars_z"]:
        sc.add_capped_pillar(pl["w"], pz, fc["pillar_h"])
    for i in range(len(fc["west_pillars_z"]) - 1):
        sc.add_fence_panel_z(fc["west_pillars_z"][i], fc["west_pillars_z"][i + 1], 0.0)
    for pz in fc["west_pillars_z"]:
        sc.add_capped_pillar(0.0, pz, fc["pillar_h"])
    for i in range(len(fc["north_pillars_x"]) - 1):
        sc.add_fence_panel_x(fc["north_pillars_x"][i], fc["north_pillars_x"][i + 1], 0.0)

    # Small modest signboard SN1 (East of open gate)
    sc.add_box(sn["x1"] + 0.2, sn["x1"] + 0.34, sn["z"] - 0.06, sn["z"] + 0.06, 0.0, sn["board_y1"], PAL["trim_green"], None, 0.0)
    sc.add_box(sn["x2"] - 0.34, sn["x2"] - 0.2, sn["z"] - 0.06, sn["z"] + 0.06, 0.0, sn["board_y1"], PAL["trim_green"], None, 0.0)
    sc.add_box(sn["x1"], sn["x2"], sn["z"] - 0.08, sn["z"] + 0.08, sn["board_y1"], sn["board_y2"], PAL["trim_green"], PAL["gold"], 0.32)

    # West walkway SB1
    sc.add_box(sb["x1"], sb["x2"], sb["z1"], sb["z2"], 0.0, sb["floor_y"], "#e6e7e2", "#94a3b8", 0.16)

    # Classical white colonnaded Serambi SR1 (East) & SR2 (South) — glossy white-cream ceramic tiles!
    sc.add_box(sr1["x1"], sr1["x2"], sr1["z1"], sr1["z2"], 0.0, sy, PAL["plinth_conc"], "#475569", 0.18, top_color=PAL["serambi_floor"])
    sc.add_box(sr2["x1"], sr2["x2"], sr2["z1"], sr2["z2"], 0.0, sy, PAL["plinth_conc"], "#475569", 0.18, top_color=PAL["serambi_floor"])
    for pz in sr1["pillars_z"]:
        sc.add_box(sr1["x2"] - 0.36, sr1["x2"] - 0.02, pz - 0.19, pz + 0.19, sy, sy + 0.26, PAL["wall_pure"], "#64748b", 0.18)
        sc.add_box(sr1["x2"] - 0.32, sr1["x2"] - 0.06, pz - 0.15, pz + 0.15, sy + 0.26, sr1["roof_y"] - 0.22, PAL["wall_pure"], "#64748b", 0.18)
        sc.add_box(sr1["x2"] - 0.38, sr1["x2"], pz - 0.21, pz + 0.21, sr1["roof_y"] - 0.22, sr1["roof_y"], PAL["wall_pure"], "#64748b", 0.18)
    for px in sr2["pillars_x"]:
        sc.add_box(px - 0.19, px + 0.19, sr2["z2"] - 0.36, sr2["z2"] - 0.02, sy, sy + 0.26, PAL["wall_pure"], "#64748b", 0.18)
        sc.add_box(px - 0.15, px + 0.15, sr2["z2"] - 0.32, sr2["z2"] - 0.06, sy + 0.26, sr2["roof_y"] - 0.22, PAL["wall_pure"], "#64748b", 0.18)
        sc.add_box(px - 0.21, px + 0.21, sr2["z2"] - 0.38, sr2["z2"], sr2["roof_y"] - 0.22, sr2["roof_y"], PAL["wall_pure"], "#64748b", 0.18)
    # Steps
    st1_z1, st1_z2 = sr1["steps_z"]
    for i in range(3):
        sc.add_box(sr1["x2"] + i * 0.28, sr1["x2"] + (i + 1) * 0.28, st1_z1, st1_z2, 0.0, sy * (1 - i * 0.32), PAL["step_concrete"], "#475569", 0.14)
    st2_x1, st2_x2 = sr2["steps_x"]
    for i in range(3):
        sc.add_box(st2_x1, st2_x2, sr2["z2"] + i * 0.28, sr2["z2"] + (i + 1) * 0.28, 0.0, sy * (1 - i * 0.32), PAL["step_concrete"], "#475569", 0.14)

    # Stepped classical white cornice around SR1 & SR2
    for z_step, ext, col in [
        ((sr1["roof_y"], sr1["roof_y"] + 0.18), 0.05, PAL["wall_shade"]),
        ((sr1["roof_y"] + 0.18, sr1["roof_y"] + 0.36), 0.16, PAL["wall_pure"]),
        ((sr1["roof_y"] + 0.36, sr1["roof_top_y"]), 0.28, PAL["wall_pure"]),
    ]:
        sc.add_box(sr1["x1"], sr1["x2"] + ext, sr1["z1"] - ext, sr1["z2"] + ext, z_step[0], z_step[1], col, "#475569", 0.22, top_color="#f7f7f4")
        sc.add_box(sr2["x1"] - 0.05, sr2["x2"] + ext, sr2["z1"], sr2["z2"] + ext, z_step[0], z_step[1], col, "#475569", 0.22, top_color="#f7f7f4")

    # PD1: SW Wooden Pendopo / Pelana Genteng Tanah Liat Cokelat!
    sc.add_box(pd["x1"], pd["x2"], pd["z1"], pd["z2"], 0.0, pl["pendopo_y"], PAL["plinth_conc"], "#475569", 0.18, top_color="#d8d1c7")
    # Low green-gray side wall on West + jade rear side panel!
    sc.add_box(pd["x1"], pd["x1"] + 0.20, pd["z1"] + 0.2, pd["z2"] - 0.2, pl["pendopo_y"], pd["side_wall_h"], PAL["pendopo_wall_gray"], "#334155", 0.20)
    sc.add_box(pd["x1"], pd["x1"] + 0.22, pd["back_jade_z"][0], pd["back_jade_z"][1], pl["pendopo_y"], pd["eave_y"], PAL["pendopo_wall_jade"], "#14532d", 0.20)
    # Timber posts
    for pz in pd["posts_z"]:
        sc.add_box(pd["x1"] + 0.04, pd["x1"] + 0.22, pz - 0.09, pz + 0.09, pl["pendopo_y"], pd["eave_y"], PAL["pendopo_wood"], PAL["pendopo_edge"], 0.16)
        sc.add_box(pd["x2"] - 0.22, pd["x2"] - 0.04, pz - 0.09, pz + 0.09, pl["pendopo_y"], pd["eave_y"], PAL["pendopo_wood"], PAL["pendopo_edge"], 0.16)
    # Pitched brown clay-tile gable roof (subdivided rows for weathered terracotta look!)
    pcx = (pd["x1"] + pd["x2"]) / 2
    pza, pzb = pd["z1"], pd["z2"] + pd["overhang_z"]
    px_l, px_r = pd["x1"] - pd["overhang_x"], pd["x2"] + 0.18
    ya_p, yb_p = sc.wy(pzb), sc.wy(pza)
    n_pr, n_pc = 5, 6
    for side_x in [px_l, px_r]:
        for r in range(n_pr):
            t0, t1 = r / n_pr, (r + 1) / n_pr
            xa0 = side_x + (pcx - side_x) * t0
            xa1 = side_x + (pcx - side_x) * t1
            zz0 = pd["eave_y"] + (pd["ridge_y"] - pd["eave_y"]) * t0
            zz1 = pd["eave_y"] + (pd["ridge_y"] - pd["eave_y"]) * t1
            for c in range(n_pc):
                s0, s1 = c / n_pc, (c + 1) / n_pc
                yy0 = ya_p + (yb_p - ya_p) * s0
                yy1 = ya_p + (yb_p - ya_p) * s1
                col = [PAL["pendopo_tile_1"], PAL["pendopo_tile_2"], PAL["pendopo_tile_3"]][(r + c) % 3]
                if side_x < pcx:
                    sc.add_poly([(xa0, yy0, zz0), (xa0, yy1, zz0), (xa1, yy1, zz1), (xa1, yy0, zz1)], col, PAL["pendopo_edge"], 0.15)
                else:
                    sc.add_poly([(xa0, yy1, zz0), (xa0, yy0, zz0), (xa1, yy0, zz1), (xa1, yy1, zz1)], col, PAL["pendopo_edge"], 0.15)
    # Dark ridge cap + EXPOSED WOODEN TRUSS (kuda-kuda) on South gable end!
    sc.add_bar((pcx, ya_p, pd["ridge_y"] + 0.04), (pcx, yb_p, pd["ridge_y"] + 0.04), 0.16, PAL["pendopo_edge"], None, 0.0)
    sc.add_poly([(px_l + 0.14, ya_p + 0.08, pd["eave_y"]), (pcx, ya_p + 0.08, pd["ridge_y"] - 0.16), (px_r - 0.14, ya_p + 0.08, pd["eave_y"])],
                "#3b2a1f", None, 0.0)
    sc.add_bar((px_l + 0.08, ya_p + 0.02, pd["eave_y"]), (px_r - 0.08, ya_p + 0.02, pd["eave_y"]), 0.14, PAL["pendopo_wood_lt"], PAL["pendopo_edge"], 0.12)
    sc.add_bar((pcx, ya_p + 0.02, pd["eave_y"]), (pcx, ya_p + 0.02, pd["ridge_y"] - 0.12), 0.13, PAL["pendopo_wood_lt"], PAL["pendopo_edge"], 0.12)
    for sx in [pd["x1"] + 0.55, pd["x2"] - 0.55]:
        sc.add_bar((pcx, ya_p + 0.02, pd["eave_y"] + 0.04), (sx, ya_p + 0.02, pd["eave_y"] + 0.86), 0.10, PAL["pendopo_wood_lt"], None, 0.0)
        sc.add_bar((sx, ya_p + 0.02, pd["eave_y"]), (sx, ya_p + 0.02, pd["eave_y"] + 0.86), 0.09, PAL["pendopo_wood_lt"], None, 0.0)

    # Main hall M1
    sc.add_box(mh["x1"], mh["x2"], mh["z1"], mh["z2"], 0.0, fy, PAL["plinth_conc"], "#475569", 0.20)
    sc.add_box(mh["x1"], mh["x2"], mh["z1"], mh["z2"], fy, fy + mh["wall_h"], PAL["wall_white"], PAL["wall_outline"], 0.26)

    # Teak double doors + green-gold arched calligraphy/rooster transom
    ed1, ed2 = mh["east_door_z"]
    sc.add_box(mh["x2"] - 0.02, mh["x2"] + 0.08, ed1, ed2, fy, fy + 2.38, PAL["teak_door"], PAL["teak_dark"], 0.22)
    sc.add_box(mh["x2"] - 0.01, mh["x2"] + 0.07, ed1 + 0.10, ed2 - 0.10, fy + 2.38, fy + 3.00, PAL["ornament_green"], PAL["ornament_gold"], 0.42)
    sd1, sd2 = mh["south_door_x"]
    sc.add_box(sd1, sd2, mh["z2"] - 0.02, mh["z2"] + 0.08, fy, fy + 2.38, PAL["teak_door"], PAL["teak_dark"], 0.22)
    sc.add_box(sd1 + 0.10, sd2 - 0.10, mh["z2"] - 0.01, mh["z2"] + 0.07, fy + 2.38, fy + 3.00, PAL["ornament_green"], PAL["ornament_gold"], 0.42)

    # Tall rectangular teak-framed windows + 3 vertical vent slots!
    for wx1, wx2 in mh["north_windows_x"]:
        sc.add_teak_window_3d("north", wx1, wx2, mh["z1"], fy)
    for wx1, wx2 in mh["south_windows_x"]:
        sc.add_teak_window_3d("south", wx1, wx2, mh["z2"], fy)
    for wz1, wz2 in mh["east_windows_z"]:
        sc.add_teak_window_3d("east", wz1, wz2, mh["x2"], fy)
    for wz1, wz2 in mh["west_windows_z"]:
        sc.add_teak_window_3d("west", wz1, wz2, mh["x1"], fy)

    # Mihrab MH1 (West)
    sc.add_box(mr["x1"], mr["x2"], mr["z1"], mr["z2"], 0.0, fy, PAL["plinth_conc"], "#475569", 0.20)
    sc.add_box(mr["x1"], mr["x2"], mr["z1"], mr["z2"], fy, fy + mr["wall_h"], PAL["wall_white"], "#475569", 0.25)
    sc.add_box(mr["x1"] - 0.18, mr["x2"] + 0.02, mr["z1"] - 0.18, mr["z2"] + 0.18, mr["roof_top_y"] - 0.32, mr["roof_top_y"],
               PAL["wall_pure"], "#475569", 0.25, top_color="#f7f7f4")
    sc.add_teak_window_3d("west", 6.20, 7.40, mr["x1"], fy + 0.25)

    # Single-tier glazed green-white ceramic limas roof + white octagonal drum + DIAMOND ONION DOME!
    mcx, mcz = (mh["x1"] + mh["x2"]) / 2, (mh["z1"] + mh["z2"]) / 2
    ov = mh["roof_overhang"]
    top_hw = mh["drum_r"] * 0.96
    # Cornice trim collar just under roof eave
    sc.add_box(mh["x1"] - ov * 0.65, mh["x2"] + ov * 0.65, mh["z1"] - ov * 0.65, mh["z2"] + ov * 0.65,
               mh["cornice_bot_y"] + 0.18, mh["roof_eave_y"], PAL["wall_pure"], "#475569", 0.22)
    sc.add_tiled_frustum_roof(
        mh["x1"] - ov, mh["x2"] + ov, mh["z1"] - ov, mh["z2"] + ov,
        mcx - top_hw, mcx + top_hw, mcz - top_hw, mcz + top_hw,
        mh["roof_eave_y"], mh["roof_top_y"], n_rows=9, n_cols=16, layer=1,
    )
    sc.add_octagonal_drum(mcx, mcz, mh["drum_r"], mh["drum_base_y"], mh["drum_top_y"])
    sc.add_diamond_onion_dome_3d(mcx, mcz, mh["drum_top_y"], mh["dome_r"], mh["dome_h"], n_lat=10, n_lon=20)

    # Gold finial spire
    top_dome = mh["drum_top_y"] + mh["dome_h"]
    sc.add_cylinder(mcx, mcz, 0.055, top_dome - 0.05, mh["finial_top_y"] - 0.20, PAL["gold"], segs=6)
    sc.add_sphere_3d(mcx, mcz, top_dome + 0.12, 0.16, 0.26, PAL["gold"], "#92400e", 4, 8)
    sc.add_sphere_3d(mcx, mcz, top_dome + 0.48, 0.11, 0.18, PAL["gold"], "#92400e", 4, 8)
    sc.add_sphere_3d(mcx, mcz, mh["finial_top_y"] - 0.34, 0.18, 0.32, PAL["gold"], "#92400e", 4, 8)

    # Wudhu & WC W1
    sc.add_box(wu["x1"], wu["x2"], wu["z1"], wu["z2"], 0.0, wu["wall_h"], PAL["wall_white"], "#475569", 0.24)
    sc.add_box(wu["x1"] - 0.03, wu["x2"] + 0.03, wu["z1"] - 0.03, wu["z2"] + 0.03, 0.0, 0.90, PAL["wudhu_tile"], "#0284c7", 0.16)
    xa, xb = wu["x1"] - wu["overhang"], wu["x2"] + wu["overhang"]
    ya, yb = sc.wy(wu["z2"] + wu["overhang"]), sc.wy(wu["z1"] - wu["overhang"])
    sc.add_poly([(xa, ya, wu["roof_west_y"]), (xb, ya, wu["roof_east_y"]),
                 (xb, yb, wu["roof_east_y"]), (xa, yb, wu["roof_west_y"])],
                PAL["pendopo_tile_1"], PAL["pendopo_edge"], 0.26)

    # Slender white toa speaker pole MN1 (NW)
    sc.add_box(mn["cx"] - 0.24, mn["cx"] + 0.24, mn["cz"] - 0.24, mn["cz"] + 0.24, 0.0, 0.72, PAL["wall_pure"], "#475569", 0.20)
    for h0, h1 in [(0.72, 2.7), (2.7, 4.7), (4.7, 6.7), (6.7, mn["shaft_h"])]:
        sc.add_cylinder(mn["cx"], mn["cz"], 0.095, h0, h1, "#ffffff", segs=8, edge="#64748b")
    sc.add_box(mn["cx"] - 0.34, mn["cx"] + 0.34, mn["cz"] - 0.34, mn["cz"] + 0.34, mn["shaft_h"], mn["shaft_h"] + 0.16, "#e2e8f0", "#475569", 0.18)
    for dx, dz in [(0.34, 0), (-0.34, 0), (0, 0.34), (0, -0.34)]:
        sc.add_box(mn["cx"] + dx - 0.12, mn["cx"] + dx + 0.12, mn["cz"] + dz - 0.12, mn["cz"] + dz + 0.12,
                   mn["shaft_h"] + 0.20, mn["shaft_h"] + 0.44, PAL["silver"], "#334155", 0.16)
    sc.add_cylinder(mn["cx"], mn["cz"], 0.04, mn["shaft_h"] + 0.16, mn["top_y"], "#64748b", segs=6)

    # Parked scooters P1
    for sco in pk["scooters"]:
        sc.add_box(sco["x"] - 0.56, sco["x"] + 0.56, sco["z"] - 0.20, sco["z"] + 0.20, 0.22, 0.76, sco["color"], "#1e293b", 0.18)
        sc.add_box(sco["x"] - 0.30, sco["x"] + 0.26, sco["z"] - 0.17, sco["z"] + 0.17, 0.76, 0.86, "#1f2937", None, 0.0)
        sc.add_box(sco["x"] + 0.34, sco["x"] + 0.50, sco["z"] - 0.24, sco["z"] + 0.24, 0.84, 1.02, "#334155", None, 0.0)

    # Shrubs, Banana trees, Coconut palms & Shade trees
    for sx, sz, sr in MASJID["shrubs"]:
        sc.add_cylinder(sx, sz, sr, 0.0, 0.56, PAL["shrub"], segs=8)
    for tr in MASJID["trees"]:
        if tr["kind"] == "banana":
            sc.add_banana_tree(tr["x"], tr["z"], tr["h"])
        elif tr["kind"] == "coconut":
            sc.add_coconut_tree(tr["x"], tr["z"], tr["h"])
        else:
            sc.add_cylinder(tr["x"], tr["z"], 0.19, 0.0, tr["h"] * 0.48, PAL["coconut_trunk"], segs=7)
            sc.add_sphere_3d(tr["x"], tr["z"], tr["h"] * 0.38, tr["r"], tr["h"] * 0.55, PAL["shade_foliage"], "#1f4219", 5, 10)

    return sc


def render_3d_isometrik() -> Path:
    sc = build_scene_3d()
    fig = plt.figure(figsize=(16.4, 8.4), dpi=200, facecolor="#f8f6f0")
    fig.subplots_adjust(left=0.018, right=0.982, top=0.86, bottom=0.035, wspace=0.035)

    fig.suptitle(
        "RENDER 3D ISOMETRIK — MASJID DARUSSALAM (SESUAI FOTO STREET VIEW)",
        fontsize=14.6, fontweight="bold", color="#1b2430", y=0.952,
    )
    fig.text(
        0.5, 0.910,
        f"Skala 1 m = {STUDS_PER_METER:.2f} studs ({SCALE_STATUS})  •  "
        f"Atap Limas Keramik Hijau-Putih + Kubah Bawang Diamond + Pendopo Genteng Cokelat + Pagar Besi Putih Silang",
        ha="center", va="center", fontsize=8.3, color="#475569",
    )

    # View 1: Low-angle Southeast / South-Southeast Street View match!
    ax1 = fig.add_subplot(1, 2, 1, projection="3d")
    labels_se = [
        (7.4, 6.8, 12.1, "KB1: Kubah Diamond", "#065f46"),
        (3.9, 14.6, 4.95, "PD1: Pendopo", "#9a3412"),
        (10.5, 13.8, 4.90, "SR2: Serambi", "#2d6a4f"),
        (17.6, 3.6, 3.95, "W1: Wudhu/WC", "#0369a1"),
        (13.4, 17.2, 2.55, "GB1: Gerbang Terbuka", "#15803d"),
        (1.35, 1.25, 10.1, "MN1: Toa", "#475569"),
    ]
    sc.render_to_ax(ax1, elev=21, azim=-115,
                    title="1. Sudut Selatan-Tenggara (Perspektif Mirip Street View)", labels=labels_se)

    # View 2: Northwest / Qibla overview (azim=150 separates slender toa pole clearly from dome!)
    ax2 = fig.add_subplot(1, 2, 2, projection="3d")
    labels_nw = [
        (7.4, 6.8, 12.2, "KB1: Kubah Diamond", "#065f46"),
        (1.4, 6.8, 4.85, "MH1: Mihrab", "#0f766e"),
        (3.9, 14.6, 4.95, "PD1: Pendopo", "#9a3412"),
        (17.6, 3.6, 3.95, "W1: Wudhu/WC", "#0369a1"),
        (1.35, 1.25, 10.1, "MN1: Toa", "#475569"),
    ]
    sc.render_to_ax(ax2, elev=26, azim=152,
                    title="2. Sudut Barat-Laut / Kiblat (Mihrab, Atap & Sisi Pendopo)", labels=labels_nw)

    out_path = OUT_DIR / "masjid_darussalam_3d_isometrik.png"
    fig.savefig(out_path, dpi=200)
    plt.close(fig)
    return out_path


def print_summary() -> None:
    mh = MASJID["main_hall"]
    mr = MASJID["mihrab"]
    sr1 = MASJID["serambi_east"]
    sr2 = MASJID["serambi_south"]
    pd = MASJID["pendopo"]
    wu = MASJID["wudhu"]
    pl = MASJID["plot"]
    print(f"Skala: 1 m = {STUDS_PER_METER:.2f} studs ({SCALE_STATUS})")
    items = [
        ("Halaman (plot)", pl["w"], pl["d"], None),
        ("Ruang Shalat (M1)", mh["x2"] - mh["x1"], mh["z2"] - mh["z1"], mh["wall_h"]),
        ("Mihrab (MH1)", mr["x2"] - mr["x1"], mr["z2"] - mr["z1"], mr["wall_h"]),
        ("Serambi Timur (SR1)", sr1["x2"] - sr1["x1"], sr1["z2"] - sr1["z1"], sr1["roof_top_y"]),
        ("Serambi Selatan Klasik (SR2)", sr2["x2"] - sr2["x1"], sr2["z2"] - sr2["z1"], sr2["roof_top_y"]),
        ("Pendopo Pelana Cokelat (PD1)", pd["x2"] - pd["x1"], pd["z2"] - pd["z1"], pd["ridge_y"]),
        ("Wudhu & WC (W1)", wu["x2"] - wu["x1"], wu["z2"] - wu["z1"], wu["wall_h"]),
        ("Kubah Bawang Diamond (KB1)", mh["dome_r"] * 2, mh["dome_r"] * 2, mh["dome_h"]),
    ]
    for name, w, d, h in items:
        if h is None:
            print(f"  - {name}: {w:.2f} x {d:.2f} m ({m2s(w):.2f} x {m2s(d):.2f} studs)")
        else:
            print(f"  - {name}: {w:.2f} x {d:.2f} x {h:.2f} m ({m2s(w):.2f} x {m2s(d):.2f} x {m2s(h):.2f} studs)")


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    p1 = render_vs_satelit()
    p2 = render_denah()
    p3 = render_orthographic()
    p4 = render_3d_isometrik()
    print("Generated:")
    for p in (p1, p2, p3, p4):
        print(f"  OK {p}")
    print_summary()


if __name__ == "__main__":
    main()
