#!/usr/bin/env python3
"""Interactive room-level floorplan editor for **Toko Mbak Sati's house, 6 kiosks,
and backyard** directly overlaid on the **zoomed Google Maps satellite photo**.

Unlike the full-map/outer-block editor (`tools/toko_mbak_sati_editor.py`), this
separate editor focuses tightly on the house footprint (`X=58..86 m, Z=63.5..99.5 m`)
and splits R1 & R2 into individual draggable/resizable rooms with true RGBA
transparency over the real roof imagery.

Does NOT modify any Roblox `.luau`, `data/map/*.json`, or `.rbxl` files.

Usage:
    python tools/rumah_toko_sati_editor.py                # launch interactive GUI
    python tools/rumah_toko_sati_editor.py --init-draft   # write starter JSON
    python tools/rumah_toko_sati_editor.py --export-png   # export satellite PNG
"""

from __future__ import annotations

import argparse
import copy
import json
import tkinter as tk
from pathlib import Path
from tkinter import colorchooser, filedialog, messagebox, ttk
from typing import Any

from PIL import Image, ImageDraw, ImageFont, ImageTk

ROOT = Path(__file__).resolve().parent.parent
SAT_REG_PATH = ROOT / "docs" / "references" / "rencana_map_cimpon" / "satelit_toko_sati_hq_reg.json"
SCALE_CFG_PATH = ROOT / "data" / "map" / "scale_config.json"
DEFAULT_JSON = ROOT / "docs" / "references" / "rencana_map_cimpon" / "rumah_toko_sati_editable.json"
DEFAULT_EXPORT = ROOT / "docs" / "references" / "rencana_map_cimpon" / "rumah_toko_sati_custom_denah.png"

# Use the full crisp HQ satellite photo (X=54.28..89.17 m, Z=67.34..98.50 m, 17.49 px/m)
CROP_M = (54.28, 67.34, 89.17, 98.50)

# Category -> (hex color, default height m, default elevation m)
CATEGORIES: dict[str, tuple[str, float, float]] = {
    "r_keluarga": ("#fef08a", 3.6, 0.55),
    "kamar_tidur": ("#fbbf24", 3.6, 0.55),
    "r_makan": ("#fdba74", 3.6, 0.55),
    "dapur": ("#fb923c", 3.1, 0.55),
    "km_wc": ("#38bdf8", 3.0, 0.50),
    "gudang_rumah": ("#cbd5e1", 3.1, 0.55),
    "kios_sati": ("#ffffff", 3.6, 0.55),
    "kios_gudang": ("#ea580c", 3.6, 0.55),
    "kios_laundry": ("#facc15", 3.6, 0.55),
    "kios_kosong": ("#be123c", 3.6, 0.55),
    "teras": ("#94a3b8", 2.8, 0.48),
    "booth_ti": ("#16a34a", 2.35, 0.42),
    "latar": ("#65a30d", 0.0, 0.0),
    "gazebo": ("#d97706", 4.1, 0.50),
    "kandang_ayam": ("#a16207", 2.65, 0.65),
    "umbaran": ("#78350f", 0.0, 0.0),
    "sumur": ("#0ea5e9", 0.9, 0.0),
    "jemuran": ("#e2e8f0", 1.5, 0.0),
    "pohon": ("#15803d", 4.5, 0.0),
    "pintu": ("#06b6d4", 2.1, 0.55),
    "bukaan": ("#f97316", 2.4, 0.55),
    "jalan_ref": ("#334155", 0.0, 0.40),
    "selokan": ("#0284c7", 0.0, -0.30),
    "lainnya": ("#e11d48", 3.0, 0.55),
}

GROUPS = ["rumah", "kios", "latar", "pintu", "jalan"]
FACINGS = ["S", "N", "E", "W", "H", "V"]


def load_meta() -> dict[str, Any]:
    reg = json.loads(SAT_REG_PATH.read_text(encoding="utf-8"))
    cfg = json.loads(SCALE_CFG_PATH.read_text(encoding="utf-8"))
    ext = reg["extent_m"]
    w_px, h_px = reg["size_px"]
    img_path = ROOT / reg["image_path"]
    return {
        "image_path": str(img_path),
        "size_px": [w_px, h_px],
        "extent_m": ext,
        "ppm_x": float(reg["ppm_x"]),
        "ppm_z": float(reg["ppm_z"]),
        "studs_per_meter": float(cfg.get("studs_per_meter", 4.25)),
        "red_circle_m": None,
    }


def make_crop_image(meta: dict[str, Any], upscale: int = 2) -> tuple[Image.Image, dict[str, float]]:
    """Load the sharp HQ satellite image directly (4x sharper than extended crop)."""
    full = Image.open(meta["image_path"]).convert("RGBA")
    resized = full.resize((full.width * upscale, full.height * upscale), Image.Resampling.BICUBIC)
    return resized, dict(meta["extent_m"])


def make_item(
    iid: str,
    label: str,
    cat: str,
    group: str,
    x1: float,
    z1: float,
    x2: float,
    z2: float,
    *,
    height_m: float | None = None,
    elev_m: float | None = None,
    facing: str = "S",
    color: str | None = None,
    note: str = "",
) -> dict[str, Any]:
    dc, dh, de = CATEGORIES.get(cat, CATEGORIES["lainnya"])
    lx1, lx2 = sorted((round(x1, 2), round(x2, 2)))
    lz1, lz2 = sorted((round(z1, 2), round(z2, 2)))
    return {
        "id": iid,
        "label": label,
        "category": cat,
        "group": group,
        "color": color or dc,
        "rect_m": [lx1, lz1, lx2, lz2],
        "height_m": round(dh if height_m is None else height_m, 2),
        "floor_elevation_m": round(de if elev_m is None else elev_m, 2),
        "facing": facing,
        "note": note,
    }


def make_starter_items() -> list[dict[str, Any]]:
    """Starter rooms aligned directly to satellite world meters (X, Z)."""
    return [
        # ---- REFERENSI JALAN & DRAINASE ----
        make_item("gang_masjid", "Gang Masjid", "jalan_ref", "jalan", 60.5, 67.4, 63.4, 95.5, height_m=0.0, facing="N", color="#94a3b8", note="Cor beton sisi barat menuju Masjid Darussalam."),
        make_item("selokan_barat", "SL1 Selokan", "selokan", "jalan", 63.4, 71.8, 64.0, 95.5, height_m=0.0, facing="N", note="Selokan beton kecil tepi barat rumah."),
        make_item("jl_samas", "Jl. Samas Kretek", "jalan_ref", "jalan", 54.5, 95.5, 89.0, 98.4, height_m=0.0, facing="E", color="#334155", note="Jalan raya timur-barat di selatan kios."),

        # ---- LATAR BELAKANG (UTARA: Z = 67.4..75.8 m) ----
        make_item("latar_l1", "L1 Latar Belakang", "latar", "latar", 64.4, 67.4, 82.0, 75.8, height_m=0.0, facing="N", note="Pekarangan belakang rumah (arah Masjid Darussalam)."),
        make_item("gazebo_g1", "G1 Gazebo", "gazebo", "latar", 67.2, 68.8, 70.8, 72.4, facing="N", note="Gazebo 4 tiang, lantai panggung, atap limas."),
        make_item("kandang_ka1", "KA1 Kandang Ayam", "kandang_ayam", "latar", 74.8, 68.0, 79.8, 71.0, facing="S", note="Kandang panggung kawat ram + atap asbes miring."),
        make_item("umbaran_ka1", "KA1-UM Umbaran", "umbaran", "latar", 74.4, 71.0, 80.0, 72.7, height_m=0.0, facing="S", note="Tanah/sekam berpagar bambu."),
        make_item("jemuran_jm1", "JM1 Jemuran", "jemuran", "latar", 71.3, 72.8, 73.5, 73.7, facing="N"),
        make_item("sumur_s1", "S1 Sumur", "sumur", "latar", 77.2, 73.1, 79.2, 74.9, facing="W"),
        make_item("teras_belakang", "TB1 Teras Blkg", "teras", "latar", 69.2, 74.0, 74.6, 75.8, height_m=2.5, elev_m=0.42, facing="N"),
        make_item("pohon_pisang", "PH1 Pisang", "pohon", "latar", 65.2, 67.7, 67.0, 69.5, height_m=3.5),
        make_item("pohon_mangga", "PH2 Mangga", "pohon", "latar", 71.2, 67.7, 74.0, 70.5, height_m=5.2),
        make_item("pohon_kelapa", "PH3 Kelapa", "pohon", "latar", 79.4, 73.4, 81.8, 75.8, height_m=7.8),

        # ---- RUMAH UTAMA R1 (ATAP GENTENG COKELAT: X = 64.4..73.6, Z = 75.8..87.8) ----
        make_item("r1_kt2", "K. Tidur 2", "kamar_tidur", "rumah", 64.4, 75.8, 69.8, 79.3, note="Kamar tidur utara-barat."),
        make_item("r1_kt1", "K. Tidur 1", "kamar_tidur", "rumah", 64.4, 79.3, 69.8, 82.8, note="Kamar tidur tengah-barat."),
        make_item("r1_rt", "R. Keluarga", "r_keluarga", "rumah", 64.4, 82.8, 69.8, 87.8, note="Ruang keluarga & tamu (terhubung ke kios K1-K2)."),
        make_item("r1_rm", "R. Makan", "r_makan", "rumah", 69.8, 75.8, 73.6, 82.8, note="Koridor & ruang makan ke teras belakang."),
        make_item("r1_kt3", "K. Tidur 3", "kamar_tidur", "rumah", 69.8, 82.8, 73.6, 87.8, note="Kamar tidur ke-3 / R. sholat."),

        # ---- SAYAP TIMUR R2 (ATAP SENG ABU-ABU: X = 73.6..82.2, Z = 75.8..87.8) ----
        make_item("r2_km", "KM / WC", "km_wc", "rumah", 73.6, 75.8, 82.2, 78.6, note="Kamar mandi, WC & tempat cuci."),
        make_item("r2_dp", "Dapur", "dapur", "rumah", 73.6, 78.6, 82.2, 83.4, note="Area dapur & masak."),
        make_item("r2_gd", "Gudang Rmh", "gudang_rumah", "rumah", 73.6, 83.4, 82.2, 87.8, note="Gudang stok belakang K4."),

        # ---- 6 PINTU KIOS (X = 64.0..82.8, Z = 87.8..91.4, TOTAL 18.8 m) ----
        make_item("kios_1", "K1 Sati 1*", "kios_sati", "kios", 64.0, 87.8, 67.6, 91.4, note="Lebar 3.6m, terhubung dalam ke K2 & K3; dinding barat pink pudar."),
        make_item("kios_2", "K2 Sati 2*", "kios_sati", "kios", 67.6, 87.8, 71.2, 91.4, note="Lebar 3.6m, terhubung dalam ke K1 & K3; akses ke R1."),
        make_item("kios_3", "K3 Sati 3*", "kios_sati", "kios", 71.2, 87.8, 74.1, 91.4, note="Renovasi digabung ke K1-K2."),
        make_item("kios_4", "K4 Gudang", "kios_gudang", "kios", 74.1, 87.8, 77.0, 91.4, note="Folding gate marun ½ buka."),
        make_item("kios_5", "K5 Laundry", "kios_laundry", "kios", 77.0, 87.8, 79.9, 91.4, note="Puri Laundry."),
        make_item("kios_6", "K6 Drh.", "kios_kosong", "kios", 79.9, 87.8, 82.8, 91.4, note="Kosongan / ex. Praktik Dokter Hewan Drh. Septi."),

        # ---- TERAS, PELATARAN, TEH IDAMAN & PROPS DEPAN ----
        make_item("teras_t1", "T1 Teras Asbes", "teras", "kios", 64.0, 91.4, 82.8, 92.8, height_m=2.9, elev_m=0.48),
        make_item("apron_ap1", "AP1 Pelataran", "teras", "jalan", 64.0, 92.8, 82.8, 95.5, height_m=0.0, elev_m=0.42, color="#cbd5e1"),
        make_item("lincak_lb", "LC1 Lincak", "gazebo", "kios", 64.1, 91.5, 65.2, 92.4, height_m=0.55, elev_m=0.55, color="#ca8a04"),
        make_item("booth_ti", "TI1 Teh Idaman", "booth_ti", "kios", 64.2, 93.2, 66.6, 94.8, note="Kontainer hijau tua + kanopi besi hitam terbuka."),
        make_item("rak_laundry", "PL-R Laundry", "kios_laundry", "kios", 76.6, 93.3, 79.6, 94.5, height_m=1.4, elev_m=0.42, color="#facc15"),

        # ---- PINTU & BUKAAN ANTAR-RUANG ----
        make_item("buka_k1_k2", "Bukaan K1-K2", "bukaan", "pintu", 67.45, 88.3, 67.75, 90.9, facing="V", note="Terhubung lebar tanpa dinding sekat."),
        make_item("buka_k2_k3", "Bukaan K2-K3", "bukaan", "pintu", 71.05, 88.3, 71.35, 90.9, facing="V", note="Terhubung lebar hasil renovasi."),
        make_item("pintu_k2_r1", "P.K2-R1", "pintu", "pintu", 68.1, 87.6, 69.1, 88.0, facing="H"),
        make_item("pintu_k4_gd", "P.K4-GD", "pintu", "pintu", 75.1, 87.6, 76.1, 88.0, facing="H"),
        make_item("pintu_rm_tb", "P.Belakang", "pintu", "pintu", 71.0, 75.6, 72.2, 76.0, facing="H"),
        make_item("pintu_samping", "P.Samping", "pintu", "pintu", 64.2, 84.0, 64.6, 85.0, facing="V"),
        make_item("pintu_pg1", "PG1 Pagar Besi", "pintu", "pintu", 64.1, 72.2, 64.6, 75.4, height_m=1.65, elev_m=0.0, facing="V", color="#14b8a6"),
        make_item("pintu_kt1", "P.KT1", "pintu", "pintu", 69.65, 80.6, 69.95, 81.5, facing="V"),
        make_item("pintu_kt2", "P.KT2", "pintu", "pintu", 69.65, 77.1, 69.95, 78.0, facing="V"),
        make_item("pintu_dp", "P.Dapur", "pintu", "pintu", 73.45, 80.5, 73.75, 81.4, facing="V"),
        make_item("pintu_km", "P.WC", "pintu", "pintu", 73.45, 76.7, 73.75, 77.6, facing="V"),
    ]


def build_payload(items: list[dict[str, Any]], meta: dict[str, Any]) -> dict[str, Any]:
    spm = meta["studs_per_meter"]
    out: list[dict[str, Any]] = []
    for it in items:
        x1, x2 = sorted((it["rect_m"][0], it["rect_m"][2]))
        z1, z2 = sorted((it["rect_m"][1], it["rect_m"][3]))
        w, d = x2 - x1, z2 - z1
        obj = dict(it)
        obj["rect_m"] = [round(x1, 2), round(z1, 2), round(x2, 2), round(z2, 2)]
        obj["width_m"] = round(w, 2)
        obj["depth_m"] = round(d, 2)
        obj["width_st"] = round(w * spm, 2)
        obj["depth_st"] = round(d * spm, 2)
        out.append(obj)
    return {
        "schema_version": 2,
        "title": "Denah Khusus Rumah, 6 Kios & Latar (Basis Citra Satelit)",
        "status": "draft_editable_before_roblox",
        "coordinate_system": "World meter dari Gerbang Utama SDN Cimpon (+X=Timur, +Z=Selatan, -Z=Utara).",
        "crop_meters": list(CROP_M),
        "studs_per_meter": spm,
        "items": out,
    }


def _hex_rgba(c: str, a: int) -> tuple[int, int, int, int]:
    h = c.lstrip("#")
    if len(h) != 6:
        return (203, 213, 225, a)
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)


def _load_font(size: int) -> ImageFont.ImageFont:
    for name in ("arialbd.ttf", "arial.ttf", "DejaVuSans-Bold.ttf", "DejaVuSans.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            continue
    return ImageFont.load_default()


def compose_satellite_overlay(
    bg_img: Image.Image,
    ext: dict[str, float],
    items: list[dict[str, Any]],
    *,
    alpha: float = 0.45,
    show_grid: bool = True,
    show_labels: bool = True,
    show_dims: bool = True,
    show_doors: bool = True,
    show_roads: bool = True,
    show_red_circle: bool = False,
    red_circle_m: dict[str, float] | None = None,
    selected_idx: int | None = None,
) -> Image.Image:
    """Return RGBA image with crisp translucent room boxes composited over the satellite crop."""
    w, h = bg_img.size
    overlay = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay, "RGBA")
    sx = w / (ext["x_max"] - ext["x_min"])
    sz = h / (ext["z_max"] - ext["z_min"])

    def m2p(xm: float, zm: float) -> tuple[float, float]:
        return ((xm - ext["x_min"]) * sx, (zm - ext["z_min"]) * sz)

    f_lbl = _load_font(max(10, min(14, w // 70)))
    f_dim = _load_font(max(9, min(12, w // 84)))
    f_axis = _load_font(max(9, min(12, w // 82)))

    if show_grid:
        gx = int(ext["x_min"]) + 1
        while gx <= int(ext["x_max"]):
            px, _ = m2p(gx, ext["z_min"])
            maj = gx % 2 == 0
            draw.line([(px, 0), (px, h)], fill=(255, 255, 255, 75 if maj else 32), width=1)
            if maj:
                draw.text((px + 2, 3), f"{gx}m", fill=(255, 255, 255, 220), font=f_axis)
            gx += 1
        gz = int(ext["z_min"]) + 1
        while gz <= int(ext["z_max"]):
            _, py = m2p(ext["x_min"], gz)
            maj = gz % 2 == 0
            draw.line([(0, py), (w, py)], fill=(255, 255, 255, 75 if maj else 32), width=1)
            if maj:
                draw.text((3, py + 2), f"Z{gz}", fill=(255, 255, 255, 220), font=f_axis)
            gz += 1

    if show_red_circle and red_circle_m:
        rx1, ry1 = m2p(red_circle_m["x_min"], red_circle_m["z_min"])
        rx2, ry2 = m2p(red_circle_m["x_max"], red_circle_m["z_max"])
        draw.rectangle([rx1, ry1, rx2, ry2], outline=(239, 68, 68, 225), width=3)

    order = {"jalan": 0, "latar": 1, "kios": 2, "rumah": 3, "pintu": 4}
    indices = sorted(
        range(len(items)),
        key=lambda i: (order.get(items[i].get("group", "rumah"), 2), 0 if items[i].get("category") in ("latar", "teras", "umbaran") else 1),
    )

    fa_base = max(25, min(215, int(255 * alpha)))
    for i in indices:
        it = items[i]
        if it.get("group") == "pintu" and not show_doors:
            continue
        if it.get("group") == "jalan" and not show_roads:
            continue
        x1, z1, x2, z2 = it["rect_m"]
        px1, py1 = m2p(x1, z1)
        px2, py2 = m2p(x2, z2)
        sel = i == selected_idx
        col = it.get("color", "#cbd5e1")
        cat = it.get("category", "")
        if cat in ("pintu", "bukaan"):
            draw.rectangle([px1, py1, px2, py2], fill=_hex_rgba(col, 235), outline=(250, 204, 21, 255) if sel else (15, 23, 42, 255), width=3 if sel else 2)
            continue
        fa = int(fa_base * (0.55 if cat in ("latar", "jalan_ref", "teras") else 1.0))
        draw.rectangle(
            [px1, py1, px2, py2],
            fill=_hex_rgba(col, fa),
            outline=(250, 204, 21, 255) if sel else _hex_rgba(col, 240),
            width=4 if sel else 2,
        )
        if sel:
            for hx, hy in [(px1, py1), (px2, py1), (px1, py2), (px2, py2)]:
                draw.rectangle([hx - 6, hy - 6, hx + 6, hy + 6], fill=(250, 204, 21, 255), outline=(15, 23, 42, 255), width=1)

        if show_labels and cat not in ("latar", "selokan") and (px2 - px1) > 34 and (py2 - py1) > 18:
            cx, cy = (px1 + px2) / 2, (py1 + py2) / 2
            lbl = it["label"]
            tb = draw.textbbox((0, 0), lbl, font=f_lbl)
            tw, th = tb[2] - tb[0], tb[3] - tb[1]
            dim_txt = f"{abs(x2-x1):.1f}×{abs(z2-z1):.1f}m" if (show_dims and (px2 - px1) > 58 and (py2 - py1) > 34) else ""
            if dim_txt:
                db = draw.textbbox((0, 0), dim_txt, font=f_dim)
                dw, dh = db[2] - db[0], db[3] - db[1]
                bw, bh = max(tw, dw) + 8, th + dh + 6
            else:
                dw = dh = 0
                bw, bh = tw + 8, th + 5
            lx1, ly1 = cx - bw / 2, cy - bh / 2
            draw.rounded_rectangle([lx1, ly1, lx1 + bw, ly1 + bh], radius=4, fill=(15, 23, 42, 195))
            draw.text((cx - tw / 2, ly1 + 2), lbl, fill=(255, 255, 255, 255), font=f_lbl)
            if dim_txt:
                draw.text((cx - dw / 2, ly1 + th + 4), dim_txt, fill=(226, 232, 240, 245), font=f_dim)

    return Image.alpha_composite(bg_img, overlay)


def export_png_with_table(payload: dict[str, Any], meta: dict[str, Any], out_path: Path, alpha: float = 0.40) -> None:
    bg, actual_ext = make_crop_image(meta, upscale=2)
    comp = compose_satellite_overlay(
        bg, actual_ext, payload["items"], alpha=alpha,
        show_grid=True, show_labels=True, show_dims=True, show_doors=True,
        show_roads=True, show_red_circle=False, red_circle_m=meta["red_circle_m"],
    ).convert("RGB")

    pad_t, pad_r, pad_b = 72, 410, 40
    canvas = Image.new("RGB", (comp.width + pad_r, pad_t + comp.height + pad_b), (248, 250, 252))
    canvas.paste(comp, (0, pad_t))
    draw = ImageDraw.Draw(canvas)
    spm = meta["studs_per_meter"]

    draw.text((16, 14), "DENAH KHUSUS RUMAH, 6 KIOS & LATAR — BASIS CITRA SATELIT", fill=(15, 23, 42), font=_load_font(22))
    draw.text((16, 44), f"Koordinat dunia (m) dari Gerbang Utama SDN Cimpon  •  1 m = {spm} studs  •  Utara (Masjid) ▲  |  Selatan (Jl. Samas) ▼", fill=(71, 85, 105), font=_load_font(13))

    rx = comp.width + 18
    ry = pad_t + 4
    draw.text((rx, ry), "DAFTAR RUANG & UKURAN", fill=(15, 23, 42), font=_load_font(15))
    ry += 26
    draw.line([(rx, ry), (rx + 370, ry)], fill=(15, 23, 42), width=2)
    ry += 10
    f_row = _load_font(12)
    for it in payload["items"]:
        if it.get("group") == "pintu":
            continue
        if ry > pad_t + comp.height - 16:
            break
        rgb = _hex_rgba(it.get("color", "#cbd5e1"), 255)[:3]
        draw.rectangle([rx, ry + 2, rx + 12, ry + 14], fill=rgb, outline=(30, 41, 59), width=1)
        draw.text((rx + 18, ry), it["label"][:22], fill=(15, 23, 42), font=f_row)
        dims = f"{it['width_m']:.1f}×{it['depth_m']:.1f}m ({it['width_st']:.0f}×{it['depth_st']:.0f}st)"
        draw.text((rx + 195, ry), dims, fill=(71, 85, 105), font=f_row)
        ry += 21

    draw.text((16, pad_t + comp.height + 12), "Edit interaktif: python tools/rumah_toko_sati_editor.py   •   Ctrl+S simpan ke rumah_toko_sati_editable.json", fill=(71, 85, 105), font=_load_font(12))
    out_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(out_path)


class HouseSatEditorApp:
    """Tkinter interactive room editor overlaid on the real satellite house crop."""

    def __init__(self, root: tk.Tk, json_path: Path) -> None:
        self.root = root
        self.json_path = json_path
        self.meta = load_meta()
        self.spm = self.meta["studs_per_meter"]
        self.bg_full, self.ext = make_crop_image(self.meta, upscale=2)

        if json_path.exists():
            data = json.loads(json_path.read_text(encoding="utf-8"))
            self.items: list[dict[str, Any]] = data.get("items", make_starter_items())
        else:
            self.items = make_starter_items()

        self.undo_stack: list[list[dict[str, Any]]] = []
        self.selected_idx: int | None = None
        self.tool = tk.StringVar(value="select")
        self.snap_var = tk.DoubleVar(value=0.1)
        self.alpha_var = tk.DoubleVar(value=0.42)
        self.show_grid = tk.BooleanVar(value=True)
        self.show_labels = tk.BooleanVar(value=True)
        self.show_dims = tk.BooleanVar(value=True)
        self.show_doors = tk.BooleanVar(value=True)
        self.show_roads = tk.BooleanVar(value=True)

        self.zoom = 1.0
        self.pan_x = 0.0
        self.pan_y = 0.0
        self._drag_mode: str | None = None
        self._drag_start = (0.0, 0.0)
        self._orig_rect: list[float] | None = None
        self._pan_orig = (0.0, 0.0)
        self._draw_start_m: tuple[float, float] | None = None
        self._temp_rect_m: list[float] | None = None
        self._tk_img: ImageTk.PhotoImage | None = None

        self.root.title("Editor Denah Khusus Rumah Toko Mbak Sati (Basis Citra Satelit)")
        self.root.geometry("1400x870")
        self._build_ui()
        self.root.after(80, self._fit_view)
        self._refresh_list()

    def _build_ui(self) -> None:
        tb = ttk.Frame(self.root, padding=5)
        tb.pack(side=tk.TOP, fill=tk.X)
        for val, lbl in [("select", "Pilih/Geser"), ("draw", "Gambar Ruang"), ("door", "Tambah Pintu")]:
            ttk.Radiobutton(tb, text=lbl, value=val, variable=self.tool).pack(side=tk.LEFT, padx=3)
        ttk.Separator(tb, orient=tk.VERTICAL).pack(side=tk.LEFT, fill=tk.Y, padx=6)
        ttk.Label(tb, text="Snap:").pack(side=tk.LEFT, padx=(0, 2))
        ttk.Combobox(tb, textvariable=self.snap_var, values=[0.0, 0.1, 0.25, 0.5], width=5, state="readonly").pack(side=tk.LEFT, padx=2)
        ttk.Button(tb, text="Fit", command=self._fit_view).pack(side=tk.LEFT, padx=3)
        ttk.Button(tb, text="Duplikat", command=self._duplicate).pack(side=tk.LEFT, padx=2)
        ttk.Button(tb, text="Hapus", command=self._delete).pack(side=tk.LEFT, padx=2)
        ttk.Button(tb, text="Undo", command=self._undo).pack(side=tk.LEFT, padx=2)
        ttk.Separator(tb, orient=tk.VERTICAL).pack(side=tk.LEFT, fill=tk.Y, padx=6)
        ttk.Checkbutton(tb, text="Grid", variable=self.show_grid, command=self._redraw).pack(side=tk.LEFT, padx=2)
        ttk.Checkbutton(tb, text="Label", variable=self.show_labels, command=self._redraw).pack(side=tk.LEFT, padx=2)
        ttk.Checkbutton(tb, text="Ukuran", variable=self.show_dims, command=self._redraw).pack(side=tk.LEFT, padx=2)
        ttk.Checkbutton(tb, text="Pintu", variable=self.show_doors, command=self._redraw).pack(side=tk.LEFT, padx=2)
        ttk.Checkbutton(tb, text="Jalan", variable=self.show_roads, command=self._redraw).pack(side=tk.LEFT, padx=2)
        ttk.Label(tb, text="Transparansi:").pack(side=tk.LEFT, padx=(8, 2))
        ttk.Scale(tb, from_=0.10, to=0.85, variable=self.alpha_var, length=85, command=lambda _v: self._redraw()).pack(side=tk.LEFT)
        ttk.Button(tb, text="Reset", command=self._reset).pack(side=tk.RIGHT, padx=2)
        ttk.Button(tb, text="Export PNG", command=self._export_png).pack(side=tk.RIGHT, padx=2)
        ttk.Button(tb, text="Simpan JSON (Ctrl+S)", command=self._save_json).pack(side=tk.RIGHT, padx=2)

        body = ttk.Frame(self.root)
        body.pack(side=tk.TOP, fill=tk.BOTH, expand=True)
        self.canvas = tk.Canvas(body, bg="#0f172a", highlightthickness=0)
        self.canvas.pack(side=tk.LEFT, fill=tk.BOTH, expand=True)

        sb = ttk.Frame(body, width=350, padding=8)
        sb.pack(side=tk.RIGHT, fill=tk.Y)
        sb.pack_propagate(False)
        ttk.Label(sb, text="Daftar Ruang, Kios, Latar & Pintu", font=("Arial", 10, "bold")).pack(anchor=tk.W)
        lf = ttk.Frame(sb)
        lf.pack(fill=tk.BOTH, expand=True, pady=(4, 8))
        self.listbox = tk.Listbox(lf, font=("Consolas", 9), exportselection=False)
        scr = ttk.Scrollbar(lf, orient=tk.VERTICAL, command=self.listbox.yview)
        self.listbox.config(yscrollcommand=scr.set)
        self.listbox.pack(side=tk.LEFT, fill=tk.BOTH, expand=True)
        scr.pack(side=tk.RIGHT, fill=tk.Y)
        self.listbox.bind("<<ListboxSelect>>", self._on_select)

        prop = ttk.LabelFrame(sb, text="Properti Terpilih", padding=6)
        prop.pack(fill=tk.X)
        self.v_label, self.v_cat, self.v_grp = tk.StringVar(), tk.StringVar(), tk.StringVar()
        self.v_facing, self.v_h, self.v_elev, self.v_note = tk.StringVar(), tk.StringVar(), tk.StringVar(), tk.StringVar()
        self.v_dims = tk.StringVar(value="-")
        rows = [
            ("Label", ttk.Entry(prop, textvariable=self.v_label)),
            ("Kategori", ttk.Combobox(prop, textvariable=self.v_cat, values=list(CATEGORIES.keys()), state="readonly")),
            ("Grup", ttk.Combobox(prop, textvariable=self.v_grp, values=GROUPS, state="readonly")),
            ("Hadap", ttk.Combobox(prop, textvariable=self.v_facing, values=FACINGS, state="readonly")),
            ("Tinggi (m)", ttk.Entry(prop, textvariable=self.v_h)),
            ("Elevasi (m)", ttk.Entry(prop, textvariable=self.v_elev)),
            ("Catatan", ttk.Entry(prop, textvariable=self.v_note)),
        ]
        for r, (lbl, w) in enumerate(rows):
            ttk.Label(prop, text=lbl).grid(row=r, column=0, sticky=tk.W, pady=2)
            w.grid(row=r, column=1, sticky=tk.EW, pady=2, padx=(6, 0))
        prop.columnconfigure(1, weight=1)
        btns = ttk.Frame(prop)
        btns.grid(row=len(rows), column=0, columnspan=2, sticky=tk.EW, pady=(6, 2))
        ttk.Button(btns, text="Terapkan", command=self._apply_props).pack(side=tk.LEFT, fill=tk.X, expand=True, padx=(0, 3))
        ttk.Button(btns, text="Warna...", command=self._pick_color).pack(side=tk.LEFT, fill=tk.X, expand=True, padx=(3, 0))
        ttk.Label(prop, textvariable=self.v_dims, font=("Consolas", 8), foreground="#334155", wraplength=310, justify=tk.LEFT).grid(
            row=len(rows) + 1, column=0, columnspan=2, sticky=tk.W, pady=(4, 0)
        )

        self.status = tk.StringVar(value=f"Basis Citra Satelit Rumah Toko Mbak Sati  |  1 m = {self.spm} studs  |  Geser slider Transparansi untuk melihat atap asli")
        ttk.Label(self.root, textvariable=self.status, relief=tk.SUNKEN, anchor=tk.W, padding=(8, 3)).pack(side=tk.BOTTOM, fill=tk.X)

        self.canvas.bind("<Configure>", lambda _e: self._redraw())
        self.canvas.bind("<ButtonPress-1>", self._on_left_down)
        self.canvas.bind("<B1-Motion>", self._on_left_drag)
        self.canvas.bind("<ButtonRelease-1>", self._on_left_up)
        self.canvas.bind("<ButtonPress-2>", self._on_pan_down)
        self.canvas.bind("<B2-Motion>", self._on_pan_drag)
        self.canvas.bind("<ButtonPress-3>", self._on_pan_down)
        self.canvas.bind("<B3-Motion>", self._on_pan_drag)
        self.canvas.bind("<MouseWheel>", self._on_wheel)
        self.root.bind("<Control-s>", lambda _e: self._save_json())
        self.root.bind("<Control-z>", lambda _e: self._undo())
        self.root.bind("<Delete>", lambda _e: self._delete())

    def _snap(self, v: float) -> float:
        s = float(self.snap_var.get())
        return round(round(v / s) * s, 2) if s > 0 else round(v, 2)

    def _m2img(self, xm: float, zm: float) -> tuple[float, float]:
        w, h = self.bg_full.size
        return (
            (xm - self.ext["x_min"]) * w / (self.ext["x_max"] - self.ext["x_min"]),
            (zm - self.ext["z_min"]) * h / (self.ext["z_max"] - self.ext["z_min"]),
        )

    def _m2s(self, xm: float, zm: float) -> tuple[float, float]:
        ix, iy = self._m2img(xm, zm)
        return (self.pan_x + ix * self.zoom, self.pan_y + iy * self.zoom)

    def _s2m(self, sx: float, sy: float) -> tuple[float, float]:
        w, h = self.bg_full.size
        ix = (sx - self.pan_x) / self.zoom
        iy = (sy - self.pan_y) / self.zoom
        return (
            self.ext["x_min"] + ix * (self.ext["x_max"] - self.ext["x_min"]) / w,
            self.ext["z_min"] + iy * (self.ext["z_max"] - self.ext["z_min"]) / h,
        )

    def _fit_view(self) -> None:
        cw = max(400, self.canvas.winfo_width() or 1020)
        ch = max(400, self.canvas.winfo_height() or 780)
        w, h = self.bg_full.size
        self.zoom = min((cw - 16) / w, (ch - 16) / h)
        self.pan_x = (cw - w * self.zoom) / 2.0
        self.pan_y = (ch - h * self.zoom) / 2.0
        self._redraw()

    def _push_undo(self) -> None:
        self.undo_stack.append(copy.deepcopy(self.items))
        if len(self.undo_stack) > 40:
            self.undo_stack.pop(0)

    def _undo(self) -> None:
        if not self.undo_stack:
            return
        self.items = self.undo_stack.pop()
        self.selected_idx = None
        self._refresh_list()
        self._redraw()

    def _refresh_list(self) -> None:
        self.listbox.delete(0, tk.END)
        for it in self.items:
            tag = it.get("group", "rumah").upper()[:5]
            self.listbox.insert(tk.END, f"[{tag}] {it['label']}")
        if self.selected_idx is not None and 0 <= self.selected_idx < len(self.items):
            self.listbox.selection_set(self.selected_idx)
            self._fill_props(self.items[self.selected_idx])

    def _fill_props(self, it: dict[str, Any]) -> None:
        self.v_label.set(it.get("label", ""))
        self.v_cat.set(it.get("category", "lainnya"))
        self.v_grp.set(it.get("group", "rumah"))
        self.v_facing.set(it.get("facing", "S"))
        self.v_h.set(str(it.get("height_m", 0.0)))
        self.v_elev.set(str(it.get("floor_elevation_m", 0.0)))
        self.v_note.set(it.get("note", ""))
        x1, z1, x2, z2 = it["rect_m"]
        w, d = abs(x2 - x1), abs(z2 - z1)
        self.v_dims.set(
            f"X: {x1:.2f}..{x2:.2f} m | Z: {z1:.2f}..{z2:.2f} m\n"
            f"Ukuran: {w:.2f}×{d:.2f} m  ({w*self.spm:.1f}×{d*self.spm:.1f} st) | Luas: {w*d:.2f} m²"
        )

    def _on_select(self, _e: tk.Event) -> None:
        sel = self.listbox.curselection()
        if not sel:
            return
        self.selected_idx = int(sel[0])
        self._fill_props(self.items[self.selected_idx])
        self._redraw()

    def _apply_props(self) -> None:
        if self.selected_idx is None:
            return
        self._push_undo()
        it = self.items[self.selected_idx]
        it["label"] = self.v_label.get().strip() or it["id"]
        it["category"] = self.v_cat.get()
        it["group"] = self.v_grp.get()
        it["facing"] = self.v_facing.get()
        it["note"] = self.v_note.get().strip()
        try:
            it["height_m"] = round(float(self.v_h.get()), 2)
            it["floor_elevation_m"] = round(float(self.v_elev.get()), 2)
        except ValueError:
            messagebox.showwarning("Input salah", "Tinggi dan Elevasi harus berupa angka.")
        self._refresh_list()
        self._redraw()

    def _pick_color(self) -> None:
        if self.selected_idx is None:
            return
        col = colorchooser.askcolor(color=self.items[self.selected_idx].get("color", "#fef08a"))[1]
        if col:
            self._push_undo()
            self.items[self.selected_idx]["color"] = col
            self._redraw()

    def _duplicate(self) -> None:
        if self.selected_idx is None:
            return
        self._push_undo()
        src = copy.deepcopy(self.items[self.selected_idx])
        src["id"] = f"{src['id']}_copy"
        src["label"] = f"{src['label']}*"
        x1, z1, x2, z2 = src["rect_m"]
        src["rect_m"] = [round(x1 + 0.5, 2), round(z1 + 0.5, 2), round(x2 + 0.5, 2), round(z2 + 0.5, 2)]
        self.items.append(src)
        self.selected_idx = len(self.items) - 1
        self._refresh_list()
        self._redraw()

    def _delete(self) -> None:
        if self.selected_idx is None:
            return
        self._push_undo()
        self.items.pop(self.selected_idx)
        self.selected_idx = None
        self.v_dims.set("-")
        self._refresh_list()
        self._redraw()

    def _reset(self) -> None:
        if messagebox.askyesno("Reset", "Kembalikan semua ruangan & pintu ke posisi awal di atas foto satelit?"):
            self._push_undo()
            self.items = make_starter_items()
            self.selected_idx = None
            self._refresh_list()
            self._redraw()

    def _save_json(self) -> None:
        payload = build_payload(self.items, self.meta)
        self.json_path.parent.mkdir(parents=True, exist_ok=True)
        self.json_path.write_text(json.dumps(payload, indent=2, ensure_ascii=False), encoding="utf-8")
        self.status.set(f"Tersimpan: {self.json_path} ({len(self.items)} item)")

    def _export_png(self) -> None:
        out = filedialog.asksaveasfilename(
            title="Simpan Denah Satelit PNG",
            initialdir=str(DEFAULT_EXPORT.parent),
            initialfile=DEFAULT_EXPORT.name,
            defaultextension=".png",
            filetypes=[("PNG", "*.png")],
        )
        if not out:
            return
        export_png_with_table(build_payload(self.items, self.meta), self.meta, Path(out), alpha=self.alpha_var.get())
        self.status.set(f"PNG diekspor: {out}")

    def _hit_test(self, sx: float, sy: float) -> tuple[int | None, str]:
        if self.selected_idx is not None and 0 <= self.selected_idx < len(self.items):
            it = self.items[self.selected_idx]
            x1, z1 = self._m2s(it["rect_m"][0], it["rect_m"][1])
            x2, z2 = self._m2s(it["rect_m"][2], it["rect_m"][3])
            for code, hx, hy in [("nw", x1, z1), ("ne", x2, z1), ("sw", x1, z2), ("se", x2, z2)]:
                if abs(sx - hx) <= 9 and abs(sy - hy) <= 9:
                    return (self.selected_idx, code)
        xm, zm = self._s2m(sx, sy)
        for idx in range(len(self.items) - 1, -1, -1):
            it = self.items[idx]
            if it.get("group") == "pintu" and not self.show_doors.get():
                continue
            if it.get("group") == "jalan" and not self.show_roads.get():
                continue
            x1, z1, x2, z2 = it["rect_m"]
            if x1 <= xm <= x2 and z1 <= zm <= z2:
                return (idx, "move")
        return (None, "")

    def _on_left_down(self, e: tk.Event) -> None:
        if self.tool.get() in ("draw", "door"):
            xm, zm = self._s2m(e.x, e.y)
            self._draw_start_m = (self._snap(xm), self._snap(zm))
            self._drag_mode = self.tool.get()
            return
        idx, mode = self._hit_test(e.x, e.y)
        self.selected_idx = idx
        self._drag_mode = mode if idx is not None else None
        self._drag_start = (e.x, e.y)
        if idx is not None:
            self._orig_rect = list(self.items[idx]["rect_m"])
            self._push_undo()
            self._refresh_list()
        self._redraw()

    def _on_left_drag(self, e: tk.Event) -> None:
        if self._drag_mode in ("draw", "door") and self._draw_start_m is not None:
            xm, zm = self._s2m(e.x, e.y)
            xm, zm = self._snap(xm), self._snap(zm)
            x1, z1 = self._draw_start_m
            self._temp_rect_m = [min(x1, xm), min(z1, zm), max(x1, xm), max(z1, zm)]
            self._redraw()
            return
        if self._drag_mode and self.selected_idx is not None and self._orig_rect is not None:
            xm0, zm0 = self._s2m(*self._drag_start)
            xm1, zm1 = self._s2m(e.x, e.y)
            dx, dz = xm1 - xm0, zm1 - zm0
            ox1, oz1, ox2, oz2 = self._orig_rect
            if self._drag_mode == "move":
                nx1, nz1 = self._snap(ox1 + dx), self._snap(oz1 + dz)
                nr = [nx1, nz1, round(nx1 + (ox2 - ox1), 2), round(nz1 + (oz2 - oz1), 2)]
            else:
                x1, z1, x2, z2 = ox1, oz1, ox2, oz2
                if "w" in self._drag_mode:
                    x1 = self._snap(x1 + dx)
                if "e" in self._drag_mode:
                    x2 = self._snap(x2 + dx)
                if "n" in self._drag_mode:
                    z1 = self._snap(z1 + dz)
                if "s" in self._drag_mode:
                    z2 = self._snap(z2 + dz)
                nr = [min(x1, x2 - 0.2), min(z1, z2 - 0.2), max(x2, x1 + 0.2), max(z2, z1 + 0.2)]
            self.items[self.selected_idx]["rect_m"] = [round(v, 2) for v in nr]
            self._fill_props(self.items[self.selected_idx])
            self._redraw()

    def _on_left_up(self, _e: tk.Event) -> None:
        if self._drag_mode in ("draw", "door") and self._temp_rect_m is not None:
            x1, z1, x2, z2 = self._temp_rect_m
            if (x2 - x1) >= 0.2 and (z2 - z1) >= 0.2:
                self._push_undo()
                if self._drag_mode == "door":
                    it = make_item(f"pintu_{len(self.items)+1}", f"P.{len(self.items)+1}", "pintu", "pintu", x1, z1, x2, z2, facing="H" if (x2 - x1) >= (z2 - z1) else "V")
                else:
                    it = make_item(f"ruang_{len(self.items)+1}", f"Ruang {len(self.items)+1}", "kamar_tidur", "rumah", x1, z1, x2, z2)
                self.items.append(it)
                self.selected_idx = len(self.items) - 1
                self.tool.set("select")
                self._refresh_list()
            self._temp_rect_m = None
            self._draw_start_m = None
        self._drag_mode = None
        self._orig_rect = None
        self._redraw()

    def _on_pan_down(self, e: tk.Event) -> None:
        self._drag_start = (e.x, e.y)
        self._pan_orig = (self.pan_x, self.pan_y)

    def _on_pan_drag(self, e: tk.Event) -> None:
        self.pan_x = self._pan_orig[0] + (e.x - self._drag_start[0])
        self.pan_y = self._pan_orig[1] + (e.y - self._drag_start[1])
        self._redraw()

    def _on_wheel(self, e: tk.Event) -> None:
        factor = 1.15 if e.delta > 0 else 1.0 / 1.15
        xm, zm = self._s2m(e.x, e.y)
        self.zoom = max(0.4, min(6.0, self.zoom * factor))
        ix, iy = self._m2img(xm, zm)
        self.pan_x = e.x - ix * self.zoom
        self.pan_y = e.y - iy * self.zoom
        self._redraw()

    def _redraw(self) -> None:
        cw, ch = self.canvas.winfo_width(), self.canvas.winfo_height()
        if cw < 10 or ch < 10:
            return
        self.canvas.delete("all")
        comp = compose_satellite_overlay(
            self.bg_full, self.ext, self.items,
            alpha=self.alpha_var.get(),
            show_grid=self.show_grid.get(),
            show_labels=self.show_labels.get(),
            show_dims=self.show_dims.get(),
            show_doors=self.show_doors.get(),
            show_roads=self.show_roads.get(),
            selected_idx=self.selected_idx,
        )
        nw = max(1, int(comp.width * self.zoom))
        nh = max(1, int(comp.height * self.zoom))
        resized = comp.resize((nw, nh), Image.Resampling.BILINEAR)
        self._tk_img = ImageTk.PhotoImage(resized)
        self.canvas.create_image(self.pan_x, self.pan_y, anchor=tk.NW, image=self._tk_img)

        if self._temp_rect_m is not None:
            sx1, sy1 = self._m2s(self._temp_rect_m[0], self._temp_rect_m[1])
            sx2, sy2 = self._m2s(self._temp_rect_m[2], self._temp_rect_m[3])
            self.canvas.create_rectangle(sx1, sy1, sx2, sy2, outline="#38bdf8", width=2, dash=(4, 3))


def main() -> None:
    parser = argparse.ArgumentParser(description="Satellite-backed room editor for Toko Mbak Sati's house.")
    parser.add_argument("--json", type=Path, default=DEFAULT_JSON)
    parser.add_argument("--init-draft", action="store_true", help="Write starter JSON and exit")
    parser.add_argument("--export-png", action="store_true", help="Render PNG over satellite photo and exit")
    args = parser.parse_args()

    meta = load_meta()
    if args.init_draft or not args.json.exists():
        payload = build_payload(make_starter_items(), meta)
        args.json.parent.mkdir(parents=True, exist_ok=True)
        args.json.write_text(json.dumps(payload, indent=2, ensure_ascii=False), encoding="utf-8")
        print(f"Wrote starter JSON: {args.json} ({len(payload['items'])} items)")
        if args.init_draft and not args.export_png:
            return

    if args.export_png:
        payload = json.loads(args.json.read_text(encoding="utf-8"))
        export_png_with_table(payload, meta, DEFAULT_EXPORT, alpha=0.44)
        print(f"Exported: {DEFAULT_EXPORT}")
        return

    root = tk.Tk()
    HouseSatEditorApp(root, args.json)
    root.mainloop()


if __name__ == "__main__":
    main()
