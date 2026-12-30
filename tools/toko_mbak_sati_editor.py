#!/usr/bin/env python3
"""Interactive top-down editor specifically for **Toko Mbak Sati** & its **2 road
access routes** (`Jl. Samas Kretek` + `Gang Masjid`) over the SIFT-registered
Google Maps satellite image.

Follows the same UX and Pillow + Tkinter architecture as `tools/denah_editor.py`.
Does NOT modify any Roblox `.luau`, `data/map/*.json`, or `.rbxl` files.

Usage:
    python tools/toko_mbak_sati_editor.py                # launch interactive GUI
    python tools/toko_mbak_sati_editor.py --init-draft   # write starter JSON only
    python tools/toko_mbak_sati_editor.py --export-png   # render headless previews
"""

from __future__ import annotations

import argparse
import copy
import json
import sys
import tkinter as tk
from pathlib import Path
from tkinter import colorchooser, filedialog, messagebox, ttk
from typing import Any

from PIL import Image, ImageDraw, ImageFont, ImageTk

ROOT = Path(__file__).resolve().parent.parent
SAT_REG_PATH = ROOT / "docs" / "references" / "rencana_map_cimpon" / "satelit_registration.json"
SCALE_CFG_PATH = ROOT / "data" / "map" / "scale_config.json"
DEFAULT_JSON = ROOT / "docs" / "references" / "rencana_map_cimpon" / "toko_mbak_sati_editable.json"
DEFAULT_EXPORT_TOKO = ROOT / "docs" / "references" / "rencana_map_cimpon" / "editor_preview_toko_sati.png"
DEFAULT_EXPORT_ROUTES = ROOT / "docs" / "references" / "rencana_map_cimpon" / "editor_preview_2_jalan_akses.png"

CATEGORIES: dict[str, tuple[str, float, str]] = {
    "kios": ("#f8fafc", 3.3, "interior"),
    "gudang": ("#ea580c", 3.3, "interior"),
    "laundry": ("#facc15", 3.3, "interior"),
    "kosong_drh": ("#9f1239", 3.3, "exterior_only"),
    "teh_idaman": ("#16a34a", 2.35, "structure"),
    "lincak": ("#ca8a04", 0.55, "structure"),
    "selokan": ("#0284c7", 0.0, "ground"),
    "teras": ("#93c5fd", 2.85, "open_roof"),
    "papan_nama": ("#f59e0b", 2.0, "structure"),
    "rumah": ("#b45309", 3.6, "interior"),
    "sayap": ("#64748b", 3.05, "interior"),
    "parkir": ("#475569", 0.0, "ground"),
    "latar": ("#65a30d", 0.0, "ground"),
    "gazebo": ("#d97706", 4.15, "open_roof"),
    "kandang_ayam": ("#a16207", 2.65, "structure"),
    "umbaran": ("#92400e", 0.0, "ground"),
    "sumur": ("#0ea5e9", 0.9, "structure"),
    "jemuran": ("#e2e8f0", 1.5, "structure"),
    "pintu": ("#14b8a6", 1.7, "structure"),
    "pohon": ("#15803d", 5.0, "structure"),
    "jalan_raya": ("#334155", 0.0, "ground"),
    "gang": ("#94a3b8", 0.0, "ground"),
    "masjid": ("#10b981", 11.3, "interior"),
    "tetangga": ("#fb923c", 3.6, "exterior_only"),
    "lainnya": ("#e11d48", 3.0, "exterior_only"),
}

BUILD_MODES = ["interior", "exterior_only", "open_roof", "structure", "ground"]
FACINGS = ["S", "N", "E", "W"]
LAYERS = ["toko", "jalan", "konteks"]


def load_meta() -> dict[str, Any]:
    reg = json.loads(SAT_REG_PATH.read_text(encoding="utf-8"))
    cfg = json.loads(SCALE_CFG_PATH.read_text(encoding="utf-8"))
    ext = reg["new_extent_meters"]
    w_px, h_px = reg["new_size_px"]
    ppm_x = w_px / (ext["x_max"] - ext["x_min"])
    ppm_z = h_px / (ext["z_max"] - ext["z_min"])
    return {
        "image_path": reg["new_image"],
        "size_px": [w_px, h_px],
        "extent_m": ext,
        "ppm_x": ppm_x,
        "ppm_z": ppm_z,
        "studs_per_meter": float(cfg["studs_per_meter"]),
        "red_circle_m": reg["red_circle_meters"],
        "scale_status": cfg.get("status", "locked"),
    }


def m_to_px(xm: float, zm: float, meta: dict[str, Any]) -> tuple[float, float]:
    ext = meta["extent_m"]
    return ((xm - ext["x_min"]) * meta["ppm_x"], (zm - ext["z_min"]) * meta["ppm_z"])


def px_to_m(px: float, py: float, meta: dict[str, Any]) -> tuple[float, float]:
    ext = meta["extent_m"]
    return (ext["x_min"] + px / meta["ppm_x"], ext["z_min"] + py / meta["ppm_z"])


def make_zone(
    zid: str,
    label: str,
    cat: str,
    x1: float,
    z1: float,
    x2: float,
    z2: float,
    *,
    height_m: float | None = None,
    elev_m: float = 0.0,
    facing: str = "S",
    layer: str = "toko",
    build_mode: str | None = None,
    color: str | None = None,
    note: str = "",
) -> dict[str, Any]:
    def_col, def_h, def_mode = CATEGORIES.get(cat, CATEGORIES["lainnya"])
    lx1, lx2 = sorted((round(x1, 2), round(x2, 2)))
    lz1, lz2 = sorted((round(z1, 2), round(z2, 2)))
    return {
        "id": zid,
        "label": label,
        "category": cat,
        "layer": layer,
        "color": color or def_col,
        "rect_m": [lx1, lz1, lx2, lz2],
        "height_m": round(def_h if height_m is None else height_m, 2),
        "floor_elevation_m": round(elev_m, 2),
        "facing": facing,
        "build_mode": build_mode or def_mode,
        "note": note,
    }


def make_starter_zones() -> list[dict[str, Any]]:
    """Pre-populated editable zones matching the 4 Google Street View photos, red circle, Jl. Samas Kretek, and Gang Masjid."""
    return [
        # ---- JALAN & AKSES (2 JALAN KE TOKO MBAK SATI) ----
        make_zone(
            "jl_samas_kretek", "Jl. Samas Kretek (Akses 1 - Jalan Raya)", "jalan_raya",
            -34.0, 95.5, 129.5, 102.5, height_m=0.0, elev_m=0.40, facing="E", layer="jalan",
            note="Jalan raya timur-barat di SELATAN Toko Mbak Sati — ikut di-build di Roblox nanti.",
        ),
        make_zone(
            "jalan_depan_selatan", "Jl. Depan SD (Akses 1)", "jalan_raya",
            0.57, -28.0, 5.14, 95.5, height_m=0.0, elev_m=0.40, facing="S", layer="jalan",
            note="Jalan aspal lurus dari SDN Cimpon turun ke pertigaan Jl. Samas Kretek.",
        ),
        make_zone(
            "gang_masjid", "Gang Masjid (Akses 2 - Barat Toko)", "gang",
            60.5, 55.0, 63.4, 95.5, height_m=0.0, elev_m=0.15, facing="S", layer="jalan",
            note="Akses ke-2 dari Masjid Darussalam menuju samping/depan Toko Mbak Sati & Jl. Samas Kretek.",
        ),
        make_zone(
            "selokan_barat", "SL1 Selokan Barat", "selokan",
            63.4, 71.8, 64.0, 95.5, height_m=0.0, elev_m=-0.25, facing="W", layer="toko",
            note="Selokan terbuka di sisi timur Gang Masjid sepanjang dinding pink K1, dinding semen R1, hingga pagar besi hitam.",
        ),
        # ---- TOKO MBAK SATI: PELATARAN, TEH IDAMAN, 6 PINTU KIOS (K1-K6 = 18.8 m) ----
        make_zone(
            "apron_parkir", "AP1 Pelataran Beton & Parkir", "parkir",
            64.0, 92.8, 82.8, 95.5, height_m=0.0, elev_m=0.42, facing="S", layer="toko",
            build_mode="ground",
            note="Pelataran beton depan 6 pintu kios tepi utara Jl. Samas Kretek — tempat booth Teh Idaman, rak Puri Laundry, & parkir motor.",
        ),
        make_zone(
            "teras_kanopi", "T1 Teras & Kanopi Depan (6 Kios)", "teras",
            64.0, 91.4, 82.8, 92.8, height_m=2.85, elev_m=0.55, facing="S", layer="toko",
            build_mode="open_roof",
            note="Kanopi atap gelombang depan sepanjang K1–K6 dengan parapet beton berundak di atas K3–K6.",
        ),
        make_zone(
            "kanopi_teh_idaman", "TI-K Kanopi Hitam Teh Idaman", "teras",
            64.0, 92.8, 68.8, 95.2, height_m=2.85, elev_m=0.42, facing="S", layer="toko",
            color="#1e293b", build_mode="open_roof",
            note="Kanopi rangka besi hitam terbuka di atas booth Teh Idaman (terdapat sangkar burung gantung & freezer putih di bawahnya).",
        ),
        make_zone(
            "booth_teh_idaman", "TI1 Teh Idaman (Booth Hijau)", "teh_idaman",
            64.2, 93.2, 66.4, 94.9, height_m=2.35, elev_m=0.42, facing="S", layer="toko",
            build_mode="structure",
            note="Booth seng hijau tua Teh Idaman di sudut barat-daya pelataran beton, logo bulat hijau muda menghadap Jl. Samas Kretek.",
        ),
        make_zone(
            "aframe_teh_idaman", "TI-A A-frame Cup Jumbo 3.000", "papan_nama",
            66.6, 94.0, 67.4, 94.8, height_m=1.15, elev_m=0.42, facing="S", layer="toko",
            color="#e2e8f0", build_mode="structure",
            note="Papan lipat A-frame bertuliskan 'CUP JUMBO 3.000' di depan-timur booth Teh Idaman.",
        ),
        make_zone(
            "lincak_bambu", "LC1 Lincak Bambu", "lincak",
            64.0, 91.4, 65.0, 92.6, height_m=0.55, elev_m=0.55, facing="E", layer="toko",
            build_mode="structure",
            note="Bangku lincak bambu di ujung barat teras K1 menempel dinding luar pink pudar sisi Gang Masjid (sesuai Street View).",
        ),
        make_zone(
            "rak_puri_laundry", "PL-R Rak Puri Laundry", "laundry",
            76.2, 93.3, 79.4, 94.8, height_m=1.55, elev_m=0.42, facing="S", layer="toko",
            color="#eab308", build_mode="structure",
            note="Rak jemuran stainless panjang & papan berdiri kuning 'PURI LAUNDRY' di pelataran beton depan K5.",
        ),
        make_zone(
            "papan_nama", "SN1 Papan Toko Mbak Sati (2:1)", "papan_nama",
            67.8, 92.35, 71.8, 92.8, height_m=2.0, elev_m=2.85, facing="S", layer="toko",
            build_mode="structure",
            note="Pakai papan_toko_mbak_sati.png rasio 2:1 di fascia atas K1–K3 menghadap Jl. Samas Kretek.",
        ),
        # ---- 6 PINTU KIOS (BARAT -> TIMUR: 3.6 + 3.6 + 2.9 + 2.9 + 2.9 + 2.9 = 18.8 m) ----
        make_zone(
            "kios_1", "K1 Toko Mbak Sati 1 (Lebar*)", "kios",
            64.0, 87.8, 67.6, 91.4, height_m=3.3, elev_m=0.55, facing="S", layer="toko",
            color="#f8fafc", build_mode="interior",
            note="Pintu ke-1 paling barat (lebih lebar, 3.6 m). Etalase & sembako, dinding luar barat pink pudar dekat lincak bambu. TERHUBUNG DI BAGIAN DALAM dengan K2 dan K3 (pasca-renovasi).",
        ),
        make_zone(
            "kios_2", "K2 Toko Mbak Sati 2 (Lebar*)", "kios",
            67.6, 87.8, 71.2, 91.4, height_m=3.3, elev_m=0.55, facing="S", layer="toko",
            color="#f1f5f9", build_mode="interior",
            note="Pintu ke-2 (lebih lebar, 3.6 m). Pintu kaca/aluminium & area sembako utama. TERHUBUNG DI BAGIAN DALAM dengan K1 dan K3 (pasca-renovasi).",
        ),
        make_zone(
            "kios_3", "K3 Toko Mbak Sati 3 (Gabung*)", "kios",
            71.2, 87.8, 74.1, 91.4, height_m=3.3, elev_m=0.55, facing="S", layer="toko",
            color="#e2e8f0", build_mode="interior",
            note="Pintu ke-3 (2.9 m). Folding gate merah marun (terbuka). TERHUBUNG DI BAGIAN DALAM dengan K1 dan K2 (pasca-renovasi) sebagai satu kesatuan Toko Mbak Sati.",
        ),
        make_zone(
            "kios_4", "K4 Gudang Toko Mbak Sati", "gudang",
            74.1, 87.8, 77.0, 91.4, height_m=3.3, elev_m=0.55, facing="S", layer="toko",
            color="#ea580c", build_mode="interior",
            note="Pintu ke-4 (2.9 m). Folding gate merah marun (terbuka), lemari kaca & stok barang gudang Toko Mbak Sati.",
        ),
        make_zone(
            "kios_5", "K5 Puri Laundry", "laundry",
            77.0, 87.8, 79.9, 91.4, height_m=3.3, elev_m=0.55, facing="S", layer="toko",
            color="#facc15", build_mode="interior",
            note="Pintu ke-5 (2.9 m). Folding gate merah marun; di depan ada rak jemuran stainless & papan kuning 'PURI LAUNDRY'.",
        ),
        make_zone(
            "kios_6", "K6 Kosongan (ex. Drh. Septi)", "kosong_drh",
            79.9, 87.8, 82.8, 91.4, height_m=3.3, elev_m=0.55, facing="S", layer="toko",
            color="#9f1239", build_mode="exterior_only",
            note="Pintu ke-6 paling timur (2.9 m). Folding gate merah marun tertutup, bekas papan 'Praktik Dokter Hewan Drh. Septi — Kretek Bantul'.",
        ),
        # ---- RUMAH UTAMA, SAYAP TIMUR, & KANOPI SAMPING BARAT ----
        make_zone(
            "rumah_utama", "R1 Rumah Utama (Genteng Cokelat)", "rumah",
            64.4, 75.8, 73.6, 87.8, height_m=3.6, elev_m=0.55, facing="S", layer="toko",
            note="Rumah utama beratap genteng cokelat (bubungan utara-selatan), dinding barat semen abu menghadap Gang Masjid.",
        ),
        make_zone(
            "kanopi_samping_barat", "KS1 Kanopi Asbes Samping", "teras",
            63.7, 75.8, 64.4, 81.5, height_m=2.3, elev_m=0.45, facing="W", layer="toko",
            color="#64748b", build_mode="open_roof",
            note="Kanopi asbes miring di dinding semen abu sisi barat R1 di atas pintu kayu & jendela menghadap Gang Masjid (Street View #4).",
        ),
        make_zone(
            "sayap_timur", "R2 Sayap Timur (Atap Seng)", "sayap",
            73.6, 75.8, 82.2, 87.8, height_m=3.05, elev_m=0.55, facing="E", layer="toko",
            note="Dapur, kamar mandi/WC, dan ruang belakang/stok di belakang K4–K6 (diperlebar selaras bentang 6 kios).",
        ),
        make_zone(
            "teras_belakang", "TB1 Teras Belakang", "teras",
            69.8, 74.0, 75.4, 75.8, height_m=2.4, elev_m=0.42, facing="N", layer="toko",
            note="Akses keluar dari rumah ke latar kandang ayam & gazebo.",
        ),
        # ---- LATAR BELAKANG (L1) ----
        make_zone(
            "latar_belakang", "L1 Latar Belakang (Ubah Sesuai Asli)", "latar",
            64.4, 66.2, 82.2, 75.8, height_m=0.0, elev_m=0.0, facing="N", layer="toko",
            note="Pekarang belakang hijau di utara rumah utama & sayap timur.",
        ),
        make_zone(
            "gazebo", "G1 Gazebo Limas Kayu", "gazebo",
            67.6, 68.6, 71.2, 72.2, height_m=4.15, elev_m=0.50, facing="N", layer="toko",
            note="Gazebo kayu/bambu 4 tiang, lantai panggung, atap limas.",
        ),
        make_zone(
            "kandang_ayam", "KA1 Kandang Ayam Panggung", "kandang_ayam",
            74.6, 67.8, 79.6, 70.8, height_m=2.65, elev_m=0.65, facing="S", layer="toko",
            note="Kandang panggung kawat ram & atap asbes miring.",
        ),
        make_zone(
            "area_umbaran", "KA1-UM Umbaran / Sekam Ayam", "umbaran",
            74.2, 70.8, 79.8, 72.7, height_m=0.0, elev_m=0.0, facing="S", layer="toko",
            note="Tanah/sekam berpagar bambu di depan kandang ayam.",
        ),
        make_zone(
            "sumur_kran", "S1 Sumur Cincin & Kran", "sumur",
            77.2, 73.4, 79.2, 75.2, height_m=0.9, elev_m=0.0, facing="W", layer="toko",
            note="Sumur cincin + bak/kran cuci.",
        ),
        make_zone(
            "jemuran", "JM1 Jemuran Pakaian", "jemuran",
            71.9, 72.8, 73.9, 73.8, height_m=1.5, elev_m=0.0, facing="N", layer="toko",
            note="Tali/rak jemuran di antara gazebo & kandang ayam.",
        ),
        make_zone(
            "pagar_besi_hitam", "PG1 Pagar Besi Hitam (Pintu Samping)", "pintu",
            63.9, 71.8, 64.6, 75.8, height_m=1.65, elev_m=0.0, facing="W", layer="toko",
            note="Pagar besi hitam & pintu samping dari Gang Masjid menuju pekarangan belakang (gazebo & kandang ayam, Street View #4).",
        ),
        make_zone(
            "pohon_pisang", "PH1 Rumpun Pisang", "pohon",
            66.3, 66.3, 68.1, 68.0, height_m=3.5, elev_m=0.0, facing="N", layer="toko",
        ),
        make_zone(
            "pohon_mangga", "PH2 Pohon Mangga", "pohon",
            71.5, 66.5, 74.3, 69.3, height_m=5.2, elev_m=0.0, facing="N", layer="toko",
        ),
        make_zone(
            "pohon_kelapa", "PH3 Pohon Kelapa", "pohon",
            79.6, 73.4, 82.0, 75.8, height_m=7.8, elev_m=0.0, facing="N", layer="toko",
        ),
        # ---- KONTEKS SEKITAR (PATOKAN VISUAL) ----
        make_zone(
            "sdn_cimpon_ref", "SDN Cimpon (Patokan)", "masjid",
            -28.2, -28.0, 0.57, 28.57, height_m=4.0, elev_m=0.65, facing="E", layer="konteks",
            color="#06b6d4", build_mode="exterior_only",
            note="Patokan posisi sekolah (tidak diubah di editor ini).",
        ),
        make_zone(
            "masjid_darussalam", "Masjid Darussalam (Patokan)", "masjid",
            47.5, 37.5, 63.5, 56.5, height_m=11.3, elev_m=0.60, facing="E", layer="konteks",
            note="Patokan posisi masjid asli (+7.5° di satelit).",
        ),
        make_zone(
            "mie_ayam_merapi", "Mie Ayam & Bakso Merapi 2", "tetangga",
            34.0, 78.5, 55.5, 94.0, height_m=3.6, elev_m=0.55, facing="S", layer="konteks",
            note="Tetangga barat Gang Masjid.",
        ),
        make_zone(
            "nana_pancing", "Nana Pancing", "tetangga",
            90.0, 80.5, 106.0, 94.5, height_m=3.6, elev_m=0.55, facing="S", layer="konteks",
            note="Tetangga timur Toko Mbak Sati.",
        ),
        make_zone(
            "toko_putra_cell", "toko putra Cell", "tetangga",
            106.5, 83.0, 122.0, 94.5, height_m=3.5, elev_m=0.55, facing="S", layer="konteks",
            note="Timur Nana Pancing di utara Jl. Samas Kretek.",
        ),
        make_zone(
            "rumah_messi", "Rumah messi / Sudut Barat", "tetangga",
            -31.0, 76.5, -5.0, 93.5, height_m=3.8, elev_m=0.55, facing="S", layer="konteks",
            note="Klaster sudut barat pertigaan Jalan Depan x Jl. Samas Kretek.",
        ),
    ]


def build_payload(zones: list[dict[str, Any]], meta: dict[str, Any]) -> dict[str, Any]:
    spm = meta["studs_per_meter"]
    out_zones: list[dict[str, Any]] = []
    for z in zones:
        x1, x2 = sorted((z["rect_m"][0], z["rect_m"][2]))
        z1, z2 = sorted((z["rect_m"][1], z["rect_m"][3]))
        w, d = x2 - x1, z2 - z1
        item = dict(z)
        item["rect_m"] = [round(x1, 2), round(z1, 2), round(x2, 2), round(z2, 2)]
        item["meters"] = {
            "x_min": round(x1, 2),
            "z_min": round(z1, 2),
            "x_max": round(x2, 2),
            "z_max": round(z2, 2),
            "width_m": round(w, 2),
            "depth_m": round(d, 2),
            "center_x_m": round((x1 + x2) / 2.0, 2),
            "center_z_m": round((z1 + z2) / 2.0, 2),
        }
        item["studs"] = {
            "scale": spm,
            "x_min": round(x1 * spm, 2),
            "z_min": round(z1 * spm, 2),
            "x_max": round(x2 * spm, 2),
            "z_max": round(z2 * spm, 2),
            "width_st": round(w * spm, 2),
            "depth_st": round(d * spm, 2),
            "height_st": round(float(z.get("height_m", 0.0)) * spm, 2),
        }
        out_zones.append(item)

    return {
        "schema_version": 1,
        "title": "Denah Toko Mbak Sati Editable (Pra-ACC Roblox)",
        "status": "draft_editable_before_roblox",
        "scale": {
            "status": meta["scale_status"],
            "studs_per_meter": spm,
            "new_sat_pixels_per_meter_x": round(meta["ppm_x"], 5),
            "new_sat_pixels_per_meter_z": round(meta["ppm_z"], 5),
        },
        "source_image": meta["image_path"],
        "extent_meters": meta["extent_m"],
        "red_circle_meters": meta["red_circle_m"],
        "access_routes": [
            {
                "id": "akses_1_sd_jl_samas",
                "name": "Jalur 1 (Utama): SDN Cimpon -> Jalan Depan -> Jl. Samas Kretek -> Kios Toko Mbak Sati (K1–K3)",
                "waypoints_m": [[2.85, 0.0], [2.85, 99.0], [69.4, 99.0], [69.4, 92.8]],
                "color": "#facc15",
            },
            {
                "id": "akses_2_masjid_gang",
                "name": "Jalur 2 (Pintas): Masjid Darussalam -> Gang Masjid -> Pagar Besi Hitam (PG1)",
                "waypoints_m": [[60.5, 55.5], [61.95, 55.5], [61.95, 73.8], [64.0, 73.8]],
                "color": "#22d3ee",
            },
            {
                "id": "akses_2b_gang_ke_kios",
                "name": "Jalur 2B: Gang Masjid -> Pertigaan Jl. Samas -> Depan Kios",
                "waypoints_m": [[61.95, 73.8], [61.95, 99.0], [69.4, 99.0]],
                "color": "#22d3ee",
            },
        ],
        "zones": out_zones,
    }


def _hex_to_rgba(color: str, alpha: int) -> tuple[int, int, int, int]:
    c = color.lstrip("#")
    if len(c) != 6:
        return (234, 88, 12, alpha)
    return (int(c[0:2], 16), int(c[2:4], 16), int(c[4:6], 16), alpha)


def _load_font(size: int) -> ImageFont.ImageFont:
    for name in ("arialbd.ttf", "arial.ttf", "DejaVuSans-Bold.ttf", "DejaVuSans.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            continue
    return ImageFont.load_default()


def _zone_draw_rank(z: dict[str, Any]) -> tuple[int, int]:
    layer_rank = {"jalan": 0, "konteks": 1, "toko": 2}.get(z.get("layer", "toko"), 2)
    cat = z.get("category", "")
    mode = z.get("build_mode", "")
    if cat in ("latar", "umbaran", "parkir", "jalan_raya", "gang", "selokan") or mode == "ground":
        sub = 0
    elif cat == "gazebo":
        sub = 2
    elif mode == "open_roof":
        sub = 1
    elif mode == "structure" or cat in ("teh_idaman", "lincak", "papan_nama", "pohon", "sumur", "jemuran", "pintu", "kandang_ayam"):
        sub = 3
    else:
        sub = 2
    return (layer_rank, sub)


def _format_zone_label_lines(z: dict[str, Any], bw_px: float, bh_px: float, *, zoomed: bool, show_dims: bool) -> list[str]:
    """Build clean, non-truncated label lines tuned for zoomed vs overview maps."""
    zid = z.get("id", "")
    raw_lbl = z.get("label", zid).split(" (")[0]
    m = z["meters"]
    dim_str = f"{m['width_m']:.1f}×{m['depth_m']:.1f}m"

    if not zoomed:
        # Compact overview map: show crisp short identifiers for key zones
        overview_skip = {
            "latar_belakang", "papan_nama", "aframe_teh_idaman", "lincak_bambu",
            "kanopi_teh_idaman", "kanopi_samping_barat", "selokan_barat",
            "apron_parkir", "teras_kanopi", "teras_belakang", "rak_puri_laundry",
            "pohon_pisang", "pohon_kelapa", "jemuran", "sumur_kran", "pagar_besi_hitam",
            "area_umbaran", "pohon_mangga",
        }
        if zid in overview_skip:
            return []
        overview_map = {
            "kios_1": ["K1"],
            "kios_2": ["K2"],
            "kios_3": ["K3"],
            "kios_4": ["K4"],
            "kios_5": ["K5"],
            "kios_6": ["K6"],
            "booth_teh_idaman": ["TI1"],
            "jalan_depan_selatan": ["Jl. Depan SD"],
            "gang_masjid": ["Gang Masjid"],
            "jl_samas_kretek": ["Jl. Samas Kretek", dim_str] if show_dims else ["Jl. Samas Kretek"],
            "rumah_utama": ["R1", dim_str] if show_dims else ["R1"],
            "sayap_timur": ["R2", dim_str] if show_dims else ["R2"],
            "gazebo": ["G1"],
            "kandang_ayam": ["KA1"],
        }
        if zid in overview_map:
            return overview_map[zid]
        if bw_px < 55:
            return [raw_lbl.split(" ")[0]] if " " in raw_lbl else [raw_lbl[:6]]
        short = raw_lbl if len(raw_lbl) <= 26 else raw_lbl[:25] + "…"
        return [short, dim_str] if (show_dims and bw_px >= 90 and bh_px >= 34) else [short]

    # Zoomed Toko view: full clarity on all 6 doors + Teh Idaman + props
    zoom_map: dict[str, list[str]] = {
        "kios_1": ["K1", "Sati 1*", dim_str] if show_dims else ["K1", "Sati 1*"],
        "kios_2": ["K2", "Sati 2*", dim_str] if show_dims else ["K2", "Sati 2*"],
        "kios_3": ["K3", "Sati 3*", dim_str] if show_dims else ["K3", "Sati 3*"],
        "kios_4": ["K4", "Gudang", dim_str] if show_dims else ["K4", "Gudang"],
        "kios_5": ["K5", "P. Laundry", dim_str] if show_dims else ["K5", "P. Laundry"],
        "kios_6": ["K6", "ex. Drh", dim_str] if show_dims else ["K6", "ex. Drh"],
        "booth_teh_idaman": ["TI1", "Teh Idaman"],
        "aframe_teh_idaman": ["TI-A"],
        "kanopi_teh_idaman": ["TI-K Kanopi Hitam"],
        "lincak_bambu": ["LC1"],
        "rak_puri_laundry": ["PL-R Rak Laundry", dim_str] if show_dims else ["PL-R Rak Laundry"],
        "teras_kanopi": [f"T1 Kanopi 6 Kios ({dim_str})"] if show_dims else ["T1 Kanopi 6 Kios"],
        "apron_parkir": [f"AP1 Pelataran Beton ({dim_str})"] if show_dims else ["AP1 Pelataran Beton"],
        "selokan_barat": ["SL1"],
        "kanopi_samping_barat": ["KS1"],
        "pagar_besi_hitam": ["PG1"],
        "kandang_ayam": ["KA1 Kandang Ayam", dim_str] if show_dims else ["KA1 Kandang Ayam"],
        "area_umbaran": ["KA1-UM Umbaran", dim_str] if show_dims else ["KA1-UM Umbaran"],
        "gang_masjid": ["Gang Masjid", dim_str] if show_dims else ["Gang Masjid"],
        "jl_samas_kretek": ["Jl. Samas Kretek", dim_str] if show_dims else ["Jl. Samas Kretek"],
        "papan_nama": ["SN1"],
    }
    if zid in zoom_map:
        return zoom_map[zid]
    if z.get("category") == "latar":
        return []
    if bw_px < 95 and " " in raw_lbl:
        code = raw_lbl.split(" ")[0]
        return [code, dim_str] if (show_dims and bw_px >= 68 and bh_px >= 42) else [code]
    short = raw_lbl if len(raw_lbl) <= 22 else raw_lbl[:21] + "…"
    return [short, dim_str] if (show_dims and bw_px >= 75 and bh_px >= 34) else [short]


def _rects_overlap(a: tuple[float, float, float, float], b: tuple[float, float, float, float], pad: float = 2.0) -> bool:
    return not (a[2] + pad <= b[0] or a[0] >= b[2] + pad or a[3] + pad <= b[1] or a[1] >= b[3] + pad)


def render_annotated_image(
    base_img: Image.Image,
    payload: dict[str, Any],
    meta: dict[str, Any],
    crop_m: tuple[float, float, float, float],
    *,
    show_labels: bool = True,
    show_dims: bool = True,
    show_routes: bool = True,
    show_context: bool = True,
    show_red_circle: bool = True,
    show_zone_legend: bool = False,
    alpha_pct: float = 0.45,
    scale_out: int = 3,
    title: str = "",
) -> Image.Image:
    """Render a crisp upscaled annotated PNG over a meter-crop of the satellite image."""
    cx1, cz1, cx2, cz2 = crop_m
    px1, py1 = m_to_px(cx1, cz1, meta)
    px2, py2 = m_to_px(cx2, cz2, meta)
    ix1 = max(0, int(round(px1)))
    iy1 = max(0, int(round(py1)))
    ix2 = min(base_img.width, int(round(px2)))
    iy2 = min(base_img.height, int(round(py2)))
    crop = base_img.crop((ix1, iy1, ix2, iy2)).convert("RGBA")
    out_w, out_h = crop.width * scale_out, crop.height * scale_out
    crop = crop.resize((out_w, out_h), Image.Resampling.BICUBIC)
    ppm_out = meta["ppm_x"] * scale_out
    zoomed = ppm_out >= 18.0

    header_h = 48 if title else 0
    legend_h = 48 if show_zone_legend else 0
    footer_h = (58 if show_routes else 0) + legend_h
    canvas = Image.new("RGBA", (out_w, header_h + out_h + footer_h), (15, 23, 42, 255))
    canvas.paste(crop, (0, header_h))

    def world_to_out(xm: float, zm: float) -> tuple[float, float]:
        ux, uy = m_to_px(xm, zm, meta)
        return ((ux - ix1) * scale_out, header_h + (uy - iy1) * scale_out)

    overlay = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay, "RGBA")
    if zoomed:
        font_lbl = _load_font(max(12, min(16, out_w // 70)))
        font_sub = _load_font(max(11, min(13, out_w // 86)))
        font_dim = _load_font(max(10, min(12, out_w // 95)))
        font_title = _load_font(max(15, min(22, out_w // 48)))
        font_leg = _load_font(max(11, min(14, out_w // 78)))
    else:
        font_lbl = _load_font(max(10, min(13, out_w // 108)))
        font_sub = _load_font(max(9, min(11, out_w // 128)))
        font_dim = _load_font(max(9, min(11, out_w // 132)))
        font_title = _load_font(max(14, min(20, out_w // 70)))
        font_leg = _load_font(max(10, min(14, out_w // 98)))

    # Grid lines every 5 m
    gx = int(cx1 // 5) * 5
    while gx <= cx2:
        ox, _ = world_to_out(gx, cz1)
        if 0 <= ox <= out_w:
            draw.line([(ox, header_h), (ox, header_h + out_h)], fill=(255, 255, 255, 42), width=1)
            if ox >= 42:
                draw.text((ox + 2, header_h + 3), f"{gx}m", fill=(255, 255, 255, 200), font=font_dim)
        gx += 5
    gz = int(cz1 // 5) * 5
    while gz <= cz2:
        _, oy = world_to_out(cx1, gz)
        if header_h + 18 <= oy <= header_h + out_h - 14:
            draw.line([(0, oy), (out_w, oy)], fill=(255, 255, 255, 42), width=1)
            draw.text((3, oy + 2), f"Z{gz}", fill=(255, 255, 255, 200), font=font_dim)
        gz += 5

    # Red circle reference bbox
    if show_red_circle:
        rc = meta["red_circle_m"]
        rx1, ry1 = world_to_out(rc["x_min"], rc["z_min"])
        rx2, ry2 = world_to_out(rc["x_max"], rc["z_max"])
        draw.rectangle([rx1, ry1, rx2, ry2], outline=(239, 68, 68, 225), width=max(2, scale_out // 3))

    # Draw order: jalan -> konteks -> toko(ground -> open_roof -> interior -> structure)
    zones_sorted = sorted(payload["zones"], key=_zone_draw_rank)
    fill_alpha = max(25, min(210, int(255 * alpha_pct)))

    # Collect label specs with priority (higher priority placed first)
    label_specs: list[tuple[int, dict[str, Any], float, float, float, float, list[str]]] = []
    priority_by_id = {
        "kios_1": 100, "kios_2": 100, "kios_3": 100, "kios_4": 100, "kios_5": 100, "kios_6": 100,
        "booth_teh_idaman": 96, "rak_puri_laundry": 92, "jl_samas_kretek": 90, "gang_masjid": 89,
        "jalan_depan_selatan": 88, "lincak_bambu": 86, "aframe_teh_idaman": 84, "pagar_besi_hitam": 83,
        "selokan_barat": 80, "kanopi_samping_barat": 79, "papan_nama": 78,
        "rumah_utama": 76, "sayap_timur": 75, "gazebo": 74, "kandang_ayam": 73,
        "teras_kanopi": 70, "apron_parkir": 69, "kanopi_teh_idaman": 68,
        "teras_belakang": 66, "sumur_kran": 64, "jemuran": 63, "area_umbaran": 62,
    }

    for z in zones_sorted:
        if z.get("layer") == "konteks" and not show_context:
            continue
        x1, z1, x2, z2 = z["rect_m"]
        if x2 < cx1 or x1 > cx2 or z2 < cz1 or z1 > cz2:
            continue
        ox1, oy1 = world_to_out(x1, z1)
        ox2, oy2 = world_to_out(x2, z2)
        ox1_c, oy1_c = max(0.0, ox1), max(float(header_h), oy1)
        ox2_c, oy2_c = min(float(out_w), ox2), min(float(header_h + out_h), oy2)
        col = z.get("color", "#ea580c")
        zid = z.get("id", "")
        is_ground = z.get("build_mode") == "ground"
        is_open = z.get("build_mode") == "open_roof" and z.get("category") != "gazebo"

        if zid == "kanopi_teh_idaman":
            fa = 48
            ol_w = max(2, scale_out // 2)
        elif is_ground:
            fa = int(fill_alpha * 0.72)
            ol_w = max(1, scale_out // 4)
        elif is_open:
            fa = int(fill_alpha * 0.52)
            ol_w = max(2, scale_out // 3)
        elif z.get("layer") == "konteks":
            fa = int(fill_alpha * 0.62)
            ol_w = max(2, scale_out // 3)
        else:
            fa = int(min(220, fill_alpha * 1.18)) if zid.startswith("kios_") or zid in ("booth_teh_idaman", "rak_puri_laundry", "lincak_bambu") else fill_alpha
            ol_w = max(2, scale_out // 3)

        draw.rectangle(
            [ox1_c, oy1_c, ox2_c, oy2_c],
            fill=_hex_to_rgba(col, fa),
            outline=_hex_to_rgba(col, 250),
            width=ol_w,
        )

        # Draw crisp door-divider bar along southern frontage of K1-K6 for visual clarity
        if zid.startswith("kios_") and zoomed:
            draw.line([(ox1_c + 2, oy2_c - 2), (ox2_c - 2, oy2_c - 2)], fill=(15, 23, 42, 235), width=max(3, scale_out // 2))

        if show_labels:
            if z.get("layer") == "konteks" and zoomed and (ox2_c - ox1_c) < 60:
                continue
            lines = _format_zone_label_lines(z, ox2_c - ox1_c, oy2_c - oy1_c, zoomed=zoomed, show_dims=show_dims)
            if lines:
                prio = priority_by_id.get(zid, 55 if z.get("layer") == "toko" else 40)
                label_specs.append((prio, z, ox1_c, oy1_c, ox2_c, oy2_c, lines))

    # Access routes highlight (2 roads to Toko Mbak Sati)
    if show_routes:
        for rt in payload.get("access_routes", []):
            pts = [world_to_out(wx, wz) for wx, wz in rt["waypoints_m"]]
            rc = _hex_to_rgba(rt["color"], 245)
            w_line = max(3, int(scale_out * (0.95 if zoomed else 1.45)))
            draw.line(pts, fill=(15, 23, 42, 225), width=w_line + 4, joint="curve")
            draw.line(pts, fill=rc, width=w_line, joint="curve")
            if len(pts) >= 2:
                (ax0, ay0), (ax1, ay1) = pts[-2], pts[-1]
                dx, dy = ax1 - ax0, ay1 - ay0
                ln = max(1.0, (dx * dx + dy * dy) ** 0.5)
                ux, uy = dx / ln, dy / ln
                px_, py_ = -uy, ux
                sz = max(9, int(scale_out * (2.6 if zoomed else 3.8)))
                tri = [
                    (ax1, ay1),
                    (ax1 - ux * sz + px_ * sz * 0.55, ay1 - uy * sz + py_ * sz * 0.55),
                    (ax1 - ux * sz - px_ * sz * 0.55, ay1 - uy * sz - py_ * sz * 0.55),
                ]
                draw.polygon(tri, fill=rc, outline=(15, 23, 42, 255))

    # Anchor overrides in zoomed view so thin/overlapping strips stay completely clean
    def _preferred_anchor(zid: str, ox1_c: float, oy1_c: float, ox2_c: float, oy2_c: float) -> tuple[float, float, bool]:
        cx_t, cy_t = (ox1_c + ox2_c) / 2.0, (oy1_c + oy2_c) / 2.0
        if not zoomed:
            if zid == "jl_samas_kretek":
                return (world_to_out(34.0, 99.0)[0], cy_t, False)
            if zid == "gang_masjid":
                return (cx_t, world_to_out(61.95, 76.0)[1], False)
            if zid == "jalan_depan_selatan":
                return (cx_t, world_to_out(2.85, 42.0)[1], False)
            return (cx_t, cy_t, False)
        # Zoomed Toko preview custom anchors (zero overlap between K1-K6, TI1, PL-R, T1, AP1, LC1, SL1, KS1, PG1)
        if zid == "jl_samas_kretek":
            return (world_to_out(74.8, 99.2)[0], world_to_out(74.8, 99.2)[1], False)
        if zid == "gang_masjid":
            return (world_to_out(61.95, 83.0)[0], world_to_out(61.95, 83.0)[1], False)
        if zid == "teras_kanopi":
            return (world_to_out(76.2, 92.1)[0], cy_t, False)
        if zid == "apron_parkir":
            return (world_to_out(72.6, 94.15)[0], cy_t, False)
        if zid == "kanopi_teh_idaman":
            return (world_to_out(65.8, 96.15)[0], world_to_out(65.8, 96.15)[1], True)
        if zid == "papan_nama":
            return (world_to_out(69.8, 92.55)[0], world_to_out(69.8, 92.55)[1] - 2, True)
        if zid == "booth_teh_idaman":
            return (world_to_out(65.3, 94.05)[0], world_to_out(65.3, 94.05)[1], False)
        if zid == "aframe_teh_idaman":
            return (world_to_out(68.25, 95.35)[0], world_to_out(68.25, 95.35)[1], True)
        if zid == "lincak_bambu":
            return (world_to_out(58.4, 92.1)[0], world_to_out(58.4, 92.1)[1], True)
        if zid == "selokan_barat":
            return (world_to_out(58.4, 86.2)[0], world_to_out(58.4, 86.2)[1], True)
        if zid == "kanopi_samping_barat":
            return (world_to_out(58.4, 78.6)[0], world_to_out(58.4, 78.6)[1], True)
        if zid == "pagar_besi_hitam":
            return (world_to_out(58.4, 73.8)[0], world_to_out(58.4, 73.8)[1], True)
        if zid == "rak_puri_laundry":
            return (cx_t, cy_t, False)
        return (cx_t, cy_t, False)

    # Greedy collision-free label placement (2-pass: leader lines UNDER pills)
    placed_boxes: list[tuple[float, float, float, float]] = []
    draw_queue: list[tuple[dict[str, Any], tuple[float, float, float, float], list[tuple[int, int, ImageFont.ImageFont, str]], float, float, int, int, bool, float, float]] = []
    label_specs.sort(key=lambda t: (-t[0], t[2]))
    for _prio, z, ox1_c, oy1_c, ox2_c, oy2_c, lines in label_specs:
        zid = z.get("id", "")
        line_fonts = [font_lbl] + [font_sub if i == 1 else font_dim for i in range(1, len(lines))]
        if not zoomed and zid.startswith("kios_"):
            line_fonts = [font_sub]
        elif zoomed and zid == "booth_teh_idaman":
            line_fonts = [font_lbl, font_dim]
        sizes = []
        for ln_txt, fnt in zip(lines, line_fonts):
            bb = draw.textbbox((0, 0), ln_txt, font=fnt)
            sizes.append((bb[2] - bb[0], bb[3] - bb[1], fnt, ln_txt))
        pad_x = 4 if (not zoomed and zid.startswith("kios_")) else (5 if zid == "booth_teh_idaman" else 6)
        pad_y = 2 if (not zoomed and zid.startswith("kios_")) else 4
        line_gap = 2
        tw_box = max(s[0] for s in sizes) + pad_x * 2
        th_box = sum(s[1] for s in sizes) + line_gap * (len(sizes) - 1) + pad_y * 2

        ax, ay, use_leader = _preferred_anchor(zid, ox1_c, oy1_c, ox2_c, oy2_c)
        orig_cx, orig_cy = (ox1_c + ox2_c) / 2.0, (oy1_c + oy2_c) / 2.0
        if zid == "kanopi_teh_idaman" and zoomed:
            orig_cx, orig_cy = world_to_out(65.8, 95.2)

        # Candidate offsets: try preferred anchor first, then small vertical/horizontal nudges
        if use_leader or zid.startswith("kios_"):
            offsets = [(0.0, 0.0), (0.0, -th_box - 2), (0.0, th_box + 2)]
        else:
            offsets = [
                (0.0, 0.0),
                (0.0, -(th_box * 0.75 + 4)),
                (0.0, (th_box * 0.75 + 4)),
                (-(tw_box * 0.65), 0.0),
                ((tw_box * 0.65), 0.0),
                (0.0, -(th_box * 1.45 + 6)),
                (0.0, (th_box * 1.45 + 6)),
            ]

        chosen_box: tuple[float, float, float, float] | None = None
        for dx, dy in offsets:
            lx1 = max(2.0, min(out_w - tw_box - 2.0, ax + dx - tw_box / 2.0))
            ly1 = max(header_h + 2.0, min(header_h + out_h - th_box - 2.0, ay + dy - th_box / 2.0))
            cand = (lx1, ly1, lx1 + tw_box, ly1 + th_box)
            if not any(_rects_overlap(cand, pb, pad=2.0) for pb in placed_boxes):
                chosen_box = cand
                break
        if chosen_box is None:
            # Skip non-critical colliding labels on overview; force K1-K6 & TI1
            if zoomed and zid in ("kios_1", "kios_2", "kios_3", "kios_4", "kios_5", "kios_6", "booth_teh_idaman", "rak_puri_laundry"):
                lx1 = max(2.0, min(out_w - tw_box - 2.0, ax - tw_box / 2.0))
                ly1 = max(header_h + 2.0, min(header_h + out_h - th_box - 2.0, ay - th_box / 2.0))
                chosen_box = (lx1, ly1, lx1 + tw_box, ly1 + th_box)
            else:
                continue

        placed_boxes.append(chosen_box)
        draw_queue.append((z, chosen_box, sizes, tw_box, th_box, pad_y, line_gap, use_leader, orig_cx, orig_cy))

    # Pass 1: leader lines & target dots underneath all pills
    for z, chosen_box, _sizes, _tw_box, _th_box, _pad_y, _line_gap, use_leader, orig_cx, orig_cy in draw_queue:
        if not use_leader:
            continue
        lx1, ly1, lx2, ly2 = chosen_box
        bcx = (lx1 + lx2) / 2.0
        bcy = (ly1 + ly2) / 2.0
        sx_edge = lx2 if bcx < orig_cx - 12 else (lx1 if bcx > orig_cx + 12 else bcx)
        sy_edge = ly1 if bcy > orig_cy + 12 else (ly2 if bcy < orig_cy - 12 else bcy)
        draw.line([(sx_edge, sy_edge), (orig_cx, orig_cy)], fill=(15, 23, 42, 230), width=4)
        draw.line([(sx_edge, sy_edge), (orig_cx, orig_cy)], fill=(255, 255, 255, 235), width=2)
        draw.ellipse([orig_cx - 3, orig_cy - 3, orig_cx + 3, orig_cy + 3], fill=_hex_to_rgba(z.get("color", "#ffffff"), 255), outline=(15, 23, 42, 255))

    # Pass 2: crisp pills & text on top
    for z, chosen_box, sizes, tw_box, _th_box, pad_y, line_gap, use_leader, _orig_cx, _orig_cy in draw_queue:
        zid = z.get("id", "")
        lx1, ly1, lx2, ly2 = chosen_box
        border_col = _hex_to_rgba(z.get("color", "#94a3b8"), 230) if (zoomed and (zid.startswith("kios_") or use_leader or zid in ("booth_teh_idaman", "rak_puri_laundry"))) else None
        draw.rounded_rectangle([lx1, ly1, lx2, ly2], radius=4, fill=(15, 23, 42, 226), outline=border_col, width=2 if border_col else 1)
        cy_cur = ly1 + pad_y
        for idx_l, (tw, th, fnt, ln_txt) in enumerate(sizes):
            txt_col = (255, 255, 255, 255) if idx_l == 0 else (226, 232, 240, 240)
            draw.text((lx1 + (tw_box - tw) / 2.0, cy_cur - 1), ln_txt, fill=txt_col, font=fnt)
            cy_cur += th + line_gap

    if title:
        draw.rectangle([0, 0, out_w, header_h], fill=(15, 23, 42, 255))
        draw.text((14, (header_h - 20) // 2), title, fill=(255, 255, 255, 255), font=font_title)

    fy = header_h + out_h
    if show_routes:
        draw.rectangle([0, fy, out_w, fy + 58], fill=(15, 23, 42, 255))
        draw.line([(14, fy + 18), (44, fy + 18)], fill=(250, 204, 21, 255), width=4)
        draw.text((54, fy + 10), "Jalur 1 (Utama): SDN Cimpon -> Jl. Depan -> Jl. Samas Kretek -> Depan K1–K3", fill=(254, 240, 138, 255), font=font_leg)
        draw.line([(14, fy + 40), (44, fy + 40)], fill=(34, 211, 238, 255), width=4)
        draw.text((54, fy + 32), "Jalur 2 (Pintas): Masjid Darussalam -> Gang Masjid -> PG1 Pagar Besi Hitam / Jl. Samas", fill=(165, 243, 252, 255), font=font_leg)
        fy += 58

    if show_zone_legend:
        draw.rectangle([0, fy, out_w, fy + legend_h], fill=(30, 41, 59, 255))
        swatches = [
            ("#f8fafc", "K1–K3* Toko Mbak Sati (terhubung di dalam)"),
            ("#ea580c", "K4 Gudang"),
            ("#facc15", "K5 Puri Laundry"),
            ("#9f1239", "K6 ex. Drh. Septi"),
            ("#16a34a", "TI1 Teh Idaman"),
            ("#ca8a04", "LC1 Lincak"),
            ("#0284c7", "SL1 Selokan"),
            ("#14b8a6", "PG1 Pagar Besi Hitam"),
        ]
        sx, sy = 14, fy + 7
        for col_hex, txt in swatches:
            tw_sw = draw.textbbox((0, 0), txt, font=font_dim)[2]
            if sx + tw_sw + 30 > out_w - 10:
                sx = 14
                sy += 21
            draw.rectangle([sx, sy + 2, sx + 12, sy + 14], fill=_hex_to_rgba(col_hex, 255), outline=(255, 255, 255, 200))
            draw.text((sx + 17, sy), txt, fill=(241, 245, 249, 255), font=font_dim)
            sx += tw_sw + 32

    return Image.alpha_composite(canvas, overlay).convert("RGB")


class TokoSatiEditorApp:
    """Interactive Tkinter + Pillow floorplan editor for Toko Mbak Sati."""

    def __init__(self, root: tk.Tk, json_path: Path) -> None:
        self.root = root
        self.json_path = json_path
        self.meta = load_meta()
        self.spm = self.meta["studs_per_meter"]
        self.base_img = Image.open(self.meta["image_path"]).convert("RGBA")

        if json_path.exists():
            data = json.loads(json_path.read_text(encoding="utf-8"))
            self.zones: list[dict[str, Any]] = data.get("zones", make_starter_zones())
            self.access_routes: list[dict[str, Any]] = data.get("access_routes", build_payload([], self.meta)["access_routes"])
        else:
            self.zones = make_starter_zones()
            self.access_routes = build_payload([], self.meta)["access_routes"]

        self.undo_stack: list[list[dict[str, Any]]] = []
        self.selected_idx: int | None = None
        self.tool = tk.StringVar(value="select")
        self.show_labels = tk.BooleanVar(value=True)
        self.show_dims = tk.BooleanVar(value=True)
        self.show_routes = tk.BooleanVar(value=True)
        self.show_context = tk.BooleanVar(value=True)
        self.show_red_circle = tk.BooleanVar(value=True)
        self.alpha_var = tk.DoubleVar(value=0.45)

        self.zoom = 2.8
        self.pan_x = 0.0
        self.pan_y = 0.0
        self._drag_mode: str | None = None
        self._drag_start = (0.0, 0.0)
        self._orig_rect: list[float] | None = None
        self._draw_start_m: tuple[float, float] | None = None
        self._temp_rect_m: list[float] | None = None
        self._tk_img: ImageTk.PhotoImage | None = None

        self.root.title("Editor Denah Toko Mbak Sati + 2 Jalan Akses (Pra-ACC Roblox)")
        self.root.geometry("1420x860")
        self._build_ui()
        self._zoom_to_meters(54.5, 62.0, 86.5, 103.0)
        self._refresh_list()
        self._redraw()

    def _build_ui(self) -> None:
        tb = ttk.Frame(self.root, padding=5)
        tb.pack(side=tk.TOP, fill=tk.X)

        for val, lbl in [("select", "Pilih/Geser"), ("draw", "Gambar Kotak")]:
            ttk.Radiobutton(tb, text=lbl, value=val, variable=self.tool).pack(side=tk.LEFT, padx=3)
        ttk.Separator(tb, orient=tk.VERTICAL).pack(side=tk.LEFT, fill=tk.Y, padx=6)
        ttk.Button(tb, text="Zoom Toko", command=lambda: self._zoom_to_meters(54.5, 62.0, 86.5, 103.0)).pack(side=tk.LEFT, padx=2)
        ttk.Button(tb, text="Zoom 2 Jalan", command=lambda: self._zoom_to_meters(-34.0, -5.0, 129.0, 103.0)).pack(side=tk.LEFT, padx=2)
        ttk.Separator(tb, orient=tk.VERTICAL).pack(side=tk.LEFT, fill=tk.Y, padx=6)
        ttk.Button(tb, text="Duplikat", command=self._duplicate_selected).pack(side=tk.LEFT, padx=2)
        ttk.Button(tb, text="Hapus", command=self._delete_selected).pack(side=tk.LEFT, padx=2)
        ttk.Button(tb, text="Undo", command=self._undo).pack(side=tk.LEFT, padx=2)
        ttk.Separator(tb, orient=tk.VERTICAL).pack(side=tk.LEFT, fill=tk.Y, padx=6)
        ttk.Checkbutton(tb, text="Label", variable=self.show_labels, command=self._redraw).pack(side=tk.LEFT, padx=2)
        ttk.Checkbutton(tb, text="Ukuran", variable=self.show_dims, command=self._redraw).pack(side=tk.LEFT, padx=2)
        ttk.Checkbutton(tb, text="2 Jalan Akses", variable=self.show_routes, command=self._redraw).pack(side=tk.LEFT, padx=2)
        ttk.Checkbutton(tb, text="Konteks", variable=self.show_context, command=self._redraw).pack(side=tk.LEFT, padx=2)
        ttk.Checkbutton(tb, text="Lingk. Merah", variable=self.show_red_circle, command=self._redraw).pack(side=tk.LEFT, padx=2)
        ttk.Label(tb, text="Opasitas:").pack(side=tk.LEFT, padx=(8, 2))
        ttk.Scale(tb, from_=0.15, to=0.85, variable=self.alpha_var, length=80, command=lambda _v: self._redraw()).pack(side=tk.LEFT)
        ttk.Button(tb, text="Reset Awal", command=self._reset_starter).pack(side=tk.RIGHT, padx=2)
        ttk.Button(tb, text="Export PNG", command=self._export_png_dialog).pack(side=tk.RIGHT, padx=2)
        ttk.Button(tb, text="Simpan JSON (Ctrl+S)", command=self._save_json).pack(side=tk.RIGHT, padx=2)

        body = ttk.Frame(self.root)
        body.pack(side=tk.TOP, fill=tk.BOTH, expand=True)

        self.canvas = tk.Canvas(body, bg="#0f172a", highlightthickness=0)
        self.canvas.pack(side=tk.LEFT, fill=tk.BOTH, expand=True)

        sb = ttk.Frame(body, width=340, padding=8)
        sb.pack(side=tk.RIGHT, fill=tk.Y)
        sb.pack_propagate(False)

        ttk.Label(sb, text="Daftar Zona (Toko, Jalan, Konteks)", font=("Arial", 10, "bold")).pack(anchor=tk.W)
        lf = ttk.Frame(sb)
        lf.pack(fill=tk.BOTH, expand=True, pady=(4, 8))
        self.listbox = tk.Listbox(lf, font=("Consolas", 9), exportselection=False)
        scr = ttk.Scrollbar(lf, orient=tk.VERTICAL, command=self.listbox.yview)
        self.listbox.config(yscrollcommand=scr.set)
        self.listbox.pack(side=tk.LEFT, fill=tk.BOTH, expand=True)
        scr.pack(side=tk.RIGHT, fill=tk.Y)
        self.listbox.bind("<<ListboxSelect>>", self._on_list_select)

        prop = ttk.LabelFrame(sb, text="Properti Zona Terpilih", padding=6)
        prop.pack(fill=tk.X)
        self.v_label = tk.StringVar()
        self.v_cat = tk.StringVar()
        self.v_layer = tk.StringVar()
        self.v_facing = tk.StringVar()
        self.v_mode = tk.StringVar()
        self.v_h = tk.StringVar()
        self.v_elev = tk.StringVar()
        self.v_note = tk.StringVar()
        self.v_dims = tk.StringVar(value="-")

        rows = [
            ("Label", ttk.Entry(prop, textvariable=self.v_label)),
            ("Kategori", ttk.Combobox(prop, textvariable=self.v_cat, values=list(CATEGORIES.keys()), state="readonly")),
            ("Layer", ttk.Combobox(prop, textvariable=self.v_layer, values=LAYERS, state="readonly")),
            ("Hadap", ttk.Combobox(prop, textvariable=self.v_facing, values=FACINGS, state="readonly")),
            ("Mode", ttk.Combobox(prop, textvariable=self.v_mode, values=BUILD_MODES, state="readonly")),
            ("Tinggi (m)", ttk.Entry(prop, textvariable=self.v_h)),
            ("Elevasi (m)", ttk.Entry(prop, textvariable=self.v_elev)),
            ("Catatan", ttk.Entry(prop, textvariable=self.v_note)),
        ]
        for r, (lbl, widget) in enumerate(rows):
            ttk.Label(prop, text=lbl).grid(row=r, column=0, sticky=tk.W, pady=2)
            widget.grid(row=r, column=1, sticky=tk.EW, pady=2, padx=(6, 0))
        prop.columnconfigure(1, weight=1)

        btns = ttk.Frame(prop)
        btns.grid(row=len(rows), column=0, columnspan=2, sticky=tk.EW, pady=(6, 2))
        ttk.Button(btns, text="Terapkan", command=self._apply_props).pack(side=tk.LEFT, fill=tk.X, expand=True, padx=(0, 3))
        ttk.Button(btns, text="Warna...", command=self._pick_color).pack(side=tk.LEFT, fill=tk.X, expand=True, padx=(3, 0))

        ttk.Label(prop, textvariable=self.v_dims, font=("Consolas", 8), foreground="#334155", wraplength=300, justify=tk.LEFT).grid(
            row=len(rows) + 1, column=0, columnspan=2, sticky=tk.W, pady=(4, 0)
        )

        self.status = tk.StringVar(value=f"Skala: 1 m = {self.spm} studs  |  Drag kanan/tengah = geser peta, scroll = zoom")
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
        self.root.bind("<Delete>", lambda _e: self._delete_selected())

    def _zoom_to_meters(self, x1: float, z1: float, x2: float, z2: float) -> None:
        self.root.update_idletasks()
        cw = max(400, self.canvas.winfo_width() or 1060)
        ch = max(300, self.canvas.winfo_height() or 780)
        px1, py1 = m_to_px(x1, z1, self.meta)
        px2, py2 = m_to_px(x2, z2, self.meta)
        self.zoom = max(0.8, min(14.0, min(cw / max(10, px2 - px1), ch / max(10, py2 - py1))))
        cx_px, cy_px = (px1 + px2) / 2.0, (py1 + py2) / 2.0
        self.pan_x = cw / 2.0 - cx_px * self.zoom
        self.pan_y = ch / 2.0 - cy_px * self.zoom
        self._redraw()

    def _screen_to_img(self, sx: float, sy: float) -> tuple[float, float]:
        return ((sx - self.pan_x) / self.zoom, (sy - self.pan_y) / self.zoom)

    def _img_to_screen(self, ix: float, iy: float) -> tuple[float, float]:
        return (ix * self.zoom + self.pan_x, iy * self.zoom + self.pan_y)

    def _push_undo(self) -> None:
        self.undo_stack.append(copy.deepcopy(self.zones))
        if len(self.undo_stack) > 40:
            self.undo_stack.pop(0)

    def _undo(self) -> None:
        if not self.undo_stack:
            return
        self.zones = self.undo_stack.pop()
        self.selected_idx = None
        self._refresh_list()
        self._redraw()

    def _refresh_list(self) -> None:
        self.listbox.delete(0, tk.END)
        for z in self.zones:
            tag = z.get("layer", "toko").upper()[:5]
            self.listbox.insert(tk.END, f"[{tag}] {z['label']}")
        if self.selected_idx is not None and 0 <= self.selected_idx < len(self.zones):
            self.listbox.selection_set(self.selected_idx)
            self._fill_props(self.zones[self.selected_idx])

    def _fill_props(self, z: dict[str, Any]) -> None:
        self.v_label.set(z.get("label", ""))
        self.v_cat.set(z.get("category", "lainnya"))
        self.v_layer.set(z.get("layer", "toko"))
        self.v_facing.set(z.get("facing", "S"))
        self.v_mode.set(z.get("build_mode", "exterior_only"))
        self.v_h.set(str(z.get("height_m", 0.0)))
        self.v_elev.set(str(z.get("floor_elevation_m", 0.0)))
        self.v_note.set(z.get("note", ""))
        x1, z1, x2, z2 = z["rect_m"]
        w, d = abs(x2 - x1), abs(z2 - z1)
        self.v_dims.set(
            f"X: {x1:.2f}..{x2:.2f} m | Z: {z1:.2f}..{z2:.2f} m\n"
            f"Ukuran: {w:.2f}×{d:.2f} m  ({w*self.spm:.1f}×{d*self.spm:.1f} studs)"
        )

    def _on_list_select(self, _e: tk.Event) -> None:
        sel = self.listbox.curselection()
        if not sel:
            return
        self.selected_idx = int(sel[0])
        self._fill_props(self.zones[self.selected_idx])
        self._redraw()

    def _apply_props(self) -> None:
        if self.selected_idx is None:
            return
        self._push_undo()
        z = self.zones[self.selected_idx]
        z["label"] = self.v_label.get().strip() or z["id"]
        z["category"] = self.v_cat.get()
        z["layer"] = self.v_layer.get()
        z["facing"] = self.v_facing.get()
        z["build_mode"] = self.v_mode.get()
        z["note"] = self.v_note.get().strip()
        try:
            z["height_m"] = round(float(self.v_h.get()), 2)
            z["floor_elevation_m"] = round(float(self.v_elev.get()), 2)
        except ValueError:
            messagebox.showwarning("Input salah", "Tinggi dan Elevasi harus berupa angka.")
        self._refresh_list()
        self._redraw()

    def _pick_color(self) -> None:
        if self.selected_idx is None:
            return
        col = colorchooser.askcolor(color=self.zones[self.selected_idx].get("color", "#ea580c"))[1]
        if col:
            self._push_undo()
            self.zones[self.selected_idx]["color"] = col
            self._redraw()

    def _duplicate_selected(self) -> None:
        if self.selected_idx is None:
            return
        self._push_undo()
        src = copy.deepcopy(self.zones[self.selected_idx])
        src["id"] = f"{src['id']}_copy"
        src["label"] = f"{src['label']} (Copy)"
        x1, z1, x2, z2 = src["rect_m"]
        src["rect_m"] = [round(x1 + 1.0, 2), round(z1 + 1.0, 2), round(x2 + 1.0, 2), round(z2 + 1.0, 2)]
        self.zones.append(src)
        self.selected_idx = len(self.zones) - 1
        self._refresh_list()
        self._redraw()

    def _delete_selected(self) -> None:
        if self.selected_idx is None:
            return
        self._push_undo()
        self.zones.pop(self.selected_idx)
        self.selected_idx = None
        self.v_dims.set("-")
        self._refresh_list()
        self._redraw()

    def _reset_starter(self) -> None:
        if messagebox.askyesno("Reset", "Kembalikan semua zona ke posisi draft awal?"):
            self._push_undo()
            self.zones = make_starter_zones()
            self.selected_idx = None
            self._refresh_list()
            self._redraw()

    def _save_json(self) -> None:
        payload = build_payload(self.zones, self.meta)
        self.json_path.parent.mkdir(parents=True, exist_ok=True)
        self.json_path.write_text(json.dumps(payload, indent=2, ensure_ascii=False), encoding="utf-8")
        self.status.set(f"Tersimpan: {self.json_path} ({len(self.zones)} zona)")

    def _export_png_dialog(self) -> None:
        out = filedialog.asksaveasfilename(
            title="Simpan Export PNG",
            initialdir=str(DEFAULT_EXPORT_TOKO.parent),
            initialfile=DEFAULT_EXPORT_TOKO.name,
            defaultextension=".png",
            filetypes=[("PNG", "*.png")],
        )
        if not out:
            return
        payload = build_payload(self.zones, self.meta)
        im = render_annotated_image(
            self.base_img, payload, self.meta, (54.5, 62.0, 86.5, 103.0),
            show_labels=self.show_labels.get(), show_dims=self.show_dims.get(),
            show_routes=self.show_routes.get(), show_context=self.show_context.get(),
            show_red_circle=self.show_red_circle.get(), show_zone_legend=True,
            alpha_pct=self.alpha_var.get(),
            scale_out=8, title="Denah Editable Toko Mbak Sati (6 Kios + Teh Idaman) + 2 Jalan Akses",
        )
        im.save(out)
        self.status.set(f"PNG diekspor: {out}")

    def _hit_test(self, sx: float, sy: float) -> tuple[int | None, str]:
        if self.selected_idx is not None and 0 <= self.selected_idx < len(self.zones):
            z = self.zones[self.selected_idx]
            px1, py1 = self._img_to_screen(*m_to_px(z["rect_m"][0], z["rect_m"][1], self.meta))
            px2, py2 = self._img_to_screen(*m_to_px(z["rect_m"][2], z["rect_m"][3], self.meta))
            for code, hx, hy in [("nw", px1, py1), ("ne", px2, py1), ("sw", px1, py2), ("se", px2, py2)]:
                if abs(sx - hx) <= 8 and abs(sy - hy) <= 8:
                    return (self.selected_idx, code)
        ix, iy = self._screen_to_img(sx, sy)
        xm, zm = px_to_m(ix, iy, self.meta)
        for idx in range(len(self.zones) - 1, -1, -1):
            z = self.zones[idx]
            if z.get("layer") == "konteks" and not self.show_context.get():
                continue
            x1, z1, x2, z2 = z["rect_m"]
            if x1 <= xm <= x2 and z1 <= zm <= z2:
                return (idx, "move")
        return (None, "")

    def _on_left_down(self, e: tk.Event) -> None:
        if self.tool.get() == "draw":
            ix, iy = self._screen_to_img(e.x, e.y)
            self._draw_start_m = px_to_m(ix, iy, self.meta)
            self._drag_mode = "draw"
            return
        idx, mode = self._hit_test(e.x, e.y)
        self.selected_idx = idx
        self._drag_mode = mode if idx is not None else None
        self._drag_start = (e.x, e.y)
        if idx is not None:
            self._orig_rect = list(self.zones[idx]["rect_m"])
            self._push_undo()
            self._refresh_list()
        self._redraw()

    def _on_left_drag(self, e: tk.Event) -> None:
        if self._drag_mode == "draw" and self._draw_start_m is not None:
            ix, iy = self._screen_to_img(e.x, e.y)
            xm, zm = px_to_m(ix, iy, self.meta)
            x1, z1 = self._draw_start_m
            self._temp_rect_m = [min(x1, xm), min(z1, zm), max(x1, xm), max(z1, zm)]
            self._redraw()
            return
        if self._drag_mode and self.selected_idx is not None and self._orig_rect is not None:
            dx_m = (e.x - self._drag_start[0]) / (self.zoom * self.meta["ppm_x"])
            dz_m = (e.y - self._drag_start[1]) / (self.zoom * self.meta["ppm_z"])
            ox1, oz1, ox2, oz2 = self._orig_rect
            if self._drag_mode == "move":
                nr = [ox1 + dx_m, oz1 + dz_m, ox2 + dx_m, oz2 + dz_m]
            else:
                x1, z1, x2, z2 = ox1, oz1, ox2, oz2
                if "w" in self._drag_mode:
                    x1 += dx_m
                if "e" in self._drag_mode:
                    x2 += dx_m
                if "n" in self._drag_mode:
                    z1 += dz_m
                if "s" in self._drag_mode:
                    z2 += dz_m
                nr = [min(x1, x2 - 0.3), min(z1, z2 - 0.3), max(x2, x1 + 0.3), max(z2, z1 + 0.3)]
            self.zones[self.selected_idx]["rect_m"] = [round(v, 2) for v in nr]
            self._fill_props(self.zones[self.selected_idx])
            self._redraw()

    def _on_left_up(self, _e: tk.Event) -> None:
        if self._drag_mode == "draw" and self._temp_rect_m is not None:
            x1, z1, x2, z2 = self._temp_rect_m
            if (x2 - x1) >= 0.4 and (z2 - z1) >= 0.4:
                self._push_undo()
                new_z = make_zone(f"zona_{len(self.zones)+1}", f"Zona Baru {len(self.zones)+1}", "lainnya", x1, z1, x2, z2)
                self.zones.append(new_z)
                self.selected_idx = len(self.zones) - 1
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
        new_zoom = max(0.8, min(14.0, self.zoom * factor))
        ix, iy = self._screen_to_img(e.x, e.y)
        self.zoom = new_zoom
        self.pan_x = e.x - ix * self.zoom
        self.pan_y = e.y - iy * self.zoom
        self._redraw()

    def _redraw(self) -> None:
        cw = self.canvas.winfo_width()
        ch = self.canvas.winfo_height()
        if cw < 10 or ch < 10:
            return
        self.canvas.delete("all")
        nw = int(self.base_img.width * self.zoom)
        nh = int(self.base_img.height * self.zoom)
        resized = self.base_img.resize((max(1, nw), max(1, nh)), Image.Resampling.NEAREST if self.zoom > 3 else Image.Resampling.BILINEAR)
        self._tk_img = ImageTk.PhotoImage(resized)
        self.canvas.create_image(self.pan_x, self.pan_y, anchor=tk.NW, image=self._tk_img)

        if self.show_red_circle.get():
            rc = self.meta["red_circle_m"]
            sx1, sy1 = self._img_to_screen(*m_to_px(rc["x_min"], rc["z_min"], self.meta))
            sx2, sy2 = self._img_to_screen(*m_to_px(rc["x_max"], rc["z_max"], self.meta))
            self.canvas.create_rectangle(sx1, sy1, sx2, sy2, outline="#ef4444", width=2, dash=(6, 4))

        alpha_stipple = "gray50" if self.alpha_var.get() >= 0.4 else "gray25"
        for idx, z in enumerate(self.zones):
            if z.get("layer") == "konteks" and not self.show_context.get():
                continue
            sx1, sy1 = self._img_to_screen(*m_to_px(z["rect_m"][0], z["rect_m"][1], self.meta))
            sx2, sy2 = self._img_to_screen(*m_to_px(z["rect_m"][2], z["rect_m"][3], self.meta))
            sel = idx == self.selected_idx
            self.canvas.create_rectangle(
                sx1, sy1, sx2, sy2,
                fill=z.get("color", "#ea580c"),
                stipple=alpha_stipple,
                outline="#facc15" if sel else z.get("color", "#ea580c"),
                width=3 if sel else 1,
            )
            if sel:
                for hx, hy in [(sx1, sy1), (sx2, sy1), (sx1, sy2), (sx2, sy2)]:
                    self.canvas.create_rectangle(hx - 5, hy - 5, hx + 5, hy + 5, fill="#facc15", outline="#0f172a")
            if self.show_labels.get() and (sx2 - sx1) > 28 and (sy2 - sy1) > 16:
                lbl = z["label"].split(" (")[0]
                if self.show_dims.get():
                    w = abs(z["rect_m"][2] - z["rect_m"][0])
                    d = abs(z["rect_m"][3] - z["rect_m"][1])
                    lbl = f"{lbl}\n{w:.1f}×{d:.1f}m"
                self.canvas.create_text((sx1 + sx2) / 2, (sy1 + sy2) / 2, text=lbl, fill="white", font=("Arial", 8, "bold"), justify=tk.CENTER)

        if self.show_routes.get():
            for rt in self.access_routes:
                coords: list[float] = []
                for wx, wz in rt["waypoints_m"]:
                    sx, sy = self._img_to_screen(*m_to_px(wx, wz, self.meta))
                    coords.extend([sx, sy])
                self.canvas.create_line(*coords, fill=rt["color"], width=4, arrow=tk.LAST)

        if self._temp_rect_m is not None:
            sx1, sy1 = self._img_to_screen(*m_to_px(self._temp_rect_m[0], self._temp_rect_m[1], self.meta))
            sx2, sy2 = self._img_to_screen(*m_to_px(self._temp_rect_m[2], self._temp_rect_m[3], self.meta))
            self.canvas.create_rectangle(sx1, sy1, sx2, sy2, outline="#38bdf8", width=2, dash=(4, 3))


def main() -> None:
    parser = argparse.ArgumentParser(description="Interactive denah editor for Toko Mbak Sati & 2 road access routes.")
    parser.add_argument("--json", type=Path, default=DEFAULT_JSON, help="Editable JSON path")
    parser.add_argument("--init-draft", action="store_true", help="Write starter JSON and exit")
    parser.add_argument("--export-png", action="store_true", help="Render headless PNG previews and exit")
    args = parser.parse_args()

    meta = load_meta()
    if args.init_draft or not args.json.exists():
        payload = build_payload(make_starter_zones(), meta)
        args.json.parent.mkdir(parents=True, exist_ok=True)
        args.json.write_text(json.dumps(payload, indent=2, ensure_ascii=False), encoding="utf-8")
        print(f"Wrote starter JSON: {args.json} ({len(payload['zones'])} zones)")
        if args.init_draft and not args.export_png:
            return

    if args.export_png:
        payload = json.loads(args.json.read_text(encoding="utf-8"))
        base = Image.open(meta["image_path"]).convert("RGBA")
        im_toko = render_annotated_image(
            base, payload, meta, (54.5, 62.0, 86.5, 103.0),
            alpha_pct=0.40, scale_out=8, show_zone_legend=True,
            title="TOKO MBAK SATI (6 KIOS + TEH IDAMAN) + JL. SAMAS KRETEK + GANG MASJID",
        )
        im_toko.save(DEFAULT_EXPORT_TOKO)
        im_routes = render_annotated_image(
            base, payload, meta, (-34.0, -5.0, 129.0, 103.0),
            alpha_pct=0.38, scale_out=2, show_zone_legend=False,
            title="RENCANA 2 JALAN AKSES KE TOKO MBAK SATI (PRA-ACC ROBLOX)",
        )
        im_routes.save(DEFAULT_EXPORT_ROUTES)
        print(f"Exported: {DEFAULT_EXPORT_TOKO}")
        print(f"Exported: {DEFAULT_EXPORT_ROUTES}")
        return

    root = tk.Tk()
    TokoSatiEditorApp(root, args.json)
    root.mainloop()


if __name__ == "__main__":
    main()
