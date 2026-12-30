"""Render Rencana Map v6 vs Satelit Diperluas & Map Roblox Saat Ini.

CLI:
    python tools/render_rencana_map_vs_satelit.py

Outputs (in docs/references/rencana_map_cimpon/):
    - rencana_map_v6_perbandingan_3panel.png
    - rencana_map_v6_tabel_koordinat.png

Read-only terhadap .luau, data/map/*.json, denah_editor.py, dan .rbxl.
"""

from __future__ import annotations

import math
import sys
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
from matplotlib.gridspec import GridSpec
from matplotlib.patches import (
    Circle,
    Ellipse,
    FancyArrowPatch,
    FancyBboxPatch,
    Polygon,
    Rectangle,
)
from PIL import Image

REPO_ROOT = Path(__file__).resolve().parent.parent
TOOLS_DIR = REPO_ROOT / "tools"
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import render_map_audit_cimpon as rma  # noqa: E402

REF_DIR = REPO_ROOT / "docs" / "references" / "rencana_map_cimpon"
REG_JSON = REF_DIR / "satelit_registration.json"
PLAN_JSON = REF_DIR / "rencana_map_v6_draft.json"
OUT_3PANEL = REF_DIR / "rencana_map_v6_perbandingan_3panel.png"
OUT_TABLE = REF_DIR / "rencana_map_v6_tabel_koordinat.png"


def get_zone_style(category: str) -> tuple[str, str, float, str | None]:
    """Return (facecolor, edgecolor, alpha, hatch)."""
    styles: dict[str, tuple[str, str, float, str | None]] = {
        "sekolah": ("#10b981", "#065f46", 0.34, None),
        "jalan": ("#334155", "#f8fafc", 0.56, None),
        "jalan_raya": ("#1e293b", "#facc15", 0.62, None),
        "gang": ("#38bdf8", "#0369a1", 0.55, None),
        "sawah": ("#22c55e", "#14532d", 0.25, "///"),
        "lahan_terbuka": ("#84cc16", "#3f6212", 0.20, None),
        "masjid": ("#14b8a6", "#115e59", 0.44, None),
        "halaman_masjid": ("#99f6e4", "#0f766e", 0.38, None),
        "pekarangan": ("#eab308", "#854d0e", 0.28, "..."),
        "toko_sati": ("#f59e0b", "#b45309", 0.44, None),
        "warung": ("#fb923c", "#9a3412", 0.42, None),
        "rumah_warga": ("#d97706", "#78350f", 0.40, None),
        "rumah_warga_eks": ("#c084fc", "#6b21a8", 0.32, None),
    }
    return styles.get(category, ("#94a3b8", "#334155", 0.32, None))


def draw_red_circle(ax, rc: dict, label: bool = False, lw: float = 2.0, ls: str = "--", color: str = "#ef4444") -> None:
    cx = (rc["x_min"] + rc["x_max"]) / 2.0
    cz = (rc["z_min"] + rc["z_max"]) / 2.0
    rx = rc["x_max"] - rc["x_min"]
    rz = rc["z_max"] - rc["z_min"]
    el = Ellipse(
        (cx, cz), width=rx, height=rz,
        fill=False, edgecolor=color, linewidth=lw, linestyle=ls, zorder=22,
    )
    ax.add_patch(el)
    if label:
        ax.text(
            cx, rc["z_min"] - 1.6,
            "Lingkaran Merah User\n(Toko Mbak Sati)",
            ha="center", va="bottom", fontsize=6.4, fontweight="bold",
            color="#fef2f2",
            bbox=dict(boxstyle="round,pad=0.2", facecolor="#b91c1c", edgecolor="#ffffff", lw=0.7, alpha=0.92),
            zorder=25,
        )


def draw_badge(ax, x: float, z: float, num: int | str, bg: str = "#0f172a", fg: str = "#ffffff", size: float = 6.2, zorder: int = 24) -> None:
    ax.text(
        x, z, str(num),
        ha="center", va="center", fontsize=size, fontweight="bold", color=fg,
        bbox=dict(boxstyle="circle,pad=0.22", facecolor=bg, edgecolor="#ffffff", lw=0.85, alpha=0.95),
        zorder=zorder,
    )


def draw_plan_zones(ax, plan: dict, sat_mode: bool = True, show_numbers: bool = True) -> None:
    """Draw all Rencana Map v6 zones accurately onto axes."""
    zones = plan["zones"]
    # Draw order: grounds/fields -> roads/alleys -> buildings -> school details -> badges
    order_priority = {
        "sawah": 1,
        "lahan_terbuka": 1.2,
        "halaman_masjid": 2.0,
        "pekarangan": 2.4,
        "jalan": 3.0,
        "jalan_raya": 3.2,
        "gang": 3.5,
        "sekolah": 4.0,
        "rumah_warga_eks": 4.2,
        "rumah_warga": 4.5,
        "warung": 4.8,
        "masjid": 5.0,
        "toko_sati": 5.2,
    }
    ordered = sorted(zones, key=lambda z: order_priority.get(z["category"], 4.0))

    for z in ordered:
        cat = z["category"]
        m = z["meters"]
        fc, ec, alpha, hatch = get_zone_style(cat)
        if not sat_mode:
            alpha = min(0.82, alpha + 0.25)
            if cat == "sawah":
                fc, alpha = "#dcfce7", 0.90
            elif cat == "lahan_terbuka":
                fc, alpha = "#ecfccb", 0.85
            elif cat == "sekolah":
                fc, alpha = "#a7f3d0", 0.85
            elif cat == "jalan":
                fc, ec, alpha = "#475569", "#1e293b", 0.95
            elif cat == "jalan_raya":
                fc, ec, alpha = "#334155", "#0f172a", 0.96
            elif cat == "gang":
                fc, ec, alpha = "#bae6fd", "#0284c7", 0.92
            elif cat == "pekarangan":
                fc, ec, alpha = "#fef08a", "#a16207", 0.85
            elif cat == "masjid":
                fc, ec, alpha = "#5eead4", "#0f766e", 0.90
            elif cat == "toko_sati":
                fc, ec, alpha = "#fbbf24", "#92400e", 0.92
            elif cat == "warung":
                fc, ec, alpha = "#fdba74", "#9a3412", 0.88
            elif cat == "rumah_warga":
                fc, ec, alpha = "#fcd34d", "#92400e", 0.82
            elif cat == "rumah_warga_eks":
                fc, ec, alpha = "#e9d5ff", "#6b21a8", 0.78

        if z["id"] == "gang_masjid" and "polygon_m" in z:
            poly = Polygon(
                z["polygon_m"], closed=True,
                facecolor=fc, edgecolor=ec, lw=1.6, alpha=alpha, zorder=6.0,
            )
            ax.add_patch(poly)
            # Center dashed path
            pts = np.array(z["polygon_m"])
            ax.plot(
                [64.25, 64.25, 63.75, 61.5, 58.0],
                [44.5, 56.5, 69.5, 76.5, 95.0],
                color="#ffffff" if sat_mode else "#0369a1", lw=1.0, ls="--", alpha=0.85, zorder=6.2,
            )
        elif z["id"] == "rumah_warga_timur_eksisting" and "footprints_m" in z:
            # Draw each real visible roof individually so it hugs the satellite image cleanly!
            for fp in z["footprints_m"]:
                r_fc = "#a855f7" if fp["status"] == "PERTAHANKAN" else ("#c084fc" if fp["status"] == "GESER" else "#9333ea")
                if not sat_mode:
                    r_fc = "#e9d5ff" if fp["status"] != "BARU" else "#d8b4fe"
                ax.add_patch(Rectangle(
                    (fp["x_min"], fp["z_min"]),
                    fp["x_max"] - fp["x_min"],
                    fp["z_max"] - fp["z_min"],
                    facecolor=r_fc, edgecolor="#581c87", lw=1.1, alpha=0.45 if sat_mode else 0.85, zorder=5.2,
                ))
        elif z["id"] == "rumah_messi_dan_sudut_barat" and "subparts_m" in z:
            for sp in z["subparts_m"]:
                ax.add_patch(Rectangle(
                    (sp["x_min"], sp["z_min"]),
                    sp["x_max"] - sp["x_min"],
                    sp["z_max"] - sp["z_min"],
                    facecolor=fc, edgecolor=ec, lw=1.3, alpha=alpha, zorder=6.0,
                ))
        else:
            ax.add_patch(Rectangle(
                (m["x_min"], m["z_min"]), m["w"], m["d"],
                facecolor=fc, edgecolor=ec, lw=(1.6 if cat in ("toko_sati", "masjid", "sekolah") else 1.15),
                alpha=alpha, hatch=hatch, zorder=4.0 + order_priority.get(cat, 1.0) * 0.5,
            ))

        # Draw crisp subparts for Toko Mbak Sati & Pekarangan
        if z["id"] == "toko_mbak_sati" and "subparts_m" in z:
            for sp in z["subparts_m"]:
                sp_fc = "#fef08a" if sp["id"] == "kios_depan" else ("#f97316" if sp["id"] == "rumah_utama" else "#fb923c")
                ax.add_patch(Rectangle(
                    (sp["x_min"], sp["z_min"]),
                    sp["x_max"] - sp["x_min"],
                    sp["z_max"] - sp["z_min"],
                    facecolor=sp_fc, edgecolor="#7c2d12", lw=1.15, alpha=(0.48 if sat_mode else 0.90), zorder=7.5,
                ))
            # South facing indicator bar (kios depan -> Jl. Samas Kretek)
            ax.plot([62.0, 75.0], [93.6, 93.6], color="#fef08a", lw=2.2, zorder=7.8)

        if z["id"] == "pekarangan_belakang_toko_sati" and "subparts_m" in z:
            for sp in z["subparts_m"]:
                sp_fc = "#fde047" if sp["id"] == "kandang_ayam" else "#bef264"
                ax.add_patch(Rectangle(
                    (sp["x_min"], sp["z_min"]),
                    sp["x_max"] - sp["x_min"],
                    sp["z_max"] - sp["z_min"],
                    facecolor=sp_fc, edgecolor="#713f12", lw=0.95, alpha=(0.62 if sat_mode else 0.92), zorder=6.8,
                ))
                if not sat_mode:
                    lbl_sp = "Kandang\nAyam" if sp["id"] == "kandang_ayam" else "Gazebo"
                    ax.text(
                        (sp["x_min"] + sp["x_max"]) / 2.0,
                        (sp["z_min"] + sp["z_max"]) / 2.0,
                        lbl_sp, ha="center", va="center", fontsize=4.8, fontweight="bold", color="#422006", zorder=8.0,
                    )

        # Dome marker for Masjid Darussalam
        if z["id"] == "masjid_darussalam" and "dome_center_m" in z:
            dx, dz = z["dome_center_m"]
            ax.add_patch(Circle((dx, dz), radius=3.0, facecolor="#ccfbf1", edgecolor="#0f766e", lw=1.4, alpha=0.88, zorder=7.6))
            ax.add_patch(Circle((dx, dz), radius=1.1, facecolor="#0f766e", edgecolor="#ffffff", lw=0.8, zorder=7.7))

        # Center dashed lane line on roads
        if z["id"] == "jalan_depan":
            ax.plot([2.86, 2.86], [m["z_min"], m["z_max"]], color="#fef08a", lw=0.95, ls=(0, (4, 3)), alpha=0.9, zorder=6.4)
        elif z["id"] == "jl_samas_kretek":
            ax.plot([m["x_min"], m["x_max"]], [98.5, 98.5], color="#facc15", lw=1.15, ls=(0, (6, 4)), alpha=0.92, zorder=6.4)

    # Numbered ID badges (hand-placed inside each zone so zero overlap!)
    if show_numbers:
        badge_pos: dict[int, tuple[float, float, str]] = {
            1: (-14.0, 2.0, "#065f46"),
            2: (2.86, 36.0, "#1e293b"),
            3: (48.0, 98.5, "#1e293b"),
            4: (-17.0, 52.5, "#15803d"),
            5: (25.5, 48.0, "#3f6212"),
            6: (19.5, 81.5, "#4d7c0f"),
            7: (55.0, 48.5, "#0f766e"),
            8: (55.5, 55.2, "#0d9488"),
            9: (63.4, 65.5, "#0369a1"),
            10: (73.0, 71.8, "#a16207"),
            11: (71.0, 84.5, "#b45309"),
            12: (44.8, 86.2, "#c2410c"),
            13: (48.8, 72.5, "#92400e"),
            14: (85.5, 88.5, "#ea580c"),
            15: (98.0, 87.5, "#c2410c"),
            16: (114.2, 88.8, "#c2410c"),
            17: (88.0, 64.8, "#166534"),
            18: (118.8, 69.0, "#166534"),
            19: (-18.2, 85.0, "#92400e"),
            20: (86.5, 11.8, "#6b21a8"),
        }
        for no, (bx, bz, bg) in badge_pos.items():
            draw_badge(ax, bx, bz, no, bg=bg, size=(5.1 if sat_mode else 6.0), zorder=26)


def setup_sat_ax(ax, ext: dict, title: str, show_ylabel: bool = True, studs_per_m: float = 4.25) -> None:
    ax.set_xlim(ext["x_min"], ext["x_max"])
    ax.set_ylim(ext["z_max"], ext["z_min"])  # North (-Z) UP, South (+Z) DOWN
    ax.set_aspect("equal", adjustable="box")
    ax.set_xticks(range(-30, 131, 20))
    ax.set_yticks(range(-20, 105, 20))
    ax.grid(True, color="#e2e8f0", lw=0.45, ls=":", alpha=0.45, zorder=2)
    ax.tick_params(labelsize=7.5, colors="#334155")
    ax.set_xlabel("X (meter, +X = Timur)", fontsize=8.4, color="#1e293b", labelpad=4)
    if show_ylabel:
        ax.set_ylabel("Z (meter, +Z = Selatan, -Z = Utara)", fontsize=8.4, color="#1e293b", labelpad=4)
    ax.set_title(title, fontsize=10.6, fontweight="bold", color="#0f172a", pad=20)

    ax_top = ax.secondary_xaxis("top", functions=(lambda m: m * studs_per_m, lambda s: s / studs_per_m))
    ax_top.set_xticks(range(-100, 560, 100))
    ax_top.tick_params(labelsize=6.6, colors="#64748b")
    ax_top.set_xlabel("X (studs @ 4.25)", fontsize=7.2, color="#64748b", labelpad=3)


def render_3panel(
    sat_img: np.ndarray,
    reg: dict,
    plan: dict,
    denah: dict,
    expanded: dict,
    nb: dict,
    studs_per_m: float,
) -> None:
    ext = reg["new_extent_meters"]
    extent_box = [ext["x_min"], ext["x_max"], ext["z_max"], ext["z_min"]]
    rc = reg["red_circle_meters"]

    fig = plt.figure(figsize=(27, 11.4), facecolor="#f1f5f9", dpi=160)
    gs = GridSpec(
        1, 3, figure=fig,
        left=0.036, right=0.985, top=0.815, bottom=0.145, wspace=0.085,
    )

    ax_a = fig.add_subplot(gs[0, 0])
    ax_b = fig.add_subplot(gs[0, 1])
    ax_c = fig.add_subplot(gs[0, 2])

    # Banner
    fig.text(
        0.036, 0.955,
        "PERBANDINGAN 3-PANEL: CITRA SATELIT ASLI vs MAP ROBLOX SAAT INI vs RENCANA MAP v6",
        fontsize=18.0, fontweight="bold", color="#0f172a", va="center",
    )
    fig.text(
        0.036, 0.916,
        f"Registrasi SIFT: {reg['inliers']}/{reg['good_matches']} inliers  •  Median error: {reg['residual_median_m']:.3f} m  •  "
        f"Rotasi: {reg['rotation_deg']:.4f}°  •  Skala Citra: {reg['new_pixels_per_meter']:.2f} px/m  •  Skala Roblox: {studs_per_m:.2f} studs/m  •  "
        f"Origin (0, 0) = Tengah Gerbang Utama SDN Cimpon",
        fontsize=9.4, color="#334155", va="center",
    )

    # --------------------------------------------------------------
    # PANEL A: SATELIT ASLI + PIN LANDMARK
    # --------------------------------------------------------------
    ax_a.imshow(sat_img, extent=extent_box, origin="upper", aspect="equal", zorder=0)
    setup_sat_ax(ax_a, ext, "A. Citra Satelit Asli Diperluas + Landmark", show_ylabel=True, studs_per_m=studs_per_m)
    draw_red_circle(ax_a, rc, label=True, lw=2.1, ls="--", color="#ef4444")

    # Landmark callouts (clean, non-overlapping)
    pins_a = [
        ("SDN Cimpon", (-14.0, 2.0), (-18.0, -21.0), "#065f46", "#d1fae5"),
        ("Jl. Depan\n(U-S lurus)", (2.86, 52.0), (14.5, 42.0), "#0f172a", "#f1f5f9"),
        ("Masjid\nDarussalam", (55.0, 44.0), (54.5, 22.0), "#0f766e", "#ccfbf1"),
        ("Gang\nMasjid", (63.5, 62.0), (41.0, 61.0), "#0369a1", "#e0f2fe"),
        ("Mie Ayam &\nBakso Merapi 2", (44.0, 86.0), (26.5, 69.0), "#9a3412", "#ffedd5"),
        ("Nana\nPancing", (98.0, 86.0), (105.0, 62.0), "#1d4ed8", "#dbeafe"),
        ("Toko Putra\nCell", (114.0, 88.0), (114.0, 43.0), "#6d28d9", "#ede9fe"),
        ("Rumah Messi", (-10.0, 85.0), (-19.0, 60.0), "#7e22ce", "#f3e8ff"),
        ("Jl. Samas Kretek (Z=95..102 m)", (48.0, 98.5), (48.0, 100.8), "#0f172a", "#fef08a"),
    ]
    for txt, (px, pz), (tx, tz), ec, fc in pins_a:
        if txt.startswith("Jl. Samas"):
            ax_a.text(
                tx, tz - 2.3, txt,
                ha="center", va="center", fontsize=6.0, fontweight="bold", color="#0f172a",
                bbox=dict(boxstyle="round,pad=0.18", facecolor=fc, edgecolor=ec, lw=0.8, alpha=0.92),
                zorder=25,
            )
            continue
        ax_a.scatter([px], [pz], s=26, color=ec, edgecolor="#ffffff", lw=0.9, zorder=23)
        ax_a.annotate(
            txt, xy=(px, pz), xytext=(tx, tz),
            ha="center", va="center", fontsize=5.8, fontweight="bold", color=ec,
            arrowprops=dict(arrowstyle="-|>,head_width=0.22,head_length=0.36", color=ec, lw=1.0),
            bbox=dict(boxstyle="round,pad=0.18", facecolor=fc, edgecolor=ec, lw=0.8, alpha=0.93),
            zorder=24,
        )

    rma.draw_compass(ax_a, 118.0, -15.5, 6.2)

    # --------------------------------------------------------------
    # PANEL B: MAP ROBLOX SAAT INI (OVERLAY + PANAH PERGESERAN)
    # --------------------------------------------------------------
    ax_b.imshow(sat_img, extent=extent_box, origin="upper", aspect="equal", alpha=0.56, zorder=0)
    setup_sat_ax(ax_b, ext, "B. Map Roblox SAAT INI (Salah Posisi & Tabrakan Masjid)", show_ylabel=False, studs_per_m=studs_per_m)

    # Real Masjid Darussalam footprint warning highlight
    masjid_z = next(z for z in plan["zones"] if z["id"] == "masjid_darussalam")["meters"]
    ax_b.add_patch(Rectangle(
        (masjid_z["x_min"], masjid_z["z_min"]), masjid_z["w"], masjid_z["d"],
        facecolor="#e11d48", edgecolor="#881337", lw=2.2, ls="-", alpha=0.28, hatch="xxx", zorder=11,
    ))
    ax_b.add_patch(Rectangle(
        (masjid_z["x_min"], masjid_z["z_min"]), masjid_z["w"], masjid_z["d"],
        facecolor="none", edgecolor="#ffe4e6", lw=1.0, ls="--", zorder=11.5,
    ))

    # Draw school zones from sdn_cimpon_denah.json
    for z in denah["zones"]:
        m = z["meters"]
        if z["id"] in ("jalan_depan", "sawah_barat", "lahan_kosong_selatan"):
            continue
        ax_b.add_patch(Rectangle(
            (m["x_min"], m["z_min"]), m["width_m"], m["depth_m"],
            facecolor=("#10b981" if z["category"] not in ("rumah_warga", "warung") else "#a855f7"),
            edgecolor="#064e3b", lw=0.75, alpha=0.45, zorder=5,
        ))

    # Draw current NeighborhoodBuilder roads & houses
    for r in nb["roads"]:
        ax_b.add_patch(Rectangle((r.x1, r.z1), r.width, r.depth, facecolor="#475569", edgecolor="#1e293b", lw=0.7, alpha=0.62, zorder=4))
    for h in nb["houses"]:
        is_south = h.z2 > 28.57
        ax_b.add_patch(Rectangle(
            (h.x1, h.z1), h.width, h.depth,
            facecolor=("#ef4444" if is_south else "#64748b"),
            edgecolor=("#7f1d1d" if is_south else "#334155"),
            lw=(1.1 if is_south else 0.7), alpha=(0.45 if is_south else 0.38),
            hatch=("///" if is_south else None), zorder=6,
        ))

    # Draw current dusun_cimpon_expanded.json zones
    for z in expanded["zones"]:
        m = z["meters"]
        zid = z["id"]
        if zid == "pertigaan_cimpon_selatan":
            ax_b.add_patch(Rectangle(
                (m["x_min"], m["z_min"]), m["width_m"], m["depth_m"],
                facecolor="#1e293b", edgecolor="#ef4444", lw=2.0, alpha=0.72, zorder=8,
            ))
        elif zid == "jalan_selatan_lanjutan":
            ax_b.add_patch(Rectangle(
                (m["x_min"], m["z_min"]), m["width_m"], m["depth_m"],
                facecolor="#334155", edgecolor="#0f172a", lw=0.9, alpha=0.72, zorder=7,
            ))
        elif zid == "toko_mbak_sati":
            ax_b.add_patch(Rectangle(
                (m["x_min"], m["z_min"]), m["width_m"], m["depth_m"],
                facecolor="#fbbf24", edgecolor="#7c2d12", lw=2.2, alpha=0.88, zorder=12,
            ))
        elif zid == "nana_pancing":
            ax_b.add_patch(Rectangle(
                (m["x_min"], m["z_min"]), m["width_m"], m["depth_m"],
                facecolor="#f97316", edgecolor="#7c2d12", lw=1.8, alpha=0.82, zorder=12,
            ))
        elif zid in ("warung_pojok_cimpon", "pos_ronda_cimpon"):
            ax_b.add_patch(Rectangle(
                (m["x_min"], m["z_min"]), m["width_m"], m["depth_m"],
                facecolor="#dc2626", edgecolor="#fef2f2", lw=1.6, alpha=0.86, zorder=12.5,
            ))
        elif z["category"] == "sawah":
            ax_b.add_patch(Rectangle(
                (m["x_min"], m["z_min"]), m["width_m"], m["depth_m"],
                facecolor="#84cc16", edgecolor="#3f6212", lw=1.0, ls="--", alpha=0.22, zorder=3,
            ))
        elif z["category"] == "jalan":
            ax_b.add_patch(Rectangle(
                (m["x_min"], m["z_min"]), m["width_m"], m["depth_m"],
                facecolor="#94a3b8", edgecolor="#475569", lw=0.6, ls="--", alpha=0.5, zorder=4.5,
            ))
        else:
            ax_b.add_patch(Rectangle(
                (m["x_min"], m["z_min"]), m["width_m"], m["depth_m"],
                facecolor="#f87171", edgecolor="#991b1b", lw=0.8, ls="--", alpha=0.28, zorder=6.5,
            ))

    # Draw red circle target for Toko Mbak Sati
    draw_red_circle(ax_b, rc, label=False, lw=2.0, ls="--", color="#ef4444")

    # 3 Bold Red Shift Arrows (old -> true satellite position)
    corrs = {c["id"]: c for c in plan["corrections"]}
    arrow_specs = [
        (corrs["toko_mbak_sati"], -0.18, "Toko Sati\nΔ 68.2 m\n(290 st)", (42.0, 72.0)),
        (corrs["nana_pancing"], -0.22, "Nana Pancing\nΔ 80.9 m\n(344 st)", (83.0, 62.5)),
        (corrs["pertigaan_jalan_raya"], 0.0, "Pertigaan\nΔ 60.0 m S\n(255 st)", (-16.0, 69.0)),
    ]
    for c, rad, lbl, (lx, lz) in arrow_specs:
        ox, oz = c["old_center_m"]
        nx, nz = c["new_center_m"]
        arr = FancyArrowPatch(
            (ox, oz), (nx, nz),
            connectionstyle=f"arc3,rad={rad}",
            arrowstyle="-|>,head_width=5.5,head_length=8.0",
            color="#dc2626", linewidth=2.6, zorder=26,
        )
        ax_b.add_patch(arr)
        ax_b.scatter([ox], [oz], s=36, color="#fef08a", edgecolor="#7f1d1d", lw=1.2, zorder=27)
        ax_b.scatter([nx], [nz], s=44, color="#22c55e", edgecolor="#052e16", lw=1.2, zorder=27)
        ax_b.text(
            lx, lz, lbl,
            ha="center", va="center", fontsize=6.0, fontweight="bold", color="#ffffff",
            bbox=dict(boxstyle="round,pad=0.22", facecolor="#b91c1c", edgecolor="#ffffff", lw=0.9, alpha=0.95),
            zorder=28,
        )

    # Collision callout on Masjid Darussalam
    ax_b.annotate(
        "TABRAKAN!\nPertigaan, Pos Ronda,\nWr. Pojok & EastR3_S2\ndi atas Masjid Darussalam",
        xy=(55.0, 41.0), xytext=(84.0, 21.5),
        ha="center", va="center", fontsize=5.8, fontweight="bold", color="#fff1f2",
        arrowprops=dict(arrowstyle="-|>,head_width=0.28,head_length=0.45", color="#be123c", lw=1.7),
        bbox=dict(boxstyle="round,pad=0.25", facecolor="#9f1239", edgecolor="#ffe4e6", lw=1.0, alpha=0.96),
        zorder=29,
    )
    ax_b.text(
        79.0, 38.5, "pertigaan_cimpon_selatan\n(SALAH di Z=36..41 m)",
        ha="center", va="center", fontsize=5.2, fontweight="bold", color="#fef2f2",
        bbox=dict(boxstyle="round,pad=0.14", facecolor="#7f1d1d", edgecolor="#fca5a5", lw=0.6, alpha=0.92),
        zorder=20,
    )

    # --------------------------------------------------------------
    # PANEL C: RENCANA DENAH MAP v6 (OVERLAY PRESISI 1:1)
    # --------------------------------------------------------------
    ax_c.imshow(sat_img, extent=extent_box, origin="upper", aspect="equal", alpha=0.72, zorder=0)
    setup_sat_ax(ax_c, ext, "C. RENCANA Denah Map v6 (Overlay Presisi 1:1 Satelit)", show_ylabel=False, studs_per_m=studs_per_m)
    draw_plan_zones(ax_c, plan, sat_mode=True, show_numbers=True)
    draw_red_circle(ax_c, rc, label=False, lw=2.0, ls="--", color="#ef4444")

    # Compact key tags on Panel C (strictly non-overlapping)
    c_tags = [
        ("SDN Cimpon", -14.0, -14.0, "#065f46", "#ecfdf5"),
        ("Masjid Darussalam", 55.0, 34.0, "#0f766e", "#f0fdfa"),
        ("Toko Mbak Sati\n(Kios→Selatan)", 71.0, 91.2, "#92400e", "#fef3c7"),
        ("Kandang & Gazebo", 73.0, 59.0, "#713f12", "#fef9c3"),
        ("Sawah Nana", 88.0, 51.5, "#14532d", "#dcfce7"),
    ]
    for txt, tx, tz, ec, fc in c_tags:
        ax_c.text(
            tx, tz, txt,
            ha="center", va="center", fontsize=(4.6 if "Kios" in txt else 5.3), fontweight="bold", color=ec,
            bbox=dict(boxstyle="round,pad=0.14", facecolor=fc, edgecolor=ec, lw=0.72, alpha=0.94),
            zorder=29,
        )

    # --------------------------------------------------------------
    # BOTTOM LEGEND STRIP (outside all 3 panels)
    # --------------------------------------------------------------
    leg_ax = fig.add_axes([0.036, 0.018, 0.949, 0.072])
    leg_ax.set_xlim(0, 100)
    leg_ax.set_ylim(0, 10)
    leg_ax.axis("off")
    leg_ax.add_patch(FancyBboxPatch(
        (0.0, 0.3), 100.0, 9.2, boxstyle="round,pad=0.18,rounding_size=0.5",
        facecolor="#ffffff", edgecolor="#cbd5e1", lw=1.0,
    ))
    leg_items = [
        ("#10b981", "#065f46", None, "1 SDN Cimpon"),
        ("#334155", "#facc15", None, "2–3 Jl. Depan & Jl. Samas"),
        ("#38bdf8", "#0369a1", None, "9 Gang Masjid (serong)"),
        ("#22c55e", "#14532d", "///", "4,17–18 Sawah/Ladang"),
        ("#84cc16", "#3f6212", None, "5–6 Lahan & Pohon"),
        ("#14b8a6", "#115e59", None, "7–8 Masjid & Serambi"),
        ("#eab308", "#854d0e", "...", "10 Pekarangan (Kandang/Gazebo)"),
        ("#f59e0b", "#b45309", None, "11 Toko Mbak Sati (v6)"),
        ("#fb923c", "#9a3412", None, "12,14–16 Warung/Toko"),
        ("#d97706", "#78350f", None, "13,19 Rumah Warga Baru"),
        ("#c084fc", "#6b21a8", None, "20 Rumah Timur Eksisting"),
        ("#dc2626", "#7f1d1d", "xxx", "Tabrakan / Hapus (Panel B)"),
    ]
    for i, (fc, ec, ht, lbl) in enumerate(leg_items):
        row = i // 6
        col = i % 6
        bx = 1.2 + col * 16.4
        by = 6.7 if row == 0 else 2.8
        leg_ax.add_patch(Rectangle((bx, by - 1.1), 2.1, 2.2, facecolor=fc, edgecolor=ec, lw=0.9, hatch=ht, alpha=0.82))
        leg_ax.text(bx + 2.6, by, lbl, fontsize=7.5, fontweight="bold", color="#1e293b", va="center")

    fig.savefig(OUT_3PANEL, dpi=160)
    plt.close(fig)


def render_table_png(reg: dict, plan: dict, studs_per_m: float) -> None:
    ext = reg["new_extent_meters"]
    rc = reg["red_circle_meters"]

    fig = plt.figure(figsize=(26.5, 15.2), facecolor="#f4f6f9", dpi=160)
    gs = GridSpec(
        1, 2, figure=fig,
        width_ratios=[1.12, 1.00],
        left=0.036, right=0.978, top=0.865, bottom=0.055, wspace=0.085,
    )

    ax_map = fig.add_subplot(gs[0, 0])
    ax_tbl = fig.add_subplot(gs[0, 1])

    # Title banner
    fig.text(
        0.036, 0.960,
        "DENAH VEKTOR RENCANA MAP v6 & TABEL KOORDINAT LENGKAP (METER + STUDS @ 4.25)",
        fontsize=18.2, fontweight="bold", color="#0f172a", va="center",
    )
    fig.text(
        0.036, 0.927,
        f"Acuan: Registrasi SIFT Citra Satelit Diperluas ({reg['inliers']}/{reg['good_matches']} inliers, median error {reg['residual_median_m']:.3f} m, "
        f"rotasi {reg['rotation_deg']:.4f}°)  •  Origin (0, 0) = Tengah Gerbang Utama SDN Cimpon  •  U = -Z, S = +Z, T = +X, B = -X",
        fontsize=9.5, color="#334155", va="center",
    )

    # --------------------------------------------------------------
    # LEFT: CLEAN VECTOR FLOORPLAN v6
    # --------------------------------------------------------------
    ax_map.set_facecolor("#ffffff")
    pad_l, pad_r, pad_t, pad_b = 4.0, 4.0, 20.0, 5.0
    xlim = (ext["x_min"] - pad_l, ext["x_max"] + pad_r)
    zlim = (ext["z_min"] - pad_t, ext["z_max"] + pad_b)
    ax_map.set_xlim(xlim)
    ax_map.set_ylim(zlim[1], zlim[0])  # North (-Z) UP
    ax_map.set_aspect("equal", adjustable="box")

    ax_map.set_xticks(range(-30, 131, 10))
    ax_map.set_yticks(range(-40, 111, 10))
    ax_map.set_xticks(range(-35, 135, 5), minor=True)
    ax_map.set_yticks(range(-45, 110, 5), minor=True)
    ax_map.grid(which="major", color="#cbd5e1", lw=0.75, linestyle="-", zorder=0)
    ax_map.grid(which="minor", color="#e2e8f0", lw=0.45, linestyle=":", zorder=0)
    ax_map.tick_params(labelsize=8.0, colors="#334155")

    ax_top = ax_map.secondary_xaxis("top", functions=(lambda m: m * studs_per_m, lambda s: s / studs_per_m))
    ax_right = ax_map.secondary_yaxis("right", functions=(lambda m: m * studs_per_m, lambda s: s / studs_per_m))
    ax_top.set_xticks(range(-150, 600, 50))
    ax_right.set_yticks(range(-200, 500, 50))
    ax_top.tick_params(labelsize=7.4, colors="#475569")
    ax_right.tick_params(labelsize=7.4, colors="#475569")
    ax_top.set_xlabel("X (studs @ 4.25 stud/m)", fontsize=8.4, color="#475569", labelpad=5)
    ax_right.set_ylabel("Z (studs @ 4.25 stud/m)", fontsize=8.4, color="#475569", labelpad=6)

    ax_map.set_xlabel("X (meter)  —  Barat (-X)   ←   0 = Gerbang Utama   →   Timur (+X)", fontsize=9.0, color="#0f172a", labelpad=6)
    ax_map.set_ylabel("Z (meter)  —  Selatan (+Z)   ←   0 = Gerbang Utama   →   Utara (-Z)", fontsize=9.0, color="#0f172a", labelpad=6)
    ax_map.set_title("Denah Vektor Rencana Map v6 (Grid 10 m / Minor 5 m + Skala Studs)", fontsize=11.6, fontweight="bold", color="#0f172a", pad=22)

    # Draw v6 plan
    draw_plan_zones(ax_map, plan, sat_mode=False, show_numbers=True)
    draw_red_circle(ax_map, rc, label=False, lw=2.0, ls="--", color="#dc2626")
    ax_map.annotate(
        "Lingkaran Merah User\n(Toko Mbak Sati)",
        xy=(72.0, rc["z_min"] + 0.5), xytext=(78.5, 51.5),
        ha="center", va="center", fontsize=5.8, fontweight="bold", color="#fef2f2",
        arrowprops=dict(arrowstyle="-|>,head_width=0.25,head_length=0.4", color="#b91c1c", lw=1.25),
        bbox=dict(boxstyle="round,pad=0.2", facecolor="#b91c1c", edgecolor="#ffffff", lw=0.8, alpha=0.95),
        zorder=29,
    )

    # Ghosted OLD positions (Toko Sati, Nana Pancing, Pertigaan) + shift arrows
    for c in plan["corrections"]:
        ob = c["old_bounds_m"]
        ax_map.add_patch(Rectangle(
            (ob["x_min"], ob["z_min"]),
            ob["x_max"] - ob["x_min"], ob["z_max"] - ob["z_min"],
            facecolor="none", edgecolor="#64748b", lw=1.4, ls="--", alpha=0.85, zorder=15,
        ))
        ox, oz = c["old_center_m"]
        nx, nz = c["new_center_m"]
        rad = -0.14 if c["id"] != "pertigaan_jalan_raya" else 0.0
        ax_map.add_patch(FancyArrowPatch(
            (ox, oz), (nx, nz),
            connectionstyle=f"arc3,rad={rad}",
            arrowstyle="-|>,head_width=4.0,head_length=6.0",
            color="#94a3b8", lw=1.5, ls="--", alpha=0.85, zorder=16,
        ))

    ax_map.text(14.0, 40.3, "LAMA: Toko Sati\n(HAPUS/GESER)", ha="center", va="bottom", fontsize=5.2, color="#475569", fontweight="bold", zorder=17)
    ax_map.text(28.0, 40.3, "LAMA: Nana\n(HAPUS/GESER)", ha="center", va="bottom", fontsize=5.2, color="#475569", fontweight="bold", zorder=17)

    # Origin crosshair
    ax_map.scatter([0], [0], s=58, color="#0f766e", edgecolor="#ffffff", lw=1.2, zorder=28)
    ax_map.annotate(
        "Origin (0, 0)\nGerbang Utama",
        xy=(0, 0), xytext=(-16.5, -39.0),
        ha="center", va="center", fontsize=6.4, fontweight="bold", color="#0f766e",
        arrowprops=dict(arrowstyle="-|>,head_width=0.25,head_length=0.4", color="#0f766e", lw=1.1),
        bbox=dict(boxstyle="round,pad=0.2", facecolor="#ccfbf1", edgecolor="#0f766e", lw=0.8),
        zorder=29,
    )

    # Clean labels on vector map
    vec_labels = [
        ("SDN CIMPON\n(Eksisting)", -14.0, -10.5, "#064e3b", 6.5, None, 0),
        ("Jalan Depan (X=0.57..5.14)", 2.86, 12.0, "#ffffff", 4.7, None, 90),
        ("Jl. Samas Kretek (Z=95..102 m)", 30.0, 98.5, "#fef08a", 6.0, "#334155", 0),
        ("Sawah Selatan SD\n(0 bangunan)", -17.0, 61.5, "#166534", 5.8, "#f0fdf4", 0),
        ("Lahan Kosong & Pohon\nTimur Jalan", 25.5, 57.5, "#365314", 5.7, None, 0),
        ("Kebun Pohon\nSudut Pertigaan", 19.5, 75.0, "#3f6212", 5.4, None, 0),
        ("Masjid Darussalam", 55.0, 35.0, "#134e4a", 5.8, "#f0fdfa", 0),
        ("Gang Masjid", 64.25, 50.5, "#0c4a6e", 4.6, None, 90),
        ("TOKO MBAK SATI\n(Hadap Selatan)", 71.0, 90.8, "#78350f", 5.3, None, 0),
        ("Mie Ayam &\nBakso Merapi 2", 44.8, 81.5, "#7c2d12", 5.4, None, 0),
        ("Nana Pancing", 98.0, 82.8, "#7c2d12", 5.3, None, 0),
        ("Toko Putra Cell", 114.2, 85.0, "#7c2d12", 5.1, None, 0),
        ("Sawah Nana", 88.0, 58.8, "#14532d", 5.1, "#f0fdf4", 0),
        ("Sawah Timur", 118.8, 61.8, "#14532d", 5.1, "#f0fdf4", 0),
        ("Rumah Messi &\nSudut Barat", -18.0, 79.8, "#78350f", 5.2, None, 0),
        ("Rumah Warga Timur\n(Eksisting)", 95.0, -3.5, "#581c87", 5.8, None, 0),
    ]
    for txt, x, z, col, fs, pill_bg, rot in vec_labels:
        kw = dict(ha="center", va="center", fontsize=fs, fontweight="bold", color=col, rotation=rot, zorder=23)
        if pill_bg is not None:
            kw["bbox"] = dict(boxstyle="round,pad=0.16", facecolor=pill_bg, edgecolor=col, lw=0.5, alpha=0.90)
        ax_map.text(x, z, txt, **kw)

    # Compass in upper right clear space
    rma.draw_compass(ax_map, 118.0, -37.5, 6.2)

    # --------------------------------------------------------------
    # RIGHT: KPI SUMMARY CARDS + FULL COORDINATE TABLE + REMOVED LIST
    # --------------------------------------------------------------
    ax_tbl.set_facecolor("#f4f6f9")
    ax_tbl.set_xlim(0, 100)
    ax_tbl.set_ylim(0, 100)
    ax_tbl.axis("off")

    # Outer card
    ax_tbl.add_patch(FancyBboxPatch(
        (0.2, 0.2), 99.6, 99.5, boxstyle="round,pad=0.2,rounding_size=0.9",
        facecolor="#ffffff", edgecolor="#cbd5e1", lw=1.2,
    ))

    ax_tbl.text(2.0, 96.4, "RINGKASAN JARAK KOREKSI UTAMA (POSISI LAMA -> SATELIT v6)", fontsize=10.2, fontweight="bold", color="#0f172a", va="center")

    corrs = {c["id"]: c for c in plan["corrections"]}
    kpi_cards = [
        ("Toko Mbak Sati", corrs["toko_mbak_sati"], "#fef3c7", "#d97706", "#78350f"),
        ("Nana Pancing", corrs["nana_pancing"], "#ffedd5", "#ea580c", "#7c2d12"),
        ("Pertigaan Jalan Raya", corrs["pertigaan_jalan_raya"], "#fee2e2", "#dc2626", "#7f1d1d"),
    ]
    for idx, (title_k, c, bg, ec, tc) in enumerate(kpi_cards):
        cx0 = 2.0 + idx * 32.4
        ax_tbl.add_patch(FancyBboxPatch(
            (cx0, 84.5), 31.2, 9.6, boxstyle="round,pad=0.25,rounding_size=0.6",
            facecolor=bg, edgecolor=ec, lw=1.2,
        ))
        ax_tbl.text(cx0 + 1.2, 91.6, title_k, fontsize=8.0, fontweight="bold", color=tc, va="center")
        ax_tbl.text(cx0 + 1.2, 88.8, f"Δ {c['distance_m']:.2f} m  ({c['distance_studs']:.1f} studs)", fontsize=9.8, fontweight="bold", color="#0f172a", va="center")
        ox, oz = c["old_center_m"]
        nx, nz = c["new_center_m"]
        ax_tbl.text(cx0 + 1.2, 86.2, f"({ox:.1f},{oz:.1f}) -> ({nx:.1f},{nz:.1f}) m", fontsize=6.4, color=tc, va="center")

    # Main Table Header
    ax_tbl.text(2.0, 81.6, "TABEL KOORDINAT RENCANA MAP v6 (20 ZONA • 1 m = 4.25 studs)", fontsize=9.6, fontweight="bold", color="#0f172a", va="center")

    col_x = [2.0, 5.2, 23.2, 43.2, 54.4, 65.2, 74.8, 86.0]
    headers = ["#", "ID Zona", "Label", "X1..X2 (m)", "Z1..Z2 (m)", "W×D (m)", "W×D (st)", "Status"]
    hy = 78.2
    ax_tbl.add_patch(Rectangle((1.4, hy - 1.5), 97.2, 3.0, facecolor="#1e293b", edgecolor="#0f172a", lw=0.6))
    for x, h in zip(col_x, headers):
        ax_tbl.text(x, hy, h, fontsize=6.45, fontweight="bold", color="#ffffff", va="center")

    status_colors = {
        "PERTAHANKAN": ("#dcfce7", "#166534"),
        "GESER": ("#fef3c7", "#92400e"),
        "BARU": ("#dbeafe", "#1e40af"),
        "HAPUS": ("#fee2e2", "#991b1b"),
    }

    y = 75.3
    row_h = 2.52
    for idx, z in enumerate(plan["zones"]):
        m = z["meters"]
        s = z["studs"]
        is_sati = z["id"] == "toko_mbak_sati"
        row_bg = "#fef9c3" if is_sati else ("#f8fafc" if idx % 2 == 1 else "#ffffff")
        ax_tbl.add_patch(Rectangle((1.4, y - row_h / 2.0), 97.2, row_h, facecolor=row_bg, edgecolor="#e2e8f0", lw=0.45))

        id_short = z["id"]
        if len(id_short) > 25:
            id_short = id_short[:24] + "…"
        lbl_short = z["label"]
        if len(lbl_short) > 29:
            lbl_short = lbl_short[:28] + "…"

        fw = "bold" if is_sati or z["id"] in ("masjid_darussalam", "jl_samas_kretek", "gang_masjid") else "normal"
        vals = [
            str(z["no"]),
            id_short,
            lbl_short,
            f"[{m['x_min']:.1f}..{m['x_max']:.1f}]",
            f"[{m['z_min']:.1f}..{m['z_max']:.1f}]",
            f"{m['w']:.1f}×{m['d']:.1f}",
            f"{s['w']:.0f}×{s['d']:.0f}",
        ]
        for x, v in zip(col_x[:7], vals):
            ax_tbl.text(x, y, v, fontsize=5.85, color="#0f172a", va="center", fontweight=fw)

        st = z["status"]
        sbg, sfg = status_colors.get(st, ("#f1f5f9", "#334155"))
        ax_tbl.add_patch(FancyBboxPatch(
            (col_x[7] - 0.3, y - 0.92), 11.4, 1.84,
            boxstyle="round,pad=0.05,rounding_size=0.35",
            facecolor=sbg, edgecolor=sfg, lw=0.6,
        ))
        ax_tbl.text(col_x[7] + 5.4, y, st, fontsize=5.4, fontweight="bold", color=sfg, va="center", ha="center")
        y -= row_h

    # Removed old zones mini-table
    rem_y = y - 1.8
    ax_tbl.text(2.0, rem_y, "DAFTAR ZONA LAMA YANG WAJIB DIHAPUS / DIGANTI (STATUS: HAPUS)", fontsize=8.4, fontweight="bold", color="#991b1b", va="center")
    rem_y -= 2.3
    ax_tbl.add_patch(Rectangle((1.4, rem_y - 1.10), 97.2, 2.2, facecolor="#991b1b", edgecolor="#7f1d1d", lw=0.5))
    ax_tbl.text(2.0, rem_y, "ID Lama", fontsize=5.9, fontweight="bold", color="#ffffff", va="center")
    ax_tbl.text(29.0, rem_y, "Sumber", fontsize=5.9, fontweight="bold", color="#ffffff", va="center")
    ax_tbl.text(47.5, rem_y, "Koordinat Lama (m)", fontsize=5.9, fontweight="bold", color="#ffffff", va="center")
    ax_tbl.text(68.0, rem_y, "Alasan Penghapusan", fontsize=5.9, fontweight="bold", color="#ffffff", va="center")
    rem_y -= 2.02

    rstep = 1.90
    for idx, rz in enumerate(plan["removed_old_zones"]):
        bg = "#fef2f2" if idx % 2 == 0 else "#ffffff"
        ax_tbl.add_patch(Rectangle((1.4, rem_y - rstep / 2.0), 97.2, rstep, facecolor=bg, edgecolor="#fecaca", lw=0.35))
        ax_tbl.text(2.0, rem_y, rz["id"], fontsize=5.35, fontweight="bold", color="#7f1d1d", va="center")
        ax_tbl.text(29.0, rem_y, rz["source"], fontsize=5.2, color="#334155", va="center")
        ax_tbl.text(47.5, rem_y, rz["old_m"], fontsize=5.15, color="#334155", va="center")
        ax_tbl.text(68.0, rem_y, rz["reason"], fontsize=5.05, color="#7f1d1d", va="center")
        rem_y -= rstep

    # Footer note
    ax_tbl.text(
        2.0, 1.55,
        "Catatan: Status BARU = landmark nyata di satelit baru yang belum ada di map Roblox. "
        "Draft ini BELUM mengubah file .luau, data/map/*.json, denah_editor.py, atau .rbxl.",
        fontsize=5.55, color="#475569", fontweight="bold", va="center",
    )

    fig.savefig(OUT_TABLE, dpi=160)
    plt.close(fig)


def main() -> None:
    reg = rma.load_json(REG_JSON)
    plan = rma.load_json(PLAN_JSON)
    scale_cfg = rma.load_json(rma.DATA_MAP / "scale_config.json")
    denah = rma.load_json(rma.DATA_MAP / "sdn_cimpon_denah.json")
    expanded = rma.load_json(rma.DATA_MAP / "dusun_cimpon_expanded.json")
    nb = rma.parse_neighborhood_luau(denah)

    studs_per_m = float(scale_cfg["studs_per_meter"])
    sat_img = np.array(Image.open(reg["new_image"]))

    # Sanity-check Euclidean correction distances
    for c in plan["corrections"]:
        ox, oz = c["old_center_m"]
        nx, nz = c["new_center_m"]
        dist_m = math.hypot(nx - ox, nz - oz)
        dist_st = dist_m * studs_per_m
        assert abs(dist_m - c["distance_m"]) < 0.05, f"Mismatch distance_m for {c['id']}: {dist_m:.2f} vs {c['distance_m']}"
        print(
            f"[KOREKSI] {c['label']}: lama ({ox:.2f}, {oz:.2f}) m -> v6 ({nx:.2f}, {nz:.2f}) m | "
            f"Δ=({nx-ox:+.2f}, {nz-oz:+.2f}) m | jarak = {dist_m:.2f} m ({dist_st:.2f} studs)"
        )

    REF_DIR.mkdir(parents=True, exist_ok=True)
    render_3panel(sat_img, reg, plan, denah, expanded, nb, studs_per_m)
    render_table_png(reg, plan, studs_per_m)

    print(f"Saved: {OUT_3PANEL}")
    print(f"Saved: {OUT_TABLE}")
    print(f"JSON:  {PLAN_JSON}")


if __name__ == "__main__":
    main()
