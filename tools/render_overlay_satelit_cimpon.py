"""Overlay current Roblox map footprints directly on top of the real Google Maps
satellite image (`01_satelit_google_maps.jpg`) for side-by-side comparison.

Usage:
    python tools/render_overlay_satelit_cimpon.py

Output:
    docs/references/toko_mbak_sati_preview/perbandingan_satelit_vs_map_roblox.png
    docs/references/toko_mbak_sati_preview/zoom_satelit_selatan_toko_sati.png
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.patches as mpatches
import matplotlib.pyplot as plt
from matplotlib.patches import FancyBboxPatch, Rectangle
import numpy as np
from PIL import Image

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT / "tools"))

from render_map_audit_cimpon import (  # noqa: E402
    RectItem,
    load_json,
    parse_config_studs_per_meter,
    parse_neighborhood_luau,
)

SAT_IMAGE = REPO_ROOT / "raw_photos_private" / "sdn_cimpon" / "01_satelit_google_maps.jpg"
DATA_MAP = REPO_ROOT / "data" / "map"
OUT_DIR = REPO_ROOT / "docs" / "references" / "toko_mbak_sati_preview"
OUT_FULL = OUT_DIR / "perbandingan_satelit_vs_map_roblox.png"
OUT_ZOOM = OUT_DIR / "zoom_satelit_selatan_toko_sati.png"


def detect_satellite_crop(img_arr: np.ndarray) -> tuple[int, int, int, int]:
    """Return (x1, y1, x2, y2) excluding Google Maps left white panel and Windows taskbar."""
    h, w, _ = img_arr.shape
    # Find the end of the left white Google Maps sidebar (around x=495)
    mid = img_arr[200 : h - 150, :, :].mean(axis=(0, 2))
    x1 = 0
    for c in range(w):
        if c > 350 and mid[c] < 230:
            x1 = c
            break
    # Exclude Windows taskbar at the bottom (starts ~948 px)
    y2 = h
    for r in range(h - 70, h):
        if img_arr[r, max(x1, 600) : w - 150, :].mean() < 42:
            y2 = r
            break
    return (x1, 0, w, y2)


def m_to_px(x_m: float, z_m: float, ox: float, oy: float, ppm: float) -> tuple[float, float]:
    return ox + x_m * ppm, oy + z_m * ppm


def px_to_m_bounds(crop: tuple[int, int, int, int], ox: float, oy: float, ppm: float) -> tuple[float, float, float, float]:
    x1, y1, x2, y2 = crop
    return ((x1 - ox) / ppm, (x2 - ox) / ppm, (y2 - oy) / ppm, (y1 - oy) / ppm)


def draw_compass(ax, x_m: float, z_m: float, size_m: float = 5.5) -> None:
    ax.annotate(
        "",
        xy=(x_m, z_m - size_m),
        xytext=(x_m, z_m + size_m * 0.5),
        arrowprops=dict(arrowstyle="-|>,head_width=0.35,head_length=0.55", color="#ef4444", lw=2.2),
        zorder=25,
    )
    ax.text(
        x_m, z_m - size_m - 1.5, "U (-Z)", color="white", fontsize=8, fontweight="bold",
        ha="center", va="bottom", zorder=26,
        bbox=dict(boxstyle="round,pad=0.18", facecolor="#0f172a", edgecolor="white", alpha=0.85, lw=0.7),
    )


def add_meter_grid(ax, xm1: float, xm2: float, zm_top: float, zm_bot: float, step: float = 10.0) -> None:
    gx_start = int(np.floor(xm1 / step) * step)
    gz_start = int(np.floor(zm_top / step) * step)
    for x in np.arange(gx_start, xm2 + 0.1, step):
        ax.axvline(x, color="white", alpha=0.20, lw=0.6, ls="--", zorder=2)
    for z in np.arange(gz_start, zm_bot + 0.1, step):
        ax.axhline(z, color="white", alpha=0.20, lw=0.6, ls="--", zorder=2)


def draw_rect_m(
    ax, item: RectItem, face: str, edge: str, alpha: float, lw: float = 1.4, ls: str = "-",
    hatch: str | None = None, zorder: int = 8,
) -> None:
    rect = Rectangle(
        (item.x1, item.z1), item.width, item.depth,
        facecolor=face, edgecolor=edge, alpha=alpha, lw=lw, linestyle=ls, hatch=hatch, zorder=zorder,
    )
    ax.add_patch(rect)


def draw_label_pill(
    ax, x: float, z: float, text: str, bg: str = "#0f172a", fg: str = "white",
    ec: str = "white", fs: float = 6.5, alpha: float = 0.88, zorder: int = 20, ha: str = "center",
    va: str = "center",
) -> None:
    ax.text(
        x, z, text, color=fg, fontsize=fs, fontweight="bold", ha=ha, va=va, zorder=zorder,
        bbox=dict(boxstyle="round,pad=0.22", facecolor=bg, edgecolor=ec, alpha=alpha, lw=0.8),
    )


def collect_items(denah: dict, expanded: dict) -> tuple[list[RectItem], list[RectItem], list[RectItem], list[RectItem]]:
    school_zones: list[RectItem] = []
    school_ids = {
        "mushola", "ruang_alat_olahraga", "kelas_3", "kelas_4", "kelas_5", "kelas_6",
        "kelas_2", "kelas_1", "ruang_guru", "selasar_tengah", "dapur", "kantin",
        "uks", "toilet_belakang", "sayap_selatan", "parkiran_sepeda",
    }
    for z in denah["zones"]:
        if z["id"] in school_ids:
            m = z["meters"]
            school_zones.append(
                RectItem(z["id"], z["label"], m["x_min"], m["z_min"], m["x_max"], m["z_max"], "denah.json", "school")
            )

    nb = parse_neighborhood_luau(denah)
    nb_houses: list[RectItem] = nb["houses"]
    nb_grounds: list[RectItem] = nb["grounds"]
    nb_roads: list[RectItem] = nb["roads"]

    exp_items: list[RectItem] = []
    for z in expanded["zones"]:
        m = z["meters"]
        exp_items.append(
            RectItem(
                z["id"], z["label"], m["x_min"], m["z_min"], m["x_max"], m["z_max"],
                "expanded.json", z["category"], z.get("note", ""),
                estimated=("[ESTIMATED]" in z.get("note", "")),
            )
        )
    return school_zones, nb_houses, exp_items, nb_roads + nb_grounds


def setup_satellite_ax(ax, img_arr: np.ndarray, crop: tuple[int, int, int, int], ox: float, oy: float, ppm: float) -> tuple[float, float, float, float]:
    cx1, cy1, cx2, cy2 = crop
    sub = img_arr[cy1:cy2, cx1:cx2]
    xm1, xm2, zm_bot, zm_top = px_to_m_bounds(crop, ox, oy, ppm)
    # extent = [left, right, bottom, top]
    ax.imshow(sub, extent=[xm1, xm2, zm_bot, zm_top], aspect="equal", zorder=0)
    ax.set_xlim(xm1, xm2)
    ax.set_ylim(zm_bot, zm_top)  # inverted: North (-Z) on top, South (+Z) on bottom
    add_meter_grid(ax, xm1, xm2, zm_top, zm_bot, step=10.0)
    # Origin marker
    ax.plot(0, 0, marker="o", markersize=6, color="#22d3ee", markeredgecolor="#0f172a", markeredgewidth=1.2, zorder=22)
    ax.set_xlabel("X (meter)  —  Barat (-X)  ←  Gerbang Utama (0)  →  Timur (+X)", fontsize=8.5, color="#1e293b")
    ax.set_ylabel("Z (meter)  —  Utara (-Z)  ↑  →  Selatan (+Z)", fontsize=8.5, color="#1e293b")
    ax.tick_params(labelsize=7.5, colors="#334155")
    return xm1, xm2, zm_top, zm_bot


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    scale_cfg = load_json(DATA_MAP / "scale_config.json")
    denah = load_json(DATA_MAP / "sdn_cimpon_denah.json")
    expanded = load_json(DATA_MAP / "dusun_cimpon_expanded.json")
    spm = parse_config_studs_per_meter()

    ox, oy = float(scale_cfg["origin_px"][0]), float(scale_cfg["origin_px"][1])
    ppm = float(scale_cfg["pixels_per_meter"])

    img = Image.open(SAT_IMAGE).convert("RGB")
    img_arr = np.array(img)
    crop = detect_satellite_crop(img_arr)
    # Keep crop clean inside actual satellite photo
    print(f"Satellite image: {img.size[0]}x{img.size[1]}, crop={crop}, origin=({ox},{oy}), ppm={ppm}, spm={spm}")

    school_zones, nb_houses, exp_items, nb_infra = collect_items(denah, expanded)
    toko_sati = next(it for it in exp_items if it.item_id == "toko_mbak_sati")
    pertigaan = next(it for it in exp_items if it.item_id == "pertigaan_cimpon_selatan")

    # ------------------------------------------------------------------
    # IMAGE 1: Side-by-side full satellite vs Roblox map overlay
    # ------------------------------------------------------------------
    fig, axes = plt.subplots(1, 2, figsize=(22, 10.5), dpi=150, facecolor="#f8fafc")
    fig.subplots_adjust(left=0.04, right=0.985, top=0.87, bottom=0.11, wspace=0.12)

    fig.suptitle(
        "PERBANDINGAN LANGSUNG: CITRA SATELIT GOOGLE MAPS ASLI vs OVERLAY MAP ROBLOX SAAT INI",
        fontsize=15.5, fontweight="bold", color="#0f172a", y=0.96,
    )
    fig.text(
        0.5, 0.922,
        f"Sumber: 01_satelit_google_maps.jpg (7.0 px/m, origin Gerbang Utama = [{ox:.0f}, {oy:.0f}] px)  •  "
        f"Runtime Roblox: {spm} stud/m (scale_config.json)  •  Selatan foto terpotong di Z = {(crop[3]-oy)/ppm:.1f} m",
        ha="center", fontsize=9.5, color="#475569",
    )

    # Panel 1: Clean satellite photo + real landmarks
    ax1 = axes[0]
    xm1, xm2, zm_top, zm_bot = setup_satellite_ax(ax1, img_arr, crop, ox, oy, ppm)
    ax1.set_title("A. CITRA SATELIT ASLI (Google Maps)", fontsize=12, fontweight="bold", color="#0f172a", pad=10)
    draw_compass(ax1, xm1 + 9, zm_top + 20, size_m=5.5)
    draw_label_pill(ax1, 0, -2.5, "Gerbang (0,0)", bg="#0891b2", fs=6.5)
    draw_label_pill(ax1, -13, 2, "SDN CIMPON\n(bangunan asli)", bg="#065f46", fs=6.8)
    draw_label_pill(ax1, -22, 48, "SAWAH / KEBUN\n(tidak ada rumah)", bg="#166534", ec="#bbf7d0", fs=6.8)
    draw_label_pill(ax1, 16, 40, "LAHAN KOSONG /\nRUMPUT LIAR", bg="#854d0e", ec="#fef08a", fs=6.6)
    draw_label_pill(ax1, 45, 50, "Masjid Darussalam\n(bangunan asli)", bg="#1e3a8a", ec="#bfdbfe", fs=6.6)
    draw_label_pill(ax1, 14, -37, "Suro garage", bg="#334155", fs=6.2)
    draw_label_pill(ax1, 78, -62, "Bengkel LAS", bg="#334155", fs=6.2)
    # Show line of real road
    ax1.text(2.8, -58, "Jalan\nAspal\nUtama\n(lurus\nU–S)", color="white", fontsize=6.0, ha="center", va="center",
             fontweight="bold", bbox=dict(boxstyle="round,pad=0.2", facecolor="#0f172a", alpha=0.65, edgecolor="none"))

    # Panel 2: Satellite + Roblox map overlay
    ax2 = axes[1]
    setup_satellite_ax(ax2, img_arr, crop, ox, oy, ppm)
    ax2.set_title("B. OVERLAY MAP ROBLOX SAAT INI DI ATAS SATELIT (Transparan)", fontsize=12, fontweight="bold", color="#991b1b", pad=10)
    draw_compass(ax2, xm1 + 9, zm_top + 20, size_m=5.5)

    # School footprint (cyan outline)
    for it in school_zones:
        draw_rect_m(ax2, it, "#06b6d4", "#a5f3fc", alpha=0.24, lw=1.2, zorder=6)

    # KebunSelatanBarat (green dashed)
    for it in nb_infra:
        if it.item_id == "nb_kebun_sw":
            draw_rect_m(ax2, it, "#22c55e", "#bbf7d0", alpha=0.20, lw=1.4, ls="--", zorder=5)
        elif it.category == "selokan":
            draw_rect_m(ax2, it, "#38bdf8", "#0284c7", alpha=0.55, lw=0.8, zorder=7)

    # South boundary line
    ax2.axhline(28.57, color="#ef4444", lw=1.7, ls="--", zorder=12)
    ax2.text(xm1 + 2, 27.6, "Batas Selatan SD (Z=28.57 m)", color="#fef2f2", fontsize=6.5, fontweight="bold",
             ha="left", va="bottom", zorder=15, bbox=dict(boxstyle="round,pad=0.15", facecolor="#b91c1c", alpha=0.88, edgecolor="none"))

    # Expansion roads (highlighted dark slate/red dashed because Pertigaan isn't in satellite!)
    for it in exp_items:
        if it.item_id == "pertigaan_cimpon_selatan":
            draw_rect_m(ax2, it, "#0f172a", "#facc15", alpha=0.52, lw=1.8, ls="--", zorder=9)
        elif it.category == "jalan":
            draw_rect_m(ax2, it, "#334155", "#cbd5e1", alpha=0.35, lw=1.0, ls=":", zorder=7)
        elif it.category == "sawah":
            draw_rect_m(ax2, it, "#84cc16", "#ecfccb", alpha=0.20, lw=1.0, ls="--", zorder=5)

    # NeighborhoodBuilder houses (red if south of SD z_max > 28.57, translucent rose otherwise)
    for it in nb_houses:
        is_south = it.z2 > 28.57
        if is_south:
            draw_rect_m(ax2, it, "#ef4444", "#fecaca", alpha=0.52, lw=1.7, hatch="///", zorder=11)
        else:
            draw_rect_m(ax2, it, "#f87171", "#fee2e2", alpha=0.24, lw=1.0, zorder=8)

    # Expansion buildings (purple/orange dashed)
    for it in exp_items:
        if it.item_id == "toko_mbak_sati":
            draw_rect_m(ax2, it, "#f59e0b", "#fef08a", alpha=0.68, lw=2.4, ls="-", zorder=14)
        elif it.category in ("warung", "pos_ronda"):
            draw_rect_m(ax2, it, "#a855f7", "#f3e8ff", alpha=0.45, lw=1.5, ls="--", zorder=13)
        elif it.category == "rumah_warga":
            is_south = it.z2 > 28.57
            draw_rect_m(
                ax2, it,
                "#ec4899" if is_south else "#c084fc",
                "#fce7f3" if is_south else "#f3e8ff",
                alpha=0.40 if is_south else 0.18,
                lw=1.3 if is_south else 0.9, ls="--", zorder=10,
            )

    # Key callout labels on Panel 2 (spaced cleanly so none overlap)
    draw_label_pill(ax2, toko_sati.cx - 2, toko_sati.cz - 2.0, "TOKO MBAK SATI\n(di lahan kosong!)", bg="#b45309", ec="#fef08a", fs=5.8, zorder=22)
    draw_label_pill(ax2, 62, 38.5, "PERTIGAAN FIKTIF\n(tidak ada di satelit)", bg="#713f12", ec="#facc15", fs=5.8, zorder=22)
    draw_label_pill(ax2, 43, 52.0, "Warung + EastR3_S2\n(TUMPUK Masjid!)", bg="#991b1b", ec="#fecaca", fs=5.6, zorder=22)
    draw_label_pill(ax2, 24, 60.2, "rmh_09..14 (sebagian di luar foto)", bg="#831843", ec="#fce7f3", fs=5.4, zorder=22)

    # Legend bar at bottom
    legend_handles = [
        mpatches.Patch(facecolor="#06b6d4", edgecolor="#a5f3fc", alpha=0.5, label="SDN Cimpon (denah.json — pas dgn atap asli)"),
        mpatches.Patch(facecolor="#f59e0b", edgecolor="#fef08a", alpha=0.8, lw=1.6, label="Toko Mbak Sati saat ini [ESTIMATED / SALAH]"),
        mpatches.Patch(facecolor="#ef4444", edgecolor="#fecaca", alpha=0.65, hatch="///", label="6 rumah NeighborhoodBuilder di selatan SD (overlap!)"),
        mpatches.Patch(facecolor="#a855f7", edgecolor="#f3e8ff", alpha=0.55, ls="--", label="NanaPancing / Warung / PosRonda (Expansion)"),
        mpatches.Patch(facecolor="#ec4899", edgecolor="#fce7f3", alpha=0.50, ls="--", label="rumah_warga_timur_09..14 (Expansion)"),
        mpatches.Patch(facecolor="#0f172a", edgecolor="#facc15", alpha=0.65, ls="--", label="pertigaan_cimpon_selatan (tidak tampak di satelit)"),
    ]
    fig.legend(
        handles=legend_handles, loc="lower center", ncol=3, fontsize=8.5,
        frameon=True, facecolor="white", edgecolor="#cbd5e1", bbox_to_anchor=(0.5, 0.01),
    )

    fig.savefig(OUT_FULL, dpi=150, facecolor=fig.get_facecolor())
    plt.close(fig)

    # ------------------------------------------------------------------
    # IMAGE 2: Big zoomed satellite comparison right around South SD & Toko Mbak Sati
    # ------------------------------------------------------------------
    fig2, axes2 = plt.subplots(1, 2, figsize=(21, 10.5), dpi=150, facecolor="#f8fafc")
    fig2.subplots_adjust(left=0.045, right=0.985, top=0.86, bottom=0.11, wspace=0.12)
    fig2.suptitle(
        "ZOOM SELATAN SDN CIMPON: CITRA SATELIT ASLI vs BANGUNAN ROBLOX SAAT INI",
        fontsize=15, fontweight="bold", color="#0f172a", y=0.955,
    )
    fig2.text(
        0.5, 0.916,
        f"Area fokus: X = -35..80 m  •  Z = 10..68 m (selatan SD)  •  1 m = 7.0 px satelit = {spm} stud Roblox",
        ha="center", fontsize=9.5, color="#475569",
    )

    # Crop satellite array to Z=10..bottom, X=-35..80
    z_top_req, z_bot_req = 10.0, min(68.0, (crop[3] - oy) / ppm)
    x_l_req, x_r_req = -35.0, 80.0
    px_l = max(crop[0], int(ox + x_l_req * ppm))
    px_r = min(crop[2], int(ox + x_r_req * ppm))
    px_t = max(crop[1], int(oy + z_top_req * ppm))
    px_b = min(crop[3], int(oy + z_bot_req * ppm))
    zcrop = (px_l, px_t, px_r, px_b)

    # Left: clean zoomed satellite
    zax1 = axes2[0]
    setup_satellite_ax(zax1, img_arr, zcrop, ox, oy, ppm)
    zax1.set_title("A. SATELIT ASLI — Area Selatan SDN Cimpon", fontsize=12, fontweight="bold", color="#0f172a", pad=10)
    zax1.axhline(28.57, color="#22d3ee", lw=1.6, ls="--", zorder=12)
    draw_label_pill(zax1, -20, 27.0, "Batas Selatan SD (Z=28.57 m)", bg="#0e7490", fs=6.8)
    draw_label_pill(zax1, -15, 48, "SAWAH & KEBUN HIJAU\n(0 bangunan di satelit)", bg="#166534", ec="#bbf7d0", fs=7.5)
    draw_label_pill(zax1, 16, 40, "LAHAN KOSONG / RUMPUT\n(dari selatan gang sampai\nbarat-laut masjid)", bg="#854d0e", ec="#fef08a", fs=7.2)
    draw_label_pill(zax1, 46, 56, "MASJID DARUSSALAM\n(bangunan berkubah asli)", bg="#1e3a8a", ec="#bfdbfe", fs=7.2)
    draw_label_pill(zax1, 21, 22, "Rumah warga\n(asli satelit)", bg="#334155", fs=6.2)
    draw_label_pill(zax1, 38, 17, "Rumah warga\n(asli satelit)", bg="#334155", fs=6.2)

    # Right: zoomed satellite + overlay
    zax2 = axes2[1]
    setup_satellite_ax(zax2, img_arr, zcrop, ox, oy, ppm)
    zax2.set_title("B. OVERLAY ROBLOX — Tabrakan & Salah Posisi Terlihat Jelas", fontsize=12, fontweight="bold", color="#991b1b", pad=10)
    zax2.axhline(28.57, color="#ef4444", lw=1.8, ls="--", zorder=12)

    for it in school_zones:
        if it.z2 >= z_top_req:
            draw_rect_m(zax2, it, "#06b6d4", "#a5f3fc", alpha=0.25, lw=1.4, zorder=6)
    for it in nb_infra:
        if it.item_id == "nb_kebun_sw":
            draw_rect_m(zax2, it, "#22c55e", "#bbf7d0", alpha=0.18, lw=1.5, ls="--", zorder=5)
        elif it.category == "selokan":
            draw_rect_m(zax2, it, "#38bdf8", "#0284c7", alpha=0.55, lw=1.0, zorder=7)
    for it in exp_items:
        if it.item_id == "pertigaan_cimpon_selatan":
            draw_rect_m(zax2, it, "#0f172a", "#facc15", alpha=0.55, lw=2.0, ls="--", zorder=9)
        elif it.category == "jalan":
            draw_rect_m(zax2, it, "#334155", "#cbd5e1", alpha=0.35, lw=1.1, ls=":", zorder=7)

    # Draw SE NeighborhoodBuilder houses with crisp labels
    for it in nb_houses:
        if it.z2 > 26.0:
            draw_rect_m(zax2, it, "#ef4444", "#fecaca", alpha=0.50, lw=1.9, hatch="///", zorder=11)
            zax2.text(
                it.cx, it.z1 + 1.8, it.item_id, color="#fef2f2", fontsize=5.8, fontweight="bold",
                ha="center", va="top", zorder=23,
                bbox=dict(boxstyle="round,pad=0.12", facecolor="#991b1b", alpha=0.88, edgecolor="#fecaca", lw=0.6),
            )

    # Draw Expansion buildings in zoom
    for it in exp_items:
        if it.z2 < z_top_req or it.z1 > z_bot_req:
            continue
        if it.item_id == "toko_mbak_sati":
            draw_rect_m(zax2, it, "#f59e0b", "#fef08a", alpha=0.70, lw=2.6, zorder=14)
            draw_label_pill(zax2, it.cx, it.cz + 1.2, "TOKO MBAK SATI\nx=8..20, z=42..52\n(Overlap SEK_1 & SEK_2)", bg="#92400e", ec="#fef08a", fs=6.2, zorder=24)
        elif it.item_id == "nana_pancing":
            draw_rect_m(zax2, it, "#a855f7", "#f3e8ff", alpha=0.48, lw=1.8, ls="--", zorder=13)
            draw_label_pill(zax2, it.cx, it.cz + 1.6, "NanaPancing\n(Ovl EastR2_S2)", bg="#581c87", ec="#f3e8ff", fs=5.8, zorder=24)
        elif it.item_id == "warung_pojok_cimpon":
            draw_rect_m(zax2, it, "#a855f7", "#f3e8ff", alpha=0.48, lw=1.8, ls="--", zorder=13)
            draw_label_pill(zax2, it.cx, it.cz + 1.6, "WarungPojok\n(Ovl EastR3_S2\n+ Masjid!)", bg="#7f1d1d", ec="#fecaca", fs=5.6, zorder=24)
        elif it.item_id == "pos_ronda_cimpon":
            draw_rect_m(zax2, it, "#a855f7", "#f3e8ff", alpha=0.52, lw=1.8, ls="--", zorder=13)
            draw_label_pill(zax2, it.cx, it.cz + 4.5, "PosRonda", bg="#581c87", ec="#f3e8ff", fs=5.6, zorder=24)
        elif it.category == "rumah_warga":
            draw_rect_m(zax2, it, "#ec4899", "#fce7f3", alpha=0.42, lw=1.5, ls="--", zorder=10)
            short = it.item_id.replace("rumah_warga_timur_", "rmh_")
            if it.cz >= z_top_req + 2.5:
                draw_label_pill(zax2, it.cx, min(it.cz + 1.5, z_bot_req - 2.0), short, bg="#831843", ec="#fce7f3", fs=5.6, zorder=22)

    draw_label_pill(zax2, 56, 38.5, "pertigaan_cimpon_selatan (Z=36..41) — tidak ada aspal di satelit!", bg="#713f12", ec="#facc15", fs=6.1, zorder=25)
    draw_label_pill(zax2, -16, 48, "KebunSelatanBarat\n(OK — sesuai satelit,\n0 bangunan)", bg="#166534", ec="#bbf7d0", fs=6.6, zorder=23)

    # Bottom callout (2 clean wrapped lines)
    fig2.text(
        0.5, 0.036,
        "1) Barat jalan selatan SD sudah benar (sawah/kebun kosong).  "
        "2) Di timur jalan, satelit asli adalah lahan kosong & Masjid Darussalam — BUKAN pertigaan aspal, BUKAN 6 rumah NB, dan BUKAN deretan ruko bertumpuk.\n"
        "3) Sebut posisi asli Toko Mbak Sati di citra satelit ini (mis. \"di barat jalan dekat ...\" atau koordinat X, Z) dan arah hadapnya agar langsung saya geser & bersihkan map.",
        ha="center", va="center", fontsize=9.0, color="#1e293b", linespacing=1.45,
        bbox=dict(boxstyle="round,pad=0.45", facecolor="white", edgecolor="#94a3b8", lw=1.0),
    )

    fig2.savefig(OUT_ZOOM, dpi=150, facecolor=fig2.get_facecolor())
    plt.close(fig2)
    print("Saved:")
    print(f"  {OUT_FULL}")
    print(f"  {OUT_ZOOM}")


if __name__ == "__main__":
    main()
