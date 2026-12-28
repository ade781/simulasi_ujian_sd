#!/usr/bin/env python3
"""Split 40 Gemini asset sheets (sesi_1..sesi_4) into individual Roblox-ready PNGs.

- Detects white (#FFFFFF) gutters automatically around expected grid dividers.
- Trims outer white margins cleanly (and shaves 3px inside seamless textures to prevent tiling seams).
- Resizes with Lanczos resampling and compresses to crisp 8-bit palette PNGs.
- Generates assets/generated_2d/asset_manifest_v9.json for AssetIds.luau & upload docs.
"""

from __future__ import annotations

import json
from dataclasses import dataclass
from pathlib import Path
from typing import Sequence

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
INCOMING = ROOT / "assets" / "incoming_gemini"
OUT_BASE = ROOT / "assets" / "generated_2d"
MANIFEST_PATH = OUT_BASE / "asset_manifest_v9.json"


@dataclass(frozen=True)
class SheetSpec:
    src: str  # relative to INCOMING
    rows: int
    cols: int
    out_dir: str  # relative to OUT_BASE
    names: Sequence[str]  # row-major, without .png
    max_w: int
    max_h: int
    colors: int = 256
    seamless_shave: int = 0
    keep_exact_size: bool = False


SHEETS: list[SheetSpec] = [
    # --- SESI 1: 32 Book Covers + 4 Shelf Signs + 1 Library Banner ---
    SheetSpec(
        "sesi_1/s1_01.png",
        2,
        2,
        "book_covers",
        ["cover_timun_mas", "cover_prambanan", "cover_ki_hajar", "cover_lutung"],
        280,
        374,
        128,
    ),
    SheetSpec(
        "sesi_1/s1_02.png",
        2,
        2,
        "book_covers",
        ["cover_beringin", "cover_pramuka", "cover_hewan_endemik", "cover_samudra"],
        280,
        374,
        128,
    ),
    SheetSpec(
        "sesi_1/s1_03.png",
        2,
        2,
        "book_covers",
        ["cover_rawa_pening", "cover_kancil_opak", "cover_parangtritis", "cover_diponegoro"],
        280,
        374,
        128,
    ),
    SheetSpec(
        "sesi_1/s1_04.png",
        2,
        2,
        "book_covers",
        ["cover_rara_cimpon", "cover_proses_hujan", "cover_tata_surya", "cover_kelas_3_bersih"],
        280,
        374,
        128,
    ),
    SheetSpec(
        "sesi_1/s1_05.png",
        2,
        2,
        "book_covers",
        ["cover_biji_mangga", "cover_unggah_ungguh", "cover_gizi_seimbang", "cover_batik_parang"],
        280,
        374,
        128,
    ),
    SheetSpec(
        "sesi_1/s1_06.png",
        2,
        2,
        "book_covers",
        ["cover_membaca_menulis", "cover_kamus_inggris", "cover_pancasila", "cover_hak_kewajiban"],
        280,
        374,
        128,
    ),
    SheetSpec(
        "sesi_1/s1_07.png",
        2,
        2,
        "book_covers",
        ["cover_aksara_jawa", "cover_wudhu_sholat", "cover_seni_gamelan", "cover_olahraga_pjok"],
        280,
        374,
        128,
    ),
    SheetSpec(
        "sesi_1/s1_08.png",
        2,
        2,
        "book_covers",
        ["cover_perkalian", "cover_pecahan", "cover_energi_magnet", "cover_tubuh_kita"],
        280,
        374,
        128,
    ),
    SheetSpec(
        "sesi_1/s1_09.png",
        2,
        2,
        "library_signs",
        [
            "rak_cerita_rakyat_fabel",
            "rak_sains_ensiklopedia",
            "rak_buku_pelajaran_sd",
            "rak_bahasa_jawa_budaya",
        ],
        420,
        240,
        128,
    ),
    SheetSpec(
        "sesi_1/s1_10.png",
        1,
        1,
        "library_signs",
        ["banner_perpustakaan_tunas_ilmu"],
        864,
        320,
        128,
    ),
    # --- SESI 2: 7 Full Mading Boards + 27 Student Artworks ---
    SheetSpec("sesi_2/s2_01.png", 1, 1, "mading", ["mading_kelas_1"], 768, 440, 128),
    SheetSpec("sesi_2/s2_02.png", 1, 1, "mading", ["mading_kelas_2"], 768, 440, 128),
    SheetSpec("sesi_2/s2_03.png", 1, 1, "mading", ["mading_kelas_3"], 768, 440, 128),
    SheetSpec("sesi_2/s2_04.png", 1, 1, "mading", ["mading_kelas_4"], 768, 440, 128),
    SheetSpec("sesi_2/s2_05.png", 1, 1, "mading", ["mading_kelas_5"], 768, 440, 128),
    SheetSpec("sesi_2/s2_06.png", 1, 1, "mading", ["mading_kelas_6"], 768, 440, 128),
    SheetSpec("sesi_2/s2_07.png", 1, 1, "mading", ["mading_perpus"], 768, 440, 128),
    SheetSpec(
        "sesi_2/s2_08.png",
        3,
        3,
        "karya_siswa",
        [
            "karya_k1_apel",
            "karya_k1_kucing",
            "karya_k1_rumah",
            "karya_k1_matahari",
            "karya_k1_pohon",
            "karya_k1_bunga",
            "karya_k2_origami_kapal",
            "karya_k2_kelinci",
            "karya_k2_pelangi",
        ],
        280,
        280,
        128,
    ),
    SheetSpec(
        "sesi_2/s2_09.png",
        3,
        3,
        "karya_siswa",
        [
            "karya_k3_daun",
            "karya_k3_bunga_sepatu",
            "karya_k3_pantai_parangtritis",
            "karya_k4_batik_parang",
            "karya_k4_kupu_kupu",
            "karya_k4_rumah_joglo",
            "karya_k4_magnet",
            "karya_k4_panel_surya",
            "karya_k3_akar_tanaman",
        ],
        280,
        280,
        128,
    ),
    SheetSpec(
        "sesi_2/s2_10.png",
        3,
        3,
        "karya_siswa",
        [
            "karya_k5_siklus_air",
            "karya_k5_diponegoro",
            "karya_k5_rantai_makanan",
            "karya_k6_tata_surya",
            "karya_k6_batik_kawung",
            "karya_k6_rangkaian_listrik",
            "karya_k6_bangun_ruang",
            "karya_k5_peta_indonesia",
            "karya_k6_ornamen_kaligrafi",
        ],
        280,
        280,
        128,
    ),
    # --- SESI 3: 36 School Posters + 1 MADE BY ADE7 Mural ---
    SheetSpec(
        "sesi_3/s3_01.png",
        2,
        2,
        "posters_kelas",
        [
            "poster_k1_huruf_az",
            "poster_k1_angka_1_20",
            "poster_k1_hari_bulan",
            "poster_k2_bangun_datar",
        ],
        340,
        454,
        128,
    ),
    SheetSpec(
        "sesi_3/s3_02.png",
        2,
        2,
        "posters_kelas",
        [
            "poster_k3_tabel_perkalian",
            "poster_k3_arah_mata_angin",
            "poster_k4_pecahan_sudut",
            "poster_k4_daur_hidup",
        ],
        340,
        454,
        128,
    ),
    SheetSpec(
        "sesi_3/s3_03.png",
        2,
        2,
        "posters_kelas",
        [
            "poster_k5_sistem_pencernaan",
            "poster_k5_rantai_makanan",
            "poster_k5_peta_indonesia",
            "poster_k6_tata_surya",
        ],
        340,
        454,
        128,
    ),
    SheetSpec(
        "sesi_3/s3_04.png",
        2,
        2,
        "posters_kelas",
        [
            "poster_k6_aksara_jawa",
            "poster_k6_rumus_luas_volume",
            "poster_pancasila",
            "poster_k6_target_tka_2026",
        ],
        340,
        454,
        128,
    ),
    SheetSpec(
        "sesi_3/s3_05.png",
        2,
        2,
        "posters_ruangan",
        [
            "poster_mushola_bismillah",
            "poster_mushola_tata_wudhu",
            "poster_mushola_tata_sholat",
            "poster_mushola_doa_belajar",
        ],
        340,
        454,
        128,
    ),
    SheetSpec(
        "sesi_3/s3_06.png",
        2,
        2,
        "posters_ruangan",
        [
            "poster_uks_cuci_tangan",
            "poster_uks_isi_piringku",
            "poster_uks_kotak_p3k",
            "poster_uks_kebersihan_gigi",
        ],
        340,
        454,
        128,
    ),
    SheetSpec(
        "sesi_3/s3_07.png",
        2,
        2,
        "posters_ruangan",
        [
            "poster_kantin_menu_sehat",
            "poster_dapur_pangan_aman",
            "poster_kantin_pilah_sampah",
            "poster_hemat_air_listrik",
        ],
        340,
        454,
        128,
    ),
    SheetSpec(
        "sesi_3/s3_08.png",
        2,
        2,
        "posters_ruangan",
        [
            "poster_guru_visi_misi",
            "poster_guru_struktur_organisasi",
            "poster_pjok_pemanasan",
            "poster_lab_keselamatan_ipa",
        ],
        340,
        454,
        128,
    ),
    SheetSpec(
        "sesi_3/s3_09.png",
        2,
        2,
        "posters_ruangan",
        [
            "poster_budaya_rumah_joglo",
            "poster_budaya_batik_parang",
            "poster_budaya_batik_kawung",
            "poster_budaya_gamelan_jawa",
        ],
        340,
        454,
        128,
    ),
    SheetSpec(
        "sesi_3/s3_10.png",
        1,
        1,
        "banners_dan_papan",
        ["mural_made_by_ade7"],
        864,
        320,
        128,
    ),
    # --- SESI 4: Banners, Village Signs, Book Illustrations, Textures, 2D Props ---
    SheetSpec(
        "sesi_4/s4_01.png",
        1,
        1,
        "banners_dan_papan",
        ["spanduk_selamat_datang"],
        864,
        352,
        128,
    ),
    SheetSpec(
        "sesi_4/s4_02.png",
        1,
        1,
        "banners_dan_papan",
        ["spanduk_sekolah_ramah_anak"],
        864,
        320,
        128,
    ),
    SheetSpec(
        "sesi_4/s4_03.png",
        2,
        2,
        "banners_dan_papan",
        [
            "papan_toko_mbak_sati",
            "papan_nana_pancing",
            "papan_warung_pojok",
            "papan_suro_garage",
        ],
        480,
        260,
        128,
    ),
    SheetSpec(
        "sesi_4/s4_04.png",
        2,
        2,
        "banners_dan_papan",
        [
            "papan_bengkel_las",
            "papan_pos_ronda",
            "papan_batas_dusun",
            "rambu_kawasan_sekolah",
        ],
        480,
        260,
        128,
    ),
    SheetSpec(
        "sesi_4/s4_05.png",
        3,
        3,
        "ilustrasi_buku",
        [
            "ilus_cerita_rawa_pening",
            "ilus_cerita_kancil_buaya",
            "ilus_cerita_timun_mas",
            "ilus_cerita_prambanan",
            "ilus_cerita_lutung_kasarung",
            "ilus_cerita_diponegoro",
            "ilus_cerita_ki_hajar",
            "ilus_cerita_parangtritis",
            "ilus_cerita_sawah_cimpon",
        ],
        280,
        280,
        128,
    ),
    SheetSpec(
        "sesi_4/s4_06.png",
        3,
        3,
        "ilustrasi_buku",
        [
            "ilus_mapel_pecahan_pizza",
            "ilus_mapel_jam_0730",
            "ilus_mapel_bangun_datar",
            "ilus_mapel_siklus_air",
            "ilus_mapel_tata_surya",
            "ilus_mapel_magnet",
            "ilus_mapel_rangkaian_listrik",
            "ilus_mapel_pencernaan",
            "ilus_mapel_hewan_endemik",
        ],
        280,
        280,
        128,
    ),
    SheetSpec(
        "sesi_4/s4_07.png",
        2,
        2,
        "textures_seamless",
        [
            "tex_keramik_kelas_krem",
            "tex_paving_halaman",
            "tex_aspal_jalan_desa",
            "tex_lantai_kayu_jati",
        ],
        384,
        384,
        128,
        seamless_shave=4,
        keep_exact_size=True,
    ),
    SheetSpec(
        "sesi_4/s4_08.png",
        2,
        2,
        "textures_seamless",
        [
            "tex_genteng_terracotta",
            "tex_dinding_mint_sekolah",
            "tex_bata_merah_desa",
            "tex_anyaman_bambu_gedek",
        ],
        384,
        384,
        128,
        seamless_shave=4,
        keep_exact_size=True,
    ),
    SheetSpec(
        "sesi_4/s4_09.png",
        2,
        2,
        "textures_seamless",
        [
            "tex_sawah_padi_hijau",
            "tex_rumput_halaman",
            "tex_tanah_kebun_cokelat",
            "tex_semak_daun_tropis",
        ],
        384,
        384,
        128,
        seamless_shave=4,
        keep_exact_size=True,
    ),
    SheetSpec(
        "sesi_4/s4_10.png",
        2,
        2,
        "props_2d",
        [
            "prop_jam_dinding_0700",
            "prop_kalender_dinding",
            "prop_papan_tulis_semangat",
            "prop_pelat_motor_ab2026sd",
        ],
        320,
        320,
        128,
    ),
]


def _white_fraction_profile(arr: np.ndarray, axis: int, threshold: int = 247) -> np.ndarray:
    """Fraction of near-white pixels along each row (axis=1) or column (axis=0)."""
    is_white = (arr[:, :, 0] >= threshold) & (arr[:, :, 1] >= threshold) & (arr[:, :, 2] >= threshold)
    return is_white.mean(axis=axis)


def _trim_white_border(arr: np.ndarray, threshold: int = 247, min_content_frac: float = 0.015) -> np.ndarray:
    """Remove solid white outer margins around a single sheet or panel."""
    h, w, _ = arr.shape
    row_nonwhite = 1.0 - _white_fraction_profile(arr, axis=1, threshold=threshold)
    col_nonwhite = 1.0 - _white_fraction_profile(arr, axis=0, threshold=threshold)

    ys = np.where(row_nonwhite > min_content_frac)[0]
    xs = np.where(col_nonwhite > min_content_frac)[0]
    if len(ys) == 0 or len(xs) == 0:
        return arr
    y0, y1 = int(ys[0]), int(ys[-1]) + 1
    x0, x1 = int(xs[0]), int(xs[-1]) + 1
    # Guard against over-cropping tiny sheets
    if (y1 - y0) < h * 0.2 or (x1 - x0) < w * 0.2:
        return arr
    return arr[y0:y1, x0:x1]


def _find_splits(profile: np.ndarray, count: int) -> list[tuple[int, int]]:
    """Find `count` content intervals separated by white gutter bands."""
    length = len(profile)
    if count == 1:
        return [(0, length)]

    # Search for peak white gutter centers near expected positions
    cuts: list[tuple[int, int]] = []
    for k in range(1, count):
        expected = int(round(length * k / count))
        win_lo = max(0, expected - int(length * 0.14 / count * 2))
        win_hi = min(length, expected + int(length * 0.14 / count * 2))
        window = profile[win_lo:win_hi]
        best_val = float(window.max())
        if best_val < 0.85:
            # Fallback to uniform cut if no clear white gutter exists
            cuts.append((expected, expected))
            continue
        # Expand contiguous band around the peak white level
        gutter_thresh = max(0.88, best_val - 0.05)
        peak_rel = int(np.argmax(window))
        peak = win_lo + peak_rel
        g0 = peak
        while g0 > win_lo and profile[g0 - 1] >= gutter_thresh:
            g0 -= 1
        g1 = peak
        while g1 + 1 < win_hi and profile[g1 + 1] >= gutter_thresh:
            g1 += 1
        cuts.append((g0, g1 + 1))

    ranges: list[tuple[int, int]] = []
    start = 0
    for g0, g1 in cuts:
        ranges.append((start, g0))
        start = g1
    ranges.append((start, length))
    return ranges


def _compress_and_save(
    img: Image.Image,
    out_path: Path,
    max_w: int,
    max_h: int,
    colors: int,
    keep_exact_size: bool,
) -> tuple[int, int, int]:
    """Resize and save as compact quantized 8-bit PNG."""
    if keep_exact_size:
        w, h = img.size
        side = min(w, h)
        left = (w - side) // 2
        top = (h - side) // 2
        img = img.crop((left, top, left + side, top + side))
        img = img.resize((max_w, max_h), Image.Resampling.LANCZOS)
    else:
        img.thumbnail((max_w, max_h), Image.Resampling.LANCZOS)

    # Quantize to 8-bit adaptive palette without dithering grain for crisp text & tiny PNG size
    quant = img.quantize(colors=colors, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    quant.save(out_path, format="PNG", optimize=True, compress_level=9)
    return quant.size[0], quant.size[1], out_path.stat().st_size


def split_all() -> dict:
    manifest_items: list[dict] = []
    total_bytes = 0

    for spec in SHEETS:
        src_path = INCOMING / spec.src
        if not src_path.exists():
            raise FileNotFoundError(f"Missing input sheet: {src_path}")

        raw_img = Image.open(src_path).convert("RGB")
        arr = np.asarray(raw_img)
        trimmed = _trim_white_border(arr, threshold=246, min_content_frac=0.01)

        if spec.rows == 1 and spec.cols == 1:
            panels = [trimmed]
        else:
            row_prof = _white_fraction_profile(trimmed, axis=1, threshold=246)
            col_prof = _white_fraction_profile(trimmed, axis=0, threshold=246)
            row_ranges = _find_splits(row_prof, spec.rows)
            col_ranges = _find_splits(col_prof, spec.cols)
            panels = []
            for y0, y1 in row_ranges:
                for x0, x1 in col_ranges:
                    sub = trimmed[y0:y1, x0:x1]
                    sub = _trim_white_border(sub, threshold=246, min_content_frac=0.02)
                    panels.append(sub)

        if len(panels) != len(spec.names):
            raise RuntimeError(f"{spec.src}: expected {len(spec.names)} panels, got {len(panels)}")

        for panel_arr, name in zip(panels, spec.names):
            if spec.seamless_shave > 0:
                s = spec.seamless_shave
                if panel_arr.shape[0] > s * 4 and panel_arr.shape[1] > s * 4:
                    panel_arr = panel_arr[s:-s, s:-s]
            panel_img = Image.fromarray(panel_arr)
            out_path = OUT_BASE / spec.out_dir / f"{name}.png"
            w, h, nbytes = _compress_and_save(
                panel_img,
                out_path,
                spec.max_w,
                spec.max_h,
                spec.colors,
                spec.keep_exact_size,
            )
            total_bytes += nbytes
            manifest_items.append(
                {
                    "id": name,
                    "category": spec.out_dir,
                    "path": f"assets/generated_2d/{spec.out_dir}/{name}.png",
                    "source": spec.src,
                    "width": w,
                    "height": h,
                    "size_kb": round(nbytes / 1024, 1),
                }
            )

    summary_by_cat: dict[str, dict] = {}
    for item in manifest_items:
        c = summary_by_cat.setdefault(item["category"], {"count": 0, "total_kb": 0.0})
        c["count"] += 1
        c["total_kb"] = round(c["total_kb"] + item["size_kb"], 1)

    manifest = {
        "source_sheets": len(SHEETS),
        "total_assets": len(manifest_items),
        "total_mb": round(total_bytes / 1024 / 1024, 2),
        "by_category": summary_by_cat,
        "assets": manifest_items,
    }
    MANIFEST_PATH.write_text(json.dumps(manifest, indent=2, ensure_ascii=False), encoding="utf-8")
    return manifest


if __name__ == "__main__":
    result = split_all()
    print(f"SPLIT COMPLETE: {result['source_sheets']} sheets -> {result['total_assets']} PNGs ({result['total_mb']} MB)")
    for cat, info in result["by_category"].items():
        print(f"  {cat:20s} | {info['count']:2d} files | {info['total_kb']:7.1f} KB")
