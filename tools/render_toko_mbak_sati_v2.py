#!/usr/bin/env python3
"""Architectural blueprint, satellite overlay & 3D isometric renderer for
Toko Mbak Sati v2 (Street-View Authentic Revision — 6 Kios Bays + Teh Idaman).

Sources & locked parameters:
  - docs/references/rencana_map_cimpon/satelit_registration.json
  - data/map/scale_config.json (4.25 studs/m)
  - 4 Google Street View photographs (Poncosari-Kretek & Gang Masjid)
  - assets/generated_2d/banners_dan_papan/papan_toko_mbak_sati.png (exact 2:1 ref)

Outputs 4 high-resolution PNGs into docs/references/rencana_map_cimpon/:
  1. toko_sati_v2_vs_satelit.png
  2. toko_sati_v2_denah.png
  3. toko_sati_v2_tampak_orthographic.png
  4. toko_sati_v2_3d_isometrik.png

World Coordinate Convention (+X=Timur, +Z=Selatan, -Z=Utara, +Y=Elevasi m):
  - Jl. Samas Kretek (J1): South (Z=96.4..102.8 m)
  - Gang Masjid (GM1) & Selokan Barat (SL1): West edge
  - Deretan 6 Kios (K1..K6, total 18.8 m at X=63.4..82.2 m, Z=87.6..91.6 m):
      K1 (3.6 m): Toko Mbak Sati 1 (terhubung dalam ke K2 & K3)
      K2 (3.6 m): Toko Mbak Sati 2 (terhubung dalam ke K1 & K3)
      K3 (2.9 m): Toko Mbak Sati 3 (direnovasi & digabung ke K1-K2; sangkar burung)
      K4 (2.9 m): Gudang
      K5 (2.9 m): Puri Laundry (+ rak jemuran stainless & papan kuning berdiri)
      K6 (2.9 m): Kosongan / ex. Praktik Dokter Hewan Drh. Septi (tertutup + plang putih)
  - Pelataran Depan SW: Booth Teh Idaman (TI) kontainer hijau + kanopi baja hitam
    terbuka + A-frame "CUP JUMBO 3.000" + lampu jalan sudut (LP1)
  - Rumah Utama (R1): dinding semen abu-abu, genteng cokelat, kanopi asbes miring
    kecil & pagar besi hitam sepanjang Gang Masjid
  - Sayap Timur (R2): atap seng/asbes abu-abu (strip seng terang di utara)
  - Latar Belakang Utara (L1): Gazebo (G1), Kandang Ayam (KA1), Sumur (S1), Jemuran (JM1)

Usage:
    python tools/render_toko_mbak_sati_v2.py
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
from matplotlib.patches import Circle, FancyBboxPatch, Polygon as MplPolygon, Rectangle, Wedge
from mpl_toolkits.mplot3d.art3d import Poly3DCollection
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SAT_REG_PATH = ROOT / "docs" / "references" / "rencana_map_cimpon" / "satelit_registration.json"
SCALE_CONFIG_PATH = ROOT / "data" / "map" / "scale_config.json"
SIGN_IMAGE_PATH = ROOT / "assets" / "generated_2d" / "banners_dan_papan" / "papan_toko_mbak_sati.png"
OUT_DIR = ROOT / "docs" / "references" / "rencana_map_cimpon"

with SAT_REG_PATH.open("r", encoding="utf-8") as _f:
    SAT_REG: dict[str, Any] = json.load(_f)
with SCALE_CONFIG_PATH.open("r", encoding="utf-8") as _f:
    SCALE_CFG: dict[str, Any] = json.load(_f)

STUDS_PER_METER = float(SCALE_CFG["studs_per_meter"])
SCALE_STATUS = str(SCALE_CFG.get("status", "locked"))
SAT_PPM = float(SAT_REG["new_pixels_per_meter"])
SAT_EXTENT = SAT_REG["new_extent_meters"]
RED_CIRCLE_M = SAT_REG["red_circle_meters"]


def m2s(m: float) -> float:
    return m * STUDS_PER_METER


# ==============================================================================
# PARAMETRIC LAYOUT (World meters: +X=Timur, +Z=Selatan, -Z=Utara)
# ==============================================================================
def _build_kios_bays() -> list[dict[str, Any]]:
    specs = [
        ("K1", 3.6, "Toko Mbak Sati 1", "toko", "open", "#fef3c7", "#92400e"),
        ("K2", 3.6, "Toko Mbak Sati 2", "toko", "open", "#fef3c7", "#92400e"),
        ("K3", 2.9, "Toko Mbak Sati 3", "toko", "half", "#fef3c7", "#92400e"),
        ("K4", 2.9, "Gudang", "gudang", "half", "#e2e8f0", "#334155"),
        ("K5", 2.9, "Puri Laundry", "laundry", "half", "#dbeafe", "#1d4ed8"),
        ("K6", 2.9, "Kosongan /\nex. Drh. Septi", "vet", "closed", "#fee2e2", "#991b1b"),
    ]
    bays: list[dict[str, Any]] = []
    cur_x = 63.4
    for code, width, label, kind, gate_state, tint, badge_bg in specs:
        bays.append({
            "code": code,
            "x1": round(cur_x, 3),
            "x2": round(cur_x + width, 3),
            "width": width,
            "label": label,
            "kind": kind,
            "gate_state": gate_state,
            "tint": tint,
            "badge_bg": badge_bg,
        })
        cur_x = round(cur_x + width, 3)
    return bays


KIOS_BAYS = _build_kios_bays()  # Total: 63.4 .. 82.2 (18.8 m)

LAYOUT: dict[str, Any] = {
    "plot": {
        "x1": 63.4,
        "x2": 82.2,
        "z1": 66.2,
        "z2": 96.4,
        "road_y": 0.40,
        "apron_y": 0.42,
        "yard_y": 0.00,
        "floor_y": 0.55,
    },
    # Jl. Samas Kretek (selatan)
    "road": {
        "x1": 50.0,
        "x2": 90.0,
        "z1": 96.4,
        "z2": 102.8,
        "code": "J1",
        "name": "Jl. Samas Kretek",
    },
    # Gang Masjid (barat, lurus sepanjang kios & sedikit miring NNE mengikuti satelit)
    "gang_masjid": {
        "poly": [(59.4, 96.4), (62.8, 96.4), (63.1, 87.6), (63.6, 76.0), (64.4, 65.0), (61.2, 65.0), (60.4, 76.0), (59.8, 87.6)],
        "code": "GM1",
        "name": "Gang Masjid",
    },
    # Selokan beton barat di tepi Gang Masjid (terlihat jelas di Foto 2, 3, 4)
    "ditch": {
        "poly": [(62.8, 96.4), (63.4, 96.4), (63.4, 87.6), (64.2, 76.0), (64.9, 65.0), (64.4, 65.0), (63.6, 76.0), (63.1, 87.6)],
        "code": "SL1",
        "culvert_z": (95.4, 96.4),
    },
    # Lampu jalan sudut barat-daya (Foto 2)
    "streetlight": {
        "x": 63.18,
        "z": 95.85,
        "h": 4.90,
        "code": "LP1",
    },
    # Pelataran beton depan / parkir (Z=93.4..96.4, kedalaman 3.0 m)
    "front_apron": {
        "x1": 63.4,
        "x2": 82.2,
        "z1": 93.4,
        "z2": 96.4,
        "code": "AP1",
    },
    # T1: Teras depan & atap asbes gelombang miring (seluruh 6 pintu kios)
    "terrace": {
        "x1": 63.4,
        "x2": 82.2,
        "z1": 91.6,
        "z2": 93.4,
        "eave_front_y": 2.95,
        "eave_back_y": 3.45,
        "pillar_w": 0.30,
        "arch_r": 0.34,
        "code": "T1",
    },
    # Deretan 6 pintu kios (total 18.8 m)
    "kios": {
        "x1": 63.4,
        "x2": 82.2,
        "z1": 87.6,
        "z2": 91.6,
        "wall_h": 2.90,       # tinggi dinding dari floor_y=0.55 ke 3.45 m
        "door_top_y": 2.85,   # puncak bukaan lengkung folding gate
        "bays": KIOS_BAYS,
        "code": "K1–K6",
        # Parapet tembok beton bertangga abu-abu berlumut di belakang atap asbes
        "parapet_z1": 91.32,
        "parapet_z2": 91.62,
        "parapet_steps": [
            (63.4, 69.8, 3.90),   # K1–K2 rendah
            (69.8, 73.2, 4.42),   # K3 naik tingkat 1
            (73.2, 75.8, 4.86),   # K4 naik tingkat 2
            (75.8, 79.4, 5.26),   # K5 puncak tertinggi
            (79.4, 80.9, 4.72),   # K6 turun tingkat 1
            (80.9, 82.2, 4.18),   # K6 tepi timur
        ],
        # Ornamen ventilasi bulat pada parapet (terlihat di Foto 1)
        "parapet_vents": [
            {"x": 71.50, "y": 4.00, "r": 0.21},
            {"x": 77.60, "y": 4.72, "r": 0.23},
        ],
        # Interior props Toko Mbak Sati (K1-K2-K3 tergabung!)
        "cashier": {"x1": 64.1, "x2": 66.2, "z1": 89.4, "z2": 90.1, "code": "KS"},
        "etalase": {"x1": 63.9, "x2": 66.5, "z1": 90.75, "z2": 91.32, "code": "ET"},
        "rack_k2": {"x1": 67.6, "x2": 70.0, "z1": 88.0, "z2": 88.55},
        "freezer_k3": {"x1": 71.8, "x2": 73.1, "z1": 88.1, "z2": 89.1},
        "fridge_k2": {"x1": 67.4, "x2": 68.2, "z1": 90.3, "z2": 91.1},
        "sacks_k1": {"x1": 63.8, "x2": 65.1, "z1": 88.0, "z2": 88.9},
        "rack_k4": {"x1": 73.9, "x2": 76.0, "z1": 88.0, "z2": 88.8},
        "chest_k4": {"x1": 74.2, "x2": 75.5, "z1": 90.7, "z2": 91.35},
        "washer_k5": [{"x": 76.8, "z": 88.3}, {"x": 77.7, "z": 88.3}],
        "counter_k5": {"x1": 78.2, "x2": 79.0, "z1": 89.2, "z2": 90.8},
        "door_to_house": {"x1": 69.2, "x2": 70.2},  # akses dalam K2 -> R1
        "door_to_gudang": {"x1": 74.4, "x2": 75.3}, # akses K4 -> R2-GD
    },
    # TI: Booth kontainer hijau "TEH IDAMAN" + kanopi rangka besi hitam terbuka (Foto 1 & 2)
    "teh_idaman": {
        "x1": 63.85,
        "x2": 66.25,
        "z1": 93.75,
        "z2": 95.15,
        "base_y": 0.42,
        "booth_h": 2.15,
        "header_h": 0.48,
        "canopy_x1": 63.45,
        "canopy_x2": 67.65,
        "canopy_z1": 93.05,
        "canopy_z2": 95.75,
        "canopy_front_y": 2.75,
        "canopy_back_y": 3.05,
        "aframe": {"x": 66.48, "z": 95.05, "w": 0.68, "d": 0.56, "h": 1.18, "label": "CUP JUMBO\n3.000"},
        "planter_wall": {"x1": 63.40, "x2": 63.68, "z1": 93.35, "z2": 95.60, "h": 1.10},
        "hanging_cages": [(67.05, 94.0), (67.35, 94.55), (67.10, 95.05)],
        "code": "TI",
    },
    # Lincak bambu sudut barat-daya teras K1 (Foto 3)
    "lincak": {
        "x1": 63.65,
        "x2": 64.95,
        "z1": 91.95,
        "z2": 92.75,
        "seat_y": 0.98,
        "back_y": 1.48,
        "code": "LB",
    },
    # Sangkar burung gantung teras K3 (Foto 1)
    "k3_birdcage": {
        "x": 72.05,
        "z": 93.08,
        "y_top": 2.95,
        "code": "SB",
    },
    # Puri Laundry: rak jemuran stainless + papan kuning berdiri di depan K5 (Foto 1)
    "puri_laundry_props": {
        "rack": {"x1": 76.75, "x2": 78.95, "z1": 94.15, "z2": 94.95, "h": 1.38, "code": "PL-R"},
        "sign": {"x": 77.60, "z": 95.48, "w": 0.56, "d": 0.34, "h": 1.52, "code": "PL-S"},
    },
    # Plang putih Praktik Dokter Hewan Drh. Septi di atas K6 (Foto 1)
    "vet_sign": {
        "x1": 79.80,
        "x2": 81.70,
        "z": 91.68,
        "y1": 2.18,
        "y2": 2.86,
        "code": "PV",
    },
    # Bangku beton kecil di depan K6 (Foto 1)
    "k6_bench": {"x1": 79.48, "x2": 80.58, "z1": 92.05, "z2": 92.42, "h": 0.42},
    # Motor parkir di depan K3 (Foto 1)
    "scooters": [
        {"x": 71.15, "z": 93.95, "color": "#266cb2", "angle": 90},
    ],
    # Referensi papan nama asli 2:1 (opsional fasad / arsip di panel denah)
    "sign_ref": {
        "code": "SN1",
        "w_m": 4.0,
        "h_m": 2.0,
    },
    # R1: Rumah Utama (dinding semen abu-abu, atap genteng cokelat, barat)
    "house": {
        "x1": 64.2,
        "x2": 73.6,
        "z1": 76.0,
        "z2": 87.6,
        "wall_h": 3.55,
        "ridge_rise": 2.30,
        "overhang": 0.52,
        "code": "R1",
        "rooms": [
            {"code": "R1-RT", "name": "R. Keluarga\n& Tamu", "x1": 64.2, "x2": 69.6, "z1": 82.6, "z2": 87.6},
            {"code": "R1-KT3", "name": "K. Tidur 3 /\nR. Sholat", "x1": 69.6, "x2": 73.6, "z1": 82.6, "z2": 87.6},
            {"code": "R1-KT1", "name": "Kamar\nTidur 1", "x1": 64.2, "x2": 69.6, "z1": 79.3, "z2": 82.6},
            {"code": "R1-KT2", "name": "Kamar\nTidur 2", "x1": 64.2, "x2": 69.6, "z1": 76.0, "z2": 79.3},
            {"code": "R1-RM", "name": "R. Makan &\nKoridor Utara", "x1": 69.6, "x2": 73.6, "z1": 76.0, "z2": 82.6},
        ],
        "west_side_door_z": (78.1, 79.5),    # pintu kayu ganda di bawah kanopi asbes miring (Foto 4)
        "north_back_door_x": (71.1, 72.3),
        "west_windows_z": [(76.6, 77.6), (80.6, 82.0), (84.6, 86.0)],
        "north_windows_x": [(66.2, 67.6)],
        # Kanopi asbes miring kecil di dinding barat Gang Masjid (Foto 4)
        "west_canopy": {
            "x1": 63.48,
            "x2": 64.22,
            "z1": 76.35,
            "z2": 82.55,
            "wall_y": 2.75,
            "outer_y": 2.38,
            "code": "KC1",
        },
    },
    # R2: Sayap Timur (atap seng/asbes abu-abu, strip seng terang di utara)
    "east_wing": {
        "x1": 73.6,
        "x2": 81.2,
        "z1": 76.0,
        "z2": 87.6,
        "wall_h": 3.05,
        "roof_west_y": 3.98,
        "roof_east_y": 3.02,
        "overhang": 0.45,
        "light_strip_z2": 78.6,
        "code": "R2",
        "rooms": [
            {"code": "R2-GD", "name": "Gudang\nStok Kios", "x1": 73.6, "x2": 81.2, "z1": 83.4, "z2": 87.6},
            {"code": "R2-DP", "name": "Dapur &\nMasak", "x1": 73.6, "x2": 81.2, "z1": 78.6, "z2": 83.4},
            {"code": "R2-KM", "name": "KM / WC\n& Cuci", "x1": 73.6, "x2": 81.2, "z1": 76.0, "z2": 78.6},
        ],
        "east_windows_z": [(80.2, 81.8), (84.8, 86.2)],
        "north_door_x": (76.4, 77.3),
    },
    # TB1: Teras belakang utara
    "back_terrace": {
        "x1": 69.8,
        "x2": 75.8,
        "z1": 74.2,
        "z2": 76.0,
        "floor_y": 0.42,
        "roof_back_y": 2.90,
        "roof_front_y": 2.40,
        "code": "TB1",
    },
    # L1: Latar Belakang Utara
    "backyard": {
        "x1": 64.6,
        "x2": 82.0,
        "z1": 66.2,
        "z2": 76.0,
        "code": "L1",
    },
    # PG1: Pagar besi hitam & gerbang samping menuju pekarangan belakang (Foto 4)
    "side_gate": {
        "x": 64.6,
        "z1": 72.2,
        "z2": 76.0,
        "curb_h": 0.45,
        "fence_h": 1.65,
        "code": "PG1",
    },
    # G1: Gazebo kayu/bambu beratap limas genteng
    "gazebo": {
        "x1": 67.2,
        "x2": 70.8,
        "z1": 68.6,
        "z2": 72.2,
        "floor_y": 0.50,
        "eave_y": 2.80,
        "ridge_y": 4.15,
        "overhang": 0.50,
        "rail_h": 0.72,
        "code": "G1",
    },
    # KA1: Kandang Ayam Panggung
    "coop": {
        "x1": 75.4,
        "x2": 80.4,
        "z1": 67.8,
        "z2": 70.8,
        "floor_y": 0.65,
        "roof_north_y": 2.65,
        "roof_south_y": 2.05,
        "overhang": 0.35,
        "code": "KA1",
        "run": {"x1": 75.0, "x2": 80.8, "z1": 70.8, "z2": 72.7, "code": "KA1-UM"},
        "door_x": (75.8, 76.6),
    },
    # S1: Sumur cicin beton & bak cuci
    "well": {
        "cx": 79.4,
        "cz": 74.3,
        "r": 0.55,
        "h": 0.78,
        "pad_x1": 78.4,
        "pad_x2": 80.4,
        "pad_z1": 73.4,
        "pad_z2": 75.2,
        "code": "S1",
    },
    # JM1: Jemuran pakaian belakang
    "clothesline": {
        "x1": 72.2,
        "x2": 74.2,
        "z": 73.0,
        "h": 1.55,
        "code": "JM1",
    },
    "trees": [
        {"code": "PH1", "kind": "banana", "name": "Rumpun Pisang", "x": 66.0, "z": 67.3, "r": 0.95, "h": 3.5},
        {"code": "PH2", "kind": "mango", "name": "Pohon Mangga", "x": 73.1, "z": 67.9, "r": 1.45, "h": 5.2},
        {"code": "PH3", "kind": "coconut", "name": "Pohon Kelapa", "x": 81.1, "z": 74.9, "r": 1.65, "h": 7.8},
    ],
    "stepping_stones": [
        (65.6, 74.2), (66.7, 74.2), (67.8, 74.2), (68.9, 74.2),
        (70.2, 73.5), (69.7, 72.7),
        (71.5, 73.8), (72.6, 73.8), (73.8, 73.6),
        (75.0, 73.3), (76.2, 73.1), (77.2, 73.0),
        (77.0, 74.2), (77.8, 74.3),
    ],
    "chickens": [
        (76.3, 68.7, "inside", "#f6f2e8"),
        (77.0, 69.5, "inside", "#b56936"),
        (76.5, 70.1, "inside", "#8c4a26"),
        (78.4, 68.8, "inside", "#f6f2e8"),
        (79.4, 69.4, "inside", "#c97d3a"),
        (78.9, 70.2, "inside", "#4e3b2e"),
        (79.7, 68.6, "inside", "#f6f2e8"),
        (76.4, 71.7, "run", "#b56936"),
        (77.9, 71.9, "run", "#f6f2e8"),
        (79.2, 71.6, "run", "#8c4a26"),
    ],
    "fence": {"west_h": 1.55, "north_h": 1.50, "east_h": 1.75, "code": "PG2"},
}


# Palette calibrated directly to the 4 Google Street View photos + Bantul terrain
PAL = {
    "asphalt": "#6e6c68",
    "asphalt_line": "#ecece8",
    "gang": "#c2c5bf",
    "ditch_water": "#465445",
    "ditch_wall": "#7d807b",
    "apron": "#a8aaa4",
    "plinth": "#484c4f",
    "grass": "#8bb364",
    "grass_dark": "#6f9849",
    "earth": "#b0926d",
    "straw": "#c9b37a",
    "stone": "#b5b7b3",
    # Authentic Street-View materials
    "pillar_white": "#eef0ec",
    "pillar_shadow": "#d2d4ce",
    "wall_pink_kios": "#d6a49c",     # Dinding samping barat kios pink/salem pudar (Foto 3)
    "wall_pink_stain": "#9b817c",
    "wall_cement": "#8e908a",        # Dinding rumah semen abu-abu ekspos (Foto 3 & 4)
    "wall_cement_light": "#a4a6a0",
    "wall_interior": "#e8e3d5",
    "wall_outline": "#3f3a34",
    "parapet_grey": "#85877b",       # Parapet tembok bertangga abu-abu berlumut (Foto 1)
    "parapet_moss": "#6b7352",
    "folding_maroon": "#6f222a",     # Folding gate merah marun (Foto 1)
    "folding_maroon_hi": "#8e313a",
    "folding_maroon_dk": "#4b161b",
    "asbestos_wave": "#969890",      # Atap teras asbes gelombang miring (Foto 1)
    "asbestos_dark": "#6f746f",
    "teh_green": "#1b6b50",          # Booth kontainer hijau tua Teh Idaman (Foto 1 & 2)
    "teh_green_hi": "#2a8465",
    "teh_header": "#a6d1c0",         # Papan atas hijau mint Teh Idaman (Foto 2)
    "laundry_yellow": "#e8b93a",     # Papan berdiri kuning Puri Laundry (Foto 1)
    "stainless": "#c4cbd0",
    "roof_tile": "#a35238",          # Genteng cokelat R1 (Foto 3 & 4)
    "roof_tile_alt": "#b56045",
    "roof_ridge": "#7d3d29",
    "roof_tin": "#949997",           # Seng/asbes abu-abu R2
    "roof_tin_light": "#c8cecc",     # Strip seng terang utara R2
    "wood_dark": "#65432a",
    "wood_door": "#764e2e",
    "wood_warm": "#a67549",
    "bamboo": "#b08f57",
    "wire_mesh": "#6b7370",
    "glass": "#a6d2e0",
    "water": "#3d94cf",
    "gallon": "#3092e0",
    "lpg": "#72ba44",
    "fence_wall": "#9ea29c",
    "iron": "#22262a",
    "pole_rust": "#8f4438",          # Tiang lampu jalan sudut coklat/karat (Foto 2)
    "mat_tikar": "#d9be82",
    "foliage_banana": "#629a30",
    "foliage_mango": "#4a803e",
    "foliage_coconut": "#447a36",
    "trunk": "#6c563e",
    "ink": "#1e293b",
}


def load_sign_image() -> Image.Image | None:
    if SIGN_IMAGE_PATH.exists():
        return Image.open(SIGN_IMAGE_PATH).convert("RGBA")
    return None


def load_satellite_crop(x1: float, x2: float, z1: float, z2: float) -> Image.Image:
    sat_img = Image.open(SAT_REG["new_image"]).convert("RGB")
    w, h = sat_img.size

    def m2px(x: float, z: float) -> tuple[float, float]:
        px = (x - SAT_EXTENT["x_min"]) / (SAT_EXTENT["x_max"] - SAT_EXTENT["x_min"]) * w
        py = (z - SAT_EXTENT["z_min"]) / (SAT_EXTENT["z_max"] - SAT_EXTENT["z_min"]) * h
        return px, py

    px1, py1 = m2px(x1, z1)
    px2, py2 = m2px(x2, z2)
    return sat_img.crop((int(round(px1)), int(round(py1)), int(round(px2)), int(round(py2))))


def draw_badge(ax: plt.Axes, x: float, y: float, code: str, fontsize: float = 6.0,
               bg: str = "#1e293b", fg: str = "#ffffff", zorder: int = 30) -> None:
    ax.text(
        x, y, code,
        fontsize=fontsize, fontweight="bold", color=fg,
        ha="center", va="center", zorder=zorder,
        bbox=dict(boxstyle="round,pad=0.16", facecolor=bg, edgecolor="white", linewidth=0.65),
    )


def draw_dim_line_h(ax: plt.Axes, x1: float, x2: float, y: float, label: str,
                    color: str = "#1e293b", fontsize: float = 6.2, offset_y: float = 0.22,
                    va: str = "bottom") -> None:
    ax.annotate("", xy=(x2, y), xytext=(x1, y),
                arrowprops=dict(arrowstyle="<|-|>", color=color, lw=0.92, mutation_scale=7.5))
    ax.plot([x1, x1], [y - 0.20, y + 0.20], color=color, lw=0.75)
    ax.plot([x2, x2], [y - 0.20, y + 0.20], color=color, lw=0.75)
    ax.text((x1 + x2) / 2, y + offset_y, label, ha="center", va=va,
            fontsize=fontsize, fontweight="bold", color=color,
            bbox=dict(boxstyle="round,pad=0.09", facecolor="white", edgecolor="none", alpha=0.90))


def draw_dim_line_v(ax: plt.Axes, x: float, y1: float, y2: float, label: str,
                    color: str = "#1e293b", fontsize: float = 6.2, offset_x: float = -0.28,
                    rotation: float = 90) -> None:
    ax.annotate("", xy=(x, y2), xytext=(x, y1),
                arrowprops=dict(arrowstyle="<|-|>", color=color, lw=0.92, mutation_scale=7.5))
    ax.plot([x - 0.20, x + 0.20], [y1, y1], color=color, lw=0.75)
    ax.plot([x - 0.20, x + 0.20], [y2, y2], color=color, lw=0.75)
    ax.text(x + offset_x, (y1 + y2) / 2, label, ha="center", va="center",
            rotation=rotation, fontsize=fontsize, fontweight="bold", color=color,
            bbox=dict(boxstyle="round,pad=0.09", facecolor="white", edgecolor="none", alpha=0.90))


def draw_compass(ax: plt.Axes, cx: float, cy: float, r: float = 0.88, inverted_y: bool = False) -> None:
    s = -1.0 if inverted_y else 1.0
    ax.add_patch(Circle((cx, cy), r, facecolor="white", edgecolor="#1f2937", lw=1.05, zorder=40, alpha=0.96))
    ax.add_patch(MplPolygon([(cx, cy + s * r * 0.85), (cx - r * 0.22, cy), (cx + r * 0.22, cy)],
                            closed=True, facecolor="#b91c1c", edgecolor="#1f2937", lw=0.55, zorder=41))
    ax.add_patch(MplPolygon([(cx, cy - s * r * 0.85), (cx - r * 0.22, cy), (cx + r * 0.22, cy)],
                            closed=True, facecolor="#e5e7eb", edgecolor="#1f2937", lw=0.55, zorder=41))
    ax.text(cx, cy + s * (r + 0.22), "U", ha="center", va="bottom",
            fontsize=7.4, fontweight="bold", color="#b91c1c", zorder=42)
    ax.text(cx, cy - s * (r + 0.22), "S", ha="center", va="top",
            fontsize=6.4, fontweight="bold", color="#374151", zorder=42)
    ax.text(cx + r + 0.20, cy, "T", ha="left", va="center", fontsize=6.4, fontweight="bold", color="#374151", zorder=42)
    ax.text(cx - r - 0.20, cy, "B", ha="right", va="center", fontsize=6.4, fontweight="bold", color="#374151", zorder=42)


def draw_scale_bar(ax: plt.Axes, x0: float, y0: float, length_m: float = 5.0, inverted_y: bool = False) -> None:
    if inverted_y:
        ax.add_patch(FancyBboxPatch((x0 - 0.35, y0 - 0.88), length_m + 1.55, 1.72,
                                    boxstyle="round,pad=0.08", facecolor="white", edgecolor="#94a3b8",
                                    lw=0.8, alpha=0.95, zorder=39))
    for i in range(int(length_m)):
        color = "#1f2937" if i % 2 == 0 else "#f8fafc"
        ax.add_patch(Rectangle((x0 + i, y0 - 0.14), 1.0, 0.28, facecolor=color, edgecolor="#1f2937", lw=0.7, zorder=40))
    if inverted_y:
        ax.text(x0, y0 + 0.26, "0", ha="center", va="top", fontsize=6.0, fontweight="bold", color="#1f2937", zorder=40)
        ax.text(x0 + length_m / 2, y0 + 0.26, f"{length_m/2:.1f} m", ha="center", va="top", fontsize=5.8, color="#1f2937", zorder=40)
        ax.text(x0 + length_m, y0 + 0.26, f"{length_m:.0f} m ({m2s(length_m):.2f} st)",
                ha="center", va="top", fontsize=6.0, fontweight="bold", color="#1f2937", zorder=40)
        ax.text(x0 + length_m / 2, y0 - 0.26, f"Skala: 1 m = {STUDS_PER_METER:.2f} studs",
                ha="center", va="bottom", fontsize=5.9, fontweight="bold", color="#334155", zorder=40)


def draw_chicken_2d(ax: plt.Axes, x: float, y: float, color: str, angle: float = 0.0, s: float = 0.22) -> None:
    ax.add_patch(mpatches.Ellipse((x, y), s * 1.4, s * 0.95, angle=angle, facecolor=color, edgecolor="#2b2118", lw=0.55, zorder=18))
    dx = math.cos(math.radians(angle)) * s * 0.62
    dy = math.sin(math.radians(angle)) * s * 0.62
    ax.add_patch(Circle((x + dx, y + dy), s * 0.30, facecolor=color, edgecolor="#2b2118", lw=0.5, zorder=19))
    ax.add_patch(Circle((x + dx * 1.1, y + dy * 1.1 + s * 0.10), s * 0.12, facecolor="#dc2626", edgecolor="none", zorder=20))


def draw_birdcage_2d(ax: plt.Axes, x: float, y: float, r: float = 0.16, zorder: int = 16) -> None:
    ax.add_patch(Circle((x, y), r, facecolor="#b88450", edgecolor="#4a2e19", lw=0.75, zorder=zorder))
    ax.add_patch(Circle((x, y), r * 0.45, facecolor="#fef3c7", edgecolor="#78350f", lw=0.5, zorder=zorder + 1))


# ==============================================================================
# 1. SATELLITE COMPARISON (RED CIRCLE + 6 BAYS + TEH IDAMAN)
# ==============================================================================
def render_vs_satelit() -> Path:
    cx1, cx2 = 50.0, 90.0
    cz1, cz2 = 58.0, 103.0
    crop = load_satellite_crop(cx1, cx2, cz1, cz2)

    fig, axes = plt.subplots(1, 2, figsize=(16.8, 9.5), dpi=200, facecolor="#f8f6f0")
    fig.subplots_adjust(left=0.045, right=0.975, top=0.865, bottom=0.125, wspace=0.12)

    fig.suptitle(
        "VERIFIKASI POSISI TOKO MBAK SATI v2 (6 PINTU + TEH IDAMAN) vs CITRA SATELIT",
        fontsize=14.6, fontweight="bold", color="#1b2430", y=0.952,
    )
    fig.text(
        0.5, 0.912,
        f"Skala citra {SAT_PPM:.2f} px/m  •  Skala Roblox {STUDS_PER_METER:.2f} studs/m ({SCALE_STATUS})  •  "
        f"Deretan 6 kios: X=63.4..82.2 m (18.8 m / {m2s(18.8):.1f} st)  •  Bbox merah: X=[{RED_CIRCLE_M['x_min']:.2f}, {RED_CIRCLE_M['x_max']:.2f}] m",
        ha="center", va="center", fontsize=8.5, color="#475569",
    )

    rc = RED_CIRCLE_M
    rc_w = rc["x_max"] - rc["x_min"]
    rc_h = rc["z_max"] - rc["z_min"]

    def style_sat_ax(ax: plt.Axes, title: str) -> None:
        ax.set_title(title, fontsize=10.5, fontweight="bold", color="#1e293b", pad=9)
        ax.set_xlim(cx1, cx2)
        ax.set_ylim(cz2, cz1)
        ax.set_xticks(range(50, 91, 5))
        ax.set_yticks(range(60, 104, 5))
        ax.grid(color="#38bdf8", lw=0.42, ls=":", alpha=0.65, zorder=2)
        ax.set_xlabel("X (meter dari Gerbang Utama SDN Cimpon)  •  +X = Timur →", fontsize=8.1, color="#334155")
        ax.set_ylabel("Z (meter dari Gerbang Utama SDN Cimpon)  •  +Z = Selatan ↓", fontsize=8.1, color="#334155")
        ax.tick_params(labelsize=7.4, colors="#334155")
        ax.set_aspect("equal")

    # LEFT: Raw satellite + key landmarks
    ax0 = axes[0]
    ax0.imshow(crop, extent=(cx1, cx2, cz2, cz1), zorder=1)
    style_sat_ax(ax0, "1. CITRA SATELIT ASLI — REFERENSI LINGKARAN MERAH & STREET VIEW")
    ax0.add_patch(Rectangle((rc["x_min"], rc["z_min"]), rc_w, rc_h,
                            facecolor="none", edgecolor="#ef4444", lw=1.6, ls="--", zorder=5))
    ax0.text(rc["x_min"] + 0.4, rc["z_min"] - 0.7,
             f"Bbox Merah: {rc_w:.1f}×{rc_h:.1f} m ({m2s(rc_w):.0f}×{m2s(rc_h):.0f} st)",
             fontsize=6.4, fontweight="bold", color="#ffffff", zorder=6,
             bbox=dict(boxstyle="round,pad=0.15", facecolor="#dc2626", edgecolor="white", lw=0.6))

    callouts = [
        ("Area Hijau / Latar Belakang\n(Utara, arah Masjid Darussalam)", (73.0, 67.2), (71.5, 61.2), "#16a34a"),
        ("Atap Genteng Cokelat\n(Rumah Utama R1)", (68.9, 81.5), (56.2, 76.0), "#b45309"),
        ("Atap Seng/Abu-abu\n(Sayap Timur R2)", (77.4, 82.0), (84.4, 76.6), "#475569"),
        ("Deretan 6 Kios (K1–K6)\n18.8 m + Parapet Bertangga", (72.8, 90.0), (55.8, 90.2), "#6f222a"),
        ("Booth Teh Idaman\n(Sudut Barat-Daya)", (65.0, 94.5), (55.8, 94.5), "#1b6b50"),
        ("Gang Masjid ↑\n+ Selokan Barat", (62.2, 82.0), (54.8, 83.2), "#334155"),
        ("Jl. Samas Kretek (Jalan Raya)", (70.0, 100.8), (70.0, 100.8), "#1f2937"),
    ]
    for txt, xy, xytext, col in callouts:
        if xy == xytext:
            ax0.text(xy[0], xy[1], txt, ha="center", va="center", fontsize=7.4, fontweight="bold",
                     color="white", zorder=7,
                     bbox=dict(boxstyle="round,pad=0.22", facecolor=col, edgecolor="white", lw=0.7, alpha=0.92))
        else:
            ax0.annotate(
                txt, xy=xy, xytext=xytext,
                ha="center", va="center", fontsize=6.1, fontweight="bold", color="white", zorder=8,
                arrowprops=dict(arrowstyle="->", color="white", lw=1.35, shrinkA=2, shrinkB=2),
                bbox=dict(boxstyle="round,pad=0.17", facecolor=col, edgecolor="white", lw=0.6, alpha=0.94),
            )
    ax0.text(89.2, 86.2, "Arah\nNana Pancing →", ha="right", va="center", fontsize=6.2, fontweight="bold",
             color="#e0f2fe", zorder=7,
             bbox=dict(boxstyle="round,pad=0.15", facecolor="#0369a1", edgecolor="white", lw=0.5, alpha=0.9))

    # RIGHT: Overlay v2 Street-View authentic footprint
    ax1 = axes[1]
    ax1.imshow(crop, extent=(cx1, cx2, cz2, cz1), alpha=0.70, zorder=1)
    style_sat_ax(ax1, "2. OVERLAY FOOTPRINT v2 (6 PINTU K1–K6 + TEH IDAMAN + R1/R2/L1)")
    ax1.add_patch(Rectangle((rc["x_min"], rc["z_min"]), rc_w, rc_h,
                            facecolor="none", edgecolor="#ef4444", lw=1.4, ls="--", zorder=3))

    rd = LAYOUT["road"]
    ax1.add_patch(Rectangle((rd["x1"], rd["z1"]), rd["x2"] - rd["x1"], rd["z2"] - rd["z1"],
                            facecolor="#334155", alpha=0.50, edgecolor="#f8fafc", lw=1.0, zorder=4))
    ax1.text(70.5, 99.6, "J1 • Jl. Samas Kretek (Y=+0.40 m)", ha="center", va="center",
             fontsize=7.5, fontweight="bold", color="#f8fafc", zorder=9)

    gm = LAYOUT["gang_masjid"]
    ax1.add_patch(MplPolygon(gm["poly"], closed=True, facecolor="#cbd5e1", alpha=0.72,
                             edgecolor="#1e293b", lw=1.1, zorder=5))
    ax1.add_patch(MplPolygon(LAYOUT["ditch"]["poly"], closed=True, facecolor="#3f5242", alpha=0.85,
                             edgecolor="#0f172a", lw=0.6, zorder=6))
    ax1.text(61.5, 81.2, "GM1 • Gang Masjid", ha="center", va="center", rotation=86,
             fontsize=5.4, fontweight="bold", color="#0f172a", zorder=9,
             bbox=dict(boxstyle="round,pad=0.10", facecolor="white", edgecolor="none", alpha=0.80))

    ap = LAYOUT["front_apron"]
    ax1.add_patch(Rectangle((ap["x1"], ap["z1"]), ap["x2"] - ap["x1"], ap["z2"] - ap["z1"],
                            facecolor="#94a3b8", alpha=0.70, edgecolor="#334155", lw=0.8, zorder=5))

    # Backyard L1
    by = LAYOUT["backyard"]
    ax1.add_patch(Rectangle((by["x1"], by["z1"]), by["x2"] - by["x1"], by["z2"] - by["z1"],
                            facecolor="#4ade80", alpha=0.44, edgecolor="#14532d", lw=1.6, zorder=5))
    ax1.text(73.3, 66.85, "L1 • LATAR BELAKANG (17.4×9.8 m)", ha="center", va="center",
             fontsize=5.2, fontweight="bold", color="#052e16", zorder=11,
             bbox=dict(boxstyle="round,pad=0.09", facecolor="#dcfce7", edgecolor="#166534", lw=0.5, alpha=0.92))

    gz = LAYOUT["gazebo"]
    ax1.add_patch(Rectangle((gz["x1"], gz["z1"]), gz["x2"] - gz["x1"], gz["z2"] - gz["z1"],
                            facecolor="#d97706", alpha=0.86, edgecolor="#451a03", lw=1.2, zorder=7))
    ax1.text((gz["x1"] + gz["x2"]) / 2, (gz["z1"] + gz["z2"]) / 2, "G1\nGazebo\n3.6×3.6 m",
             ha="center", va="center", fontsize=5.0, fontweight="bold", color="white", zorder=10)

    cp = LAYOUT["coop"]
    rn = cp["run"]
    ax1.add_patch(Rectangle((rn["x1"], rn["z1"]), rn["x2"] - rn["x1"], rn["z2"] - rn["z1"],
                            facecolor="#a16207", alpha=0.60, edgecolor="#fef3c7", lw=0.8, ls="--", zorder=6))
    ax1.add_patch(Rectangle((cp["x1"], cp["z1"]), cp["x2"] - cp["x1"], cp["z2"] - cp["z1"],
                            facecolor="#64748b", alpha=0.88, edgecolor="#0f172a", lw=1.2, zorder=7))
    ax1.text((cp["x1"] + cp["x2"]) / 2, (cp["z1"] + cp["z2"]) / 2, "KA1\nKandang\n5.0×3.0 m",
             ha="center", va="center", fontsize=4.8, fontweight="bold", color="white", zorder=10)

    wl = LAYOUT["well"]
    ax1.add_patch(Circle((wl["cx"], wl["cz"]), wl["r"] + 0.18, facecolor="#38bdf8", edgecolor="#0c4a6e", lw=0.9, zorder=8))
    draw_badge(ax1, wl["cx"], wl["cz"] - 1.05, "S1", fontsize=4.4, bg="#0369a1")

    # R1 & R2
    ho = LAYOUT["house"]
    ax1.add_patch(Rectangle((ho["x1"], ho["z1"]), ho["x2"] - ho["x1"], ho["z2"] - ho["z1"],
                            facecolor="#c2410c", alpha=0.72, edgecolor="#fef3c7", lw=1.6, zorder=7))
    ax1.plot([(ho["x1"] + ho["x2"]) / 2] * 2, [ho["z1"], ho["z2"]], color="#fed7aa", lw=1.0, ls="--", zorder=8)
    ax1.text((ho["x1"] + ho["x2"]) / 2, (ho["z1"] + ho["z2"]) / 2,
             "R1 • RUMAH UTAMA\nGenteng Cokelat • Dinding Semen\n9.4×11.6 m",
             ha="center", va="center", fontsize=5.5, fontweight="bold", color="white", zorder=10,
             bbox=dict(boxstyle="round,pad=0.12", facecolor="#7c2d12", edgecolor="none", alpha=0.74))

    ew = LAYOUT["east_wing"]
    ax1.add_patch(Rectangle((ew["x1"], ew["z1"]), ew["x2"] - ew["x1"], ew["z2"] - ew["z1"],
                            facecolor="#64748b", alpha=0.72, edgecolor="#f1f5f9", lw=1.5, zorder=7))
    ax1.add_patch(Rectangle((ew["x1"], ew["z1"]), ew["x2"] - ew["x1"], ew["light_strip_z2"] - ew["z1"],
                            facecolor="#cbd5e1", alpha=0.78, edgecolor="#475569", lw=0.8, zorder=8))
    ax1.text((ew["x1"] + ew["x2"]) / 2, 77.3, "R2-KM (Seng Terang)", ha="center", va="center",
             fontsize=4.2, fontweight="bold", color="#0f172a", zorder=10)
    ax1.text((ew["x1"] + ew["x2"]) / 2, 83.2,
             "R2 • Sayap Timur\nAtap Seng\n7.6×11.6 m",
             ha="center", va="center", fontsize=5.3, fontweight="bold", color="white", zorder=10,
             bbox=dict(boxstyle="round,pad=0.11", facecolor="#334155", edgecolor="none", alpha=0.76))

    # 6 Kios Bays (K1..K6)
    ki = LAYOUT["kios"]
    tr = LAYOUT["terrace"]
    for bay in KIOS_BAYS:
        is_toko = bay["kind"] == "toko"
        ax1.add_patch(Rectangle((bay["x1"], ki["z1"]), bay["width"], ki["z2"] - ki["z1"],
                                facecolor=bay["tint"], alpha=0.88,
                                edgecolor="#92400e" if is_toko else "#334155", lw=1.1, zorder=8))
        ax1.text((bay["x1"] + bay["x2"]) / 2, (ki["z1"] + ki["z2"]) / 2,
                 f"{bay['code']}\n{bay['width']:.1f}m",
                 ha="center", va="center", fontsize=4.6, fontweight="bold", color="#0f172a", zorder=11)
    # Highlight merged K1-K3 bracket
    ax1.plot([63.5, 73.4], [87.1, 87.1], color="#b45309", lw=2.0, zorder=12)
    ax1.text(68.45, 86.65, "Toko Mbak Sati (K1–K3 Tergabung = 10.1 m)",
             ha="center", va="bottom", fontsize=3.9, fontweight="bold", color="#fef3c7", zorder=13,
             bbox=dict(boxstyle="round,pad=0.06", facecolor="#92400e", edgecolor="none", alpha=0.92))
    # Terrace strip
    ax1.add_patch(Rectangle((tr["x1"], tr["z1"]), tr["x2"] - tr["x1"], tr["z2"] - tr["z1"],
                            facecolor="#e2e8f0", alpha=0.82, edgecolor="#334155", lw=0.9, ls="--", zorder=7))
    ax1.text(74.8, 92.5, "T1 • Teras Atap Asbes Miring + Pilar Putih Lengkung (18.8 m)",
             ha="center", va="center", fontsize=4.2, fontweight="bold", color="#1e293b", zorder=10)

    # Teh Idaman + Puri Laundry markers
    ti = LAYOUT["teh_idaman"]
    ax1.add_patch(Rectangle((ti["canopy_x1"], ti["canopy_z1"]),
                            ti["canopy_x2"] - ti["canopy_x1"], ti["canopy_z2"] - ti["canopy_z1"],
                            facecolor="#1f2937", alpha=0.45, edgecolor="#111827", lw=0.9, ls="--", zorder=8))
    ax1.add_patch(Rectangle((ti["x1"], ti["z1"]), ti["x2"] - ti["x1"], ti["z2"] - ti["z1"],
                            facecolor=PAL["teh_green"], alpha=0.92, edgecolor="white", lw=0.9, zorder=9))
    ax1.text((ti["x1"] + ti["x2"]) / 2, (ti["z1"] + ti["z2"]) / 2, "TI", ha="center", va="center",
             fontsize=4.6, fontweight="bold", color="white", zorder=11)
    pr = LAYOUT["puri_laundry_props"]["rack"]
    ax1.add_patch(Rectangle((pr["x1"], pr["z1"]), pr["x2"] - pr["x1"], pr["z2"] - pr["z1"],
                            facecolor="#e2e8f0", edgecolor="#1d4ed8", lw=0.9, zorder=9))
    ps = LAYOUT["puri_laundry_props"]["sign"]
    ax1.add_patch(Circle((ps["x"], ps["z"]), 0.35, facecolor=PAL["laundry_yellow"], edgecolor="#1e293b", lw=0.7, zorder=10))
    ax1.text(74.2, 95.6, "TI: Teh Idaman  •  PL: Puri Laundry", ha="center", va="center",
             fontsize=4.4, fontweight="bold", color="#0f172a", zorder=11,
             bbox=dict(boxstyle="round,pad=0.07", facecolor="white", edgecolor="#94a3b8", lw=0.4, alpha=0.88))

    fig.text(
        0.5, 0.042,
        "RINGKASAN REVISI STREET VIEW v2: Deretan kios diperlebar menjadi 6 PINTU KIOS (X=63.4..82.2 m, total 18.8 m) — K1 (3.6 m) & K2 (3.6 m) lebih lebar dari K3–K6 (2.9 m).\n"
        "K1+K2+K3 = Toko Mbak Sati (terhubung dalam tanpa sekat penuh), K4 = Gudang, K5 = Puri Laundry (+ jemuran & papan kuning), K6 = Kosongan / ex. Drh. Septi (folding gate tertutup).\n"
        "Pelataran barat-daya dilengkapi booth kontainer hijau TEH IDAMAN + kanopi baja terbuka + A-frame \"CUP JUMBO 3.000\" + selokan barat & lampu jalan sudut.",
        ha="center", va="center", fontsize=7.8, color="#78350f", fontweight="bold",
        bbox=dict(boxstyle="round,pad=0.42", facecolor="#fef3c7", edgecolor="#d97706", lw=1.3),
    )

    out_path = OUT_DIR / "toko_sati_v2_vs_satelit.png"
    fig.savefig(out_path, dpi=200)
    plt.close(fig)
    return out_path


# ==============================================================================
# 2. ARCHITECTURAL FLOOR PLAN (DENAH — 6 BAYS, K1-K2-K3 MERGED, TEH IDAMAN)
# ==============================================================================
def render_denah(sign_img: Image.Image | None) -> Path:
    pl = LAYOUT["plot"]
    fig = plt.figure(figsize=(17.2, 12.6), dpi=200, facecolor="#f8f6f0")
    gs = GridSpec(1, 2, width_ratios=[1.54, 1.00], wspace=0.045, left=0.035, right=0.978, top=0.896, bottom=0.040)

    ax = fig.add_subplot(gs[0, 0])
    ax_info = fig.add_subplot(gs[0, 1])
    ax.set_facecolor("#eef1e8")
    ax_info.set_facecolor("#ffffff")

    fig.suptitle(
        "DENAH ARSITEKTURAL v2 — TOKO MBAK SATI (6 PINTU KIOS + TEH IDAMAN)",
        fontsize=15.0, fontweight="bold", color="#1b2430", y=0.962,
    )
    fig.text(
        0.5, 0.928,
        f"Dusun Cimpon, Bantul  •  Skala {SCALE_STATUS}: 1 m = {STUDS_PER_METER:.2f} studs  •  "
        f"6 Pintu Kios: 18.8 m ({m2s(18.8):.1f} st)  •  K1–K2–K3 TERHUBUNG DALAM  •  Utara ▲ | Jl. Samas Kretek ▼",
        ha="center", va="center", fontsize=8.5, color="#475569",
    )

    ax.set_xlim(57.2, 87.2)
    ax.set_ylim(105.0, 63.4)  # North UP, South DOWN
    ax.set_aspect("equal")

    # 1 m subtle grid
    for gx in range(58, 88):
        ax.axvline(gx, color="#cbd5e1", lw=0.32, ls=":", zorder=0)
    for gz in range(64, 105):
        ax.axhline(gz, color="#cbd5e1", lw=0.32, ls=":", zorder=0)

    # East neighbor / farmland context
    ax.add_patch(Rectangle((82.2, 63.4), 5.0, 33.0, facecolor="#d9e6c9", edgecolor="none", zorder=0.5))
    ax.text(85.55, 80.5, "Sisi Timur\nArah\nNana Pancing\n& Sawah", ha="center", va="center",
            fontsize=5.5, fontweight="bold", color="#3f6212", alpha=0.88, zorder=2)

    # Gang Masjid (GM1) & Selokan Beton Barat (SL1)
    gm = LAYOUT["gang_masjid"]
    ax.add_patch(MplPolygon(gm["poly"], closed=True, facecolor=PAL["gang"], edgecolor="#475569", lw=1.1, zorder=2))
    ax.text(61.25, 82.0, "GANG MASJID  →  Masjid Darussalam (Utara)", ha="center", va="center",
            rotation=86, fontsize=5.8, fontweight="bold", color="#1e293b", zorder=5)
    draw_badge(ax, 61.1, 91.2, gm["code"], fontsize=5.3, bg="#334155")

    dt = LAYOUT["ditch"]
    ax.add_patch(MplPolygon(dt["poly"], closed=True, facecolor=PAL["ditch_water"], edgecolor="#1e293b", lw=0.8, zorder=3))
    ax.add_patch(Rectangle((62.80, dt["culvert_z"][0]), 0.60, dt["culvert_z"][1] - dt["culvert_z"][0],
                           facecolor="#9ca3af", edgecolor="#374151", lw=0.7, zorder=4))
    draw_badge(ax, 62.15, 85.4, dt["code"], fontsize=4.6, bg="#3f5242")

    # Plot base grass
    ax.add_patch(Rectangle((pl["x1"], pl["z1"]), pl["x2"] - pl["x1"], pl["z2"] - pl["z1"],
                           facecolor=PAL["grass"], edgecolor="#1f2937", lw=1.5, zorder=1))

    # Jl. Samas Kretek (J1)
    rd = LAYOUT["road"]
    ax.add_patch(Rectangle((57.4, rd["z1"]), 29.6, rd["z2"] - rd["z1"],
                           facecolor=PAL["asphalt"], edgecolor="#1f2937", lw=1.2, zorder=2))
    for dx in np.arange(58.0, 86.2, 2.6):
        ax.plot([dx, dx + 1.3], [99.6, 99.6], color=PAL["asphalt_line"], lw=2.0, zorder=3)
    ax.text(72.0, 98.0, "JL. SAMAS KRETEK  (Jalur Utama • Elev. Y=+0.40 m)", ha="center", va="center",
            fontsize=8.2, fontweight="bold", color="#f8fafc", zorder=4)
    ax.text(72.0, 101.2, "←  Arah Poncosari / SDN Cimpon          Arah Kretek / Parangtritis  →",
            ha="center", va="center", fontsize=6.2, color="#e2e8f0", zorder=4)
    draw_badge(ax, 59.1, 98.0, rd["code"], fontsize=6.0, bg="#334155")

    # Front Apron (AP1)
    ap = LAYOUT["front_apron"]
    ax.add_patch(Rectangle((ap["x1"], ap["z1"]), ap["x2"] - ap["x1"], ap["z2"] - ap["z1"],
                           facecolor=PAL["apron"], edgecolor="#475569", lw=0.8, zorder=3))
    ax.text(72.6, 95.98, "AP1 • Pelataran Beton Depan (Y=+0.42 m)", ha="center", va="center",
            fontsize=4.8, fontweight="bold", color="#1e293b", zorder=4)

    # Corner streetlight LP1
    lp = LAYOUT["streetlight"]
    ax.add_patch(Circle((lp["x"], lp["z"]), 0.22, facecolor=PAL["pole_rust"], edgecolor="white", lw=0.8, zorder=18))
    draw_badge(ax, lp["x"] - 0.85, lp["z"], lp["code"], fontsize=4.5, bg="#7f1d1d")

    # T1: Front Terrace under sloped asbestos roof
    tr = LAYOUT["terrace"]
    ax.add_patch(Rectangle((tr["x1"], tr["z1"]), tr["x2"] - tr["x1"], tr["z2"] - tr["z1"],
                           facecolor="#e8e8e2", edgecolor="#475569", lw=1.1, zorder=5))
    # 7 white concrete arched pillars separating 6 bays
    pillar_xs = [b["x1"] for b in KIOS_BAYS] + [KIOS_BAYS[-1]["x2"]]
    for px in pillar_xs:
        ax.add_patch(Rectangle((px - 0.14, tr["z1"] - 0.04), 0.28, 0.28,
                               facecolor=PAL["pillar_white"], edgecolor="#1f2937", lw=0.7, zorder=13))
        ax.add_patch(Rectangle((px - 0.12, tr["z2"] - 0.24), 0.24, 0.24,
                               facecolor=PAL["pillar_white"], edgecolor="#1f2937", lw=0.65, zorder=13))
    draw_badge(ax, 74.95, 92.5, tr["code"], fontsize=4.8, bg="#475569")

    # K1..K6 DERETAN 6 PINTU KIOS
    ki = LAYOUT["kios"]
    # Base slab
    ax.add_patch(Rectangle((ki["x1"], ki["z1"]), ki["x2"] - ki["x1"], ki["z2"] - ki["z1"],
                           facecolor="#faf8f2", edgecolor=PAL["wall_outline"], lw=2.0, zorder=6))
    for bay in KIOS_BAYS:
        ax.add_patch(Rectangle((bay["x1"], ki["z1"]), bay["width"], ki["z2"] - ki["z1"],
                               facecolor=bay["tint"], alpha=0.55, edgecolor="none", zorder=6.5))
        # Subtle tile grid inside kios
        for tx in np.arange(bay["x1"] + 0.7, bay["x2"], 0.7):
            ax.plot([tx, tx], [ki["z1"], ki["z2"]], color="#d6d0be", lw=0.35, zorder=7)
        # Maroon folding gate line on south front (Z=91.6)
        gx1, gx2 = bay["x1"] + 0.18, bay["x2"] - 0.18
        if bay["gate_state"] == "closed":
            ax.plot([gx1, gx2], [ki["z2"], ki["z2"]], color=PAL["folding_maroon"], lw=4.2, zorder=12)
            ax.text((gx1 + gx2) / 2, ki["z2"] - 0.30, "GATE TERTUTUP", ha="center", va="bottom",
                    fontsize=3.6, fontweight="bold", color=PAL["folding_maroon"], zorder=13)
        elif bay["gate_state"] == "half":
            ax.plot([gx1, gx1 + 0.50], [ki["z2"], ki["z2"]], color=PAL["folding_maroon"], lw=4.0, zorder=12)
            ax.plot([gx2 - 0.50, gx2], [ki["z2"], ki["z2"]], color=PAL["folding_maroon"], lw=4.0, zorder=12)
            ax.plot([gx1 + 0.52, gx2 - 0.52], [ki["z2"], ki["z2"]], color=PAL["folding_maroon"], lw=1.0, ls=":", zorder=12)
        else:
            ax.plot([gx1, gx1 + 0.38], [ki["z2"], ki["z2"]], color=PAL["folding_maroon"], lw=4.0, zorder=12)
            ax.plot([gx2 - 0.38, gx2], [ki["z2"], ki["z2"]], color=PAL["folding_maroon"], lw=4.0, zorder=12)
            ax.plot([gx1 + 0.40, gx2 - 0.40], [ki["z2"], ki["z2"]], color=PAL["folding_maroon"], lw=0.9, ls=":", zorder=12)

    # Outer walls of K1..K6
    ax.plot([ki["x1"], ki["x2"]], [ki["z1"], ki["z1"]], color=PAL["wall_outline"], lw=2.3, zorder=11)
    ax.plot([ki["x2"], ki["x2"]], [ki["z1"], ki["z2"]], color=PAL["wall_outline"], lw=2.3, zorder=11)
    # West wall of K1 highlighted PINK/SALEM PUDAR!
    ax.plot([ki["x1"], ki["x1"]], [ki["z1"], ki["z2"]], color=PAL["wall_pink_kios"], lw=3.8, zorder=12)
    ax.plot([ki["x1"], ki["x1"]], [ki["z1"], ki["z2"]], color="#7f4f48", lw=0.9, zorder=13)
    ax.text(ki["x1"] - 0.25, 89.6, "Dinding\nPink/Salem", ha="right", va="center", rotation=90,
            fontsize=3.9, fontweight="bold", color="#9f4d43", zorder=14,
            bbox=dict(boxstyle="round,pad=0.06", facecolor="#fce7e4", edgecolor="#d6a49c", lw=0.5, alpha=0.92))

    # NO FULL PARTITION WALLS BETWEEN K1-K2 AND K2-K3! Wide dashed openings = TERHUBUNG DALAM
    for split_x in [67.0, 70.6]:
        ax.plot([split_x, split_x], [ki["z1"], ki["z1"] + 0.38], color=PAL["wall_outline"], lw=2.2, zorder=11)
        ax.plot([split_x, split_x], [ki["z2"] - 0.38, ki["z2"]], color=PAL["wall_outline"], lw=2.2, zorder=11)
        ax.plot([split_x, split_x], [ki["z1"] + 0.42, ki["z2"] - 0.42],
                color="#b45309", lw=1.25, ls=(0, (4, 3)), zorder=10)
    # Double-headed connecting arrows across K1<->K2<->K3
    ax.annotate("", xy=(67.55, 89.65), xytext=(66.45, 89.65),
                arrowprops=dict(arrowstyle="<->", color="#b45309", lw=1.35))
    ax.annotate("", xy=(71.15, 89.65), xytext=(70.05, 89.65),
                arrowprops=dict(arrowstyle="<->", color="#b45309", lw=1.35))
    ax.text(68.45, 89.05, "TERHUBUNG DALAM (TANPA SEKAT PENUH)",
            ha="center", va="center", fontsize=4.35, fontweight="bold", color="#78350f", zorder=15,
            bbox=dict(boxstyle="round,pad=0.10", facecolor="#fef3c7", edgecolor="#d97706", lw=0.65, alpha=0.96))

    # FULL SOLID PARTITION WALLS between K3-K4, K4-K5, K5-K6
    for wall_x in [73.5, 76.4, 79.3]:
        ax.plot([wall_x, wall_x], [ki["z1"], ki["z2"]], color=PAL["wall_outline"], lw=2.3, zorder=11)

    # Kios interior props
    ks = ki["cashier"]
    ax.add_patch(Rectangle((ks["x1"], ks["z1"]), ks["x2"] - ks["x1"], ks["z2"] - ks["z1"],
                           facecolor="#d99a5b", edgecolor=PAL["wood_dark"], lw=0.8, zorder=9))
    ax.text((ks["x1"] + ks["x2"]) / 2, (ks["z1"] + ks["z2"]) / 2, "Kasir", ha="center", va="center", fontsize=4.1, fontweight="bold", color="#2d1d10", zorder=10)
    et = ki["etalase"]
    ax.add_patch(Rectangle((et["x1"], et["z1"]), et["x2"] - et["x1"], et["z2"] - et["z1"],
                           facecolor=PAL["glass"], edgecolor="#0f766e", lw=0.8, zorder=9))
    ax.text((et["x1"] + et["x2"]) / 2, (et["z1"] + et["z2"]) / 2, "Etalase", ha="center", va="center", fontsize=3.9, fontweight="bold", color="#134e4a", zorder=10)
    sk = ki["sacks_k1"]
    ax.add_patch(Rectangle((sk["x1"], sk["z1"]), sk["x2"] - sk["x1"], sk["z2"] - sk["z1"],
                           facecolor="#e6d2a2", edgecolor="#78350f", lw=0.7, zorder=9))
    rk2 = ki["rack_k2"]
    ax.add_patch(Rectangle((rk2["x1"], rk2["z1"]), rk2["x2"] - rk2["x1"], rk2["z2"] - rk2["z1"],
                           facecolor="#d6b48c", edgecolor=PAL["wood_dark"], lw=0.7, zorder=9))
    fr2 = ki["fridge_k2"]
    ax.add_patch(Rectangle((fr2["x1"], fr2["z1"]), fr2["x2"] - fr2["x1"], fr2["z2"] - fr2["z1"],
                           facecolor="#bae6fd", edgecolor="#0284c7", lw=0.7, zorder=9))
    fz3 = ki["freezer_k3"]
    ax.add_patch(Rectangle((fz3["x1"], fz3["z1"]), fz3["x2"] - fz3["x1"], fz3["z2"] - fz3["z1"],
                           facecolor="#bae6fd", edgecolor="#0284c7", lw=0.7, zorder=9))
    rk4 = ki["rack_k4"]
    ax.add_patch(Rectangle((rk4["x1"], rk4["z1"]), rk4["x2"] - rk4["x1"], rk4["z2"] - rk4["z1"],
                           facecolor="#cbd5e1", edgecolor="#334155", lw=0.7, zorder=9))
    ch4 = ki["chest_k4"]
    ax.add_patch(Rectangle((ch4["x1"], ch4["z1"]), ch4["x2"] - ch4["x1"], ch4["z2"] - ch4["z1"],
                           facecolor="#f1f5f9", edgecolor="#64748b", lw=0.7, zorder=9))
    for wsh in ki["washer_k5"]:
        ax.add_patch(Rectangle((wsh["x"], wsh["z"]), 0.65, 0.65, facecolor="#bfdbfe", edgecolor="#1e40af", lw=0.7, zorder=9))
        ax.add_patch(Circle((wsh["x"] + 0.325, wsh["z"] + 0.325), 0.19, facecolor="white", edgecolor="#1e40af", lw=0.5, zorder=10))
    c5 = ki["counter_k5"]
    ax.add_patch(Rectangle((c5["x1"], c5["z1"]), c5["x2"] - c5["x1"], c5["z2"] - c5["z1"],
                           facecolor="#fde68a", edgecolor="#92400e", lw=0.7, zorder=9))

    # Doors K2 -> R1 & K4 -> R2-GD
    dh = ki["door_to_house"]
    ax.plot([dh["x1"], dh["x2"]], [ki["z1"], ki["z1"]], color="#fef3c7", lw=4.0, zorder=12)
    dg = ki["door_to_gudang"]
    ax.plot([dg["x1"], dg["x2"]], [ki["z1"], ki["z1"]], color="#e2e8f0", lw=4.0, zorder=12)

    # Bay badges & width labels
    for bay in KIOS_BAYS:
        cx = (bay["x1"] + bay["x2"]) / 2
        draw_badge(ax, cx, 88.25, bay["code"], fontsize=5.2, bg=bay["badge_bg"], zorder=20)
        ax.text(cx, 90.42 if bay["kind"] == "toko" else 89.85,
                bay["label"], ha="center", va="center",
                fontsize=4.15 if bay["kind"] != "vet" else 4.0,
                fontweight="bold", color="#1e293b", zorder=16,
                bbox=dict(boxstyle="round,pad=0.06", facecolor="white", edgecolor="none", alpha=0.72))

    # Lincak bambu SW corner of K1 terrace
    lb = LAYOUT["lincak"]
    ax.add_patch(Rectangle((lb["x1"], lb["z1"]), lb["x2"] - lb["x1"], lb["z2"] - lb["z1"],
                           facecolor=PAL["bamboo"], edgecolor=PAL["wood_dark"], lw=0.9, zorder=11))
    ax.text((lb["x1"] + lb["x2"]) / 2, (lb["z1"] + lb["z2"]) / 2, "Lincak\nBambu",
            ha="center", va="center", fontsize=3.7, fontweight="bold", color="#2d1d10", zorder=12)
    draw_badge(ax, lb["x2"] + 0.35, lb["z1"] + 0.30, lb["code"], fontsize=4.1, bg="#78350f")

    # K3 hanging birdcage
    bc = LAYOUT["k3_birdcage"]
    draw_birdcage_2d(ax, bc["x"], bc["z"], r=0.19)
    draw_badge(ax, bc["x"] + 0.55, bc["z"], bc["code"], fontsize=4.0, bg="#78350f")

    # K3 parked scooter
    for sc in LAYOUT["scooters"]:
        ax.add_patch(FancyBboxPatch((sc["x"] - 0.55, sc["z"] - 0.28), 1.10, 0.56,
                                    boxstyle="round,pad=0.05", facecolor=sc["color"], edgecolor="#1f2937", lw=0.8, zorder=10))

    # K6 concrete bench + white Drh. Septi signboard marker
    kb = LAYOUT["k6_bench"]
    ax.add_patch(Rectangle((kb["x1"], kb["z1"]), kb["x2"] - kb["x1"], kb["z2"] - kb["z1"],
                           facecolor="#cbd5e1", edgecolor="#475569", lw=0.7, zorder=10))
    vs = LAYOUT["vet_sign"]
    ax.add_patch(Rectangle((vs["x1"], vs["z"] - 0.12), vs["x2"] - vs["x1"], 0.20,
                           facecolor="white", edgecolor="#1f2937", lw=0.8, zorder=14))
    draw_badge(ax, (vs["x1"] + vs["x2"]) / 2, vs["z"] + 0.36, vs["code"], fontsize=3.9, bg="#475569")

    # Puri Laundry props (in front of K5)
    pr = LAYOUT["puri_laundry_props"]["rack"]
    ax.add_patch(Rectangle((pr["x1"], pr["z1"]), pr["x2"] - pr["x1"], pr["z2"] - pr["z1"],
                           facecolor="#e2e8f0", edgecolor="#475569", lw=1.0, hatch="|||", zorder=11))
    ax.text((pr["x1"] + pr["x2"]) / 2, pr["z1"] - 0.20, "Rak Jemuran Stainless",
            ha="center", va="bottom", fontsize=3.9, fontweight="bold", color="#1e293b", zorder=13,
            bbox=dict(boxstyle="round,pad=0.05", facecolor="white", edgecolor="none", alpha=0.84))
    ps = LAYOUT["puri_laundry_props"]["sign"]
    ax.add_patch(Rectangle((ps["x"] - 0.30, ps["z"] - 0.16), 0.60, 0.32,
                           facecolor=PAL["laundry_yellow"], edgecolor="#78350f", lw=0.9, zorder=12))
    ax.text(ps["x"] + 0.42, ps["z"], "Papan Kuning\n\"PURI LAUNDRY\"",
            ha="left", va="center", fontsize=3.8, fontweight="bold", color="#78350f", zorder=13,
            bbox=dict(boxstyle="round,pad=0.05", facecolor="#fef3c7", edgecolor="#d97706", lw=0.45, alpha=0.92))

    # TEH IDAMAN BOOTH + STEEL CANOPY + A-FRAME (SW apron)
    ti = LAYOUT["teh_idaman"]
    # Corner low planter wall
    pw = ti["planter_wall"]
    ax.add_patch(Rectangle((pw["x1"], pw["z1"]), pw["x2"] - pw["x1"], pw["z2"] - pw["z1"],
                           facecolor="#b5948f", edgecolor="#4b3532", lw=0.8, zorder=10))
    # Open black steel canopy footprint (dashed border!)
    ax.add_patch(Rectangle((ti["canopy_x1"], ti["canopy_z1"]),
                           ti["canopy_x2"] - ti["canopy_x1"], ti["canopy_z2"] - ti["canopy_z1"],
                           facecolor="#334155", alpha=0.14, edgecolor=PAL["iron"], lw=1.35, ls="--", zorder=9))
    for cx_p in [ti["canopy_x1"] + 0.08, ti["canopy_x2"] - 0.08]:
        for cz_p in [ti["canopy_z1"] + 0.08, ti["canopy_z2"] - 0.08]:
            ax.add_patch(Rectangle((cx_p - 0.06, cz_p - 0.06), 0.12, 0.12, facecolor=PAL["iron"], zorder=14))
    # Container booth
    ax.add_patch(Rectangle((ti["x1"], ti["z1"]), ti["x2"] - ti["x1"], ti["z2"] - ti["z1"],
                           facecolor=PAL["teh_green"], edgecolor="#064e3b", lw=1.4, zorder=11))
    ax.text((ti["x1"] + ti["x2"]) / 2, (ti["z1"] + ti["z2"]) / 2,
            "TEH\nIDAMAN", ha="center", va="center", fontsize=4.6, fontweight="bold", color="white", zorder=13)
    draw_badge(ax, ti["x1"] + 0.36, ti["z1"] - 0.28, ti["code"], fontsize=4.7, bg=PAL["teh_green"])
    # Hanging birdcages under canopy
    for hcx, hcz in ti["hanging_cages"]:
        draw_birdcage_2d(ax, hcx, hcz, r=0.14, zorder=14)
    # A-frame "CUP JUMBO 3.000"
    af = ti["aframe"]
    ax.add_patch(Rectangle((af["x"] - af["w"] / 2, af["z"] - af["d"] / 2), af["w"], af["d"],
                           facecolor="#ffffff", edgecolor="#1f2937", lw=0.9, zorder=12))
    ax.text(af["x"] + 0.45, af["z"] - 0.15, "A-frame:\n\"CUP JUMBO 3.000\"", ha="left", va="center",
            fontsize=3.5, fontweight="bold", color="#0f172a", zorder=13,
            bbox=dict(boxstyle="round,pad=0.05", facecolor="white", edgecolor="#94a3b8", lw=0.4, alpha=0.92))

    # R1: Rumah Utama (dinding semen abu-abu, genteng cokelat)
    ho = LAYOUT["house"]
    ax.add_patch(Rectangle((ho["x1"], ho["z1"]), ho["x2"] - ho["x1"], ho["z2"] - ho["z1"],
                           facecolor="#e6e4de", edgecolor=PAL["wall_outline"], lw=2.2, zorder=7))
    room_tints = {
        "R1-RT": "#f0eee9", "R1-KT3": "#e8eee4", "R1-KT1": "#e8eee4",
        "R1-KT2": "#e8eee4", "R1-RM": "#f4f1ea",
    }
    for rm in ho["rooms"]:
        ax.add_patch(Rectangle((rm["x1"], rm["z1"]), rm["x2"] - rm["x1"], rm["z2"] - rm["z1"],
                               facecolor=room_tints.get(rm["code"], "#f3f4f6"),
                               edgecolor=PAL["wall_outline"], lw=1.2, zorder=8))
        cx, cy = (rm["x1"] + rm["x2"]) / 2, (rm["z1"] + rm["z2"]) / 2
        ax.text(cx, cy - 0.16, rm["name"], ha="center", va="center", fontsize=5.3, fontweight="bold", color="#1f2937", zorder=12)
        ax.text(cx, cy + 0.62, f"{rm['x2']-rm['x1']:.1f}×{rm['z2']-rm['z1']:.1f} m", ha="center", va="center", fontsize=4.5, color="#475569", zorder=12)
        draw_badge(ax, rm["x1"] + 0.72, rm["z1"] + 0.44, rm["code"], fontsize=4.2, bg="#475569")

    # Overhang dashed line around R1 (clipped on south edge where R1 joins K1–K3 wall)
    ax.add_patch(Rectangle((ho["x1"] - ho["overhang"], ho["z1"] - ho["overhang"]),
                           (ho["x2"] - ho["x1"]) + 2 * ho["overhang"],
                           (ho["z2"] - ho["z1"]) + ho["overhang"],
                           facecolor="none", edgecolor=PAL["roof_tile"], lw=1.0, ls="--", zorder=11))
    # Small sloped asbestos canopy along west house wall (Foto 4)
    wc = ho["west_canopy"]
    ax.add_patch(Rectangle((wc["x1"], wc["z1"]), wc["x2"] - wc["x1"], wc["z2"] - wc["z1"],
                           facecolor=PAL["asbestos_wave"], alpha=0.65, edgecolor="#374151", lw=0.9, ls="--", zorder=12))
    draw_badge(ax, wc["x1"] - 0.62, (wc["z1"] + wc["z2"]) / 2, wc["code"], fontsize=4.1, bg="#4b5563")

    sd1, sd2 = ho["west_side_door_z"]
    ax.plot([ho["x1"], ho["x1"]], [sd1, sd2], color="#f0eee9", lw=4.0, zorder=12)
    ax.plot([ho["x1"], ho["x1"] - 0.62], [sd1, sd1], color=PAL["wood_door"], lw=1.6, zorder=13)
    bd1, bd2 = ho["north_back_door_x"]
    ax.plot([bd1, bd2], [ho["z1"], ho["z1"]], color="#f4f1ea", lw=4.0, zorder=12)
    ax.plot([bd1, bd1], [ho["z1"], ho["z1"] - 0.65], color=PAL["wood_door"], lw=1.6, zorder=13)
    for wz1, wz2 in ho["west_windows_z"]:
        ax.plot([ho["x1"], ho["x1"]], [wz1, wz2], color="#0284c7", lw=3.6, zorder=13)
    for wx1, wx2 in ho["north_windows_x"]:
        ax.plot([wx1, wx2], [ho["z1"], ho["z1"]], color="#0284c7", lw=3.6, zorder=13)
    draw_badge(ax, 69.5, 82.6, ho["code"], fontsize=6.4, bg="#9a3412")

    # R2: Sayap Timur (atap seng/asbes)
    ew = LAYOUT["east_wing"]
    ax.add_patch(Rectangle((ew["x1"], ew["z1"]), ew["x2"] - ew["x1"], ew["z2"] - ew["z1"],
                           facecolor="#e5e7eb", edgecolor=PAL["wall_outline"], lw=2.2, zorder=7))
    ew_tints = {"R2-GD": "#f1f5f9", "R2-DP": "#fef3c7", "R2-KM": "#e0f2fe"}
    for rm in ew["rooms"]:
        ax.add_patch(Rectangle((rm["x1"], rm["z1"]), rm["x2"] - rm["x1"], rm["z2"] - rm["z1"],
                               facecolor=ew_tints.get(rm["code"], "#e5e7eb"),
                               edgecolor=PAL["wall_outline"], lw=1.2, zorder=8))
        cx, cy = (rm["x1"] + rm["x2"]) / 2, (rm["z1"] + rm["z2"]) / 2
        ax.text(cx, cy - 0.14, rm["name"], ha="center", va="center", fontsize=5.3, fontweight="bold", color="#1f2937", zorder=12)
        ax.text(cx, cy + 0.60, f"{rm['x2']-rm['x1']:.1f}×{rm['z2']-rm['z1']:.1f} m", ha="center", va="center", fontsize=4.5, color="#475569", zorder=12)
        draw_badge(ax, rm["x1"] + 0.72, rm["z1"] + 0.44, rm["code"], fontsize=4.2, bg="#334155")
    for wz1, wz2 in ew["east_windows_z"]:
        ax.plot([ew["x2"], ew["x2"]], [wz1, wz2], color="#0284c7", lw=3.6, zorder=13)
    nd1, nd2 = ew["north_door_x"]
    ax.plot([nd1, nd2], [ew["z1"], ew["z1"]], color="#e0f2fe", lw=4.0, zorder=12)
    ax.plot([nd1, nd1], [ew["z1"], ew["z1"] - 0.62], color=PAL["wood_door"], lw=1.6, zorder=13)
    ax.plot([73.6, 73.6], [80.8, 81.8], color="#f4f1ea", lw=4.0, zorder=12)
    ax.plot([73.6, 73.6], [85.0, 85.9], color="#f0eee9", lw=4.0, zorder=12)
    draw_badge(ax, 77.4, 78.6, ew["code"], fontsize=6.4, bg="#334155")

    # TB1: Back Terrace
    bt = LAYOUT["back_terrace"]
    ax.add_patch(Rectangle((bt["x1"], bt["z1"]), bt["x2"] - bt["x1"], bt["z2"] - bt["z1"],
                           facecolor="#d6d3d1", edgecolor="#57534e", lw=1.0, zorder=6))
    ax.text((bt["x1"] + bt["x2"]) / 2, (bt["z1"] + bt["z2"]) / 2, "Teras Belakang (Utara)",
            ha="center", va="center", fontsize=5.0, fontweight="bold", color="#292524", zorder=7)
    draw_badge(ax, bt["x1"] + 0.55, bt["z1"] + 0.35, bt["code"], fontsize=4.5, bg="#57534e")

    # L1: Backyard border
    by = LAYOUT["backyard"]
    ax.add_patch(Rectangle((by["x1"], by["z1"]), by["x2"] - by["x1"], by["z2"] - by["z1"],
                           facecolor="#8bb364", alpha=0.38, edgecolor="#166534", lw=1.35, ls="--", zorder=2.5))
    draw_badge(ax, 81.1, 66.85, by["code"], fontsize=5.6, bg="#166534")

    # PG1: Black wrought-iron fence & gate along Gang Masjid (Foto 4)
    sg = LAYOUT["side_gate"]
    ax.plot([sg["x"], sg["x"]], [sg["z1"], sg["z2"]], color=PAL["iron"], lw=3.2, ls=(0, (3, 1.5)), zorder=13)
    draw_badge(ax, sg["x"] - 0.85, (sg["z1"] + sg["z2"]) / 2, sg["code"], fontsize=4.6, bg="#111827")

    # Stepping stones
    for sx, sz in LAYOUT["stepping_stones"]:
        ax.add_patch(FancyBboxPatch((sx - 0.28, sz - 0.20), 0.56, 0.40,
                                    boxstyle="round,pad=0.05", facecolor=PAL["stone"], edgecolor="#6b7280", lw=0.65, zorder=5))

    # Well S1
    wl = LAYOUT["well"]
    ax.add_patch(Rectangle((wl["pad_x1"], wl["pad_z1"]), wl["pad_x2"] - wl["pad_x1"], wl["pad_z2"] - wl["pad_z1"],
                           facecolor="#cbd5e1", edgecolor="#475569", lw=0.8, zorder=5))
    ax.add_patch(Circle((wl["cx"], wl["cz"]), wl["r"], facecolor="#94a3b8", edgecolor="#334155", lw=1.1, zorder=8))
    ax.add_patch(Circle((wl["cx"], wl["cz"]), wl["r"] * 0.68, facecolor=PAL["water"], edgecolor="#1e3a8a", lw=0.75, zorder=9))
    draw_badge(ax, wl["pad_x1"] + 0.30, wl["pad_z2"] - 0.25, wl["code"], fontsize=4.4, bg="#0369a1")

    # Clothesline JM1
    cl = LAYOUT["clothesline"]
    ax.plot([cl["x1"], cl["x2"]], [cl["z"], cl["z"]], color="#475569", lw=1.4, zorder=10)
    for i, cc in enumerate(["#ef4444", "#3b82f6", "#facc15", "#f8fafc", "#ec4899"]):
        cx = cl["x1"] + 0.14 + i * 0.36
        ax.add_patch(Rectangle((cx, cl["z"] - 0.10), 0.26, 0.20, facecolor=cc, edgecolor="#334155", lw=0.4, zorder=11))
    draw_badge(ax, cl["x2"] + 0.42, cl["z"], cl["code"], fontsize=4.2, bg="#64748b")

    # Gazebo G1
    gz = LAYOUT["gazebo"]
    ax.add_patch(Rectangle((gz["x1"] - gz["overhang"], gz["z1"] - gz["overhang"]),
                           (gz["x2"] - gz["x1"]) + 2 * gz["overhang"],
                           (gz["z2"] - gz["z1"]) + 2 * gz["overhang"],
                           facecolor="#c97d5e", alpha=0.28, edgecolor=PAL["roof_tile"], lw=1.0, ls="--", zorder=8))
    ax.add_patch(Rectangle((gz["x1"], gz["z1"]), gz["x2"] - gz["x1"], gz["z2"] - gz["z1"],
                           facecolor="#b88450", edgecolor=PAL["wood_dark"], lw=1.8, zorder=9))
    ax.add_patch(Rectangle((gz["x1"] + 0.65, gz["z1"] + 0.65), gz["x2"] - gz["x1"] - 1.30, gz["z2"] - gz["z1"] - 1.30,
                           facecolor=PAL["mat_tikar"], edgecolor="#8c6d38", lw=0.75, zorder=10))
    gcx, gcz = (gz["x1"] + gz["x2"]) / 2, (gz["z1"] + gz["z2"]) / 2
    ax.add_patch(Rectangle((gcx - 0.46, gcz - 0.34), 0.92, 0.68, facecolor=PAL["wood_dark"], edgecolor="#2d1d10", lw=0.75, zorder=11))
    ax.text(gcx, gz["z1"] + 0.36, "GAZEBO (3.6×3.6 m)", ha="center", va="center", fontsize=4.5, fontweight="bold",
            color="#3f2310", zorder=14, bbox=dict(boxstyle="round,pad=0.07", facecolor="#f8efe0", edgecolor="none", alpha=0.86))
    draw_badge(ax, gcx, gz["z2"] - 0.36, gz["code"], fontsize=5.6, bg="#92400e")

    # Chicken Coop KA1
    cp = LAYOUT["coop"]
    rn = cp["run"]
    ax.add_patch(Rectangle((rn["x1"], rn["z1"]), rn["x2"] - rn["x1"], rn["z2"] - rn["z1"],
                           facecolor=PAL["earth"], edgecolor="#785e3e", lw=0.95, ls="--", zorder=5))
    ax.text((rn["x1"] + rn["x2"]) / 2, rn["z2"] - 0.30, "Umbaran / Sekam (KA1-UM)",
            ha="center", va="center", fontsize=4.3, fontweight="bold", color="#fef3c7", zorder=6)
    ax.add_patch(Rectangle((cp["x1"], cp["z1"]), cp["x2"] - cp["x1"], cp["z2"] - cp["z1"],
                           facecolor=PAL["straw"], edgecolor=PAL["wood_dark"], lw=1.8, zorder=8))
    mid_x = (cp["x1"] + cp["x2"]) / 2
    ax.plot([mid_x, mid_x], [cp["z1"], cp["z2"]], color=PAL["wood_dark"], lw=1.3, zorder=10)
    for idx, (cx, cz, _zk, ccol) in enumerate(LAYOUT["chickens"]):
        draw_chicken_2d(ax, cx, cz, ccol, angle=(idx * 57) % 360)
    ax.text(mid_x, cp["z2"] - 0.14, "KANDANG AYAM (5.0×3.0 m)", ha="center", va="bottom", fontsize=4.3, fontweight="bold",
            color="#3f2d18", zorder=15, bbox=dict(boxstyle="round,pad=0.06", facecolor="#fef3c7", edgecolor="none", alpha=0.90))
    draw_badge(ax, mid_x, cp["z1"] + 0.78, cp["code"], fontsize=5.4, bg="#475569")

    # Trees
    for ti_tree in LAYOUT["trees"]:
        tx, tz = ti_tree["x"], ti_tree["z"]
        if ti_tree["kind"] == "banana":
            for ox, oz, sr in [(0, 0, 0.72), (0.50, 0.28, 0.52), (-0.40, 0.42, 0.48)]:
                ax.add_patch(Circle((tx + ox, tz + oz), sr, facecolor=PAL["foliage_banana"], alpha=0.80, edgecolor="#2d5a12", lw=0.65, zorder=14))
        elif ti_tree["kind"] == "mango":
            ax.add_patch(Circle((tx, tz), ti_tree["r"], facecolor=PAL["foliage_mango"], alpha=0.82, edgecolor="#1f4219", lw=0.85, zorder=14))
        elif ti_tree["kind"] == "coconut":
            for ang in range(0, 360, 45):
                rad = math.radians(ang)
                ax.add_patch(mpatches.Ellipse((tx + math.cos(rad) * 0.80, tz + math.sin(rad) * 0.80),
                                              1.45, 0.35, angle=ang, facecolor=PAL["foliage_coconut"],
                                              alpha=0.88, edgecolor="#1e4016", lw=0.55, zorder=14))
        draw_badge(ax, tx, tz, ti_tree["code"], fontsize=4.8, bg="#166534", zorder=32)

    # Boundary fences PG2
    ax.plot([by["x1"], by["x2"]], [by["z1"], by["z1"]], color="#3f3f46", lw=2.8, zorder=16)
    ax.plot([by["x2"], by["x2"]], [by["z1"], pl["z2"]], color="#3f3f46", lw=2.8, zorder=16)
    ax.plot([by["x1"], by["x1"]], [by["z1"], 72.2], color="#3f3f46", lw=2.6, zorder=16)
    draw_badge(ax, 82.8, 69.8, LAYOUT["fence"]["code"], fontsize=4.4, bg="#3f3f46")

    # Dimension lines
    draw_dim_line_h(ax, ki["x1"], ki["x2"], 65.15, f"Total Lebar 6 Kios / Plot: 18.8 m ({m2s(18.8):.1f} st)", offset_y=-0.20)
    # Individual bay width dims right under front terrace (Z=93.65? better at Z=86.95 above kios!)
    for bay in KIOS_BAYS:
        draw_dim_line_h(ax, bay["x1"], bay["x2"], 87.05, f"{bay['width']:.1f}m",
                        color="#92400e" if bay["kind"] == "toko" else "#334155",
                        fontsize=4.7, offset_y=-0.16)
    draw_dim_line_v(ax, 83.25, by["z1"], by["z2"], f"Latar {by['z2']-by['z1']:.1f} m", color="#166534", fontsize=5.3, offset_x=0.35, rotation=270)
    draw_dim_line_v(ax, 83.25, ho["z1"], ho["z2"], f"Rumah {ho['z2']-ho['z1']:.1f} m", color="#9a3412", fontsize=5.3, offset_x=0.35, rotation=270)
    draw_dim_line_v(ax, 83.25, ki["z1"], ap["z2"], f"Kios+Apron {ap['z2']-ki['z1']:.1f} m", color="#0369a1", fontsize=5.2, offset_x=0.35, rotation=270)
    draw_dim_line_v(ax, 58.65, pl["z1"], pl["z2"], f"Total Kedalaman: {pl['z2']-pl['z1']:.1f} m ({m2s(pl['z2']-pl['z1']):.1f} st)", offset_x=-0.34)

    draw_compass(ax, 84.3, 66.2, r=0.84, inverted_y=True)
    draw_scale_bar(ax, 59.4, 103.85, length_m=5.0, inverted_y=True)
    ax.axis("off")

    # ==================================================================
    # RIGHT INFO PANEL
    # ==================================================================
    ax_info.set_xlim(0, 10)
    ax_info.set_ylim(0, 15.2)
    ax_info.axis("off")
    ax_info.add_patch(FancyBboxPatch((0.08, 0.08), 9.84, 15.04, boxstyle="round,pad=0.10",
                                     facecolor="#ffffff", edgecolor="#cbd5e1", lw=1.2))

    # Original 2:1 signboard reference preview
    ax_info.text(5.0, 14.72, "REFERENSI PAPAN ASLI — SN1 (2:1, OPSIONAL FASAD)", ha="center", va="center",
                 fontsize=7.6, fontweight="bold", color="#7c2d12")
    if sign_img is not None:
        oi = OffsetImage(sign_img, zoom=0.205)
        ab = AnnotationBbox(oi, (5.0, 13.56), frameon=True,
                            bboxprops=dict(edgecolor="#991b1b", lw=1.0, facecolor="#f5cf63"))
        ax_info.add_artist(ab)
    ax_info.text(5.0, 12.48, "papan_toko_mbak_sati.png (4.0×2.0 m / 17.0×8.5 st) — arsip referensi (tidak terpasang di Street View)",
                 ha="center", va="center", fontsize=5.2, color="#475569")

    # Street View Checklist Note
    ax_info.add_patch(FancyBboxPatch((0.30, 10.90), 9.40, 1.32, boxstyle="round,pad=0.08",
                                     facecolor="#fef3c7", edgecolor="#d97706", lw=1.2))
    ax_info.text(0.50, 11.96, "DETAIL OTENTIK GOOGLE STREET VIEW (4 FOTO):", fontsize=6.4,
                 fontweight="bold", color="#92400e", va="center")
    ax_info.text(
        0.50, 11.38,
        "• 6 pintu kios + folding gate merah marun + pilar putih sudut lengkung.\n"
        "• K1–K2–K3 tanpa dinding sekat penuh (bukaan lebar \"TERHUBUNG DALAM\").\n"
        "• Atap teras asbes miring + parapet beton bertangga berornamen ventilasi bulat.\n"
        "• Dinding barat K1 pink/salem pudar; R1 semen abu-abu + kanopi asbes & pagar besi.",
        fontsize=5.2, color="#78350f", va="center", linespacing=1.28,
    )

    # Zone table (21 rows!)
    ax_info.text(0.36, 10.56, "TABEL DIMENSI 6 PINTU KIOS, TEH IDAMAN & BANGUNAN", fontsize=7.2,
                 fontweight="bold", color="#1e293b", va="center")
    rows = [
        ("K1", "Toko Mbak Sati 1 (Lebar, ≠sekat)", "3.6×4.0 m", "15.3×17.0 st", "+0.55"),
        ("K2", "Toko Mbak Sati 2 (Lebar, ≠sekat)", "3.6×4.0 m", "15.3×17.0 st", "+0.55"),
        ("K3", "Toko Mbak Sati 3 (Gabung+Sangkar)", "2.9×4.0 m", "12.3×17.0 st", "+0.55"),
        ("K4", "Gudang (Folding gate 1/2 buka)", "2.9×4.0 m", "12.3×17.0 st", "+0.55"),
        ("K5", "Puri Laundry (+Rak & Papan)", "2.9×4.0 m", "12.3×17.0 st", "+0.55"),
        ("K6", "Kosongan/ex. Drh. Septi (Tutup)", "2.9×4.0 m", "12.3×17.0 st", "+0.55"),
        ("T1", "Teras & Atap Asbes Miring", "18.8×1.8 m", "79.9×7.7 st", "+0.55"),
        ("TI", "Booth Teh Idaman + Kanopi Baja", "2.4×1.4 m*", "10.2×6.0 st", "+0.42"),
        ("LB", "Lincak Bambu Sudut SW", "1.3×0.8 m", "5.5×3.4 st", "+0.55"),
        ("PL-R/S", "Rak Stainless & Papan Kuning", "2.2×0.8 m", "9.4×3.4 st", "+0.42"),
        ("PV", "Plang Drh. Septi (Atas K6)", "1.9×0.7 m", "8.1×2.9 st", "+2.18"),
        ("AP1", "Pelataran Beton Depan", "18.8×3.0 m", "79.9×12.8 st", "+0.42"),
        ("SL1", "Selokan Beton Barat", "lebar 0.6 m", "2.6 st", "-0.30"),
        ("LP1", "Lampu Jalan Sudut SW", "tinggi 4.9 m", "20.8 st", "+0.42"),
        ("R1", "Rumah Utama (Semen+Genteng)", "9.4×11.6 m", "40.0×49.3 st", "+0.55"),
        ("KC1", "Kanopi Asbes Barat R1", "0.7×6.2 m", "3.1×26.4 st", "+2.38"),
        ("R2", "Sayap Timur (Atap Seng)", "7.6×11.6 m", "32.3×49.3 st", "+0.55"),
        ("PG1", "Pagar Besi Hitam (Gang)", "panjang 3.8 m", "16.2 st", "+0.45"),
        ("L1", "Latar Belakang Utara", "17.4×9.8 m", "74.0×41.7 st", "0.00"),
        ("G1", "Gazebo Limas Kayu", "3.6×3.6×4.2", "15.3×15.3×18", "+0.50"),
        ("KA1", "Kandang Ayam Panggung", "5.0×3.0×2.7", "21.3×12.8×11", "+0.65"),
        ("S1/JM1", "Sumur Cincin / Jemuran", "2.0×1.8 m", "8.5×7.7 st", "0.00"),
    ]
    y_top = 10.12
    row_h = 0.345
    ax_info.add_patch(Rectangle((0.28, y_top - 0.14), 9.44, 0.34, facecolor="#1e293b", edgecolor="none"))
    for cx, label in [(0.38, "Kode"), (1.28, "Komponen"), (5.00, "Dimensi (m)"), (6.95, "Studs"), (8.82, "Elev.")]:
        ax_info.text(cx, y_top + 0.03, label, fontsize=5.35, fontweight="bold", color="white", va="center")
    for idx, r in enumerate(rows):
        ry = y_top - (idx + 1) * row_h
        bg = "#fef9ec" if idx < 3 else ("#f8fafc" if idx % 2 == 0 else "#ffffff")
        ax_info.add_patch(Rectangle((0.28, ry - 0.14), 9.44, row_h, facecolor=bg, edgecolor="#e2e8f0", lw=0.4))
        ax_info.text(0.38, ry + 0.03, r[0], fontsize=5.0, fontweight="bold", color="#9a3412", va="center")
        ax_info.text(1.28, ry + 0.03, r[1], fontsize=4.95, color="#1f2937", va="center")
        ax_info.text(5.00, ry + 0.03, r[2], fontsize=4.9, color="#334155", va="center")
        ax_info.text(6.95, ry + 0.03, r[3], fontsize=4.8, color="#475569", va="center")
        ax_info.text(8.82, ry + 0.03, r[4], fontsize=4.9, color="#334155", va="center")

    # Legend
    ly = 2.02
    ax_info.text(0.34, ly + 0.16, "LEGENDA WARNA & MATERIAL STREET VIEW", fontsize=6.9, fontweight="bold", color="#1e293b")
    swatches = [
        (PAL["folding_maroon"], "Folding Gate Merah Marun"), (PAL["pillar_white"], "Pilar Putih Sudut Lengkung"),
        (PAL["wall_pink_kios"], "Dinding Barat K1 Pink/Salem"), (PAL["wall_cement"], "Dinding R1 Semen Abu-abu"),
        (PAL["parapet_grey"], "Parapet Beton Bertangga"), (PAL["asbestos_wave"], "Atap Teras Asbes Miring"),
        (PAL["teh_green"], "Booth Kontainer Teh Idaman"), (PAL["laundry_yellow"], "Papan Kuning Puri Laundry"),
        (PAL["roof_tile"], "Genteng Cokelat R1 / G1"), (PAL["roof_tin"], "Atap Seng Abu-abu R2"),
        (PAL["ditch_water"], "Selokan Beton Barat"), (PAL["iron"], "Pagar/Kanopi Besi Hitam"),
    ]
    for i, (col, txt) in enumerate(swatches):
        c, r = i % 2, i // 2
        sx = 0.36 + c * 4.76
        sy = ly - 0.16 - r * 0.27
        ax_info.add_patch(Rectangle((sx, sy - 0.08), 0.34, 0.17, facecolor=col, edgecolor="#334155", lw=0.55))
        ax_info.text(sx + 0.45, sy, txt, fontsize=5.2, color="#334155", va="center")

    ax_info.text(5.0, 0.22,
                 "*Kanopi rangka besi terbuka Teh Idaman: 4.2×2.7 m  •  Total lebar 6 kios: 3.6+3.6+2.9+2.9+2.9+2.9 = 18.8 m.",
                 ha="center", va="center", fontsize=5.0, style="italic", color="#64748b")

    out_path = OUT_DIR / "toko_sati_v2_denah.png"
    fig.savefig(out_path, dpi=200)
    plt.close(fig)
    return out_path


# ==============================================================================
# 3. ORTHOGRAPHIC 4-SIDE ELEVATIONS (STREET-VIEW AUTHENTIC)
# ==============================================================================
def draw_elev_tree(ax: plt.Axes, x: float, kind: str, h: float, r: float, base_y: float = 0.0, zorder: int = 3) -> None:
    if kind == "banana":
        for ox, sh in [(-0.30, 0.85), (0.0, 1.0), (0.34, 0.78)]:
            ax.add_patch(Rectangle((x + ox - 0.07, base_y), 0.14, sh * h * 0.68, facecolor="#5a7a32", edgecolor="#2d3f18", lw=0.55, zorder=zorder))
            for ang in [25, -25, 60, -60, 0]:
                rad = math.radians(ang)
                ax.add_patch(mpatches.Ellipse((x + ox + math.sin(rad) * 0.50, base_y + sh * h * 0.72 + math.cos(rad) * 0.15),
                                              1.05, 0.24, angle=-ang, facecolor=PAL["foliage_banana"], edgecolor="#2d5a12", lw=0.45, zorder=zorder + 1))
    elif kind == "mango":
        ax.add_patch(Rectangle((x - 0.17, base_y), 0.34, h * 0.50, facecolor=PAL["trunk"], edgecolor="#2b2118", lw=0.65, zorder=zorder))
        for ox, oy, cr in [(0, h * 0.72, r * 0.76), (-r * 0.44, h * 0.62, r * 0.52), (r * 0.44, h * 0.64, r * 0.50)]:
            ax.add_patch(Circle((x + ox, base_y + oy), cr, facecolor=PAL["foliage_mango"], edgecolor="#1f4219", lw=0.65, zorder=zorder + 1))
    elif kind == "coconut":
        xs = [x, x + 0.16, x + 0.28, x + 0.32]
        ys = [base_y, base_y + h * 0.32, base_y + h * 0.64, base_y + h * 0.90]
        ax.plot(xs, ys, color=PAL["trunk"], lw=6.0, solid_capstyle="round", zorder=zorder)
        top_x, top_y = xs[-1], ys[-1]
        for ang in [-75, -45, -15, 15, 45, 75, 105, -105]:
            rad = math.radians(ang)
            ax.add_patch(mpatches.Ellipse((top_x + math.sin(rad) * 1.05, top_y + math.cos(rad) * 0.32 - 0.14),
                                          1.9, 0.30, angle=-ang + 90, facecolor=PAL["foliage_coconut"], edgecolor="#1e4016", lw=0.45, zorder=zorder + 1))


def draw_chicken_elev(ax: plt.Axes, x: float, y: float, color: str = "#f6f2e8", flip: float = 1.0, zorder: int = 12) -> None:
    ax.add_patch(mpatches.Ellipse((x, y + 0.18), 0.30, 0.22, facecolor=color, edgecolor="#2b2118", lw=0.5, zorder=zorder))
    ax.add_patch(Circle((x + 0.14 * flip, y + 0.30), 0.08, facecolor=color, edgecolor="#2b2118", lw=0.5, zorder=zorder + 1))
    ax.add_patch(Circle((x + 0.15 * flip, y + 0.38), 0.035, facecolor="#dc2626", edgecolor="none", zorder=zorder + 2))


def draw_arched_bay_front(ax: plt.Axes, bay: dict[str, Any], fy: float, top_y: float, pw: float = 0.26, ar: float = 0.36) -> None:
    """Draws a white arched concrete bay opening with maroon folding gate."""
    ox1, ox2 = bay["x1"] + pw / 2, bay["x2"] - pw / 2
    # Dark interior recess
    ax.add_patch(Rectangle((ox1, fy), ox2 - ox1, top_y - fy, facecolor="#2a2426", edgecolor="none", zorder=6.5))
    # Subtle interior clues
    if bay["kind"] == "toko":
        ax.add_patch(Rectangle((ox1 + 0.35, fy), (ox2 - ox1) * 0.45, 1.85, facecolor="#cbd5e1", alpha=0.42, zorder=6.7))
        ax.add_patch(Rectangle((ox1 + 0.40, fy + 0.25), (ox2 - ox1) * 0.35, 0.18, facecolor="#94a3b8", zorder=6.8))
    elif bay["kind"] == "gudang":
        ax.add_patch(Rectangle((ox1 + 0.65, fy), 0.95, 0.85, facecolor="#e2e8f0", alpha=0.72, edgecolor="#64748b", lw=0.5, zorder=6.8))
    elif bay["kind"] == "laundry":
        ax.add_patch(Rectangle((ox1 + 0.55, fy), 1.15, 0.92, facecolor="#f1f5f9", alpha=0.75, edgecolor="#475569", lw=0.5, zorder=6.8))

    # Maroon folding gate panels
    if bay["gate_state"] == "closed":
        ax.add_patch(Rectangle((ox1, fy), ox2 - ox1, top_y - fy,
                               facecolor=PAL["folding_maroon"], edgecolor=PAL["folding_maroon_dk"], lw=0.8, zorder=7.2))
        for gx in np.arange(ox1 + 0.14, ox2 - 0.05, 0.16):
            ax.plot([gx, gx], [fy, top_y], color=PAL["folding_maroon_hi"], lw=0.85, zorder=7.3)
            ax.plot([gx + 0.06, gx + 0.06], [fy, top_y], color=PAL["folding_maroon_dk"], lw=0.55, zorder=7.3)
    else:
        bundle = 0.36 if bay["gate_state"] == "open" else 0.52
        for bx in [ox1, ox2 - bundle]:
            ax.add_patch(Rectangle((bx, fy), bundle, top_y - fy,
                                   facecolor=PAL["folding_maroon"], edgecolor=PAL["folding_maroon_dk"], lw=0.6, zorder=7.2))
            for gx in np.arange(bx + 0.07, bx + bundle - 0.02, 0.09):
                ax.plot([gx, gx], [fy, top_y], color=PAL["folding_maroon_hi"], lw=0.65, zorder=7.3)

    # Curved white concrete arch corner spandrels (Foto 1 signature!)
    ax.add_patch(MplPolygon([
        (ox1, top_y), (ox1 + ar, top_y),
        *[(ox1 + ar - ar * math.cos(t), top_y - ar + ar * math.sin(t)) for t in np.linspace(math.pi / 2, math.pi, 10)],
    ], closed=True, facecolor=PAL["pillar_white"], edgecolor=PAL["pillar_shadow"], lw=0.4, zorder=8))
    ax.add_patch(MplPolygon([
        (ox2, top_y), (ox2 - ar, top_y),
        *[(ox2 - ar + ar * math.cos(t), top_y - ar + ar * math.sin(t)) for t in np.linspace(math.pi / 2, 0, 10)],
    ], closed=True, facecolor=PAL["pillar_white"], edgecolor=PAL["pillar_shadow"], lw=0.4, zorder=8))


def draw_birdcage_elev(ax: plt.Axes, x: float, y_hook: float, w: float = 0.34, h: float = 0.44, zorder: int = 13) -> None:
    ax.plot([x, x], [y_hook, y_hook - 0.14], color=PAL["iron"], lw=0.8, zorder=zorder)
    y_top = y_hook - 0.14
    ax.add_patch(MplPolygon([(x - w / 2, y_top - h * 0.25), (x, y_top), (x + w / 2, y_top - h * 0.25)],
                            closed=True, facecolor="#8c5a32", edgecolor="#3f2715", lw=0.6, zorder=zorder))
    ax.add_patch(Rectangle((x - w / 2, y_top - h), w, h * 0.75, facecolor="#d6a86e", alpha=0.85,
                           edgecolor="#5a381d", lw=0.7, hatch="||", zorder=zorder))


def render_orthographic(sign_img: Image.Image | None) -> Path:
    fig, axes = plt.subplots(2, 2, figsize=(17.2, 11.2), dpi=200, facecolor="#f8f6f0")
    fig.subplots_adjust(left=0.045, right=0.975, top=0.892, bottom=0.058, wspace=0.12, hspace=0.27)
    fig.suptitle(
        "TAMPAK ORTHOGRAPHIC 4 SISI — TOKO MBAK SATI v2 (DETAIL GOOGLE STREET VIEW)",
        fontsize=15.0, fontweight="bold", color="#1b2430", y=0.960,
    )
    fig.text(
        0.5, 0.927,
        f"Skala 1 m = {STUDS_PER_METER:.2f} studs ({SCALE_STATUS})  •  6 Pintu Kios (18.8 m) + Parapet Bertangga + Booth Teh Idaman + Kanopi Asbes Barat + Pagar Besi Hitam",
        ha="center", va="center", fontsize=8.4, color="#475569",
    )

    ki = LAYOUT["kios"]
    tr = LAYOUT["terrace"]
    ho = LAYOUT["house"]
    ew = LAYOUT["east_wing"]
    bt = LAYOUT["back_terrace"]
    gz = LAYOUT["gazebo"]
    cp = LAYOUT["coop"]
    ti = LAYOUT["teh_idaman"]
    fy = LAYOUT["plot"]["floor_y"]

    def setup_elev_ax(ax: plt.Axes, title: str, xlim: tuple[float, float], ylim: tuple[float, float], xlabel: str) -> None:
        ax.set_facecolor("#e7f0f7")
        for i in range(6):
            frac = i / 6
            ax.axhspan(ylim[1] * frac, ylim[1] * (frac + 1 / 6), color=plt.cm.Blues(0.05 + 0.14 * frac), zorder=0)
        ax.axhspan(ylim[0], 0.0, color="#8f7856", zorder=1)
        ax.axhline(0.0, color="#3f2e1e", lw=1.1, zorder=2)
        ax.axhline(fy, color="#64748b", lw=0.4, ls=":", zorder=1)
        ax.set_xlim(*xlim)
        ax.set_ylim(*ylim)
        ax.set_aspect("equal")
        ax.set_title(title, fontsize=9.8, fontweight="bold", color="#1e293b", pad=7)
        ax.set_xlabel(xlabel, fontsize=7.4, color="#334155")
        ax.set_ylabel("Tinggi Y (m)", fontsize=7.4, color="#334155")
        ax.tick_params(labelsize=6.6, colors="#334155")
        ax.grid(axis="y", color="#cbd5e1", lw=0.35, ls=":", alpha=0.7)

    # ------------------------------------------------------------------
    # PANEL 1: TAMPAK DEPAN / SELATAN (6 Pintu + Parapet + Teh Idaman)
    # ------------------------------------------------------------------
    # Panel 1: adjusted xlim & left dim line + Drh. Septi sign + Puri Laundry vertical sign readability
    ax = axes[0, 0]
    setup_elev_ax(ax, "1. TAMPAK DEPAN / SELATAN (6 PINTU KIOS, PARAPET BERTANGGA & TEH IDAMAN)",
                  (60.0, 84.2), (-0.5, 8.8), "Barat (Gang Masjid) X=60.0 m  →  Timur (Nana Pancing) X=84.2 m")

    # Background coconut & R1 brown tile roof peeking behind stepped parapet
    draw_elev_tree(ax, 81.1, "coconut", 7.8, 1.65, base_y=0.0, zorder=2)
    ax.add_patch(MplPolygon([
        (ho["x1"] - ho["overhang"], fy + ho["wall_h"]),
        (ho["x2"] + ho["overhang"], fy + ho["wall_h"]),
        (ho["x2"] - 0.15, fy + ho["wall_h"] + ho["ridge_rise"]),
        (ho["x1"] + 0.15, fy + ho["wall_h"] + ho["ridge_rise"]),
    ], closed=True, facecolor=PAL["roof_tile"], edgecolor=PAL["roof_ridge"], lw=1.0, zorder=3))
    # R2 roof peeking east
    ax.add_patch(MplPolygon([
        (ew["x1"], ew["roof_west_y"]), (ew["x2"] + ew["overhang"], ew["roof_east_y"]),
        (ew["x2"] + ew["overhang"], ew["roof_east_y"] - 0.2), (ew["x1"], ew["roof_west_y"] - 0.2),
    ], closed=True, facecolor=PAL["roof_tin"], edgecolor="#475569", lw=0.8, zorder=2.8))

    # Stepped weathered grey concrete parapet rising BEHIND sloped asbestos terrace roof (Foto 1)
    for sx1, sx2, sy_top in ki["parapet_steps"]:
        ax.add_patch(Rectangle((sx1, 3.35), sx2 - sx1, sy_top - 3.35,
                               facecolor=PAL["parapet_grey"], edgecolor="#4b4f44", lw=0.85, zorder=4.2))
        # Weathered moss band along top & bottom edges
        ax.add_patch(Rectangle((sx1, sy_top - 0.16), sx2 - sx1, 0.16,
                               facecolor=PAL["parapet_moss"], alpha=0.65, edgecolor="none", zorder=4.3))
        ax.add_patch(Rectangle((sx1, 3.35), sx2 - sx1, 0.24,
                               facecolor=PAL["parapet_moss"], alpha=0.55, edgecolor="none", zorder=4.3))
    for v in ki["parapet_vents"]:
        ax.add_patch(Circle((v["x"], v["y"]), v["r"], facecolor="#5c6252", edgecolor="#3f4338", lw=0.9, zorder=4.5))
        ax.add_patch(Circle((v["x"], v["y"]), v["r"] * 0.55, facecolor="#8e9484", edgecolor="#3f4338", lw=0.6, zorder=4.6))

    # Gang Masjid curb, concrete ditch & apron
    ax.add_patch(Rectangle((60.8, 0.0), 2.0, 0.22, facecolor=PAL["gang"], edgecolor="#475569", lw=0.6, zorder=5))
    ax.add_patch(Rectangle((62.8, 0.0), 0.6, 0.35, facecolor=PAL["ditch_wall"], edgecolor="#1f2937", lw=0.7, zorder=5))
    ax.add_patch(Rectangle((63.4, 0.0), 18.8, LAYOUT["plot"]["apron_y"], facecolor=PAL["apron"], edgecolor="#475569", lw=0.8, zorder=5))
    ax.add_patch(Rectangle((ki["x1"], 0.0), ki["x2"] - ki["x1"], fy, facecolor=PAL["plinth"], edgecolor="#1f2937", lw=0.7, zorder=6))

    # White facade beam & 7 pillars framing 6 arched bays
    ax.add_patch(Rectangle((ki["x1"], fy), ki["x2"] - ki["x1"], ki["wall_h"],
                           facecolor=PAL["pillar_white"], edgecolor="#4b5563", lw=1.0, zorder=6))
    for bay in KIOS_BAYS:
        draw_arched_bay_front(ax, bay, fy, ki["door_top_y"], pw=0.28, ar=0.38)
        cx = (bay["x1"] + bay["x2"]) / 2
        ax.text(cx, 0.16, f"{bay['code']} ({bay['width']:.1f}m)", ha="center", va="center",
                fontsize=3.9, fontweight="bold", color="white", zorder=16)

    # Sloped corrugated asbestos terrace roof across all 6 bays (Foto 1)
    ax.add_patch(MplPolygon([
        (tr["x1"] - 0.12, tr["eave_front_y"]), (tr["x2"] + 0.12, tr["eave_front_y"]),
        (tr["x2"] + 0.12, tr["eave_back_y"]), (tr["x1"] - 0.12, tr["eave_back_y"]),
    ], closed=True, facecolor=PAL["asbestos_wave"], edgecolor="#3f4338", lw=0.95, zorder=9))
    for rx in np.arange(tr["x1"], tr["x2"], 0.24):
        ax.plot([rx, rx], [tr["eave_front_y"], tr["eave_back_y"]], color="#5c615b", lw=0.45, alpha=0.65, zorder=9.2)

    # White signboard "PRAKTIK DOKTER HEWAN Drh. Septi" above K6 (Foto 1)
    vs = LAYOUT["vet_sign"]
    ax.add_patch(Rectangle((vs["x1"], vs["y1"] - 0.06), vs["x2"] - vs["x1"], vs["y2"] - vs["y1"] - 0.04,
                           facecolor="#f4f6f5", edgecolor="#334155", lw=0.8, zorder=10))
    ax.text((vs["x1"] + vs["x2"]) / 2, (vs["y1"] + vs["y2"]) / 2 - 0.08,
            "PRAKTIK DOKTER HEWAN\nDrh. Septi\nKretek Bantul", ha="center", va="center",
            fontsize=3.05, fontweight="bold", color="#1e293b", zorder=11, linespacing=1.18)

    # Hanging birdcage at K3 (Foto 1)
    bc = LAYOUT["k3_birdcage"]
    draw_birdcage_elev(ax, bc["x"], tr["eave_front_y"], w=0.38, h=0.48, zorder=12)

    # K6 concrete bench
    kb = LAYOUT["k6_bench"]
    ax.add_patch(Rectangle((kb["x1"], fy), kb["x2"] - kb["x1"], kb["h"], facecolor="#cbd5e1", edgecolor="#475569", lw=0.7, zorder=10))

    # Puri Laundry stainless drying rack & tall yellow standing sign (in front of K5!)
    pr = LAYOUT["puri_laundry_props"]["rack"]
    ax.plot([pr["x1"], pr["x1"] + 0.20, pr["x2"] - 0.20, pr["x2"]], [0.42, pr["h"], pr["h"], 0.42],
            color=PAL["stainless"], lw=1.6, zorder=12)
    ax.plot([pr["x1"] + 0.14, pr["x2"] - 0.14], [1.02, 1.02], color=PAL["stainless"], lw=1.1, zorder=12)
    ax.plot([pr["x1"] + 0.26, pr["x2"] - 0.26], [0.76, 0.76], color=PAL["stainless"], lw=0.9, zorder=12)
    ps = LAYOUT["puri_laundry_props"]["sign"]
    ax.add_patch(Rectangle((ps["x"] - ps["w"] / 2 - 0.08, 0.42), ps["w"] + 0.16, ps["h"] - 0.42,
                           facecolor=PAL["laundry_yellow"], edgecolor="#78350f", lw=0.9, zorder=13))
    ax.text(ps["x"], 0.98, "PURI\nLAUNDRY", ha="center", va="center", rotation=90,
            fontsize=3.1, fontweight="bold", color="#1e293b", linespacing=0.95, zorder=14)

    # K3 parked scooter silhouette
    for sc in LAYOUT["scooters"]:
        ax.add_patch(Circle((sc["x"] - 0.30, 0.64), 0.20, facecolor="#1f2937", zorder=11))
        ax.add_patch(Circle((sc["x"] + 0.30, 0.64), 0.20, facecolor="#1f2937", zorder=11))
        ax.add_patch(Rectangle((sc["x"] - 0.35, 0.66), 0.70, 0.42, facecolor=sc["color"], edgecolor="#1f2937", lw=0.6, zorder=11))

    # TEH IDAMAN BOOTH + OPEN BLACK STEEL CANOPY + A-FRAME + BIRD CAGES (SW corner, Foto 1 & 2)
    ax.add_patch(Rectangle((ti["x1"], ti["base_y"]), ti["x2"] - ti["x1"], ti["booth_h"],
                           facecolor=PAL["teh_green"], edgecolor="#064e3b", lw=0.9, zorder=11))
    for bx in np.arange(ti["x1"] + 0.14, ti["x2"], 0.16):
        ax.plot([bx, bx], [ti["base_y"], ti["base_y"] + ti["booth_h"]], color=PAL["teh_green_hi"], lw=0.65, zorder=11.2)
    ax.add_patch(Rectangle((ti["x1"], ti["base_y"] + ti["booth_h"] - ti["header_h"]), ti["x2"] - ti["x1"], ti["header_h"],
                           facecolor=PAL["teh_header"], edgecolor="#064e3b", lw=0.7, zorder=11.4))
    ax.text((ti["x1"] + ti["x2"]) / 2, ti["base_y"] + ti["booth_h"] - ti["header_h"] / 2,
            "TEH\nIDAMAN", ha="center", va="center", fontsize=3.5, fontweight="bold", color="#064e3b", zorder=12)
    # Open steel frame canopy
    for cx_p in [ti["canopy_x1"], ti["canopy_x2"]]:
        ax.plot([cx_p, cx_p], [ti["base_y"], ti["canopy_front_y"]], color=PAL["iron"], lw=1.8, zorder=11.5)
    ax.add_patch(MplPolygon([
        (ti["canopy_x1"] - 0.1, ti["canopy_front_y"]), (ti["canopy_x2"] + 0.1, ti["canopy_front_y"]),
        (ti["canopy_x2"] + 0.1, ti["canopy_back_y"]), (ti["canopy_x1"] - 0.1, ti["canopy_back_y"]),
    ], closed=True, facecolor="#3f433e", edgecolor=PAL["iron"], lw=1.0, zorder=12))
    for hcx, _hcz in ti["hanging_cages"]:
        draw_birdcage_elev(ax, hcx, ti["canopy_front_y"], w=0.28, h=0.38, zorder=12.5)
    # A-frame "CUP JUMBO 3.000"
    af = ti["aframe"]
    ax.add_patch(Rectangle((af["x"] - af["w"] / 2, 0.42), af["w"], af["h"],
                           facecolor="#f8fafc", edgecolor="#334155", lw=0.85, zorder=13))
    ax.text(af["x"], 0.42 + af["h"] * 0.55, "CUP\nJUMBO\n3.000", ha="center", va="center",
            fontsize=2.9, fontweight="bold", color="#0369a1", linespacing=1.05, zorder=14)

    # Streetlight pole SW corner (Foto 2)
    lp = LAYOUT["streetlight"]
    ax.plot([lp["x"], lp["x"], lp["x"] - 0.85], [0.22, lp["h"], lp["h"] + 0.35], color=PAL["pole_rust"], lw=2.0, zorder=13)
    ax.add_patch(Rectangle((lp["x"] - 1.05, lp["h"] + 0.28), 0.34, 0.10, facecolor="#1f2937", zorder=14))

    # Neighbor weathered east wall hint
    ax.add_patch(Rectangle((82.2, 0.42), 2.0, 2.75, facecolor="#544d44", alpha=0.62, edgecolor="#374151", lw=0.7, zorder=4))

    # Badges & dims
    draw_badge(ax, 69.0, 7.15, "R1 (Genteng)", fontsize=4.9, bg="#9a3412")
    draw_badge(ax, 77.6, 5.75, "Parapet Bertangga", fontsize=4.5, bg="#5c6252")
    draw_badge(ax, 65.05, 3.42, "TI", fontsize=4.7, bg=PAL["teh_green"])
    draw_badge(ax, 72.05, 3.72, "SB", fontsize=4.2, bg="#78350f")
    draw_badge(ax, 77.6, 2.05, "PL", fontsize=4.3, bg="#d97706")
    draw_badge(ax, 80.75, 3.72, "PV", fontsize=4.2, bg="#475569")
    draw_badge(ax, 61.9, 1.05, "GM1", fontsize=4.5, bg="#334155")
    draw_dim_line_v(ax, 60.95, 0.0, fy + ho["wall_h"] + ho["ridge_rise"], f"{fy+ho['wall_h']+ho['ridge_rise']:.1f}m", fontsize=5.2, offset_x=-0.30)

    # ------------------------------------------------------------------
    # PANEL 2: TAMPAK BELAKANG / UTARA
    # ------------------------------------------------------------------
    ax = axes[0, 1]
    setup_elev_ax(ax, "2. TAMPAK BELAKANG / UTARA (LATAR L1: GAZEBO, KANDANG AYAM & RUMAH)",
                  (62.8, 83.2), (-0.5, 9.2), "Barat (Gang Masjid) X=62.8 m  →  Timur X=83.2 m")
    draw_elev_tree(ax, 66.0, "banana", 3.5, 0.95, base_y=0.0, zorder=3)
    draw_elev_tree(ax, 81.1, "coconut", 7.8, 1.65, base_y=0.0, zorder=2)
    ax.add_patch(Rectangle((ho["x1"], 0.0), ho["x2"] - ho["x1"], fy, facecolor=PAL["plinth"], edgecolor="#1f2937", lw=0.7, zorder=4))
    ax.add_patch(Rectangle((ho["x1"], fy), ho["x2"] - ho["x1"], ho["wall_h"], facecolor=PAL["wall_cement"], edgecolor=PAL["wall_outline"], lw=1.1, zorder=4))
    ax.add_patch(MplPolygon([
        (ho["x1"] - ho["overhang"], fy + ho["wall_h"]), (ho["x2"] + ho["overhang"], fy + ho["wall_h"]),
        (ho["x2"] - 0.15, fy + ho["wall_h"] + ho["ridge_rise"]), (ho["x1"] + 0.15, fy + ho["wall_h"] + ho["ridge_rise"]),
    ], closed=True, facecolor=PAL["roof_tile"], edgecolor=PAL["roof_ridge"], lw=1.0, zorder=5))
    bd1, bd2 = ho["north_back_door_x"]
    ax.add_patch(Rectangle((bd1, fy), bd2 - bd1, 2.15, facecolor=PAL["wood_door"], edgecolor="#3b2310", lw=0.8, zorder=6))
    for wx1, wx2 in ho["north_windows_x"]:
        ax.add_patch(Rectangle((wx1, fy + 1.05), wx2 - wx1, 1.15, facecolor=PAL["glass"], edgecolor=PAL["wood_dark"], lw=0.8, zorder=6))
    ax.add_patch(Rectangle((ew["x1"], 0.0), ew["x2"] - ew["x1"], fy, facecolor=PAL["plinth"], edgecolor="#1f2937", lw=0.7, zorder=4))
    ax.add_patch(Rectangle((ew["x1"], fy), ew["x2"] - ew["x1"], ew["wall_h"], facecolor=PAL["wall_cement_light"], edgecolor=PAL["wall_outline"], lw=1.1, zorder=4))
    nd1, nd2 = ew["north_door_x"]
    ax.add_patch(Rectangle((nd1, fy), nd2 - nd1, 2.05, facecolor=PAL["wood_door"], edgecolor="#3b2310", lw=0.8, zorder=6))
    ax.add_patch(MplPolygon([
        (ew["x1"], ew["roof_west_y"]), (ew["x2"] + ew["overhang"], ew["roof_east_y"]),
        (ew["x2"] + ew["overhang"], ew["roof_east_y"] - 0.18), (ew["x1"], ew["roof_west_y"] - 0.18),
    ], closed=True, facecolor=PAL["roof_tin_light"], edgecolor="#475569", lw=1.0, zorder=5))
    ax.add_patch(MplPolygon([(bt["x1"], bt["roof_front_y"]), (bt["x2"], bt["roof_front_y"]),
                             (bt["x2"], bt["roof_back_y"]), (bt["x1"], bt["roof_back_y"])],
                            closed=True, facecolor=PAL["asbestos_wave"], edgecolor="#475569", lw=0.9, zorder=6))
    draw_elev_tree(ax, 73.1, "mango", 5.2, 1.45, base_y=0.0, zorder=7)
    # Gazebo G1
    ax.add_patch(Rectangle((gz["x1"], 0.0), gz["x2"] - gz["x1"], gz["floor_y"], facecolor=PAL["wood_dark"], edgecolor="#2b1b10", lw=0.8, zorder=8))
    ax.add_patch(Rectangle((gz["x1"] - 0.08, gz["floor_y"]), gz["x2"] - gz["x1"] + 0.16, 0.12, facecolor=PAL["wood_warm"], edgecolor="#2b1b10", lw=0.7, zorder=9))
    for px in [gz["x1"] + 0.14, gz["x2"] - 0.14]:
        ax.add_patch(Rectangle((px - 0.08, gz["floor_y"]), 0.16, gz["eave_y"] - gz["floor_y"], facecolor=PAL["wood_dark"], zorder=9))
    ax.add_patch(MplPolygon([
        (gz["x1"] - gz["overhang"], gz["eave_y"]), (gz["x2"] + gz["overhang"], gz["eave_y"]),
        ((gz["x1"] + gz["x2"]) / 2 + 0.30, gz["ridge_y"]), ((gz["x1"] + gz["x2"]) / 2 - 0.30, gz["ridge_y"]),
    ], closed=True, facecolor=PAL["roof_tile_alt"], edgecolor=PAL["roof_ridge"], lw=1.0, zorder=11))
    # Chicken coop KA1
    for px in [cp["x1"] + 0.15, (cp["x1"] + cp["x2"]) / 2, cp["x2"] - 0.15]:
        ax.add_patch(Rectangle((px - 0.07, 0.0), 0.14, cp["floor_y"], facecolor=PAL["wood_dark"], zorder=8))
    ax.add_patch(Rectangle((cp["x1"], cp["floor_y"]), cp["x2"] - cp["x1"], 0.48, facecolor="#9c7344", edgecolor=PAL["wood_dark"], lw=0.8, zorder=9))
    ax.add_patch(Rectangle((cp["x1"], cp["floor_y"] + 0.48), cp["x2"] - cp["x1"], cp["roof_south_y"] - (cp["floor_y"] + 0.48),
                           facecolor="#d4d8d2", alpha=0.72, edgecolor=PAL["wire_mesh"], lw=0.8, hatch="xxx", zorder=9))
    ax.add_patch(MplPolygon([
        (cp["x1"] - cp["overhang"], cp["roof_south_y"]), (cp["x2"] + cp["overhang"], cp["roof_south_y"]),
        (cp["x2"] + cp["overhang"], cp["roof_north_y"]), (cp["x1"] - cp["overhang"], cp["roof_north_y"]),
    ], closed=True, facecolor=PAL["asbestos_wave"], edgecolor="#475569", lw=1.0, zorder=11))
    draw_chicken_elev(ax, 76.6, cp["floor_y"] + 0.05, "#f6f2e8", zorder=10)
    draw_chicken_elev(ax, 78.7, cp["floor_y"] + 0.05, "#b56936", flip=-1, zorder=10)
    ax.plot([64.6, 82.0], [LAYOUT["fence"]["north_h"], LAYOUT["fence"]["north_h"]], color="#3f3f46", lw=1.0, ls="--", zorder=13)
    draw_badge(ax, (gz["x1"] + gz["x2"]) / 2, 4.48, "G1", fontsize=5.2, bg="#92400e")
    draw_badge(ax, (cp["x1"] + cp["x2"]) / 2, 3.05, "KA1", fontsize=5.2, bg="#475569")
    draw_badge(ax, 68.9, 6.85, "R1", fontsize=5.2, bg="#9a3412")
    draw_badge(ax, 77.4, 4.45, "R2", fontsize=5.0, bg="#334155")
    draw_badge(ax, 73.1, 5.65, "PH2", fontsize=4.6, bg="#166534")
    draw_badge(ax, 81.1, 8.45, "PH3", fontsize=4.6, bg="#166534")

    # ------------------------------------------------------------------
    # PANEL 3: TAMPAK BARAT (GANG MASJID — FOTO 2, 3, 4!)
    # ------------------------------------------------------------------
    ax = axes[1, 0]
    setup_elev_ax(ax, "3. TAMPAK BARAT (GANG MASJID: PAGAR BESI → SEMEN + KANOPI → PINK K1 → TEH IDAMAN)",
                  (64.5, 99.8), (-0.5, 8.8), "Utara (Masjid) Z=64.5 m  →  Selatan (Jl. Samas Kretek) Z=99.8 m")
    draw_elev_tree(ax, 67.9, "mango", 5.2, 1.45, base_y=0.0, zorder=2.5)
    draw_elev_tree(ax, 66.0, "banana", 3.5, 0.95, base_y=0.0, zorder=3)
    # Concrete drainage ditch base strip along Gang Masjid (Foto 3 & 4)
    ax.add_patch(Rectangle((64.5, -0.18), 31.9, 0.28, facecolor=PAL["ditch_water"], edgecolor="#1f2937", lw=0.6, zorder=10))
    ax.add_patch(Rectangle((96.4, 0.0), 3.4, LAYOUT["plot"]["road_y"], facecolor=PAL["asphalt"], edgecolor="#334155", lw=0.7, zorder=4))
    ax.add_patch(Rectangle((93.4, 0.0), 3.0, LAYOUT["plot"]["apron_y"], facecolor=PAL["apron"], edgecolor="#475569", lw=0.7, zorder=4))
    # Gazebo G1 behind iron gate
    ax.add_patch(Rectangle((gz["z1"], 0.0), gz["z2"] - gz["z1"], gz["floor_y"], facecolor=PAL["wood_dark"], zorder=4))
    ax.add_patch(MplPolygon([
        (gz["z1"] - gz["overhang"], gz["eave_y"]), (gz["z2"] + gz["overhang"], gz["eave_y"]),
        ((gz["z1"] + gz["z2"]) / 2 + 0.3, gz["ridge_y"]), ((gz["z1"] + gz["z2"]) / 2 - 0.3, gz["ridge_y"]),
    ], closed=True, facecolor=PAL["roof_tile_alt"], edgecolor=PAL["roof_ridge"], lw=0.9, zorder=5))
    # Low cement wall north + BLACK WROUGHT-IRON FENCE & GATE PG1 (Foto 4)
    ax.add_patch(Rectangle((66.2, 0.0), 6.0, 1.35, facecolor=PAL["wall_cement"], edgecolor="#475569", lw=0.8, zorder=6))
    sg = LAYOUT["side_gate"]
    ax.add_patch(Rectangle((sg["z1"], 0.0), sg["z2"] - sg["z1"], sg["curb_h"], facecolor=PAL["wall_cement_light"], edgecolor="#334155", lw=0.8, zorder=7))
    ax.add_patch(Rectangle((sg["z1"], sg["curb_h"]), sg["z2"] - sg["z1"], sg["fence_h"] - sg["curb_h"],
                           facecolor="none", edgecolor=PAL["iron"], lw=1.6, zorder=8))
    for fz in np.arange(sg["z1"] + 0.22, sg["z2"], 0.22):
        ax.plot([fz, fz], [sg["curb_h"], sg["fence_h"]], color=PAL["iron"], lw=1.0, zorder=8)
    ax.plot([sg["z1"], sg["z2"]], [sg["fence_h"] - 0.20, sg["fence_h"] - 0.20], color=PAL["iron"], lw=1.1, zorder=8)

    # R1 grey cement house wall + brown gable roof + small sloped asbestos canopy (Foto 3 & 4)
    ax.add_patch(Rectangle((ho["z1"], 0.0), ho["z2"] - ho["z1"], fy, facecolor=PAL["plinth"], edgecolor="#1f2937", lw=0.7, zorder=5))
    ax.add_patch(Rectangle((ho["z1"], fy), ho["z2"] - ho["z1"], ho["wall_h"], facecolor=PAL["wall_cement"], edgecolor=PAL["wall_outline"], lw=1.1, zorder=5))
    sd1, sd2 = ho["west_side_door_z"]
    ax.add_patch(Rectangle((sd1, fy), sd2 - sd1, 2.05, facecolor=PAL["wood_door"], edgecolor="#3b2310", lw=0.9, zorder=7))
    for wz1, wz2 in ho["west_windows_z"]:
        ax.add_patch(Rectangle((wz1, fy + 1.05), wz2 - wz1, 1.05, facecolor=PAL["glass"], edgecolor=PAL["wood_dark"], lw=0.8, zorder=7))
    wc = ho["west_canopy"]
    ax.add_patch(MplPolygon([
        (wc["z1"], wc["outer_y"]), (wc["z2"], wc["outer_y"]),
        (wc["z2"], wc["wall_y"]), (wc["z1"], wc["wall_y"]),
    ], closed=True, facecolor=PAL["asbestos_wave"], edgecolor="#334155", lw=0.95, zorder=8))
    hmid = (ho["z1"] + ho["z2"]) / 2
    ax.add_patch(MplPolygon([
        (ho["z1"] - ho["overhang"], fy + ho["wall_h"]), (hmid, fy + ho["wall_h"] + ho["ridge_rise"]),
        (ho["z2"] + ho["overhang"], fy + ho["wall_h"]),
    ], closed=True, facecolor=PAL["roof_tile"], edgecolor=PAL["roof_ridge"], lw=1.0, zorder=6))

    # K1 faded PINK/SALMON west wall (Foto 3) + weathered bottom stain
    ax.add_patch(Rectangle((ki["z1"], 0.0), ki["z2"] - ki["z1"], fy, facecolor=PAL["plinth"], edgecolor="#1f2937", lw=0.7, zorder=6))
    ax.add_patch(Rectangle((ki["z1"], fy), ki["z2"] - ki["z1"], ki["wall_h"],
                           facecolor=PAL["wall_pink_kios"], edgecolor="#7f4f48", lw=1.1, zorder=6))
    ax.add_patch(Rectangle((ki["z1"], fy), ki["z2"] - ki["z1"], 0.95,
                           facecolor=PAL["wall_pink_stain"], alpha=0.45, edgecolor="none", zorder=6.5))
    # Stepped grey parapet silhouette peeking behind/above K1
    ax.add_patch(Rectangle((ki["parapet_z1"], 3.45), ki["parapet_z2"] - ki["parapet_z1"], 5.26 - 3.45,
                           facecolor=PAL["parapet_grey"], edgecolor="#4b4f44", lw=0.8, zorder=5.5))
    # Front asbestos terrace side profile
    ax.add_patch(MplPolygon([(tr["z1"], tr["eave_back_y"]), (tr["z2"], tr["eave_front_y"]),
                             (tr["z2"], tr["eave_front_y"] - 0.14), (tr["z1"], tr["eave_back_y"] - 0.14)],
                            closed=True, facecolor=PAL["asbestos_wave"], edgecolor="#3f4338", lw=0.85, zorder=7.5))
    # Lincak bambu in SW corner (Foto 3)
    lb = LAYOUT["lincak"]
    ax.add_patch(Rectangle((lb["z1"], fy), lb["z2"] - lb["z1"], lb["seat_y"] - fy, facecolor=PAL["bamboo"], edgecolor=PAL["wood_dark"], lw=0.7, zorder=7))
    ax.add_patch(Rectangle((lb["z1"], lb["seat_y"]), 0.12, lb["back_y"] - lb["seat_y"], facecolor=PAL["bamboo"], edgecolor=PAL["wood_dark"], lw=0.7, zorder=7))
    # Corner low planter wall + Teh Idaman green container booth + black steel canopy + streetlight (Foto 2)
    pw = ti["planter_wall"]
    ax.add_patch(Rectangle((pw["z1"], 0.42), pw["z2"] - pw["z1"], pw["h"], facecolor="#b5948f", edgecolor="#4b3532", lw=0.8, zorder=8))
    ax.add_patch(Rectangle((ti["z1"], ti["base_y"]), ti["z2"] - ti["z1"], ti["booth_h"],
                           facecolor=PAL["teh_green"], edgecolor="#064e3b", lw=0.8, zorder=7.2))
    ax.add_patch(MplPolygon([
        (ti["canopy_z1"], ti["canopy_back_y"]), (ti["canopy_z2"], ti["canopy_front_y"]),
        (ti["canopy_z2"], ti["canopy_front_y"] - 0.12), (ti["canopy_z1"], ti["canopy_back_y"] - 0.12),
    ], closed=True, facecolor="#3f433e", edgecolor=PAL["iron"], lw=0.9, zorder=8.5))
    ax.plot([ti["canopy_z1"], ti["canopy_z1"]], [0.42, ti["canopy_back_y"]], color=PAL["iron"], lw=1.4, zorder=8.2)
    ax.plot([ti["canopy_z2"], ti["canopy_z2"]], [0.42, ti["canopy_front_y"]], color=PAL["iron"], lw=1.4, zorder=8.2)
    lp = LAYOUT["streetlight"]
    ax.plot([lp["z"], lp["z"], lp["z"] + 0.75], [0.22, lp["h"], lp["h"] + 0.35], color=PAL["pole_rust"], lw=1.9, zorder=9)

    draw_badge(ax, 74.1, 2.25, "PG1 (Pagar Besi)", fontsize=4.1, bg="#111827")
    draw_badge(ax, 79.4, 3.25, "KC1", fontsize=4.2, bg="#4b5563")
    draw_badge(ax, 81.8, 6.75, "R1 (Semen+Genteng)", fontsize=4.4, bg="#9a3412")
    draw_badge(ax, 89.6, 4.10, "K1 Pink", fontsize=4.4, bg="#9f4d43")
    draw_badge(ax, 94.45, 3.55, "TI", fontsize=4.4, bg=PAL["teh_green"])
    draw_badge(ax, 98.1, 1.05, "J1", fontsize=4.8, bg="#334155")
    ax.text(84.5, -0.04, "SL1 (Selokan)", ha="center", va="center", fontsize=3.2, fontweight="bold", color="#e2e8f0", zorder=11)

    # ------------------------------------------------------------------
    # PANEL 4: TAMPAK TIMUR
    # ------------------------------------------------------------------
    ax = axes[1, 1]
    setup_elev_ax(ax, "4. TAMPAK TIMUR (SISI NANA PANCING: JALAN → K6 → R2 → KANDANG)",
                  (99.8, 64.5), (-0.5, 8.8), "Selatan (Jl. Samas Kretek) Z=99.8 m  →  Utara (Latar) Z=64.5 m")
    ax.add_patch(Rectangle((96.4, 0.0), 3.4, LAYOUT["plot"]["road_y"], facecolor=PAL["asphalt"], edgecolor="#334155", lw=0.7, zorder=4))
    ax.add_patch(Rectangle((93.4, 0.0), 3.0, LAYOUT["plot"]["apron_y"], facecolor=PAL["apron"], edgecolor="#475569", lw=0.7, zorder=4))
    # K6 east side wall + asbestos terrace overhang + stepped parapet edge
    ax.add_patch(Rectangle((ki["z1"], 0.0), ki["z2"] - ki["z1"], fy, facecolor=PAL["plinth"], edgecolor="#1f2937", lw=0.7, zorder=6))
    ax.add_patch(Rectangle((ki["z1"], fy), ki["z2"] - ki["z1"], ki["wall_h"], facecolor=PAL["wall_cement_light"], edgecolor="#334155", lw=1.0, zorder=6))
    ax.add_patch(Rectangle((ki["parapet_z1"], 3.45), ki["parapet_z2"] - ki["parapet_z1"], 5.26 - 3.45,
                           facecolor=PAL["parapet_grey"], edgecolor="#4b4f44", lw=0.8, zorder=5.5))
    ax.add_patch(MplPolygon([(tr["z1"], tr["eave_back_y"]), (tr["z2"], tr["eave_front_y"]),
                             (tr["z2"], tr["eave_front_y"] - 0.14), (tr["z1"], tr["eave_back_y"] - 0.14)],
                            closed=True, facecolor=PAL["asbestos_wave"], edgecolor="#3f4338", lw=0.85, zorder=7.5))
    # R1 brown roof behind R2
    ax.add_patch(MplPolygon([
        (ho["z1"] - ho["overhang"], fy + ho["wall_h"]), (hmid, fy + ho["wall_h"] + ho["ridge_rise"]),
        (ho["z2"] + ho["overhang"], fy + ho["wall_h"]),
    ], closed=True, facecolor=PAL["roof_tile"], alpha=0.86, edgecolor=PAL["roof_ridge"], lw=0.9, zorder=3))
    # R2 east wing wall & corrugated metal roof + north light strip
    ax.add_patch(Rectangle((ew["z1"], 0.0), ew["z2"] - ew["z1"], fy, facecolor=PAL["plinth"], edgecolor="#1f2937", lw=0.7, zorder=5))
    ax.add_patch(Rectangle((ew["z1"], fy), ew["z2"] - ew["z1"], ew["wall_h"], facecolor=PAL["wall_cement_light"], edgecolor=PAL["wall_outline"], lw=1.1, zorder=5))
    for wz1, wz2 in ew["east_windows_z"]:
        ax.add_patch(Rectangle((wz1, fy + 1.05), wz2 - wz1, 1.10, facecolor=PAL["glass"], edgecolor=PAL["wood_dark"], lw=0.8, zorder=7))
    ax.add_patch(Rectangle((ew["light_strip_z2"], ew["roof_east_y"] - 0.18), ew["z2"] - ew["light_strip_z2"], 0.22,
                           facecolor=PAL["roof_tin"], edgecolor="#475569", lw=0.8, zorder=6))
    ax.add_patch(Rectangle((ew["z1"], ew["roof_east_y"] - 0.18), ew["light_strip_z2"] - ew["z1"], 0.22,
                           facecolor=PAL["roof_tin_light"], edgecolor="#475569", lw=0.8, zorder=6))
    draw_elev_tree(ax, 74.9, "coconut", 7.8, 1.65, base_y=0.0, zorder=3)
    wl = LAYOUT["well"]
    ax.add_patch(Rectangle((wl["cz"] - wl["r"], 0.0), wl["r"] * 2, wl["h"], facecolor="#94a3b8", edgecolor="#334155", lw=0.8, zorder=7))
    for pz in [cp["z1"] + 0.15, cp["z2"] - 0.15]:
        ax.add_patch(Rectangle((pz - 0.07, 0.0), 0.14, cp["floor_y"], facecolor=PAL["wood_dark"], zorder=8))
    ax.add_patch(Rectangle((cp["z1"], cp["floor_y"]), cp["z2"] - cp["z1"], 0.48, facecolor="#9c7344", edgecolor=PAL["wood_dark"], lw=0.8, zorder=9))
    ax.add_patch(MplPolygon([
        (cp["z1"], cp["floor_y"] + 0.48), (cp["z2"], cp["floor_y"] + 0.48),
        (cp["z2"], cp["roof_south_y"]), (cp["z1"], cp["roof_north_y"]),
    ], closed=True, facecolor="#d4d8d2", alpha=0.72, edgecolor=PAL["wire_mesh"], lw=0.8, hatch="xxx", zorder=9))
    ax.add_patch(MplPolygon([
        (cp["z1"] - cp["overhang"], cp["roof_north_y"] + 0.05), (cp["z2"] + cp["overhang"], cp["roof_south_y"] - 0.05),
        (cp["z2"] + cp["overhang"], cp["roof_south_y"] - 0.16), (cp["z1"] - cp["overhang"], cp["roof_north_y"] - 0.06),
    ], closed=True, facecolor=PAL["asbestos_wave"], edgecolor="#475569", lw=0.9, zorder=10))
    draw_chicken_elev(ax, 71.7, 0.0, "#b56936", zorder=11)
    ax.plot([66.2, 96.4], [LAYOUT["fence"]["east_h"], LAYOUT["fence"]["east_h"]], color="#3f3f46", lw=0.95, ls="--", zorder=12)
    draw_badge(ax, 98.1, 1.05, "J1", fontsize=4.8, bg="#334155")
    draw_badge(ax, 89.6, 4.10, "K6", fontsize=4.8, bg="#991b1b")
    draw_badge(ax, 81.8, 4.15, "R2", fontsize=5.0, bg="#334155")
    draw_badge(ax, 81.8, 7.05, "R1", fontsize=4.9, bg="#9a3412")
    draw_badge(ax, 69.3, 3.15, "KA1", fontsize=5.0, bg="#475569")
    draw_badge(ax, 74.3, 1.38, "S1", fontsize=4.4, bg="#0369a1")

    out_path = OUT_DIR / "toko_sati_v2_tampak_orthographic.png"
    fig.savefig(out_path, dpi=200)
    plt.close(fig)
    return out_path


# ==============================================================================
# 4. 3D ISOMETRIC RENDER (2 ANGLES: SW FRONT + NE BACK)
# ==============================================================================
def hex_to_rgb(h: str) -> np.ndarray:
    h = h.lstrip("#")
    return np.array([int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)], dtype=float) / 255.0


class Scene3D:
    """Right-handed local coords: lx = world_x - x0, ly = z_max - world_z (+Y=North)."""

    def __init__(self, x0: float, z_max: float) -> None:
        self.x0 = x0
        self.z_max = z_max
        self.faces: list[tuple[np.ndarray, np.ndarray, str | None, float, float, float, bool]] = []
        sun = np.array([-0.46, -0.50, 0.73])
        self.sun_dir = sun / np.linalg.norm(sun)

    def lx(self, x: float) -> float:
        return x - self.x0

    def ly(self, z_south: float) -> float:
        return self.z_max - z_south

    def add_poly(self, pts: list[tuple[float, float, float]], color_hex: str,
                 edge_hex: str | None = None, lw: float = 0.30, alpha: float = 1.0,
                 layer: float = 1, shade: bool = True, south_only: bool = False) -> None:
        arr = np.asarray(pts, dtype=float)
        rgb = hex_to_rgb(color_hex)
        if shade and len(arr) >= 3:
            n = np.cross(arr[1] - arr[0], arr[2] - arr[0])
            norm = np.linalg.norm(n)
            if norm > 1e-8:
                n = n / norm
                dot = float(abs(np.dot(n, self.sun_dir))) if layer >= 2 else max(0.0, float(np.dot(n, self.sun_dir)))
                intensity = 0.64 + 0.36 * dot
                rgb = np.clip(rgb * intensity, 0.0, 1.0)
        self.faces.append((arr, rgb, edge_hex, lw, alpha, layer, south_only))

    def add_box(self, x1: float, x2: float, z1_s: float, z2_s: float,
                h1: float, h2: float, color: str, edge: str | None = "#2f2a24",
                lw: float = 0.28, alpha: float = 1.0, layer: float = 1, top_color: str | None = None,
                west_color: str | None = None) -> None:
        xa, xb = self.lx(min(x1, x2)), self.lx(max(x1, x2))
        ya, yb = self.ly(z2_s), self.ly(z1_s)
        p000, p100, p110, p010 = (xa, ya, h1), (xb, ya, h1), (xb, yb, h1), (xa, yb, h1)
        p001, p101, p111, p011 = (xa, ya, h2), (xb, ya, h2), (xb, yb, h2), (xa, yb, h2)
        self.add_poly([p000, p100, p101, p001], color, edge, lw, alpha, layer)
        self.add_poly([p110, p010, p011, p111], color, edge, lw, alpha, layer)
        self.add_poly([p100, p110, p111, p101], color, edge, lw, alpha, layer)
        self.add_poly([p010, p000, p001, p011], west_color or color, edge, lw, alpha, layer)
        self.add_poly([p001, p101, p111, p011], top_color or color, edge, lw, alpha, layer)

    def add_shadow_rect(self, x1: float, x2: float, z1_s: float, z2_s: float, h: float, base_z: float = 0.025) -> None:
        dx = -self.sun_dir[0] / self.sun_dir[2] * h * 0.36
        dy = -self.sun_dir[1] / self.sun_dir[2] * h * 0.36
        xa, xb = self.lx(x1), self.lx(x2)
        ya, yb = self.ly(z2_s), self.ly(z1_s)
        self.add_poly([(xa + dx, ya + dy, base_z), (xb + dx, ya + dy, base_z),
                       (xb + dx, yb + dy, base_z), (xa + dx, yb + dy, base_z)],
                      "#1e293b", None, 0.0, alpha=0.15, layer=0, shade=False)

    def add_gable_roof_ns(self, x1: float, x2: float, z1_s: float, z2_s: float,
                          eave_z: float, ridge_z: float, overhang: float,
                          color: str, ridge_color: str) -> None:
        xa, xb = self.lx(x1 - overhang), self.lx(x2 + overhang)
        xm = (xa + xb) / 2
        ya, yb = self.ly(z2_s + overhang), self.ly(z1_s - overhang)
        self.add_poly([(xa, ya, eave_z), (xa, yb, eave_z), (xm, yb, ridge_z), (xm, ya, ridge_z)],
                      color, ridge_color, 0.42, layer=2)
        self.add_poly([(xb, yb, eave_z), (xb, ya, eave_z), (xm, ya, ridge_z), (xm, yb, ridge_z)],
                      color, ridge_color, 0.42, layer=2)
        self.add_poly([(xa, ya, eave_z), (xb, ya, eave_z), (xm, ya, ridge_z)],
                      PAL["wall_cement"], PAL["wall_outline"], 0.35, layer=1)
        self.add_poly([(xb, yb, eave_z), (xa, yb, eave_z), (xm, yb, ridge_z)],
                      PAL["wall_cement"], PAL["wall_outline"], 0.35, layer=1)
        self.add_box((x1 + x2) / 2 - 0.14, (x1 + x2) / 2 + 0.14, z1_s - overhang, z2_s + overhang,
                     ridge_z - 0.02, ridge_z + 0.14, ridge_color, ridge_color, 0.18, layer=2)

    def add_shed_roof_ew(self, x1: float, x2: float, z1_s: float, z2_s: float,
                         west_h: float, east_h: float, overhang: float, color: str, edge: str) -> None:
        xa, xb = self.lx(x1), self.lx(x2 + overhang)
        ya, yb = self.ly(z2_s + overhang * 0.45), self.ly(z1_s - overhang * 0.45)
        t = 0.09
        self.add_poly([(xa, ya, west_h), (xb, ya, east_h), (xb, yb, east_h), (xa, yb, west_h)], color, edge, 0.4, layer=2)
        self.add_poly([(xb, ya, east_h - t), (xb, yb, east_h - t), (xb, yb, east_h), (xb, ya, east_h)], "#58605f", edge, 0.25, layer=2)

    def add_shed_roof_ns(self, x1: float, x2: float, z1_s: float, z2_s: float,
                         z1_h: float, z2_h: float, overhang: float, color: str, edge: str) -> None:
        xa, xb = self.lx(x1 - overhang), self.lx(x2 + overhang)
        ya, yb = self.ly(z2_s + overhang), self.ly(z1_s - overhang)
        t = 0.08
        self.add_poly([(xa, ya, z2_h), (xb, ya, z2_h), (xb, yb, z1_h), (xa, yb, z1_h)], color, edge, 0.4, layer=2)
        self.add_poly([(xa, ya, z2_h - t), (xb, ya, z2_h - t), (xb, ya, z2_h), (xa, ya, z2_h)], "#58605f", edge, 0.25, layer=2)

    def add_hip_roof(self, x1: float, x2: float, z1_s: float, z2_s: float,
                     eave_z: float, ridge_z: float, overhang: float, color: str, ridge_color: str) -> None:
        xa, xb = self.lx(x1 - overhang), self.lx(x2 + overhang)
        ya, yb = self.ly(z2_s + overhang), self.ly(z1_s - overhang)
        cx, cy = (xa + xb) / 2, (ya + yb) / 2
        self.add_poly([(xa, ya, eave_z), (xb, ya, eave_z), (cx + 0.16, cy - 0.14, ridge_z), (cx - 0.16, cy - 0.14, ridge_z)], color, ridge_color, 0.35, layer=2)
        self.add_poly([(xb, yb, eave_z), (xa, yb, eave_z), (cx - 0.16, cy + 0.14, ridge_z), (cx + 0.16, cy + 0.14, ridge_z)], color, ridge_color, 0.35, layer=2)
        self.add_poly([(xb, ya, eave_z), (xb, yb, eave_z), (cx + 0.16, cy + 0.14, ridge_z), (cx + 0.16, cy - 0.14, ridge_z)], color, ridge_color, 0.35, layer=2)
        self.add_poly([(xa, yb, eave_z), (xa, ya, eave_z), (cx - 0.16, cy - 0.14, ridge_z), (cx - 0.16, cy + 0.14, ridge_z)], color, ridge_color, 0.35, layer=2)

    def add_cylinder_approx(self, cx: float, cz_s: float, r: float, h1: float, h2: float,
                            color: str, segs: int = 10, layer: int = 1) -> None:
        lx, ly = self.lx(cx), self.ly(cz_s)
        ring1 = [(lx + math.cos(2 * math.pi * i / segs) * r, ly + math.sin(2 * math.pi * i / segs) * r, h1) for i in range(segs)]
        ring2 = [(lx + math.cos(2 * math.pi * i / segs) * r, ly + math.sin(2 * math.pi * i / segs) * r, h2) for i in range(segs)]
        for i in range(segs):
            j = (i + 1) % segs
            self.add_poly([ring1[i], ring1[j], ring2[j], ring2[i]], color, None, 0.0, layer=layer)
        self.add_poly(ring2, color, "#334155", 0.2, layer=layer)

    def add_tree(self, x: float, z_s: float, kind: str, h: float, r: float) -> None:
        if kind == "banana":
            for ox, oz, sh in [(0, 0, 1.0), (0.5, 0.22, 0.8), (-0.38, 0.3, 0.72)]:
                self.add_cylinder_approx(x + ox, z_s + oz, 0.12, 0.0, sh * h * 0.65, "#5a7a32", segs=6, layer=2)
                tx, ty, tz = self.lx(x + ox), self.ly(z_s + oz), sh * h * 0.66
                for ang in range(0, 360, 60):
                    rad = math.radians(ang)
                    dx, dy = math.cos(rad) * 1.1, math.sin(rad) * 1.1
                    px, py = -math.sin(rad) * 0.18, math.cos(rad) * 0.18
                    self.add_poly([(tx, ty, tz), (tx + dx * 0.5 + px, ty + dy * 0.5 + py, tz + 0.28),
                                   (tx + dx, ty + dy, tz - 0.14), (tx + dx * 0.5 - px, ty + dy * 0.5 - py, tz + 0.28)],
                                  PAL["foliage_banana"], "#2d5a12", 0.2, layer=2)
        elif kind == "mango":
            self.add_cylinder_approx(x, z_s, 0.20, 0.0, h * 0.52, PAL["trunk"], segs=8, layer=2)
            for ox, oz, oz_h, rr in [(0, 0, h * 0.68, r * 0.86), (0.36, -0.26, h * 0.78, r * 0.60), (-0.30, 0.30, h * 0.74, r * 0.56)]:
                self.add_cylinder_approx(x + ox, z_s + oz, rr, oz_h - 0.45, oz_h + 0.52, PAL["foliage_mango"], segs=9, layer=2)
        elif kind == "coconut":
            for s in range(5):
                f0, f1 = s / 5, (s + 1) / 5
                self.add_cylinder_approx(x + f0 * 0.28, z_s - f0 * 0.18, 0.18 - f0 * 0.04,
                                         f0 * h * 0.88, f1 * h * 0.88, PAL["trunk"], segs=7, layer=2)
            tx, ty, tz = self.lx(x + 0.28), self.ly(z_s - 0.18), h * 0.88
            for ang in range(0, 360, 45):
                rad = math.radians(ang)
                dx, dy = math.cos(rad) * 1.9, math.sin(rad) * 1.9
                px, py = -math.sin(rad) * 0.22, math.cos(rad) * 0.22
                self.add_poly([(tx, ty, tz), (tx + dx * 0.5 + px, ty + dy * 0.5 + py, tz + 0.32),
                               (tx + dx, ty + dy, tz - 0.55), (tx + dx * 0.5 - px, ty + dy * 0.5 - py, tz + 0.32)],
                              PAL["foliage_coconut"], "#1e4016", 0.2, layer=2)

    def render_to_ax(self, ax: plt.Axes, elev: float, azim: float, title: str,
                     label_points: list[tuple[float, float, float, str, str]]) -> None:
        el, az = math.radians(elev), math.radians(azim)
        cam_dir = np.array([math.cos(el) * math.cos(az), math.cos(el) * math.sin(az), math.sin(el)])
        visible = [f for f in self.faces if not (f[6] and cam_dir[1] >= 0.0)]
        sorted_faces = sorted(visible, key=lambda item: (item[5], float(np.dot(item[0].mean(axis=0), cam_dir))))
        ax.computed_zorder = False
        ax.set_facecolor("#dfeaf4")

        for idx, (pts, rgb, edge, lw, alpha, _layer, _so) in enumerate(sorted_faces):
            ax.add_collection3d(Poly3DCollection(
                [pts], facecolors=[rgb], edgecolors=[edge] if edge else ["none"],
                linewidths=lw, alpha=alpha, zorder=idx + 1,
            ))

        ax.view_init(elev=elev, azim=azim)
        ax.set_xlim(-3.2, 24.0)
        ax.set_ylim(0.0, 38.0)
        ax.set_zlim(0.0, 8.2)
        ax.set_box_aspect((27.2, 38.0, 8.2), zoom=1.45)
        ax.set_axis_off()
        ax.set_title(title, fontsize=10.2, fontweight="bold", color="#1e293b", pad=4)

        top_z = len(sorted_faces) + 50
        for x, z_s, h, code, bg in label_points:
            ax.text(self.lx(x), self.ly(z_s), h, code, ha="center", va="center",
                    fontsize=5.8, fontweight="bold", color="white", zorder=top_z,
                    bbox=dict(boxstyle="round,pad=0.16", facecolor=bg, edgecolor="white", lw=0.65))


def build_scene() -> Scene3D:
    pl = LAYOUT["plot"]
    fy = pl["floor_y"]
    sc = Scene3D(x0=60.0, z_max=102.8)

    # Road J1
    sc.add_box(57.2, 84.5, 96.4, 102.8, 0.0, pl["road_y"], PAL["asphalt"], "#475569", 0.25, layer=0)
    for dx in np.arange(58.0, 83.5, 2.6):
        sc.add_box(dx, dx + 1.3, 99.45, 99.75, pl["road_y"], pl["road_y"] + 0.02, PAL["asphalt_line"], None, 0.0, layer=0)

    # Gang Masjid & Selokan Barat
    gm = LAYOUT["gang_masjid"]
    sc.add_poly([(sc.lx(x), sc.ly(z), 0.14) for x, z in gm["poly"]], PAL["gang"], "#64748b", 0.2, layer=0, shade=False)
    dt = LAYOUT["ditch"]
    sc.add_poly([(sc.lx(x), sc.ly(z), 0.08) for x, z in dt["poly"]], PAL["ditch_water"], "#1e293b", 0.2, layer=0, shade=False)
    sc.add_box(62.80, 63.40, dt["culvert_z"][0], dt["culvert_z"][1], 0.0, 0.36, "#9ca3af", "#374151", 0.2, layer=0)

    # Lawn tiles (stop strictly at building footprint south Z=87.6 so NO green leaks into T1 terrace!)
    for gx in np.arange(pl["x1"], pl["x2"], 3.13):
        for gz in np.arange(pl["z1"], 87.6, 3.56):
            col = PAL["grass"] if (int((gx - pl["x1"]) / 3.13) + int((gz - pl["z1"]) / 3.56)) % 2 == 0 else "#81a95b"
            sc.add_box(gx, min(pl["x2"], gx + 3.13), gz, min(87.6, gz + 3.56), 0.0, 0.01, col, None, 0.0, layer=0)

    # T1 concrete terrace slab (Z=91.6..93.4) & Front Apron AP1 (Z=93.4..96.4)
    sc.add_box(63.4, 82.2, 91.6, 93.4, 0.0, pl["floor_y"] - 0.03, "#d5d6d0", "#64748b", 0.2, layer=0)
    ap = LAYOUT["front_apron"]
    sc.add_box(ap["x1"], ap["x2"], ap["z1"], ap["z2"], 0.0, pl["apron_y"], PAL["apron"], "#64748b", 0.2, layer=0)

    # Chicken run patch
    rn = LAYOUT["coop"]["run"]
    sc.add_box(rn["x1"], rn["x2"], rn["z1"], rn["z2"], 0.0, 0.04, PAL["earth"], "#785e3e", 0.18, layer=0)

    ki = LAYOUT["kios"]
    tr = LAYOUT["terrace"]
    ho = LAYOUT["house"]
    ew = LAYOUT["east_wing"]
    bt = LAYOUT["back_terrace"]
    gz = LAYOUT["gazebo"]
    cp = LAYOUT["coop"]
    ti = LAYOUT["teh_idaman"]

    sc.add_shadow_rect(ki["x1"], ki["x2"], ki["z1"], ki["z2"], 4.8)
    sc.add_shadow_rect(ho["x1"], ho["x2"], ho["z1"], ho["z2"], fy + ho["wall_h"])
    sc.add_shadow_rect(ew["x1"], ew["x2"], ew["z1"], ew["z2"], fy + ew["wall_h"])
    sc.add_shadow_rect(gz["x1"], gz["x2"], gz["z1"], gz["z2"], gz["eave_y"])
    sc.add_shadow_rect(cp["x1"], cp["x2"], cp["z1"], cp["z2"], cp["roof_north_y"])

    # Perimeter walls & PG1 black wrought-iron fence/gate
    sc.add_box(64.6, 82.0, 66.02, 66.20, 0.0, 1.35, PAL["fence_wall"], "#475569", 0.2, layer=1)
    sc.add_box(82.0, 82.18, 66.2, 93.4, 0.0, 1.50, PAL["fence_wall"], "#475569", 0.2, layer=1)
    sc.add_box(64.42, 64.60, 66.2, 72.2, 0.0, 1.35, PAL["wall_cement"], "#475569", 0.2, layer=1)
    sg = LAYOUT["side_gate"]
    sc.add_box(sg["x"] - 0.10, sg["x"] + 0.10, sg["z1"], sg["z2"], 0.0, sg["curb_h"], PAL["wall_cement_light"], "#334155", 0.2, layer=1)
    for fz in np.arange(sg["z1"] + 0.25, sg["z2"], 0.42):
        sc.add_box(sg["x"] - 0.04, sg["x"] + 0.04, fz - 0.03, fz + 0.03, sg["curb_h"], sg["fence_h"], PAL["iron"], None, 0.0, layer=1)
    sc.add_box(sg["x"] - 0.05, sg["x"] + 0.05, sg["z1"], sg["z2"], sg["fence_h"] - 0.08, sg["fence_h"], PAL["iron"], None, 0.0, layer=1)

    # K1..K6 DERETAN 6 PINTU KIOS (dibangun per-bay agar painter's algorithm 3D tidak menutupi gate!)
    for bay in KIOS_BAYS:
        bx1, bx2 = bay["x1"], bay["x2"]
        sc.add_box(bx1, bx2, ki["z1"], ki["z2"], 0.0, fy, PAL["plinth"], "#1f2937", 0.18, layer=1.0)
        sc.add_box(bx1, bx2, ki["z1"], ki["z2"], fy, fy + ki["wall_h"],
                   PAL["wall_interior"], PAL["wall_outline"], 0.24, layer=1.0,
                   west_color=PAL["wall_pink_kios"] if bx1 == ki["x1"] else PAL["wall_interior"],
                   top_color="#7e8076")
        ox1, ox2 = bx1 + 0.14, bx2 - 0.14
        # Dark recessed interior opening on south face (layer=1.15, south_only=True)
        fy_r = sc.ly(ki["z2"] + 0.03)
        sc.add_poly([(sc.lx(ox1), fy_r, fy), (sc.lx(ox2), fy_r, fy),
                     (sc.lx(ox2), fy_r, ki["door_top_y"]), (sc.lx(ox1), fy_r, ki["door_top_y"])],
                    "#2b2426", None, 0.0, layer=1.15, shade=False, south_only=True)
        # Maroon folding gates (layer=1.25, south_only=True — razor-sharp in View 1, culled in View 2!)
        fy_g = sc.ly(ki["z2"] + 0.07)
        if bay["gate_state"] == "closed":
            sc.add_poly([(sc.lx(ox1), fy_g, fy), (sc.lx(ox2), fy_g, fy),
                         (sc.lx(ox2), fy_g, ki["door_top_y"]), (sc.lx(ox1), fy_g, ki["door_top_y"])],
                        PAL["folding_maroon"], PAL["folding_maroon_dk"], 0.28, layer=1.25, shade=False, south_only=True)
            for gx in np.arange(ox1 + 0.22, ox2 - 0.10, 0.26):
                sc.add_poly([(sc.lx(gx), fy_g - 0.01, fy), (sc.lx(gx + 0.06), fy_g - 0.01, fy),
                             (sc.lx(gx + 0.06), fy_g - 0.01, ki["door_top_y"]), (sc.lx(gx), fy_g - 0.01, ki["door_top_y"])],
                            PAL["folding_maroon_hi"], None, 0.0, layer=1.28, shade=False, south_only=True)
        else:
            bundle = 0.36 if bay["gate_state"] == "open" else 0.50
            for gx_a, gx_b in [(ox1, ox1 + bundle), (ox2 - bundle, ox2)]:
                sc.add_poly([(sc.lx(gx_a), fy_g, fy), (sc.lx(gx_b), fy_g, fy),
                             (sc.lx(gx_b), fy_g, ki["door_top_y"]), (sc.lx(gx_a), fy_g, ki["door_top_y"])],
                            PAL["folding_maroon"], PAL["folding_maroon_dk"], 0.20, layer=1.25, shade=False, south_only=True)
        # Curved white arch corner spandrels (layer=1.35, south_only=True)
        ar = 0.36
        fy_a = sc.ly(ki["z2"] + 0.10)
        sc.add_poly([(sc.lx(ox1), fy_a, ki["door_top_y"]), (sc.lx(ox1 + ar), fy_a, ki["door_top_y"]), (sc.lx(ox1), fy_a, ki["door_top_y"] - ar)],
                    PAL["pillar_white"], None, 0.0, layer=1.35, south_only=True)
        sc.add_poly([(sc.lx(ox2), fy_a, ki["door_top_y"]), (sc.lx(ox2 - ar), fy_a, ki["door_top_y"]), (sc.lx(ox2), fy_a, ki["door_top_y"] - ar)],
                    PAL["pillar_white"], None, 0.0, layer=1.35, south_only=True)
        # Upper white fascia beam segment per bay
        sc.add_box(bx1, bx2, ki["z2"] - 0.04, ki["z2"] + 0.14, ki["door_top_y"], fy + ki["wall_h"],
                   PAL["pillar_white"], "#4b5563", 0.2, layer=1.0)

    for px in [b["x1"] for b in KIOS_BAYS] + [KIOS_BAYS[-1]["x2"]]:
        sc.add_box(px - 0.14, px + 0.14, ki["z2"] - 0.06, ki["z2"] + 0.14, fy, fy + ki["wall_h"],
                   PAL["pillar_white"], "#4b5563", 0.22, layer=1.0,
                   west_color=PAL["wall_pink_kios"] if px == ki["x1"] else PAL["pillar_white"])

    # Solid kios flat roof deck (Z=87.6..91.6) so NE rear view looks completely watertight
    sc.add_box(ki["x1"], ki["x2"], ki["z1"], ki["z2"], 3.40, 3.47, "#8a8c85", "#4b5563", 0.2, layer=1.12)

    # Sloped corrugated asbestos terrace roof across all 6 bays
    sc.add_shed_roof_ns(tr["x1"], tr["x2"], tr["z1"], tr["z2"], tr["eave_back_y"], tr["eave_front_y"], 0.08, PAL["asbestos_wave"], "#3f4338")

    # Stepped grey concrete parapet wall rising BEHIND terrace roof + 2 round vent discs!
    for sx1, sx2, sy_top in ki["parapet_steps"]:
        sc.add_box(sx1, sx2, ki["parapet_z1"], ki["parapet_z2"], 3.35, sy_top,
                   PAL["parapet_grey"], "#4b4f44", 0.25, layer=2.0, top_color=PAL["parapet_moss"])
    for v in ki["parapet_vents"]:
        py_v = sc.ly(ki["parapet_z2"] + 0.04)
        pts = [(sc.lx(v["x"] + math.cos(2 * math.pi * i / 12) * v["r"]), py_v,
                v["y"] + math.sin(2 * math.pi * i / 12) * v["r"]) for i in range(12)]
        sc.add_poly(pts, "#5c6252", "#2f3329", 0.3, layer=2.1, shade=False, south_only=True)

    # White signboard Praktik Dokter Hewan Drh. Septi above K6 (south_only=True)
    vs = LAYOUT["vet_sign"]
    sc.add_poly([(sc.lx(vs["x1"]), sc.ly(vs["z"] + 0.04), vs["y1"] - 0.06),
                 (sc.lx(vs["x2"]), sc.ly(vs["z"] + 0.04), vs["y1"] - 0.06),
                 (sc.lx(vs["x2"]), sc.ly(vs["z"] + 0.04), vs["y2"] - 0.08),
                 (sc.lx(vs["x1"]), sc.ly(vs["z"] + 0.04), vs["y2"] - 0.08)],
                "#f8fafc", "#334155", 0.32, layer=1.50, shade=False, south_only=True)

    # Lincak bambu SW corner of K1 terrace
    lb = LAYOUT["lincak"]
    sc.add_box(lb["x1"], lb["x2"], lb["z1"], lb["z2"], fy, lb["seat_y"], PAL["bamboo"], PAL["wood_dark"], 0.22, layer=1)
    sc.add_box(lb["x1"], lb["x2"], lb["z1"], lb["z1"] + 0.12, lb["seat_y"], lb["back_y"], PAL["bamboo"], PAL["wood_dark"], 0.2, layer=1)

    # Hanging birdcage at K3
    bc = LAYOUT["k3_birdcage"]
    sc.add_cylinder_approx(bc["x"], bc["z"], 0.18, 2.38, 2.78, "#c28e54", segs=8, layer=2)

    # Puri Laundry props (in front of K5)
    pr = LAYOUT["puri_laundry_props"]["rack"]
    sc.add_box(pr["x1"], pr["x2"], pr["z1"], pr["z2"], 0.42, 0.50, PAL["stainless"], "#475569", 0.15, layer=1)
    sc.add_box(pr["x1"], pr["x2"], pr["z1"] + 0.34, pr["z2"] - 0.34, 1.28, 1.38, PAL["stainless"], "#475569", 0.2, layer=1)
    for px in [pr["x1"] + 0.1, pr["x2"] - 0.1]:
        sc.add_box(px - 0.04, px + 0.04, pr["z1"] + 0.3, pr["z2"] - 0.3, 0.42, 1.32, PAL["stainless"], None, 0.0, layer=1)
    ps = LAYOUT["puri_laundry_props"]["sign"]
    sc.add_box(ps["x"] - ps["w"] / 2, ps["x"] + ps["w"] / 2, ps["z"] - ps["d"] / 2, ps["z"] + ps["d"] / 2,
               0.42, ps["h"], PAL["laundry_yellow"], "#78350f", 0.28, layer=1)

    # K3 parked scooter
    for sco in LAYOUT["scooters"]:
        sc.add_box(sco["x"] - 0.52, sco["x"] + 0.52, sco["z"] - 0.24, sco["z"] + 0.24, 0.45, 1.05, sco["color"], "#1f2937", 0.2, layer=1)

    # TEH IDAMAN green container booth + black steel open canopy + A-frame + corner planter wall + streetlight!
    pw = ti["planter_wall"]
    sc.add_box(pw["x1"], pw["x2"], pw["z1"], pw["z2"], 0.42, 0.42 + pw["h"], "#b5948f", "#4b3532", 0.2, layer=1)
    sc.add_box(ti["x1"], ti["x2"], ti["z1"], ti["z2"], ti["base_y"], ti["base_y"] + ti["booth_h"],
               PAL["teh_green"], "#064e3b", 0.28, layer=1, top_color=PAL["teh_green_hi"])
    sc.add_box(ti["x1"] - 0.02, ti["x2"] + 0.02, ti["z2"] - 0.02, ti["z2"] + 0.04,
               ti["base_y"] + ti["booth_h"] - ti["header_h"], ti["base_y"] + ti["booth_h"],
               PAL["teh_header"], "#064e3b", 0.2, layer=1)
    for cx_p in [ti["canopy_x1"], ti["canopy_x2"]]:
        for cz_p in [ti["canopy_z1"], ti["canopy_z2"]]:
            sc.add_box(cx_p - 0.05, cx_p + 0.05, cz_p - 0.05, cz_p + 0.05, 0.42, ti["canopy_front_y"], PAL["iron"], None, 0.0, layer=1)
    sc.add_shed_roof_ns(ti["canopy_x1"], ti["canopy_x2"], ti["canopy_z1"], ti["canopy_z2"],
                        ti["canopy_back_y"], ti["canopy_front_y"], 0.08, "#3f433e", PAL["iron"])
    af = ti["aframe"]
    sc.add_box(af["x"] - af["w"] / 2, af["x"] + af["w"] / 2, af["z"] - af["d"] / 2, af["z"] + af["d"] / 2,
               0.42, 0.42 + af["h"], "#f8fafc", "#334155", 0.25, layer=1)
    for hcx, hcz in ti["hanging_cages"]:
        sc.add_cylinder_approx(hcx, hcz, 0.13, 2.25, 2.60, "#c28e54", segs=6, layer=2)
    # Streetlight pole SW corner
    lp = LAYOUT["streetlight"]
    sc.add_box(lp["x"] - 0.05, lp["x"] + 0.05, lp["z"] - 0.05, lp["z"] + 0.05, 0.22, lp["h"], PAL["pole_rust"], None, 0.0, layer=2)
    sc.add_box(lp["x"] - 0.95, lp["x"] + 0.05, lp["z"] - 0.04, lp["z"] + 0.04, lp["h"], lp["h"] + 0.10, PAL["pole_rust"], None, 0.0, layer=2)

    # R1 Main House (exposed grey cement walls + brown tile gable roof + small sloped asbestos west canopy!)
    sc.add_box(ho["x1"], ho["x2"], ho["z1"], ho["z2"], 0.0, fy, PAL["plinth"], "#1f2937", 0.2, layer=1)
    sc.add_box(ho["x1"], ho["x2"], ho["z1"], ho["z2"], fy, fy + ho["wall_h"], PAL["wall_cement"], PAL["wall_outline"], 0.3, layer=1)
    sd1, sd2 = ho["west_side_door_z"]
    sc.add_box(ho["x1"] - 0.07, ho["x1"] + 0.02, sd1, sd2, fy, fy + 2.05, PAL["wood_door"], "#3b2310", 0.2, layer=1)
    for wz1, wz2 in ho["west_windows_z"]:
        sc.add_box(ho["x1"] - 0.05, ho["x1"] + 0.02, wz1, wz2, fy + 1.05, fy + 2.10, PAL["glass"], PAL["wood_dark"], 0.2, layer=1)
    wc = ho["west_canopy"]
    sc.add_shed_roof_ew(wc["x1"], wc["x2"], wc["z1"], wc["z2"], wc["outer_y"], wc["wall_y"], 0.04, PAL["asbestos_wave"], "#3f4338")
    sc.add_gable_roof_ns(ho["x1"], ho["x2"], ho["z1"], ho["z2"],
                         fy + ho["wall_h"], fy + ho["wall_h"] + ho["ridge_rise"],
                         ho["overhang"], PAL["roof_tile"], PAL["roof_ridge"])

    # R2 East Wing (grey corrugated metal roof + lighter strip north!) + fill narrow east bay to X=82.2
    sc.add_box(ew["x1"], ew["x2"], ew["z1"], ew["z2"], 0.0, fy, PAL["plinth"], "#1f2937", 0.2, layer=1)
    sc.add_box(ew["x1"], ew["x2"], ew["z1"], ew["z2"], fy, fy + ew["wall_h"], PAL["wall_cement_light"], PAL["wall_outline"], 0.3, layer=1)
    for wz1, wz2 in ew["east_windows_z"]:
        sc.add_box(ew["x2"] - 0.02, ew["x2"] + 0.06, wz1, wz2, fy + 1.05, fy + 2.15, PAL["glass"], PAL["wood_dark"], 0.2, layer=1.2)
    sc.add_shed_roof_ew(ew["x1"], ew["x2"], ew["light_strip_z2"], ew["z2"], ew["roof_west_y"], ew["roof_east_y"], ew["overhang"], PAL["roof_tin"], "#475569")
    sc.add_shed_roof_ew(ew["x1"], ew["x2"], ew["z1"], ew["light_strip_z2"], ew["roof_west_y"], ew["roof_east_y"], ew["overhang"], PAL["roof_tin_light"], "#475569")

    # Back Terrace TB1
    sc.add_box(bt["x1"], bt["x2"], bt["z1"], bt["z2"], 0.0, bt["floor_y"], PAL["apron"], "#475569", 0.2, layer=1)
    sc.add_shed_roof_ns(bt["x1"], bt["x2"], bt["z1"], bt["z2"], bt["roof_front_y"], bt["roof_back_y"], 0.10, PAL["asbestos_wave"], "#475569")

    # Well S1 & Clothesline JM1
    wl = LAYOUT["well"]
    sc.add_box(wl["pad_x1"], wl["pad_x2"], wl["pad_z1"], wl["pad_z2"], 0.0, 0.10, "#cbd5e1", "#475569", 0.18, layer=1)
    sc.add_cylinder_approx(wl["cx"], wl["cz"], wl["r"], 0.10, wl["h"], "#94a3b8", segs=12, layer=1)
    sc.add_cylinder_approx(wl["cx"], wl["cz"], wl["r"] * 0.72, wl["h"] - 0.04, wl["h"] + 0.02, PAL["water"], segs=10, layer=1)
    cl = LAYOUT["clothesline"]
    sc.add_box(cl["x1"] - 0.05, cl["x1"] + 0.05, cl["z"] - 0.05, cl["z"] + 0.05, 0.0, cl["h"], PAL["iron"], None, 0.0, layer=1)
    sc.add_box(cl["x2"] - 0.05, cl["x2"] + 0.05, cl["z"] - 0.05, cl["z"] + 0.05, 0.0, cl["h"], PAL["iron"], None, 0.0, layer=1)
    for i, cc in enumerate(["#ef4444", "#3b82f6", "#facc15", "#f8fafc"]):
        cx = cl["x1"] + 0.18 + i * 0.42
        sc.add_box(cx, cx + 0.30, cl["z"] - 0.03, cl["z"] + 0.03, 0.90, cl["h"] - 0.04, cc, "#334155", 0.15, layer=1)

    # Gazebo G1
    sc.add_box(gz["x1"], gz["x2"], gz["z1"], gz["z2"], 0.0, gz["floor_y"], PAL["wood_dark"], "#2b1b10", 0.25, layer=1)
    sc.add_box(gz["x1"] - 0.08, gz["x2"] + 0.08, gz["z1"] - 0.08, gz["z2"] + 0.08, gz["floor_y"], gz["floor_y"] + 0.12, PAL["wood_warm"], "#2b1b10", 0.2, layer=1)
    sc.add_box(gz["x1"] + 0.65, gz["x2"] - 0.65, gz["z1"] + 0.65, gz["z2"] - 0.65, gz["floor_y"] + 0.12, gz["floor_y"] + 0.15, PAL["mat_tikar"], "#8c6d38", 0.18, layer=1)
    for px in [gz["x1"] + 0.14, gz["x2"] - 0.14]:
        for pz in [gz["z1"] + 0.14, gz["z2"] - 0.14]:
            sc.add_box(px - 0.09, px + 0.09, pz - 0.09, pz + 0.09, gz["floor_y"] + 0.12, gz["eave_y"], PAL["wood_dark"], "#2b1b10", 0.18, layer=1)
    sc.add_hip_roof(gz["x1"], gz["x2"], gz["z1"], gz["z2"], gz["eave_y"], gz["ridge_y"], gz["overhang"], PAL["roof_tile_alt"], PAL["roof_ridge"])

    # Chicken Coop KA1
    for px in [cp["x1"] + 0.15, (cp["x1"] + cp["x2"]) / 2, cp["x2"] - 0.15]:
        for pz in [cp["z1"] + 0.15, cp["z2"] - 0.15]:
            sc.add_box(px - 0.08, px + 0.08, pz - 0.08, pz + 0.08, 0.0, cp["floor_y"], PAL["wood_dark"], "#2b1b10", 0.18, layer=1)
    sc.add_box(cp["x1"], cp["x2"], cp["z1"], cp["z2"], cp["floor_y"], cp["floor_y"] + 0.10, PAL["straw"], PAL["wood_dark"], 0.2, layer=1)
    sc.add_box(cp["x1"], cp["x2"], cp["z1"], cp["z2"], cp["floor_y"] + 0.10, cp["floor_y"] + 0.56, "#a47c48", PAL["wood_dark"], 0.2, layer=1)
    sc.add_box(cp["x1"] + 0.04, cp["x2"] - 0.04, cp["z1"] + 0.04, cp["z2"] - 0.04,
               cp["floor_y"] + 0.56, cp["roof_south_y"] - 0.04, "#cbd5e1", PAL["wire_mesh"], 0.3, alpha=0.45, layer=1)
    sc.add_shed_roof_ns(cp["x1"], cp["x2"], cp["z1"], cp["z2"], cp["roof_north_y"], cp["roof_south_y"], cp["overhang"], PAL["asbestos_wave"], "#475569")
    for cx, cz, zkind, ccol in LAYOUT["chickens"]:
        base = cp["floor_y"] + 0.10 if zkind == "inside" else 0.04
        sc.add_box(cx - 0.14, cx + 0.14, cz - 0.10, cz + 0.10, base + 0.04, base + 0.28, ccol, "#2b2118", 0.14, layer=1)

    # Narrow east strip enclosure (X=81.2..82.2) so NE view shows solid wall behind K6
    sc.add_box(81.18, 82.18, 87.55, 87.75, 0.0, 3.25, PAL["wall_cement_light"], "#4b5563", 0.18, layer=0.95)

    for ti_tree in LAYOUT["trees"]:
        sc.add_tree(ti_tree["x"], ti_tree["z"], ti_tree["kind"], ti_tree["h"], ti_tree["r"])

    return sc


def render_3d_isometric() -> Path:
    sc = build_scene()
    fig = plt.figure(figsize=(17.0, 9.0), dpi=200, facecolor="#f8f6f0")
    fig.subplots_adjust(left=0.01, right=0.99, top=0.87, bottom=0.04, wspace=0.02)
    fig.suptitle(
        "RENDER 3D ISOMETRIK v2 — 6 PINTU KIOS, TEH IDAMAN, RUMAH SEMEN & LATAR UTARA",
        fontsize=14.6, fontweight="bold", color="#1b2430", y=0.955,
    )
    fig.text(
        0.5, 0.916,
        f"Skala 1 m = {STUDS_PER_METER:.2f} studs ({SCALE_STATUS})  •  "
        f"Detail Street View: 6 Pintu Marun + Pilar Lengkung + Parapet Bertangga + Teh Idaman + Dinding Pink K1 + Pagar Besi Hitam",
        ha="center", va="center", fontsize=8.4, color="#475569",
    )

    ax1 = fig.add_subplot(1, 2, 1, projection="3d")
    ax2 = fig.add_subplot(1, 2, 2, projection="3d")

    labels_front = [
        (72.5, 99.6, 1.3, "J1: Jl. Samas Kretek", "#334155"),
        (61.4, 86.0, 1.3, "GM1 + SL1", "#3f5242"),
        (65.0, 94.4, 3.85, "TI: Teh Idaman", PAL["teh_green"]),
        (71.5, 91.2, 5.15, "K1–K3 Toko", "#92400e"),
        (77.6, 95.3, 2.35, "PL: Puri Laundry", "#d97706"),
        (77.6, 91.5, 6.10, "Parapet Bertangga", "#5c6252"),
        (80.7, 91.6, 3.70, "K6: Drh. Septi", "#991b1b"),
        (68.9, 81.8, 7.20, "R1 (Semen+Genteng)", "#9a3412"),
        (64.6, 74.1, 2.60, "PG1", "#111827"),
        (69.0, 70.4, 5.20, "G1: Gazebo", "#92400e"),
    ]
    labels_back = [
        (69.0, 70.4, 5.20, "G1: Gazebo", "#92400e"),
        (77.9, 69.3, 3.90, "KA1: Kandang Ayam", "#475569"),
        (79.4, 74.3, 1.90, "S1", "#0369a1"),
        (73.1, 67.9, 6.20, "PH2", "#166534"),
        (77.4, 81.8, 5.20, "R2 (Seng)", "#334155"),
        (68.9, 81.8, 7.40, "R1 (Genteng)", "#9a3412"),
        (72.8, 89.6, 6.00, "K1–K6 + Parapet", "#5c6252"),
    ]

    sc.render_to_ax(ax1, elev=20, azim=-118,
                    title="1. SUDUT DEPAN BARAT-DAYA (JL. SAMAS KRETEK × GANG MASJID)",
                    label_points=labels_front)
    sc.render_to_ax(ax2, elev=28, azim=52,
                    title="2. SUDUT BELAKANG TIMUR-LAUT (LATAR UTARA: KANDANG AYAM & GAZEBO)",
                    label_points=labels_back)

    out_path = OUT_DIR / "toko_sati_v2_3d_isometrik.png"
    fig.savefig(out_path, dpi=200)
    plt.close(fig)
    return out_path


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    sign_img = load_sign_image()
    if sign_img is None:
        print(f"[WARN] Sign image not found: {SIGN_IMAGE_PATH}")
    else:
        print(f"[OK] Loaded signboard: {SIGN_IMAGE_PATH} ({sign_img.size[0]}x{sign_img.size[1]})")

    total_w = sum(b["width"] for b in KIOS_BAYS)
    print(f"[OK] Kios bays: {len(KIOS_BAYS)} doors, total width = {total_w:.2f} m ({m2s(total_w):.2f} studs)")
    for b in KIOS_BAYS:
        print(f"     - {b['code']}: X=[{b['x1']:.1f}, {b['x2']:.1f}] ({b['width']:.1f} m) gate={b['gate_state']} | {b['label'].replace(chr(10), ' ')}")

    p1 = render_vs_satelit()
    print(f"[OK] Generated {p1}")
    p2 = render_denah(sign_img)
    print(f"[OK] Generated {p2}")
    p3 = render_orthographic(sign_img)
    print(f"[OK] Generated {p3}")
    p4 = render_3d_isometric()
    print(f"[OK] Generated {p4}")


if __name__ == "__main__":
    main()
