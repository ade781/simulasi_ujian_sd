#!/usr/bin/env python3
"""Generate the FULL-MAP road network blueprint & stitched satellite comparison
combining:
  - `raw_photos_private/sdn_cimpon/01_satelit_google_maps.jpg` (North coverage, 7.0 px/m)
  - User's extended satellite image (South coverage to Jl. Samas Kretek, SIFT-registered)

Does NOT modify any Roblox `.luau`, `data/map/*.json`, `denah_editor.py`, or `.rbxl`.

Usage:
    python tools/render_denah_jalan_full_map.py

Outputs (docs/references/rencana_map_cimpon/):
  - denah_jalan_full_map_vs_satelit.png
  - denah_jalan_full_map_vektor.png
"""

from __future__ import annotations

import json
import math
from pathlib import Path
from typing import Any

import cv2
import matplotlib
matplotlib.use("Agg")
import matplotlib.patches as mpatches
import matplotlib.pyplot as plt
import numpy as np
from matplotlib.gridspec import GridSpec
from matplotlib.patches import FancyBboxPatch, Polygon, Rectangle

ROOT = Path(__file__).resolve().parent.parent
SAT_REG_PATH = ROOT / "docs" / "references" / "rencana_map_cimpon" / "satelit_registration.json"
SCALE_CFG_PATH = ROOT / "data" / "map" / "scale_config.json"
DENAH_PATH = ROOT / "data" / "map" / "sdn_cimpon_denah.json"
TOKO_EDIT_PATH = ROOT / "docs" / "references" / "rencana_map_cimpon" / "toko_mbak_sati_editable.json"
OUT_DIR = ROOT / "docs" / "references" / "rencana_map_cimpon"
OUT_SAT = OUT_DIR / "denah_jalan_full_map_vs_satelit.png"
OUT_VEC = OUT_DIR / "denah_jalan_full_map_vektor.png"

# Unified full-map world bounds (meters from Gerbang Utama SDN Cimpon)
WORLD_X1, WORLD_X2 = -52.0, 132.0   # 184 m wide (782 studs)
WORLD_Z1, WORLD_Z2 = -70.0, 103.5   # 173.5 m tall (737.4 studs)
MOSAIC_PPM = 5.0  # crisp uniform mosaic resolution (920 x 868 px)


def build_satellite_mosaic(reg: dict[str, Any]) -> np.ndarray:
    """Stitch ref (north) + registered extended (south) satellite photos cleanly."""
    ref_bgr = cv2.imread(reg["ref_image"])
    new_bgr = cv2.imread(reg["new_image"])
    if ref_bgr is None or new_bgr is None:
        raise FileNotFoundError("Missing reference or extended satellite image")

    ox, oy = float(reg["ref_origin_px"][0]), float(reg["ref_origin_px"][1])
    ref_ppm = float(reg["ref_pixels_per_meter"])
    M_new_to_ref = np.array(reg["affine_new_to_ref"], dtype=np.float64)

    out_w = int(round((WORLD_X2 - WORLD_X1) * MOSAIC_PPM))
    out_h = int(round((WORLD_Z2 - WORLD_Z1) * MOSAIC_PPM))

    # Map ref_px -> mosaic_px: u = (ref_x - ox)/ref_ppm*MOSAIC_PPM - WORLD_X1*MOSAIC_PPM
    s = MOSAIC_PPM / ref_ppm
    M_ref_to_mos = np.array([
        [s, 0.0, (-ox / ref_ppm - WORLD_X1) * MOSAIC_PPM],
        [0.0, s, (-oy / ref_ppm - WORLD_Z1) * MOSAIC_PPM],
    ], dtype=np.float64)

    # Compose affine: new_px -> ref_px -> mosaic_px
    M_ref_3 = np.vstack([M_ref_to_mos, [0, 0, 1]])
    M_new_3 = np.vstack([M_new_to_ref, [0, 0, 1]])
    M_new_to_mos = (M_ref_3 @ M_new_3)[:2, :]

    # Crop ref to remove white left UI panel (x >= 495) and taskbar (y < 950)
    ref_mask = np.zeros(ref_bgr.shape[:2], dtype=np.uint8)
    ref_mask[0:948, 495:ref_bgr.shape[1]] = 255
    ref_warped = cv2.warpAffine(ref_bgr, M_ref_to_mos, (out_w, out_h))
    ref_m_w = cv2.warpAffine(ref_mask, M_ref_to_mos, (out_w, out_h))

    new_mask = np.full(new_bgr.shape[:2], 255, dtype=np.uint8)
    # Trim 1 px border artifacts
    new_mask[0, :] = 0
    new_mask[-1, :] = 0
    new_mask[:, 0] = 0
    new_mask[:, -1] = 0
    new_warped = cv2.warpAffine(new_bgr, M_new_to_mos, (out_w, out_h))
    new_m_w = cv2.warpAffine(new_mask, M_new_to_mos, (out_w, out_h))

    # Start with dark slate fill, place new_warped first for south, then ref_warped on top for higher-res north
    canvas = np.full((out_h, out_w, 3), (38, 44, 52), dtype=np.uint8)
    m_new = new_m_w > 128
    canvas[m_new] = new_warped[m_new]
    m_ref = ref_m_w > 128
    canvas[m_ref] = ref_warped[m_ref]
    return cv2.cvtColor(canvas, cv2.COLOR_BGR2RGB)


def draw_compass(ax: plt.Axes, x: float, z: float, sz: float = 7.5, dark_bg: bool = True) -> None:
    fg = "white" if dark_bg else "#0f172a"
    bg = "#0f172a" if dark_bg else "white"
    ax.add_patch(FancyBboxPatch((x - 9, z - sz - 6.5), 18, sz * 2 + 12.5, boxstyle="round,pad=0.6",
                                facecolor=bg, edgecolor="#94a3b8", alpha=0.88, lw=0.9, zorder=30))
    ax.annotate("", xy=(x, z - sz), xytext=(x, z + sz * 0.45),
                arrowprops=dict(arrowstyle="-|>,head_width=0.35,head_length=0.5", color="#ef4444", lw=2.3), zorder=31)
    ax.plot([x - 4.5, x + 4.5], [z, z], color=fg, lw=1.2, zorder=31)
    ax.text(x, z - sz - 1.5, "U (-Z)", color=fg, fontsize=7.0, fontweight="bold", ha="center", va="bottom", zorder=32)
    ax.text(x, z + sz * 0.45 + 1.0, "S (+Z)", color="#ef4444", fontsize=6.4, fontweight="bold", ha="center", va="top", zorder=32)
    ax.text(x + 5.2, z, "T", color=fg, fontsize=6.4, fontweight="bold", ha="left", va="center", zorder=32)
    ax.text(x - 5.2, z, "B", color=fg, fontsize=6.4, fontweight="bold", ha="right", va="center", zorder=32)


def draw_pill(ax: plt.Axes, x: float, z: float, txt: str, bg: str = "#0f172a", fg: str = "white",
              ec: str = "white", fs: float = 5.9, alpha: float = 0.88, zo: int = 25) -> None:
    ax.text(x, z, txt, color=fg, fontsize=fs, fontweight="bold", ha="center", va="center", zorder=zo,
            bbox=dict(boxstyle="round,pad=0.18", facecolor=bg, edgecolor=ec, alpha=alpha, lw=0.7))


def load_roads_and_zones() -> tuple[list[dict[str, Any]], list[dict[str, Any]], list[dict[str, Any]]]:
    """Return (roads, landmarks, greens) using unified coordinates."""
    roads = [
        {
            "id": "J1", "name": "Jalan Depan SDN Cimpon", "type": "aspal_desa",
            "x1": 0.57, "z1": -70.0, "x2": 5.14, "z2": 95.5, "w": 4.57, "l": 165.5, "elev": 0.40,
            "note": "Lurus U–S dari utara Suro garage hingga pertigaan Jl. Samas Kretek",
        },
        {
            "id": "J2", "name": "Jl. Samas Kretek (Jalan Raya)", "type": "jalan_raya",
            "x1": -52.0, "z1": 95.5, "x2": 132.0, "z2": 102.5, "w": 7.0, "l": 184.0, "elev": 0.40,
            "note": "Jalan raya utama 2 lajur T–B di selatan Toko Mbak Sati (ikut di-build!)",
        },
        {
            "id": "G1", "name": "Gang Masjid (Cor Beton)", "type": "gang",
            "poly": [(60.5, 95.5), (63.4, 95.5), (66.5, 55.0), (63.6, 55.0)],
            "w": 2.9, "l": 40.6, "elev": 0.15,
            "note": "Akses ke-2 dari Masjid Darussalam ke PG1 & depan Toko Mbak Sati",
        },
        {
            "id": "G2", "name": "Gang Utara (Suro garage)", "type": "gang",
            "x1": 5.14, "z1": -32.2, "x2": 34.0, "z2": -29.8, "w": 2.4, "l": 28.9, "elev": 0.35,
            "note": "Celah antar rumah di selatan Suro garage menuju klaster timur",
        },
        {
            "id": "G3", "name": "Gang Dalam Utara (Dipotong Z=20)", "type": "gang",
            "x1": 32.4, "z1": -64.0, "x2": 34.8, "z2": 20.0, "w": 2.4, "l": 84.0, "elev": 0.35,
            "note": "Dipotong di Z=20 m (tidak lagi menembus kebun/Masjid!)",
        },
        {
            "id": "G4", "name": "Gang Timur Pendek", "type": "gang",
            "x1": 5.14, "z1": 23.6, "x2": 22.0, "z2": 26.2, "w": 2.6, "l": 16.9, "elev": 0.35,
            "note": "Akses pendek masuk rumah warga tenggara (tidak tembus kebun)",
        },
    ]

    landmarks = [
        {"id": "SD", "label": "SDN Cimpon", "x1": -28.21, "z1": -30.0, "x2": 0.57, "z2": 28.57, "col": "#06b6d4", "ec": "#a5f3fc"},
        {"id": "BU", "label": "Rumah Utara", "x1": -22.0, "z1": -54.0, "x2": -2.0, "z2": -33.0, "col": "#a78bfa", "ec": "#ede9fe"},
        {"id": "SG", "label": "Suro garage", "x1": 7.71, "z1": -44.0, "x2": 18.0, "z2": -32.57, "col": "#f59e0b", "ec": "#fef3c7"},
        {"id": "BL", "label": "Bengkel LAS", "x1": 62.0, "z1": -68.0, "x2": 76.0, "z2": -56.0, "col": "#f59e0b", "ec": "#fef3c7"},
        {"id": "RT", "label": "Klaster Rumah\nTimur Asli", "x1": 6.8, "z1": -28.5, "x2": 32.0, "z2": 17.4, "col": "#cbd5e1", "ec": "#f8fafc"},
        {"id": "RT2", "label": "Klaster Timur\n(Tengah)", "x1": 35.5, "z1": -26.0, "x2": 58.0, "z2": 10.0, "col": "#cbd5e1", "ec": "#f8fafc"},
        {"id": "RT3", "label": "Rumah Panjang\nNE Masjid", "x1": 69.5, "z1": 24.5, "x2": 76.5, "z2": 46.5, "col": "#cbd5e1", "ec": "#f8fafc"},
        {"id": "MD", "label": "Masjid Darussalam\n(+7.5°)", "x1": 46.5, "z1": 37.5, "x2": 63.5, "z2": 56.5, "col": "#10b981", "ec": "#d1fae5"},
        {"id": "MS", "label": "Rumah messi &\nSudut Barat", "x1": -31.0, "z1": 76.5, "x2": -5.0, "z2": 93.5, "col": "#fb923c", "ec": "#ffedd5"},
        {"id": "MA", "label": "Mie Ayam &\nBakso Merapi 2", "x1": 34.0, "z1": 78.5, "x2": 55.5, "z2": 94.0, "col": "#fb923c", "ec": "#ffedd5"},
        {"id": "MB", "label": "Rmh Belakang\nMie Ayam", "x1": 41.0, "z1": 68.5, "x2": 56.5, "z2": 76.5, "col": "#fdba74", "ec": "#fff7ed"},
        {"id": "TL", "label": "Latar Sati\n(Gazebo+Ayam)", "x1": 66.2, "z1": 66.2, "x2": 80.2, "z2": 75.8, "col": "#84cc16", "ec": "#ecfccb"},
        {"id": "TS", "label": "Toko Mbak Sati\n(6 Kios+Teh Idaman)", "x1": 64.0, "z1": 75.8, "x2": 82.8, "z2": 95.5, "col": "#ef4444", "ec": "#fecaca"},
        {"id": "NP", "label": "Nana Pancing", "x1": 90.0, "z1": 80.5, "x2": 106.0, "z2": 94.5, "col": "#38bdf8", "ec": "#e0f2fe"},
        {"id": "PC", "label": "toko putra\nCell", "x1": 106.5, "z1": 83.0, "x2": 122.0, "z2": 94.5, "col": "#fb923c", "ec": "#ffedd5"},
    ]

    greens = [
        {"label": "Sawah Barat", "x1": -50.0, "z1": -28.0, "x2": -29.0, "z2": 29.0, "col": "#22c55e"},
        {"label": "Sawah Selatan SD\n(0 bangunan)", "x1": -42.0, "z1": 29.5, "x2": -0.2, "z2": 76.0, "col": "#16a34a"},
        {"label": "Lahan Kosong & Kebun Pohon Timur\n(0 rumah fiktif)", "x1": 5.5, "z1": 29.0, "x2": 46.0, "z2": 74.0, "col": "#65a30d"},
        {"label": "Kebun Sudut\nTenggara", "x1": 5.5, "z1": 74.0, "x2": 33.5, "z2": 94.5, "col": "#4d7c0f"},
        {"label": "Sawah Kecil\nNW Nana", "x1": 80.5, "z1": 56.0, "x2": 94.0, "z2": 75.5, "col": "#22c55e"},
    ]
    return roads, landmarks, greens


def draw_road_layer(ax: plt.Axes, roads: list[dict[str, Any]], alpha: float = 0.85) -> None:
    for r in roads:
        rtype = r["type"]
        if rtype == "jalan_raya":
            fc, ec, lw = "#1e293b", "#facc15", 1.8
        elif rtype == "aspal_desa":
            fc, ec, lw = "#334155", "#e2e8f0", 1.3
        else:
            fc, ec, lw = "#64748b", "#f1f5f9", 1.0
        if "poly" in r:
            ax.add_patch(Polygon(r["poly"], closed=True, facecolor=fc, edgecolor=ec, alpha=alpha, lw=lw, zorder=10))
        else:
            ax.add_patch(Rectangle((r["x1"], r["z1"]), r["x2"] - r["x1"], r["z2"] - r["z1"],
                                   facecolor=fc, edgecolor=ec, alpha=alpha, lw=lw, zorder=10))
        # Center dashed lane markings on J1 & J2
        if r["id"] == "J1":
            cx = (r["x1"] + r["x2"]) / 2
            ax.plot([cx, cx], [r["z1"] + 2, r["z2"] - 2], color="white", ls=(0, (4, 4)), lw=0.9, alpha=0.85, zorder=11)
        elif r["id"] == "J2":
            cz = (r["z1"] + r["z2"]) / 2
            ax.plot([r["x1"] + 2, r["x2"] - 2], [cz, cz], color="#fef08a", ls=(0, (6, 5)), lw=1.2, alpha=0.9, zorder=11)


def draw_routes(ax: plt.Axes) -> None:
    # Jalur 1: Gerbang SD (2.85, 0) -> Jl. Depan -> Pertigaan (2.85, 99.0) -> Jl. Samas Kretek -> Depan Toko (70.0, 99.0) -> K2 (70.0, 93.0)
    r1 = [(2.85, 0.0), (2.85, 99.0), (70.0, 99.0), (70.0, 93.0)]
    xs, zs = zip(*r1)
    ax.plot(xs, zs, color="#0f172a", lw=4.8, solid_capstyle="round", solid_joinstyle="round", zorder=18)
    ax.plot(xs, zs, color="#facc15", lw=2.6, solid_capstyle="round", solid_joinstyle="round", zorder=19)
    ax.annotate("", xy=(70.0, 92.2), xytext=(70.0, 95.8),
                arrowprops=dict(arrowstyle="-|>,head_width=0.32,head_length=0.45", color="#facc15", lw=2.0), zorder=20)

    # Jalur 2: Masjid Darussalam (64.8, 55.5) -> Gang Masjid -> (62.0, 99.0) & cabang PG1 (64.4, 73.8)
    r2 = [(64.8, 55.5), (62.0, 99.0), (70.0, 99.0)]
    xs2, zs2 = zip(*r2)
    ax.plot(xs2, zs2, color="#0f172a", lw=4.2, solid_capstyle="round", solid_joinstyle="round", zorder=18)
    ax.plot(xs2, zs2, color="#22d3ee", lw=2.2, solid_capstyle="round", solid_joinstyle="round", zorder=19)
    ax.annotate("", xy=(64.5, 73.8), xytext=(63.2, 73.8),
                arrowprops=dict(arrowstyle="-|>,head_width=0.28,head_length=0.4", color="#22d3ee", lw=2.0), zorder=20)


def draw_nodes(ax: plt.Axes) -> None:
    nodes = [
        ("S1", 2.85, 0.0, "Gerbang SD"),
        ("S2", 2.85, 99.0, "Pertigaan\nSamas"),
        ("S3", 62.0, 99.0, "Ujung\nGang Masjid"),
        ("S4", 70.0, 99.0, "Depan\nToko Sati"),
    ]
    for code, nx, nz, _name in nodes:
        ax.plot(nx, nz, marker="o", markersize=9.5, color="#ffffff", markeredgecolor="#0f172a", markeredgewidth=1.4, zorder=28)
        ax.text(nx, nz, code, fontsize=5.2, fontweight="bold", color="#0f172a", ha="center", va="center", zorder=29)


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    reg = json.loads(SAT_REG_PATH.read_text(encoding="utf-8"))
    cfg = json.loads(SCALE_CFG_PATH.read_text(encoding="utf-8"))
    spm = float(cfg["studs_per_meter"])
    mosaic = build_satellite_mosaic(reg)
    roads, landmarks, greens = load_roads_and_zones()

    # =========================================================================
    # IMAGE 1: Side-by-side Full Stitched Satellite vs Full-Map Road Plan
    # =========================================================================
    fig, axes = plt.subplots(1, 2, figsize=(21.5, 11.2), dpi=150, facecolor="#f8fafc")
    fig.subplots_adjust(left=0.04, right=0.985, top=0.87, bottom=0.11, wspace=0.10)
    fig.suptitle(
        "RENCANA DENAH JALAN FULL MAP — DUSUN CIMPON (SDN CIMPON → MASJID DARUSSALAM → TOKO MBAK SATI → JL. SAMAS KRETEK)",
        fontsize=14.0, fontweight="bold", color="#0f172a", y=0.955,
    )
    fig.text(
        0.5, 0.916,
        f"Mosaic satelit gabungan 2 foto (Utara–Selatan {WORLD_Z2-WORLD_Z1:.1f} m × {WORLD_X2-WORLD_X1:.1f} m)  •  "
        f"Skala Roblox: 1 m = {spm} studs  •  Origin (0, 0) = Tengah Gerbang Utama SDN Cimpon",
        ha="center", fontsize=9.4, color="#475569",
    )

    for idx, ax in enumerate(axes):
        ax.imshow(mosaic, extent=[WORLD_X1, WORLD_X2, WORLD_Z2, WORLD_Z1], aspect="equal", zorder=0)
        ax.set_xlim(WORLD_X1, WORLD_X2)
        ax.set_ylim(WORLD_Z2, WORLD_Z1)
        ax.set_xticks(np.arange(-50, 131, 20))
        ax.set_yticks(np.arange(-70, 101, 20))
        ax.grid(color="white", alpha=0.18, lw=0.6, ls="--", zorder=2)
        ax.set_xlabel("X (meter)  —  Barat (-X)  ←  Gerbang (0)  →  Timur (+X)", fontsize=8.8, color="#1e293b")
        ax.set_ylabel("Z (meter)  —  Utara (-Z)  ↑  →  Selatan (+Z)", fontsize=8.8, color="#1e293b")
        ax.tick_params(labelsize=7.5)
        draw_compass(ax, -38, -56, sz=6.8, dark_bg=True)

    # Panel A: Clean mosaic + key real landmarks
    ax1 = axes[0]
    ax1.set_title("A. MOSAIC SATELIT ASLI GABUNGAN (Utara + Selatan)", fontsize=11.5, fontweight="bold", pad=10)
    draw_pill(ax1, -14, 0, "SDN CIMPON", bg="#0e7490", fs=6.4)
    draw_pill(ax1, 13, -38, "Suro garage", bg="#334155", fs=5.8)
    draw_pill(ax1, 70, -61, "Bengkel LAS", bg="#334155", fs=5.8)
    draw_pill(ax1, 55, 45, "Masjid\nDarussalam", bg="#047857", fs=6.0)
    draw_pill(ax1, 73, 85, "Toko Mbak Sati\n(Lingk. Merah)", bg="#b91c1c", ec="#fef08a", fs=6.0)
    draw_pill(ax1, 99, 86, "Nana Pancing", bg="#0369a1", fs=5.6)
    draw_pill(ax1, 114, 89, "toko putra\nCell", bg="#334155", fs=5.4)
    draw_pill(ax1, -18, 86, "Rumah messi", bg="#334155", fs=5.6)
    draw_pill(ax1, 30, 99, "Jl. Samas Kretek (Jalan Raya T–B)", bg="#0f172a", ec="#facc15", fs=6.0)

    # Panel B: Full road network + zones + 2 access routes
    ax2 = axes[1]
    ax2.set_title("B. OVERLAY RENCANA JALAN FULL MAP v6 (Pra-ACC Roblox)", fontsize=11.5, fontweight="bold", color="#991b1b", pad=10)
    for g in greens:
        ax2.add_patch(Rectangle((g["x1"], g["z1"]), g["x2"] - g["x1"], g["z2"] - g["z1"],
                                facecolor=g["col"], edgecolor="#dcfce7", alpha=0.22, lw=1.0, ls="--", zorder=4))
    for lm in landmarks:
        ax2.add_patch(Rectangle((lm["x1"], lm["z1"]), lm["x2"] - lm["x1"], lm["z2"] - lm["z1"],
                                facecolor=lm["col"], edgecolor=lm["ec"], alpha=0.40, lw=1.2, zorder=8))
    draw_road_layer(ax2, roads, alpha=0.78)
    draw_routes(ax2)
    draw_nodes(ax2)

    # Clean labels on Panel B
    draw_pill(ax2, -14, -4, "SDN\nCimpon", bg="#0e7490", fs=5.8)
    draw_pill(ax2, 13, -38, "Suro", bg="#92400e", fs=5.3)
    draw_pill(ax2, 69, -62, "Bengkel LAS", bg="#92400e", fs=5.3)
    draw_pill(ax2, 55, 45, "Masjid\nDarussalam", bg="#047857", fs=5.6)
    draw_pill(ax2, 73.5, 85, "Toko Sati\n(6 Kios)", bg="#991b1b", ec="#fef08a", fs=5.6)
    draw_pill(ax2, 98, 87, "Nana", bg="#0369a1", fs=5.2)
    draw_pill(ax2, 114, 88, "Putra\nCell", bg="#9a3412", fs=5.0)
    draw_pill(ax2, 44, 86, "Mie Ayam", bg="#9a3412", fs=5.1)
    draw_pill(ax2, -18, 85, "Rumah\nmessi", bg="#9a3412", fs=5.1)
    draw_pill(ax2, 15, 48, "Lahan Kosong &\nPohon (0 Rumah)", bg="#365314", ec="#d9f99d", fs=5.4, alpha=0.78)
    draw_pill(ax2, -21, 52, "Sawah\nSelatan SD", bg="#14532d", ec="#bbf7d0", fs=5.4, alpha=0.78)
    draw_pill(ax2, 57.5, 72, "G1", bg="#1e293b", ec="#22d3ee", fs=5.2)
    draw_pill(ax2, 7.5, -18, "J1", bg="#1e293b", ec="white", fs=5.2)
    draw_pill(ax2, 40, 99, "J2 — Jl. Samas Kretek", bg="#0f172a", ec="#facc15", fs=5.5)

    handles = [
        mpatches.Patch(facecolor="#1e293b", edgecolor="#facc15", lw=1.4, label="J2 Jl. Samas Kretek (Jalan Raya 7.0 m)"),
        mpatches.Patch(facecolor="#334155", edgecolor="#e2e8f0", label="J1 Jalan Depan SD (4.6 m, lurus U–S)"),
        mpatches.Patch(facecolor="#64748b", edgecolor="#f1f5f9", label="G1–G4 Gang Masjid & Gang Kampung (2.4–2.9 m)"),
        mpatches.Patch(facecolor="#facc15", edgecolor="#0f172a", label="Jalur 1 (Utama): SD → J1 → J2 → Toko Sati (~167 m)"),
        mpatches.Patch(facecolor="#22d3ee", edgecolor="#0f172a", label="Jalur 2 (Pintas): Masjid → Gang Masjid → PG1 / Toko"),
        mpatches.Patch(facecolor="#ef4444", edgecolor="#fecaca", alpha=0.65, label="Toko Mbak Sati (6 kios + Teh Idaman + latar)"),
    ]
    fig.legend(handles=handles, loc="lower center", ncol=3, fontsize=8.4, frameon=True,
               facecolor="white", edgecolor="#cbd5e1", bbox_to_anchor=(0.5, 0.012))
    fig.savefig(OUT_SAT, dpi=150, facecolor=fig.get_facecolor())
    plt.close(fig)

    # =========================================================================
    # IMAGE 2: Clean Vector Full-Map Road Plan + Specification Table
    # =========================================================================
    fig2 = plt.figure(figsize=(21.5, 11.8), dpi=150, facecolor="#f8fafc")
    gs = GridSpec(1, 2, width_ratios=[1.22, 1.0], left=0.045, right=0.985, top=0.885, bottom=0.07, wspace=0.09)
    fig2.suptitle(
        "DENAH VEKTOR JALAN FULL MAP & TABEL SPESIFIKASI (SIAP ACC SEBELUM BUILD ROBLOX)",
        fontsize=14.5, fontweight="bold", color="#0f172a", y=0.956,
    )
    fig2.text(
        0.5, 0.922,
        f"Skala Roblox terkunci: 1 m = {spm} studs  •  Total Area Peta: {WORLD_X2-WORLD_X1:.0f} × {WORLD_Z2-WORLD_Z1:.1f} m "
        f"({(WORLD_X2-WORLD_X1)*spm:.0f} × {(WORLD_Z2-WORLD_Z1)*spm:.0f} studs)  •  Origin (0, 0) = Gerbang Utama SDN Cimpon",
        ha="center", fontsize=9.5, color="#475569",
    )

    vax = fig2.add_subplot(gs[0, 0])
    vax.set_facecolor("#f1f5f9")
    vax.set_xlim(WORLD_X1, WORLD_X2)
    vax.set_ylim(WORLD_Z2, WORLD_Z1)
    vax.set_aspect("equal")
    vax.set_xticks(np.arange(-50, 131, 10))
    vax.set_yticks(np.arange(-70, 101, 10))
    vax.grid(color="#cbd5e1", lw=0.6, ls="-", zorder=1)
    vax.set_xlabel("X (meter)  —  Barat (-X)  ←  0 = Gerbang Utama  →  Timur (+X)", fontsize=9.0, color="#1e293b")
    vax.set_ylabel("Z (meter)  —  Utara (-Z)  ↑  →  Selatan (+Z)", fontsize=9.0, color="#1e293b")
    vax.tick_params(labelsize=7.5)
    # Secondary stud axes
    sx = vax.secondary_xaxis("top", functions=(lambda m: m * spm, lambda s: s / spm))
    sx.set_xlabel(f"X (studs @ {spm} st/m)", fontsize=8.2, color="#475569")
    sx.tick_params(labelsize=7.0, colors="#475569")
    sy = vax.secondary_yaxis("right", functions=(lambda m: m * spm, lambda s: s / spm))
    sy.set_ylabel(f"Z (studs @ {spm} st/m)", fontsize=8.2, color="#475569")
    sy.tick_params(labelsize=7.0, colors="#475569")

    draw_compass(vax, 117, -56, sz=6.8, dark_bg=False)
    for g in greens:
        vax.add_patch(Rectangle((g["x1"], g["z1"]), g["x2"] - g["x1"], g["z2"] - g["z1"],
                                facecolor=g["col"], edgecolor="#166534", alpha=0.22, lw=1.0, hatch="//", zorder=3))
        vax.text((g["x1"] + g["x2"]) / 2, (g["z1"] + g["z2"]) / 2, g["label"],
                 fontsize=5.8, fontweight="bold", color="#14532d", ha="center", va="center", zorder=5)

    for lm in landmarks:
        vax.add_patch(Rectangle((lm["x1"], lm["z1"]), lm["x2"] - lm["x1"], lm["z2"] - lm["z1"],
                                facecolor=lm["col"], edgecolor="#0f172a", alpha=0.58, lw=1.1, zorder=7))
        vax.text((lm["x1"] + lm["x2"]) / 2, (lm["z1"] + lm["z2"]) / 2, lm["label"],
                 fontsize=5.5, fontweight="bold", color="#0f172a", ha="center", va="center", zorder=12,
                 bbox=dict(boxstyle="round,pad=0.12", facecolor="white", edgecolor="none", alpha=0.72))

    draw_road_layer(vax, roads, alpha=0.92)
    draw_routes(vax)
    draw_nodes(vax)

    # Road tags
    draw_pill(vax, 2.85, -35, "J1 (4.6 m)", bg="#0f172a", ec="#e2e8f0", fs=5.6)
    draw_pill(vax, 2.85, 55, "J1 (4.6 m)", bg="#0f172a", ec="#e2e8f0", fs=5.6)
    draw_pill(vax, 34, 99, "J2 — Jl. Samas Kretek (7.0 m)", bg="#0f172a", ec="#facc15", fs=5.8)
    draw_pill(vax, 75.5, 60, "G1 Gang Masjid\n(2.9 m)", bg="#0f172a", ec="#22d3ee", fs=4.9)
    draw_pill(vax, 20, -31, "G2 (2.4m)", bg="#334155", ec="white", fs=5.0)
    draw_pill(vax, 33.6, -50, "G3", bg="#334155", ec="white", fs=5.0)
    draw_pill(vax, 14, 24.9, "G4", bg="#334155", ec="white", fs=4.9)

    # Right side: Specification tables & Route distance cards
    tax = fig2.add_subplot(gs[0, 1])
    tax.axis("off")

    # Summary cards
    card_data = [
        ("Jalur 1 (Utama — Kuning)", "SD → J1 → Jl. Samas → K2", "~167 m  (710 studs)", "#fef9c3", "#a16207"),
        ("Jalur 2 (Pintas — Biru)", "Masjid → Gang → PG1 / K2", "~41–51 m  (174–217 st)", "#cffafe", "#0e7490"),
        ("Panjang Jl. Samas (J2)", "X = -52 .. +132 m (lebar 7 m)", "184 m  (782 studs)", "#e2e8f0", "#334155"),
    ]
    for i, (t1, t2, t3, bg, ec) in enumerate(card_data):
        cx0 = i * 0.34
        tax.add_patch(FancyBboxPatch((cx0, 0.875), 0.315, 0.115, boxstyle="round,pad=0.008",
                                     facecolor=bg, edgecolor=ec, lw=1.4, transform=tax.transAxes))
        tax.text(cx0 + 0.015, 0.960, t1, fontsize=8.0, fontweight="bold", color=ec, transform=tax.transAxes, va="center")
        tax.text(cx0 + 0.015, 0.928, t2, fontsize=7.0, color="#1e293b", transform=tax.transAxes, va="center")
        tax.text(cx0 + 0.015, 0.896, t3, fontsize=8.6, fontweight="bold", color="#0f172a", transform=tax.transAxes, va="center")

    # Table 1: Spesifikasi Jalan & Gang
    tax.text(0.0, 0.835, "1. SPESIFIKASI JARINGAN JALAN & GANG (RENCANA FULL MAP v6)", fontsize=10.0, fontweight="bold", color="#0f172a", transform=tax.transAxes)
    t1_cols = ["Kode", "Nama Jalan / Gang", "Lebar", "Panjang (m)", "Panjang (st)", "Elevasi", "Status"]
    t1_rows = [
        ["J1", "Jalan Depan SDN Cimpon", "4.6 m", "165.5 m", "703 st", "+0.40 m", "PERPANJANG"],
        ["J2", "Jl. Samas Kretek (Raya)", "7.0 m", "184.0 m", "782 st", "+0.40 m", "BARU (IKUT BUILD)"],
        ["G1", "Gang Masjid (Cor Beton)", "2.9 m", "40.6 m", "173 st", "+0.15 m", "GESER/REBUILD"],
        ["G2", "Gang Utara (Suro garage)", "2.4 m", "28.9 m", "123 st", "+0.35 m", "PERTAHANKAN"],
        ["G3", "Gang Dalam Utara", "2.4 m", "84.0 m", "357 st", "+0.35 m", "POTONG di Z=20"],
        ["G4", "Gang Timur Pendek", "2.6 m", "16.9 m", "72 st", "+0.35 m", "POTONG di X=22"],
        ["HAPUS", "pertigaan_cimpon_selatan", "5.0 m", "88.9 m", "378 st", "—", "HAPUS (Fiktif!)"],
    ]
    tbl1 = tax.table(cellText=t1_rows, colLabels=t1_cols, loc="center", cellLoc="center",
                     bbox=[0.0, 0.565, 1.0, 0.255])
    tbl1.auto_set_font_size(False)
    tbl1.set_fontsize(7.3)
    for (r, c), cell in tbl1.get_celld().items():
        cell.set_edgecolor("#cbd5e1")
        if r == 0:
            cell.set_facecolor("#0f172a")
            cell.set_text_props(color="white", fontweight="bold")
        elif r == 7:
            cell.set_facecolor("#fee2e2")
            cell.set_text_props(color="#991b1b", fontweight="bold")
        else:
            cell.set_facecolor("#ffffff" if r % 2 else "#f8fafc")
            if c == 1:
                cell.set_text_props(ha="left")
    col_widths_1 = [0.08, 0.31, 0.085, 0.12, 0.115, 0.10, 0.19]
    for ci, cw in enumerate(col_widths_1):
        for ri in range(len(t1_rows) + 1):
            tbl1[(ri, ci)].set_width(cw)

    # Table 2: Simpul Persimpangan & Akses
    tax.text(0.0, 0.525, "2. SIMPUL PERSIMPANGAN & RUTE AKSES", fontsize=10.0, fontweight="bold", color="#0f172a", transform=tax.transAxes)
    t2_cols = ["Simpul", "Koordinat (m)", "Koordinat (st)", "Keterangan"]
    t2_rows = [
        ["S1", "(2.85, 0.0)", "(12, 0)", "Gerbang Utama SDN Cimpon (start)"],
        ["S2", "(2.85, 99.0)", "(12, 421)", "Pertigaan J1 × J2 Jl. Samas Kretek"],
        ["S3", "(62.0, 99.0)", "(264, 421)", "Ujung selatan Gang Masjid × J2"],
        ["S4", "(70.0, 99.0)", "(298, 421)", "Depan Toko Mbak Sati (6 kios + TI1)"],
    ]
    tbl2 = tax.table(cellText=t2_rows, colLabels=t2_cols, loc="center", cellLoc="center",
                     bbox=[0.0, 0.355, 1.0, 0.155])
    tbl2.auto_set_font_size(False)
    tbl2.set_fontsize(7.3)
    for (r, c), cell in tbl2.get_celld().items():
        cell.set_edgecolor("#cbd5e1")
        if r == 0:
            cell.set_facecolor("#1e293b")
            cell.set_text_props(color="white", fontweight="bold")
        else:
            cell.set_facecolor("#ffffff" if r % 2 else "#f8fafc")
            if c == 3:
                cell.set_text_props(ha="left")
    for ci, cw in enumerate([0.09, 0.19, 0.18, 0.54]):
        for ri in range(len(t2_rows) + 1):
            tbl2[(ri, ci)].set_width(cw)

    # Table 3: Checklist Pembersihan vs Tambahan Bangunan
    tax.text(0.0, 0.315, "3. RINGKASAN RENCANA FULL MAP (STATUS EKSEKUSI NANTI)", fontsize=10.0, fontweight="bold", color="#0f172a", transform=tax.transAxes)
    notes = (
        "• PERTAHANKAN : SDN Cimpon, Sawah Barat, Suro garage, Bengkel LAS, rumah timur utara (Z < 20 m).\n"
        "• HAPUS (Fiktif) : pertigaan_cimpon_selatan, PertigaanSignpost, PosRondaCimpon, WarungPojokCimpon,\n"
        "   SouthEastKampung_1/2, EastR2_S1/S2, EastR3_M4/S1/S2, rumah_warga_timur_09..14, sawah_timur lama.\n"
        "• PERPANJANG  : BaseGround & EXPANSION_BOUNDS_M → X=-55..135 m, Z=-75..112 m; Sawah Selatan SD s.d. Z=76 m.\n"
        "• BUILD BARU   : Jl. Samas Kretek (J2), Masjid Darussalam (+7.5°), Gang Masjid (G1), Toko Mbak Sati\n"
        "   (6 kios + Teh Idaman + Puri Laundry + Drh. Septi + R1/R2 + Gazebo & Kandang Ayam),\n"
        "   Mie Ayam & Bakso Merapi 2, Nana Pancing (geser), toko putra Cell, Rumah messi, & pohon kebun.\n\n"
        "Catatan: Gambar ini adalah draft perencanaan pra-ACC. Belum ada file Roblox yang diubah!"
    )
    tax.add_patch(FancyBboxPatch((0.0, 0.025), 1.0, 0.275, boxstyle="round,pad=0.012",
                                 facecolor="#ffffff", edgecolor="#94a3b8", lw=1.0, transform=tax.transAxes))
    tax.text(0.02, 0.162, notes, fontsize=7.6, color="#1e293b", transform=tax.transAxes, va="center", linespacing=1.62)

    fig2.savefig(OUT_VEC, dpi=150, facecolor=fig2.get_facecolor())
    plt.close(fig2)
    print(f"Saved: {OUT_SAT}")
    print(f"Saved: {OUT_VEC}")


if __name__ == "__main__":
    main()
