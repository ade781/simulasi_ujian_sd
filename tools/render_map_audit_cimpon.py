"""Generate a detailed top-down map audit PNG for SDN Cimpon, buildings south of
the school, and the current (estimated/incorrect) position of Toko Mbak Sati.

Usage:
    python tools/render_map_audit_cimpon.py

Output:
    docs/references/toko_mbak_sati_preview/map_audit_selatan_sd_dan_toko_sati.png

Reads actual coordinates from:
  - data/map/scale_config.json
  - data/map/sdn_cimpon_denah.json
  - data/map/dusun_cimpon_expanded.json
  - src/server/MapBuilder/NeighborhoodBuilder.luau
  - src/shared/Config.luau (STUDS_PER_METER runtime check)
"""

from __future__ import annotations

import json
import re
from dataclasses import dataclass
from pathlib import Path
from typing import Iterable

import matplotlib
matplotlib.use("Agg")
import matplotlib.patches as mpatches
import matplotlib.pyplot as plt
from matplotlib.gridspec import GridSpec
from matplotlib.patches import FancyArrowPatch, FancyBboxPatch, Polygon, Rectangle

REPO_ROOT = Path(__file__).resolve().parent.parent
DATA_MAP = REPO_ROOT / "data" / "map"
LUAU_DIR = REPO_ROOT / "src" / "server" / "MapBuilder"
CONFIG_LUAU = REPO_ROOT / "src" / "shared" / "Config.luau"
OUTPUT_DIR = REPO_ROOT / "docs" / "references" / "toko_mbak_sati_preview"
OUTPUT_PNG = OUTPUT_DIR / "map_audit_selatan_sd_dan_toko_sati.png"


@dataclass
class RectItem:
    item_id: str
    label: str
    x1: float
    z1: float
    x2: float
    z2: float
    source: str
    category: str
    note: str = ""
    color: str = "#94a3b8"
    estimated: bool = False

    @property
    def cx(self) -> float:
        return (self.x1 + self.x2) / 2.0

    @property
    def cz(self) -> float:
        return (self.z1 + self.z2) / 2.0

    @property
    def width(self) -> float:
        return abs(self.x2 - self.x1)

    @property
    def depth(self) -> float:
        return abs(self.z2 - self.z1)

    def overlaps(self, other: "RectItem", min_overlap: float = 0.05) -> bool:
        ox = min(self.x2, other.x2) - max(self.x1, other.x1)
        oz = min(self.z2, other.z2) - max(self.z1, other.z1)
        return ox > min_overlap and oz > min_overlap

    def overlap_rect(self, other: "RectItem") -> tuple[float, float, float, float] | None:
        ox1 = max(self.x1, other.x1)
        oz1 = max(self.z1, other.z1)
        ox2 = min(self.x2, other.x2)
        oz2 = min(self.z2, other.z2)
        if ox2 - ox1 > 0.05 and oz2 - oz1 > 0.05:
            return (ox1, oz1, ox2, oz2)
        return None


def load_json(path: Path) -> dict:
    with path.open("r", encoding="utf-8") as fh:
        return json.load(fh)


def parse_config_studs_per_meter() -> float:
    text = CONFIG_LUAU.read_text(encoding="utf-8")
    m = re.search(r"STUDS_PER_METER\s*=\s*([0-9]+(?:\.[0-9]+)?)", text)
    if not m:
        raise ValueError("Could not find STUDS_PER_METER in Config.luau")
    return float(m.group(1))


def parse_neighborhood_luau(denah: dict) -> dict:
    """Extract actual road, alley, ditch, kebun, and house footprints from NeighborhoodBuilder.luau."""
    text = (LUAU_DIR / "NeighborhoodBuilder.luau").read_text(encoding="utf-8")
    zones = {z["id"]: z["meters"] for z in denah["zones"]}

    road_x1 = zones["jalan_depan"]["x_min"]
    road_x2 = zones["jalan_depan"]["x_max"]
    parkiran_z_max = zones["parkiran_sepeda"]["z_max"]
    lk_z1 = zones["lahan_kosong_selatan"]["z_min"]
    r1_z_min = zones["seberang_rumah_1"]["z_min"]
    sg_z_max = zones["suro_garage"]["z_max"]

    # Match computeLayoutBounds logic
    ditch_z1 = parkiran_z_max + 0.14
    ditch_z2 = ditch_z1 + 1.18
    gang_timur_z1 = max(lk_z1 + 5.2, 23.6)
    gang_timur_z2 = gang_timur_z1 + 3.0
    gang_utara_mid = (r1_z_min + sg_z_max) / 2.0
    gang_utara_z1 = gang_utara_mid - 1.1
    gang_utara_z2 = gang_utara_mid + 1.1

    m_gd = re.search(r"gangDalamX1\s*=\s*([0-9.\-]+).*?gangDalamX2\s*=\s*([0-9.\-]+)", text, re.S)
    gang_dalam_x1 = float(m_gd.group(1)) if m_gd else 32.4
    gang_dalam_x2 = float(m_gd.group(2)) if m_gd else 34.8

    m_roadz = re.search(r"local\s+roadZMin\s*=\s*([0-9.\-]+)\s*local\s+roadZMax\s*=\s*([0-9.\-]+)", text)
    road_z_min = float(m_roadz.group(1)) if m_roadz else -80.0
    road_z_max = float(m_roadz.group(2)) if m_roadz else 74.0

    m_kebun = re.search(r"local\s+kebunZ1\s*=\s*bounds\.ditchZ2\s*\+\s*([0-9.\-]+)\s*local\s+kebunZ2\s*=\s*([0-9.\-]+)", text)
    kebun_z1 = ditch_z2 + (float(m_kebun.group(1)) if m_kebun else 0.25)
    kebun_z2 = float(m_kebun.group(2)) if m_kebun else 63.0

    school_x_min = min(zones[k]["x_min"] for k in ("dapur", "kantin", "toilet_belakang")) - 0.50

    roads = [
        RectItem("nb_jalan_depan", "Jalan Depan (NeighborhoodBuilder)", road_x1, road_z_min, road_x2, road_z_max, "NeighborhoodBuilder.luau", "jalan", color="#475569"),
        RectItem("nb_gang_timur", "Gang Timur", road_x2, gang_timur_z1, 58.0, gang_timur_z2, "NeighborhoodBuilder.luau", "gang", color="#94a3b8"),
        RectItem("nb_gang_utara", "Gang Utara", road_x2, gang_utara_z1, 58.0, gang_utara_z2, "NeighborhoodBuilder.luau", "gang", color="#94a3b8"),
        RectItem("nb_gang_dalam", "Gang Dalam", gang_dalam_x1, -64.0, gang_dalam_x2, 56.0, "NeighborhoodBuilder.luau", "gang", color="#94a3b8"),
        RectItem("nb_gang_tengah", "Gang Tengah", gang_dalam_x2, -2.4, 58.0, -0.2, "NeighborhoodBuilder.luau", "gang", color="#94a3b8"),
    ]

    grounds = [
        RectItem("nb_selokan_w", "Selokan Selatan (W)", school_x_min - 1.2, ditch_z1, road_x1 - 0.04, ditch_z2, "NeighborhoodBuilder.luau", "selokan", color="#38bdf8"),
        RectItem("nb_selokan_e", "Selokan Selatan (E)", road_x2 + 0.04, ditch_z1, road_x2 + 13.5, ditch_z2, "NeighborhoodBuilder.luau", "selokan", color="#38bdf8"),
        RectItem("nb_kebun_sw", "KebunSelatanBarat (tanpa bangunan)", school_x_min - 1.5, kebun_z1, road_x1 - 0.75, kebun_z2, "NeighborhoodBuilder.luau", "kebun", color="#bbf7d0"),
    ]

    houses: list[RectItem] = []

    # 1. Direct buildKampungHouse(folder, "Name", x1, z1, x2, z2, ...)
    for m in re.finditer(
        r'buildKampungHouse\(\s*\w+,\s*"([^"]+)",\s*([\-0-9.]+),\s*([\-0-9.]+),\s*([\-0-9.]+),\s*([\-0-9.]+)',
        text,
    ):
        name, x1, z1, x2, z2 = m.group(1), float(m.group(2)), float(m.group(3)), float(m.group(4)), float(m.group(5))
        houses.append(RectItem(name, name, x1, z1, x2, z2, "NeighborhoodBuilder.luau", "rumah_nb"))

    # 2. Spec table entries { name = "...", x1 = ..., z1 = ..., x2 = ..., z2 = ... }
    for m in re.finditer(
        r'name\s*=\s*"([^"]+)",\s*x1\s*=\s*([\-0-9.]+),\s*z1\s*=\s*([\-0-9.]+),\s*x2\s*=\s*([\-0-9.]+),\s*z2\s*=\s*([\-0-9.]+)',
        text,
    ):
        name, x1, z1, x2, z2 = m.group(1), float(m.group(2)), float(m.group(3)), float(m.group(4)), float(m.group(5))
        houses.append(RectItem(name, name, x1, z1, x2, z2, "NeighborhoodBuilder.luau", "rumah_nb"))

    # 3. Bengkel LAS dan Servis Elektronik
    m_bl = re.search(
        r'buildBengkelLasElektronik\(\s*\w+,\s*([\-0-9.]+),\s*([\-0-9.]+),\s*([\-0-9.]+),\s*([\-0-9.]+)',
        text,
    )
    if m_bl:
        x1, z1, x2, z2 = (float(m_bl.group(i)) for i in range(1, 5))
        houses.append(RectItem("BengkelLas", "Bengkel LAS & Elektronik", x1, z1, x2, z2, "NeighborhoodBuilder.luau", "warung_nb"))

    return {
        "roads": roads,
        "grounds": grounds,
        "houses": houses,
        "bounds": {
            "school_x_min": school_x_min,
            "road_x1": road_x1,
            "road_x2": road_x2,
            "parkiran_z_max": parkiran_z_max,
            "ditch_z1": ditch_z1,
            "ditch_z2": ditch_z2,
            "kebun_z1": kebun_z1,
            "kebun_z2": kebun_z2,
            "gang_timur_z1": gang_timur_z1,
            "gang_timur_z2": gang_timur_z2,
            "gang_utara_z1": gang_utara_z1,
            "gang_utara_z2": gang_utara_z2,
            "gang_dalam_x1": gang_dalam_x1,
            "gang_dalam_x2": gang_dalam_x2,
        },
    }


def expansion_source_for_zone(zone: dict) -> str:
    zid = zone["id"]
    if zid in ("toko_mbak_sati", "warung_pojok_cimpon"):
        return "ExpansionShops.luau"
    if zid in ("nana_pancing", "pos_ronda_cimpon"):
        return "ExpansionLandmarks.luau"
    if zone["category"] == "rumah_warga":
        return "ExpansionVillage.luau"
    return "dusun_cimpon_expanded.json"


def draw_compass(ax, x: float, y: float, size: float) -> None:
    """Draw a clear U/S/T/B compass matching Roblox axes (-Z=U, +Z=S, +X=T, -X=B)."""
    box = FancyBboxPatch(
        (x - size * 1.38, y - size * 1.48),
        size * 2.76,
        size * 2.98,
        boxstyle="round,pad=0.3,rounding_size=1.2",
        facecolor="#ffffff",
        edgecolor="#334155",
        linewidth=1.3,
        alpha=0.95,
        zorder=30,
    )
    ax.add_patch(box)

    # Note: y-axis is inverted (top = smaller Z = North/U)
    # North arrow points UP (toward smaller Z)
    ax.annotate("", xy=(x, y - size * 0.92), xytext=(x, y + size * 0.55),
                arrowprops=dict(arrowstyle="-|>,head_width=0.35,head_length=0.55", color="#0f172a", lw=2.0), zorder=32)
    # South line
    ax.plot([x, x], [y, y + size * 0.85], color="#dc2626", lw=1.6, zorder=31)
    # East arrow (+X, right)
    ax.annotate("", xy=(x + size * 0.88, y), xytext=(x, y),
                arrowprops=dict(arrowstyle="-|>,head_width=0.25,head_length=0.4", color="#475569", lw=1.5), zorder=31)
    # West line (-X, left)
    ax.plot([x, x - size * 0.78], [y, y], color="#64748b", lw=1.3, zorder=31)

    # Center dot
    ax.scatter([x], [y], s=18, color="#0f172a", zorder=33)

    ax.text(x, y - size * 1.15, "U (-Z)", ha="center", va="center", fontsize=8.0, fontweight="bold", color="#0f172a", zorder=33)
    ax.text(x, y + size * 1.18, "S (+Z)", ha="center", va="center", fontsize=8.0, fontweight="bold", color="#dc2626", zorder=33)
    ax.text(x + size * 1.10, y, "T\n(+X)", ha="center", va="center", fontsize=6.7, fontweight="bold", color="#334155", zorder=33)
    ax.text(x - size * 1.07, y, "B\n(-X)", ha="center", va="center", fontsize=6.7, fontweight="bold", color="#64748b", zorder=33)


def draw_rect(ax, item: RectItem, **kwargs) -> Rectangle:
    r = Rectangle((item.x1, item.z1), item.width, item.depth, **kwargs)
    ax.add_patch(r)
    return r


def fmt_coords(item: RectItem, studs_per_m: float) -> str:
    return (
        f"m: ({item.cx:.1f}, {item.cz:.1f}) | "
        f"stud: ({item.cx * studs_per_m:.1f}, {item.cz * studs_per_m:.1f})"
    )


def main() -> None:
    scale_cfg = load_json(DATA_MAP / "scale_config.json")
    denah = load_json(DATA_MAP / "sdn_cimpon_denah.json")
    expanded = load_json(DATA_MAP / "dusun_cimpon_expanded.json")
    nb = parse_neighborhood_luau(denah)

    spm_config = parse_config_studs_per_meter()
    spm_scale_json = float(scale_cfg["studs_per_meter"])
    spm_expanded_json = float(expanded["scale"]["studs_per_meter"])
    studs_per_m = spm_config  # Runtime source of truth (4.25)

    south_threshold_z = nb["bounds"]["parkiran_z_max"]  # 28.57 m

    # Categorize denah zones
    school_zones: list[RectItem] = []
    denah_outside_buildings: list[RectItem] = []
    denah_grounds: list[RectItem] = []
    for z in denah["zones"]:
        m = z["meters"]
        ri = RectItem(
            z["id"],
            z["label"],
            m["x_min"],
            m["z_min"],
            m["x_max"],
            m["z_max"],
            "sdn_cimpon_denah.json",
            z["category"],
            note=z.get("note", ""),
            color=z.get("color", "#94a3b8"),
        )
        if z["id"] in ("jalan_depan", "sawah_barat", "lahan_kosong_selatan"):
            denah_grounds.append(ri)
        elif z["category"] in ("rumah_warga", "warung"):
            denah_outside_buildings.append(ri)
        else:
            school_zones.append(ri)

    # Categorize expanded zones
    exp_roads: list[RectItem] = []
    exp_sawah: list[RectItem] = []
    exp_buildings: list[RectItem] = []
    toko_sati: RectItem | None = None

    for z in expanded["zones"]:
        m = z["meters"]
        src = expansion_source_for_zone(z)
        is_est = "[ESTIMATED]" in z.get("note", "")
        ri = RectItem(
            z["id"],
            z["label"],
            m["x_min"],
            m["z_min"],
            m["x_max"],
            m["z_max"],
            src,
            z["category"],
            note=z.get("note", ""),
            color=z.get("color", "#d97706"),
            estimated=is_est,
        )
        if z["id"] == "toko_mbak_sati":
            toko_sati = ri
        if z["category"] == "jalan":
            exp_roads.append(ri)
        elif z["category"] == "sawah":
            exp_sawah.append(ri)
        else:
            exp_buildings.append(ri)

    assert toko_sati is not None, "toko_mbak_sati not found in dusun_cimpon_expanded.json"

    nb_houses: list[RectItem] = nb["houses"]

    # Identify all buildings extending south of SDN Cimpon (z_max > parkiran_z_max)
    # Include both NeighborhoodBuilder.luau and expanded JSON/Luau buildings
    south_nb = [b for b in nb_houses if b.z2 > south_threshold_z]
    south_exp = [b for b in exp_buildings if b.z2 > south_threshold_z]
    all_south_buildings = south_nb + south_exp

    # Detect overlaps between NeighborhoodBuilder and Expansion buildings (south area)
    overlap_pairs: list[tuple[RectItem, RectItem, tuple[float, float, float, float]]] = []
    for a in south_nb:
        for b in south_exp:
            ov = a.overlap_rect(b)
            if ov:
                overlap_pairs.append((a, b, ov))

    # Detect road overlaps (south houses sitting on pertigaan_cimpon_selatan)
    pertigaan = next(r for r in exp_roads if r.item_id == "pertigaan_cimpon_selatan")
    road_overlaps: list[tuple[RectItem, tuple[float, float, float, float]]] = []
    for a in south_nb:
        ov = a.overlap_rect(pertigaan)
        if ov:
            road_overlaps.append((a, ov))

    # ------------------------------------------------------------------
    # BUILD FIGURE
    # ------------------------------------------------------------------
    plt.rcParams["font.sans-serif"] = ["DejaVu Sans"]
    plt.rcParams["axes.edgecolor"] = "#475569"

    fig = plt.figure(figsize=(25, 16), facecolor="#F4F6F9", dpi=160)
    gs = GridSpec(
        2, 2,
        figure=fig,
        width_ratios=[1.16, 1.04],
        height_ratios=[1.34, 0.72],
        left=0.04,
        right=0.965,
        top=0.815,
        bottom=0.052,
        wspace=0.11,
        hspace=0.22,
    )

    ax_full = fig.add_subplot(gs[:, 0])
    ax_zoom = fig.add_subplot(gs[0, 1])
    ax_info = fig.add_subplot(gs[1, 1])

    # Title banner (3 crisp non-overlapping rows)
    fig.text(
        0.04, 0.965,
        "AUDIT POSISI MAP: TOKO MBAK SATI & BANGUNAN DI SELATAN SDN CIMPON",
        fontsize=18.0, fontweight="bold", color="#0F172A", va="center",
    )
    fig.text(
        0.04, 0.938,
        f"Sumber aktual: sdn_cimpon_denah.json + dusun_cimpon_expanded.json + NeighborhoodBuilder.luau + ExpansionShops/Landmarks/Village.luau   |   "
        f"Origin (0, 0) = Tengah Gerbang Utama   |   Skala aktif: {studs_per_m} stud/m (Config.luau & scale_config.json)",
        fontsize=9.6, color="#334155", va="center",
    )

    # Flag stale studs_per_meter warning banner on its own row
    if abs(spm_expanded_json - spm_config) > 0.01:
        warn_text = (
            f"CATATAN SKALA: dusun_cimpon_expanded.json menulis {spm_expanded_json} stud/m (header v4 lama), "
            f"namun runtime Luau memakai Config.STUDS_PER_METER = {spm_config} stud/m (scale_config.json v5)."
        )
        fig.text(
            0.04, 0.913, warn_text,
            fontsize=8.3, fontweight="bold", color="#9A3412", ha="left", va="center",
            bbox=dict(boxstyle="round,pad=0.30", facecolor="#FFEDD5", edgecolor="#EA580C", lw=1.0),
        )

    # ==================================================================
    # HELPER TO DRAW BASE MAP LAYERS
    # ==================================================================
    def render_map_layers(ax, is_zoom: bool) -> None:
        ax.set_facecolor("#F8FAFC")

        # Subtle grid
        grid_step = 10 if not is_zoom else 5
        if is_zoom:
            xlim, zlim = (-35.0, 82.0), (13.0, 84.5)
        else:
            xlim, zlim = (-46.0, 98.0), (-82.0, 96.0)

        ax.set_xlim(xlim)
        ax.set_ylim(zlim[1], zlim[0])  # INVERTED so North (-Z) is UP, South (+Z) is DOWN
        ax.set_aspect("equal", adjustable="box")

        xticks = list(range(int(xlim[0] // grid_step) * grid_step, int(xlim[1]) + grid_step, grid_step))
        zticks = list(range(int(zlim[0] // grid_step) * grid_step, int(zlim[1]) + grid_step, grid_step))
        ax.set_xticks(xticks)
        ax.set_yticks(zticks)
        ax.grid(True, linestyle=":", linewidth=0.65, color="#CBD5E1", zorder=0)

        # Secondary stud axes (top & right)
        ax_top = ax.secondary_xaxis("top", functions=(lambda m: m * studs_per_m, lambda s: s / studs_per_m))
        ax_right = ax.secondary_yaxis("right", functions=(lambda m: m * studs_per_m, lambda s: s / studs_per_m))
        stud_step = 50 if not is_zoom else 25
        ax_top.set_xticks(range(int(xlim[0] * studs_per_m // stud_step) * stud_step, int(xlim[1] * studs_per_m) + stud_step, stud_step))
        ax_right.set_yticks(range(int(zlim[0] * studs_per_m // stud_step) * stud_step, int(zlim[1] * studs_per_m) + stud_step, stud_step))
        ax_top.tick_params(labelsize=7.5, colors="#475569")
        ax_right.tick_params(labelsize=7.5, colors="#475569")
        ax_top.set_xlabel("X (stud @ 4.25 stud/m)", fontsize=8.0, color="#475569", labelpad=4)
        ax_right.set_ylabel("Z (stud @ 4.25 stud/m)", fontsize=8.0, color="#475569", labelpad=6)

        ax.set_xlabel("X (meter)  —  Barat (-X)  ←   0 = Gerbang Utama   →  Timur (+X)", fontsize=8.8, color="#1E293B", labelpad=5)
        ax.set_ylabel("Z (meter)  —  Selatan (+Z)  ←   0 = Gerbang Utama   →  Utara (-Z)", fontsize=8.8, color="#1E293B", labelpad=5)
        ax.tick_params(labelsize=8.0, colors="#334155")

        # 1. Grounds (sawah, kebun, selokan)
        for ri in denah_grounds:
            if ri.item_id == "sawah_barat":
                draw_rect(ax, ri, facecolor="#DCFCE7", edgecolor="#86EFAC", lw=0.8, zorder=1)
            elif ri.item_id == "lahan_kosong_selatan":
                draw_rect(ax, ri, facecolor="#ECFCCB", edgecolor="#84CC16", lw=0.9, ls="--", zorder=1)

        for ri in exp_sawah:
            draw_rect(ax, ri, facecolor="#D9F99D", edgecolor="#65A30D", lw=1.0, zorder=1)
            if not is_zoom:
                ax.text(ri.cx, ri.cz, "Sawah Timur\nSelatan\n(dusun_expanded)", ha="center", va="center",
                        fontsize=7.0, color="#3F6212", fontweight="bold", zorder=2)

        for ri in nb["grounds"]:
            if ri.category == "kebun":
                draw_rect(ax, ri, facecolor="#DCFCE7", edgecolor="#16A34A", lw=1.2, ls="-.", zorder=1)
                ax.text(
                    ri.cx, (44.0 if is_zoom else ri.cz),
                    "KebunSelatanBarat\n(NeighborhoodBuilder.luau)\nTIDAK ADA bangunan di barat jalan",
                    ha="center", va="center", fontsize=(7.8 if is_zoom else 6.8),
                    color="#166534", fontweight="bold",
                    bbox=dict(boxstyle="round,pad=0.28", facecolor="#F0FDF4", edgecolor="#16A34A", lw=0.8, alpha=0.9),
                    zorder=4,
                )
            elif ri.category == "selokan":
                draw_rect(ax, ri, facecolor="#38BDF8", edgecolor="#0284C7", lw=0.8, zorder=3)

        # 2. Roads & Alleys
        for ri in nb["roads"]:
            if ri.category == "jalan":
                draw_rect(ax, ri, facecolor="#475569", edgecolor="#334155", lw=0.8, zorder=2)
            else:
                draw_rect(ax, ri, facecolor="#CBD5E1", edgecolor="#64748B", lw=0.7, alpha=0.9, zorder=2)

        for ri in exp_roads:
            if ri.item_id in ("jalan_selatan_lanjutan", "pertigaan_cimpon_selatan"):
                draw_rect(ax, ri, facecolor="#334155", edgecolor="#0F172A", lw=0.9, zorder=2.2)
            else:
                draw_rect(ax, ri, facecolor="#94A3B8", edgecolor="#475569", lw=0.7, ls="--", alpha=0.65, zorder=2.1)

        # 3. School compound & interior rooms
        for ri in school_zones:
            if ri.item_id == "halaman":
                draw_rect(ax, ri, facecolor="#E2E8F0", edgecolor="#94A3B8", lw=0.7, zorder=2.5)
            elif ri.item_id == "gerbang_utama":
                draw_rect(ax, ri, facecolor="#14B8A6", edgecolor="#0F766E", lw=1.2, zorder=4.5)
            else:
                draw_rect(ax, ri, facecolor=ri.color, edgecolor="#1E293B", lw=0.85, alpha=0.88, zorder=3.5)

        # Origin crosshair (Gerbang Utama)
        ax.scatter([0], [0], s=(70 if not is_zoom else 50), color="#0F766E", edgecolor="#FFFFFF", linewidth=1.2, zorder=20)
        if not is_zoom:
            ax.annotate(
                "Origin (0, 0)\nGerbang Utama",
                xy=(0, 0), xytext=(-14, -42),
                fontsize=6.6, fontweight="bold", color="#0F766E",
                arrowprops=dict(arrowstyle="->", color="#0F766E", lw=0.8),
                bbox=dict(boxstyle="round,pad=0.2", facecolor="#CCFBF1", edgecolor="#0F766E", lw=0.6, alpha=0.92),
                zorder=21,
            )

        # 4. Horizontal reference line: South boundary of SDN Cimpon (parkiran_sepeda.z_max)
        ax.axhline(south_threshold_z, color="#DC2626", linestyle="--", linewidth=1.6, zorder=6)
        if not is_zoom:
            ax.text(
                -44.8, south_threshold_z - 1.1,
                f"BATAS SELATAN SD: z = {south_threshold_z:.2f} m ({south_threshold_z * studs_per_m:.1f} stud)",
                fontsize=7.2, fontweight="bold", color="#991B1B",
                va="bottom", ha="left",
                bbox=dict(boxstyle="round,pad=0.18", facecolor="#FEE2E2", edgecolor="#DC2626", lw=0.7, alpha=0.95),
                zorder=15,
            )
        else:
            ax.text(
                -18.8, south_threshold_z + 3.4,
                f"Batas Selatan SD\nparkiran_sepeda.z_max\n{south_threshold_z:.2f} m ({south_threshold_z * studs_per_m:.1f} st)",
                fontsize=5.8, fontweight="bold", color="#991B1B",
                va="top", ha="center",
                bbox=dict(boxstyle="round,pad=0.2", facecolor="#FEE2E2", edgecolor="#DC2626", lw=0.75, alpha=0.95),
                zorder=15,
            )

        # 5. Non-south buildings (context, muted)
        for ri in denah_outside_buildings:
            draw_rect(ax, ri, facecolor="#FDE68A", edgecolor="#B45309", lw=0.75, alpha=0.55, zorder=3.0)

        for ri in nb_houses:
            if ri.z2 <= south_threshold_z:
                draw_rect(ax, ri, facecolor="#CBD5E1", edgecolor="#475569", lw=0.8, alpha=0.62, zorder=3.2)

        for ri in exp_buildings:
            if ri.z2 <= south_threshold_z:
                draw_rect(ax, ri, facecolor="none", edgecolor="#64748B", lw=0.8, ls="--", alpha=0.7, zorder=3.3)

        # 6. SOUTH BUILDINGS (z_max > parkiran_sepeda.z_max) -> HIGHLIGHTED RED!
        for ri in south_nb:
            draw_rect(
                ax, ri,
                facecolor="#EF4444", edgecolor="#7F1D1D",
                lw=1.7, alpha=0.38, hatch="///", zorder=7.0,
            )
            # Crisp outer border without hatch tinting
            draw_rect(
                ax, ri,
                facecolor="none", edgecolor="#7F1D1D",
                lw=1.7, zorder=7.4,
            )

        for ri in south_exp:
            if ri.item_id == "toko_mbak_sati":
                continue  # Drawn specially in bright orange/gold below!
            if ri.item_id in ("nana_pancing", "warung_pojok_cimpon", "pos_ronda_cimpon"):
                draw_rect(
                    ax, ri,
                    facecolor="#DC2626", edgecolor="#991B1B",
                    lw=1.8, ls="-", alpha=0.42, zorder=7.2,
                )
            else:
                draw_rect(
                    ax, ri,
                    facecolor="#F87171", edgecolor="#B91C1C",
                    lw=1.5, ls="--", alpha=0.36, hatch="\\\\\\", zorder=6.8,
                )
                draw_rect(
                    ax, ri,
                    facecolor="none", edgecolor="#B91C1C",
                    lw=1.5, ls="--", zorder=7.3,
                )

        # 7. Overlap markers (Building-vs-Building & Building-vs-Road)
        for _a, _b, (ox1, oz1, ox2, oz2) in overlap_pairs:
            ax.add_patch(Rectangle(
                (ox1, oz1), ox2 - ox1, oz2 - oz1,
                facecolor="#581C87", edgecolor="#3B0764", lw=1.0, alpha=0.30, hatch="xxx", zorder=8.2,
            ))
        for _a, (ox1, oz1, ox2, oz2) in road_overlaps:
            ax.add_patch(Rectangle(
                (ox1, oz1), ox2 - ox1, oz2 - oz1,
                facecolor="#BE123C", edgecolor="#881337", lw=1.1, alpha=0.35, hatch="++", zorder=8.3,
            ))

        # 8. TOKO MBAK SATI -> HIGHLIGHTED BRIGHT ORANGE / YELLOW
        draw_rect(
            ax, toko_sati,
            facecolor="#FBBF24", edgecolor="#B45309",
            lw=3.0, alpha=0.82, zorder=10.0,
        )
        # Inner main wall footprint from ExpansionShops.luau (bx1=x1+0.6, bx2=x2-0.6, bz1=z1+2.2, bz2=z2-0.6)
        ax.add_patch(Rectangle(
            (toko_sati.x1 + 0.6, toko_sati.z1 + 2.2),
            toko_sati.width - 1.2,
            toko_sati.depth - 2.8,
            facecolor="#F97316", edgecolor="#7C2D12", lw=1.4, alpha=0.92, zorder=10.2,
        ))
        # Center star marker
        ax.scatter(
            [toko_sati.cx], [toko_sati.cz],
            marker="*", s=(260 if is_zoom else 190),
            color="#FEF08A", edgecolor="#7C2D12", linewidth=1.2, zorder=11.0,
        )

    # ==================================================================
    # PANEL 1: FULL OVERVIEW MAP
    # ==================================================================
    render_map_layers(ax_full, is_zoom=False)
    ax_full.set_title("A. Peta Keseluruhan SDN Cimpon & Dusun Cimpon (1:1 Koordinat Meter & Stud)", fontsize=12.0, fontweight="bold", color="#0F172A", pad=28)

    # Highlight zoom inset box on overview
    zoom_box = Rectangle((-35.0, 13.0), 117.0, 71.5, facecolor="none", edgecolor="#1D4ED8", lw=2.0, ls="--", zorder=14)
    ax_full.add_patch(zoom_box)
    ax_full.text(
        81.0, 14.8, "Area Zoom Inset (Panel B) →",
        ha="right", va="top", fontsize=7.2, fontweight="bold", color="#1D4ED8",
        bbox=dict(boxstyle="round,pad=0.22", facecolor="#EFF6FF", edgecolor="#1D4ED8", lw=0.9),
        zorder=15,
    )

    # Compass rose (upper left of full map)
    draw_compass(ax_full, -37.2, -68.0, 5.2)

    # Key labels on full map
    school_label_map = {
        "kelas_3": "K3", "kelas_4": "K4", "kelas_5": "K5",
        "selasar_tengah": "Selasar", "ruang_guru": "R.Guru",
        "kelas_6": "K6", "kelas_2": "K2", "kelas_1": "K1",
        "mushola": "Mushola", "sayap_selatan": "Perpus",
        "parkiran_sepeda": "Parkiran", "toilet_belakang": "WC",
        "kantin": "Kantin", "dapur": "Dapur", "uks": "UKS",
        "bangunan_utara": "Rmh Utara",
    }
    for ri in school_zones:
        if ri.item_id in school_label_map:
            ax_full.text(
                ri.cx, ri.cz, school_label_map[ri.item_id],
                ha="center", va="center", fontsize=(5.5 if ri.width < 7 else 6.3),
                fontweight="bold", color="#0F172A", zorder=6,
            )

    for ri in denah_outside_buildings:
        short = {
            "suro_garage": "Suro\ngarage",
            "seberang_rumah_1": "Kios\nMarun",
            "seberang_rumah_2": "Rmh\nBaluster",
            "seberang_kanopi_galvalum": "Kanopi\nGalvalum",
        }.get(ri.item_id, "")
        if short:
            ax_full.text(ri.cx, ri.cz, short, ha="center", va="center", fontsize=5.8, color="#78350F", fontweight="bold", zorder=5)

    ax_full.text(2.85, -55.0, "Jalan Depan", rotation=90, ha="center", va="center", fontsize=6.6, color="#FFFFFF", fontweight="bold", zorder=5)
    ax_full.text(2.85, 68.0, "Jalan Selatan Lanjutan", rotation=90, ha="center", va="center", fontsize=6.6, color="#FFFFFF", fontweight="bold", zorder=5)
    ax_full.text(74.0, 38.5, "Pertigaan & Jl. Dusun Cimpon Timur", ha="center", va="center", fontsize=6.4, color="#FFFFFF", fontweight="bold", zorder=5)
    ax_full.text(42.5, -47.5, "Bengkel LAS\n(NB.luau)", ha="center", va="center", fontsize=5.3, color="#334155", fontweight="bold", zorder=5)

    # Prominent arrow callout for Toko Mbak Sati on overview
    ax_full.annotate(
        f"TOKO MBAK SATI\nPOSISI SAAT INI DI MAP — SALAH / PERLU DIKOREKSI\n"
        f"({toko_sati.cx:.1f}, {toko_sati.cz:.1f}) m  |  ({toko_sati.cx * studs_per_m:.1f}, {toko_sati.cz * studs_per_m:.1f}) stud\n"
        f"Sumber: dusun_cimpon_expanded.json / ExpansionShops.luau",
        xy=(toko_sati.cx, toko_sati.cz),
        xytext=(-44.0, 74.0),
        fontsize=6.8, fontweight="bold", color="#7C2D12",
        ha="left", va="top",
        arrowprops=dict(
            arrowstyle="-|>,head_width=0.45,head_length=0.7",
            color="#EA580C", lw=2.2,
            connectionstyle="arc3,rad=0.18",
        ),
        bbox=dict(boxstyle="round,pad=0.35", facecolor="#FEF3C7", edgecolor="#EA580C", lw=1.6),
        zorder=25,
    )

    # Short labels inside non-south NB blocks so users can read them too
    for ri in south_nb:
        ax_full.text(ri.cx, ri.z1 + 1.5, ri.item_id, ha="center", va="top", fontsize=4.8, color="#7F1D1D", fontweight="bold", zorder=9)

    ax_full.text(
        -35.0, 1.0, "Sawah\nBarat", rotation=90, ha="center", va="center",
        fontsize=7.2, color="#166534", fontweight="bold", zorder=3,
    )
    ax_full.text(
        76.0, -56.0,
        "Non-Selatan (abu-abu):\n"
        "• Solid = NeighborhoodBuilder.luau\n"
        "• Putus = dusun_cimpon_expanded.json\n"
        "Banyak tumpang tindih di blok Timur!",
        ha="center", va="center", fontsize=6.6, color="#334155",
        bbox=dict(boxstyle="round,pad=0.32", facecolor="#FFFFFF", edgecolor="#94A3B8", lw=0.8, alpha=0.92),
        zorder=15,
    )

    # ==================================================================
    # PANEL 2: ZOOM INSET — SOUTH OF SDN CIMPON & TOKO MBAK SATI
    # ==================================================================
    render_map_layers(ax_zoom, is_zoom=True)
    ax_zoom.set_title("B. ZOOM INSET — Area Selatan SDN Cimpon, Toko Mbak Sati & Konflik Overlap", fontsize=12.0, fontweight="bold", color="#0F172A", pad=28)

    # Compact compass in zoom inset (upper left margin, well clear of south line)
    draw_compass(ax_zoom, -29.0, 19.6, 3.0)

    # Label school southern features visible in zoom
    for ri in school_zones:
        if ri.z2 >= 16.0:
            lbl = {"sayap_selatan": "Perpustakaan\nTunas Ilmu", "parkiran_sepeda": "Parkiran Sepeda\n(Batas Selatan)", "kelas_1": "Kelas 1", "kelas_2": "Kelas 2", "toilet_belakang": "WC"}.get(ri.item_id, "")
            if lbl:
                ax_zoom.text(ri.cx, ri.cz, lbl, ha="center", va="center", fontsize=6.0, fontweight="bold", color="#0F172A", zorder=6)

    # Selokan label
    ax_zoom.text(-14.5, nb["bounds"]["ditch_z1"] + 0.59, "Selokan Selatan (z=28.7..29.9m)", ha="center", va="center", fontsize=5.3, fontweight="bold", color="#0C4A6E", zorder=6)
    # Roads labels in zoom
    ax_zoom.text(2.85, 62.0, "Jalan Selatan Lanjutan (x=0.6..5.1m)", rotation=90, ha="center", va="center", fontsize=6.0, color="#FFFFFF", fontweight="bold", zorder=6)
    ax_zoom.text(
        33.5, 38.5, "Pertigaan & Jalan Dusun Cimpon Timur  (z = 36.0 .. 41.0 m)",
        ha="center", va="center", fontsize=6.0, color="#FFFFFF", fontweight="bold",
        bbox=dict(boxstyle="round,pad=0.18", facecolor="#334155", edgecolor="#0F172A", lw=0.5, alpha=0.92),
        zorder=14,
    )
    ax_zoom.text(12.8, 25.1, "Gang Timur\n(NB.luau)", ha="center", va="center", fontsize=5.2, color="#1E293B", fontweight="bold", zorder=5)
    ax_zoom.text(33.6, 22.0, "Gang\nDalam", ha="center", va="center", fontsize=4.9, color="#1E293B", fontweight="bold", zorder=5)
    ax_zoom.text(61.5, 64.0, "Gang\nTimur 3\n(exp)", ha="center", va="center", fontsize=5.2, color="#1E293B", fontweight="bold", zorder=5)

    # Direct clean labels for ExpansionVillage south houses (row z=55..66 and z=69..80)
    def short_exp_box(ri: RectItem, text_y_offset: float = 0.0) -> None:
        ax_zoom.text(
            ri.cx, ri.cz + text_y_offset,
            f"{ri.label.replace('Rumah Warga Timur', 'Rmh Timur')}\n"
            f"({ri.cx:.0f}, {ri.cz:.0f})m\n"
            f"({ri.cx*studs_per_m:.0f}, {ri.cz*studs_per_m:.0f})st\n"
            f"[{ri.source.replace('.luau','')}]",
            ha="center", va="center", fontsize=5.6, fontweight="bold", color="#7F1D1D",
            bbox=dict(boxstyle="round,pad=0.14", facecolor="#FEF2F2", edgecolor="#DC2626", lw=0.55, alpha=0.88),
            zorder=12,
        )

    for ri in south_exp:
        if ri.item_id == "toko_mbak_sati":
            continue
        elif ri.item_id in ("rumah_warga_timur_09",):
            # Avoid colliding with SouthEastKampung_2 which covers z=49.2..60.4
            short_exp_box(ri, text_y_offset=2.6)
        elif ri.item_id in ("rumah_warga_timur_10", "rumah_warga_timur_11", "rumah_warga_timur_12", "rumah_warga_timur_13", "rumah_warga_timur_14"):
            short_exp_box(ri, text_y_offset=0.0)
        elif ri.item_id == "rumah_warga_timur_18":
            ax_zoom.text(
                ri.cx, ri.cz,
                f"Rmh Timur 18\n(z_max=29.0m > 28.57!)\n({ri.cx:.0f}, {ri.cz:.1f})m\n({ri.cx*studs_per_m:.0f}, {ri.cz*studs_per_m:.0f})st\n[ExpansionVillage]",
                ha="center", va="center", fontsize=5.3, fontweight="bold", color="#7F1D1D",
                bbox=dict(boxstyle="round,pad=0.14", facecolor="#FEF2F2", edgecolor="#B91C1C", lw=0.55, alpha=0.9),
                zorder=12,
            )

    # Carefully placed non-overlapping callout annotations for top/contested buildings in zoom!
    callouts = [
        # (item, xytext, ha, va, text, bg, edge, txt_col, rad)
        (
            toko_sati, (-33.5, 71.0), "left", "top",
            f"TOKO MBAK SATI [ESTIMATED]\n"
            f"POSISI SAAT INI DI MAP — SALAH / PERLU DIKOREKSI!\n"
            f"Bounds: x=[8..20], z=[42..52] m  |  Center: ({toko_sati.cx:.1f}, {toko_sati.cz:.1f}) m\n"
            f"Stud (@4.25): ({toko_sati.cx*studs_per_m:.1f}, {toko_sati.cz*studs_per_m:.1f}) stud\n"
            f"Sumber: ExpansionShops.luau + dusun_cimpon_expanded.json\n"
            f"OVERLAP: SouthEastKampung_1 & SouthEastKampung_2!",
            "#FEF3C7", "#EA580C", "#7C2D12", 0.14,
        ),
        (
            next(x for x in south_nb if x.item_id == "SouthEastKampung_1"),
            (-33.5, 55.5), "left", "center",
            "SouthEastKampung_1 [NB.luau]\n"
            "x=[7.5..18.6], z=[35.6..46.6] m\n"
            "Center: (13.1, 41.1) m | (55.5, 174.7) stud\n"
            "KONFLIK: Di atas Pertigaan & Toko Mbak Sati!",
            "#FEE2E2", "#7F1D1D", "#7F1D1D", -0.10,
        ),
        (
            next(x for x in south_nb if x.item_id == "SouthEastKampung_2"),
            (-33.5, 64.0), "left", "center",
            "SouthEastKampung_2 [NB.luau]\n"
            "x=[7.6..18.8], z=[49.2..60.4] m\n"
            "Center: (13.2, 54.8) m | (56.1, 232.9) stud\n"
            "KONFLIK: Toko Mbak Sati & Rmh Timur 09!",
            "#FEE2E2", "#7F1D1D", "#7F1D1D", -0.06,
        ),
        (
            next(x for x in south_nb if x.item_id == "EastR2_S1"),
            (26.0, 14.5), "center", "top",
            "EastR2_S1 [NB.luau]\n(26.0, 33.1)m | (110.5, 140.7)st\nOverlap Pertigaan!",
            "#FEE2E2", "#7F1D1D", "#7F1D1D", 0.04,
        ),
        (
            next(x for x in south_nb if x.item_id == "EastR3_S1"),
            (44.2, 14.5), "center", "top",
            "EastR3_S1 [NB.luau]\n(42.6, 33.7)m | (181.1, 143.2)st\nOverlap Pertigaan!",
            "#FEE2E2", "#7F1D1D", "#7F1D1D", -0.04,
        ),
        (
            next(x for x in south_exp if x.item_id == "nana_pancing"),
            (55.5, 51.0), "left", "center",
            "Nana Pancing [ExpansionLandmarks]\n"
            "x=[22..34], z=[42..52] m\n"
            "(28.0, 47.0) m | (119.0, 199.8) st",
            "#FEE2E2", "#991B1B", "#7F1D1D", -0.18,
        ),
        (
            next(x for x in south_exp if x.item_id == "warung_pojok_cimpon"),
            (55.5, 42.2), "left", "center",
            "Warung Pojok [ExpansionShops]\n"
            "x=[36..46], z=[42..51] m\n"
            "(41.0, 46.5) m | (174.3, 197.6) st",
            "#FEE2E2", "#991B1B", "#7F1D1D", -0.06,
        ),
        (
            next(x for x in south_exp if x.item_id == "pos_ronda_cimpon"),
            (55.5, 33.6), "left", "center",
            "Pos Ronda [ExpansionLandmarks]\n"
            "x=[48..53], z=[42..46] m\n"
            "(50.5, 44.0) m | (214.6, 187.0) st",
            "#FEE2E2", "#991B1B", "#7F1D1D", 0.08,
        ),
    ]

    for item, (tx, ty), ha, va, text, bg, edge, col, rad in callouts:
        # Target point inside the rectangle
        px, pz = item.cx, item.cz
        if item.item_id == "nana_pancing":
            px, pz = item.x2 - 1.0, item.z2 - 1.5
        elif item.item_id == "warung_pojok_cimpon":
            px, pz = item.x2 - 1.0, item.z1 + 2.0
        elif item.item_id == "pos_ronda_cimpon":
            px, pz = item.x2 - 0.8, item.z1 + 1.5
        elif item.item_id == "SouthEastKampung_1":
            px, pz = item.x1 + 1.0, item.z1 + 3.0
        elif item.item_id == "SouthEastKampung_2":
            px, pz = item.x1 + 1.0, item.z2 - 3.0
        elif item.item_id == "toko_mbak_sati":
            px, pz = item.x1 + 2.2, item.cz

        ax_zoom.annotate(
            text,
            xy=(px, pz), xytext=(tx, ty),
            ha=ha, va=va, fontsize=5.6, fontweight="bold", color=col,
            arrowprops=dict(
                arrowstyle="-|>,head_width=0.28,head_length=0.45",
                color=edge, lw=1.25,
                connectionstyle=f"arc3,rad={rad}",
            ),
            bbox=dict(boxstyle="round,pad=0.24", facecolor=bg, edgecolor=edge, lw=1.0, alpha=0.96),
            zorder=25,
        )

    # Compact overlapping labels for EastR2_S2 and EastR3_S2 inside their own boxes
    for item_id, label_short in [("EastR2_S2", "EastR2_S2\n(NB.luau)\nOverlap Nana!"), ("EastR3_S2", "EastR3_S2\n(NB.luau)\nOverlap Wr.Pojok\n& Pos Ronda!")]:
        ri = next(x for x in south_nb if x.item_id == item_id)
        ax_zoom.text(
            ri.cx, ri.z1 + 1.6 if item_id == "EastR2_S2" else ri.z2 - 1.6,
            label_short, ha="center", va="center", fontsize=4.8, fontweight="bold", color="#FFFFFF",
            bbox=dict(boxstyle="round,pad=0.14", facecolor="#7F1D1D", edgecolor="#FFFFFF", lw=0.5, alpha=0.92),
            zorder=13,
        )

    # Inside Toko Mbak Sati label
    ax_zoom.text(
        toko_sati.cx, toko_sati.z1 + 1.2, "TOKO MBAK SATI\n(HADAP UTARA -Z)",
        ha="center", va="center", fontsize=4.9, fontweight="bold", color="#7C2D12", zorder=13,
    )

    # ==================================================================
    # PANEL 3: AUDIT LEGEND, SUMMARY & COORDINATE TABLE
    # ==================================================================
    ax_info.set_facecolor("#FFFFFF")
    ax_info.set_xlim(0, 100)
    ax_info.set_ylim(0, 100)
    ax_info.axis("off")

    # Outer border
    ax_info.add_patch(FancyBboxPatch(
        (0.3, 0.5), 99.4, 98.8,
        boxstyle="round,pad=0.4,rounding_size=1.2",
        facecolor="#FFFFFF", edgecolor="#CBD5E1", lw=1.2,
    ))

    ax_info.text(2.2, 94.0, "C. RINGKASAN AUDIT, LEGENDA & TABEL BANGUNAN SELATAN SDN CIMPON (z_max > 28.57 m)",
                 fontsize=10.2, fontweight="bold", color="#0F172A", va="center")

    # Legend strip
    legend_items = [
        ("#FBBF24", "#B45309", "-", None, "Toko Mbak Sati (SALAH/KOREKSI)"),
        ("#EF4444", "#7F1D1D", "-", "///", "Selatan — NeighborhoodBuilder.luau"),
        ("#DC2626", "#991B1B", "-", None, "Selatan — Shops / Landmarks.luau"),
        ("#F87171", "#B91C1C", "--", "\\\\\\", "Selatan — ExpansionVillage.luau"),
        ("#581C87", "#3B0764", "-", "xxx", "Area Tumpang Tindih Bangunan"),
        ("#BE123C", "#881337", "-", "++", "Bangunan di Atas Jalan Pertigaan"),
    ]
    lx = 2.2
    for idx, (fc, ec, ls, ht, lbl) in enumerate(legend_items):
        row = idx // 3
        col = idx % 3
        bx = 2.2 + col * 32.5
        by = 85.0 - row * 7.0
        ax_info.add_patch(Rectangle((bx, by - 2.0), 3.2, 4.0, facecolor=fc, edgecolor=ec, lw=1.1, ls=ls, hatch=ht, alpha=0.75))
        ax_info.text(bx + 4.0, by, lbl, fontsize=7.0, color="#1E293B", va="center", fontweight="bold")

    # Divider
    ax_info.plot([2.0, 98.0], [73.5, 73.5], color="#E2E8F0", lw=1.0)

    # Coordinate Table (compact & ultra crisp)
    headers = ["Bangunan / ID", "Center (m)", "Center (stud)", "Bounds X / Z (m)", "Sumber", "Status / Overlap"]
    col_x = [2.0, 20.8, 30.8, 42.8, 61.0, 74.0]
    hy = 70.0
    ax_info.add_patch(Rectangle((1.6, hy - 2.5), 96.8, 5.0, facecolor="#F1F5F9", edgecolor="#CBD5E1", lw=0.7))
    for cx, h in zip(col_x, headers):
        ax_info.text(cx, hy, h, fontsize=6.2, fontweight="bold", color="#0F172A", va="center")

    def short_id(s: str) -> str:
        return (
            s.replace("rumah_warga_timur_", "rmh_timur_")
            .replace("SouthEastKampung_", "SEK_")
            .replace("pertigaan_cimpon_selatan", "Pertigaan")
            .replace("warung_pojok_cimpon", "Wr.Pojok")
            .replace("pos_ronda_cimpon", "PosRonda")
            .replace("toko_mbak_sati", "TokoSati")
            .replace("nana_pancing", "NanaPancing")
        )

    # Order: Toko Mbak Sati first, then NB south houses, then remaining Expansion south
    ordered_rows: list[tuple[RectItem, str]] = [
        (toko_sati, "SALAH — ovl SEK_1 & SEK_2"),
    ]
    for ri in south_nb:
        ov_names = [short_id(b.item_id) for b in south_exp if ri.overlaps(b)]
        if ri.overlaps(pertigaan):
            ov_names.insert(0, "Pertigaan")
        status = "Ovl: " + ", ".join(ov_names) if ov_names else "Bersih"
        ordered_rows.append((ri, status))
    for ri in south_exp:
        if ri.item_id == "toko_mbak_sati":
            continue
        ov_names = [short_id(a.item_id) for a in south_nb if ri.overlaps(a)]
        status = "Ovl: " + ", ".join(ov_names) if ov_names else "Bersih (non-NB)"
        ordered_rows.append((ri, status))

    y = 64.5
    row_step = 3.45
    for idx, (ri, status) in enumerate(ordered_rows):
        if ri.item_id == "toko_mbak_sati":
            bg = "#FEF3C7"
            tc = "#7C2D12"
            fw = "bold"
        elif idx % 2 == 1:
            bg = "#F8FAFC"
            tc = "#1E293B"
            fw = "normal"
        else:
            bg = "#FFFFFF"
            tc = "#1E293B"
            fw = "normal"
        ax_info.add_patch(Rectangle((1.6, y - row_step / 2), 96.8, row_step, facecolor=bg, edgecolor="#E2E8F0", lw=0.4))

        vals = [
            ri.label if ri.item_id == "toko_mbak_sati" else ri.item_id,
            f"({ri.cx:.1f}, {ri.cz:.1f})",
            f"({ri.cx*studs_per_m:.1f}, {ri.cz*studs_per_m:.1f})",
            f"x[{ri.x1:.1f}..{ri.x2:.1f}] z[{ri.z1:.1f}..{ri.z2:.1f}]",
            ri.source.replace(".luau", "").replace("NeighborhoodBuilder", "NB.luau").replace("Expansion", "Exp"),
            status,
        ]
        for cx, v in zip(col_x, vals):
            ax_info.text(cx, y, v, fontsize=5.65, color=tc, va="center", fontweight=fw)
        y -= row_step

    # Footer note (2 crisp lines that fit comfortably inside the card)
    ax_info.text(
        2.0, 3.6,
        f"Temuan Utama: (1) Barat jalan tepat di selatan SD = KebunSelatanBarat (0 bangunan). "
        f"(2) Total {len(all_south_buildings)} entitas bangunan di z_max > {south_threshold_z:.2f} m "
        f"({len(south_nb)} NB.luau + {len(south_exp)} Expansion).\n"
        "(3) 6 pasang bangunan NB vs Expansion & 3 rumah NB vs jalan Pertigaan saling tumpang tindih! "
        "(4) Konvensi sumbu Roblox: U = -Z, S = +Z, T = +X, B = -X. (5) Skala aktif = 4.25 stud/m.",
        fontsize=5.95, color="#334155", va="center", fontweight="bold", linespacing=1.35,
    )

    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    fig.savefig(OUTPUT_PNG, dpi=160)
    plt.close(fig)

    # Print structured audit summary to stdout
    print(f"Saved: {OUTPUT_PNG}")
    print(f"Scale check: Config.luau={spm_config}, scale_config.json={spm_scale_json}, dusun_cimpon_expanded.json={spm_expanded_json}")
    print(f"South threshold (parkiran_sepeda.z_max): {south_threshold_z:.2f} m ({south_threshold_z * studs_per_m:.2f} studs)")
    print(f"Toko Mbak Sati: x=[{toko_sati.x1}, {toko_sati.x2}], z=[{toko_sati.z1}, {toko_sati.z2}] m | center=({toko_sati.cx}, {toko_sati.cz}) m = ({toko_sati.cx*studs_per_m:.2f}, {toko_sati.cz*studs_per_m:.2f}) studs")
    print(f"NeighborhoodBuilder total houses parsed: {len(nb_houses)} | south of SD: {len(south_nb)}")
    for ri in south_nb:
        print(f"  [NB]  {ri.item_id}: x=[{ri.x1}, {ri.x2}], z=[{ri.z1}, {ri.z2}] m | center=({ri.cx:.2f}, {ri.cz:.2f}) m = ({ri.cx*studs_per_m:.1f}, {ri.cz*studs_per_m:.1f}) st")
    print(f"Expansion total buildings: {len(exp_buildings)} | south of SD: {len(south_exp)}")
    for ri in south_exp:
        print(f"  [EXP] {ri.item_id} ({ri.source}): x=[{ri.x1}, {ri.x2}], z=[{ri.z1}, {ri.z2}] m | center=({ri.cx:.2f}, {ri.cz:.2f}) m = ({ri.cx*studs_per_m:.1f}, {ri.cz*studs_per_m:.1f}) st")
    print(f"Building-vs-building overlaps (south): {len(overlap_pairs)}")
    for a, b, _ in overlap_pairs:
        print(f"  OVERLAP: {a.item_id} <-> {b.item_id}")
    print(f"Road overlaps (south NB vs pertigaan_cimpon_selatan): {len(road_overlaps)}")
    for a, _ in road_overlaps:
        print(f"  ROAD OVERLAP: {a.item_id} <-> pertigaan_cimpon_selatan")


if __name__ == "__main__":
    main()
