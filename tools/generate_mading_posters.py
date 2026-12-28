#!/usr/bin/env python3
"""Generate 7 compressed 8-bit PNG Mading (Majalah Dinding) posters for SDN Cimpon.

Outputs to `assets/generated_2d/mading/` at 640x420 px, quantized to 64 colors:
- mading_kelas_1.png
- mading_kelas_2.png
- mading_kelas_3.png
- mading_kelas_4.png
- mading_kelas_5.png
- mading_kelas_6.png
- mading_perpus.png
"""

from __future__ import annotations

import argparse
import math
from dataclasses import dataclass
from pathlib import Path
from typing import Callable

from PIL import Image, ImageDraw, ImageFont

REPO_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_OUT_DIR = REPO_ROOT / "assets" / "generated_2d" / "mading"

WIDTH = 640
HEIGHT = 420

BOLD_FONTS = (
    "C:/Windows/Fonts/segoeuib.ttf",
    "C:/Windows/Fonts/arialbd.ttf",
    "C:/Windows/Fonts/verdanab.ttf",
    "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
)
REGULAR_FONTS = (
    "C:/Windows/Fonts/segoeui.ttf",
    "C:/Windows/Fonts/arial.ttf",
    "C:/Windows/Fonts/verdana.ttf",
    "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
)


@dataclass(frozen=True)
class CardSpec:
    title: str
    lines: tuple[str, ...]
    bg: str
    header_bg: str
    pin_color: str
    icon: str


@dataclass(frozen=True)
class MadingSpec:
    key: str
    title: str
    subtitle: str
    board_bg: str
    frame_color: str
    banner_color: str
    banner_accent: str
    footer_text: str
    cards: tuple[CardSpec, CardSpec, CardSpec, CardSpec]


MADING_SPECS: tuple[MadingSpec, ...] = (
    MadingSpec(
        key="mading_kelas_1",
        title="MADING KELAS 1",
        subtitle="Huruf, Angka & Kebiasaan Baik",
        board_bg="#FEF3C7",
        frame_color="#92400E",
        banner_color="#EA580C",
        banner_accent="#FDE047",
        footer_text="SDN Cimpon  •  Aku Anak Rajin & Ceria!",
        cards=(
            CardSpec(
                title="Huruf Vokal",
                lines=("A  -  I  -  U  -  E  -  O", "Apel, Ikan, Ubi,", "Ember, Obat"),
                bg="#FFFBEB",
                header_bg="#F59E0B",
                pin_color="#DC2626",
                icon="blocks",
            ),
            CardSpec(
                title="Berhitung 1 - 10",
                lines=("1 2 3 4 5", "6 7 8 9 10", "Hitung rapi tiap hari"),
                bg="#EFF6FF",
                header_bg="#2563EB",
                pin_color="#FACC15",
                icon="star",
            ),
            CardSpec(
                title="Sopan Santun",
                lines=("Ucapkan Salam,", "Tolong, Maaf,", "dan Terima Kasih"),
                bg="#ECFDF5",
                header_bg="#10B981",
                pin_color="#2563EB",
                icon="heart",
            ),
            CardSpec(
                title="Jadwal Cerita",
                lines=("Pagi: Membaca Nyaring", "Siang: Bernyanyi", "Rapi sebelum pulang"),
                bg="#FDF2F8",
                header_bg="#DB2777",
                pin_color="#16A34A",
                icon="sun",
            ),
        ),
    ),
    MadingSpec(
        key="mading_kelas_2",
        title="MADING KELAS 2",
        subtitle="Hidup Rukun, Waktu & Pecahan",
        board_bg="#E0F2FE",
        frame_color="#075985",
        banner_color="#0284C7",
        banner_accent="#FDE047",
        footer_text="SDN Cimpon  •  Rukun di Kelas, Nyaman Belajar",
        cards=(
            CardSpec(
                title="Membaca Jam",
                lines=("Jarum pendek: jam", "Jarum panjang: menit", "07.30 masuk pagi"),
                bg="#FFFFFF",
                header_bg="#0EA5E9",
                pin_color="#EF4444",
                icon="clock",
            ),
            CardSpec(
                title="Pecahan Dasar",
                lines=("1/2 = setengah", "1/4 = seperempat", "Bagi kue sama rata"),
                bg="#FEF9C3",
                header_bg="#CA8A04",
                pin_color="#2563EB",
                icon="pie",
            ),
            CardSpec(
                title="Hidup Rukun",
                lines=("Berbagi pensil warna", "Tidak mengejek teman", "Main bersama di halaman"),
                bg="#DCFCE7",
                header_bg="#16A34A",
                pin_color="#F97316",
                icon="heart",
            ),
            CardSpec(
                title="Rawat Tanaman",
                lines=("Siram pot setiap pagi", "Beri cahaya matahari", "Daun hijau kelas sejuk"),
                bg="#F0FDF4",
                header_bg="#15803D",
                pin_color="#EC4899",
                icon="leaf",
            ),
        ),
    ),
    MadingSpec(
        key="mading_kelas_3",
        title="MADING KELAS 3",
        subtitle="Energi, Siklus Air & Kerja Bakti",
        board_bg="#DCFCE7",
        frame_color="#166534",
        banner_color="#059669",
        banner_accent="#FEF08A",
        footer_text="SDN Cimpon  •  Gotong Royong Bikin Kelas Bersih",
        cards=(
            CardSpec(
                title="Siklus Air",
                lines=("1. Menguap (Evaporasi)", "2. Awan (Kondensasi)", "3. Hujan (Presipitasi)"),
                bg="#EFF6FF",
                header_bg="#2563EB",
                pin_color="#F59E0B",
                icon="drop",
            ),
            CardSpec(
                title="Wujud Benda",
                lines=("Padat: buku & meja", "Cair: air & minyak", "Gas: udara di sekitar"),
                bg="#FFF7ED",
                header_bg="#EA580C",
                pin_color="#0284C7",
                icon="blocks",
            ),
            CardSpec(
                title="Perkalian Cepat",
                lines=("3 x 4 = 12", "6 x 5 = 30", "7 x 8 = 56"),
                bg="#FEFCE8",
                header_bg="#D97706",
                pin_color="#DC2626",
                icon="star",
            ),
            CardSpec(
                title="Piket Kelas",
                lines=("Sapu & rapikan meja", "Buang sampah terpilah", "Kelas bersih bebas debu"),
                bg="#F0FDFA",
                header_bg="#0D9488",
                pin_color="#7C3AED",
                icon="leaf",
            ),
        ),
    ),
    MadingSpec(
        key="mading_kelas_4",
        title="MADING KELAS 4",
        subtitle="Aksara Jawa, Arah & Budaya",
        board_bg="#FFEDD5",
        frame_color="#9A3412",
        banner_color="#B45309",
        banner_accent="#FDE68A",
        footer_text="SDN Cimpon  •  Nguri-uri Budaya Yogyakarta",
        cards=(
            CardSpec(
                title="Aksara Nglegena",
                lines=("Ha Na Ca Ra Ka", "Da Ta Sa Wa La", "Pa Dha Ja Ya Nya"),
                bg="#FFFBEB",
                header_bg="#92400E",
                pin_color="#DC2626",
                icon="diamond",
            ),
            CardSpec(
                title="Arah Mata Angin",
                lines=("Utara di bagian atas", "Timur: matahari terbit", "Barat: matahari terbenam"),
                bg="#EFF6FF",
                header_bg="#1D4ED8",
                pin_color="#F59E0B",
                icon="compass",
            ),
            CardSpec(
                title="Gaya & Gerak",
                lines=("Dorong & tarik benda", "Gaya gesek menahan laju", "Magnet tarik besi"),
                bg="#F5F3FF",
                header_bg="#6D28D9",
                pin_color="#16A34A",
                icon="star",
            ),
            CardSpec(
                title="Unggah-Ungguh",
                lines=("Sugeng enjang, Bu", "Matur nuwun sanget", "Ndherek langkung, Pak"),
                bg="#FEF2F2",
                header_bg="#BE123C",
                pin_color="#2563EB",
                icon="book",
            ),
        ),
    ),
    MadingSpec(
        key="mading_kelas_5",
        title="MADING KELAS 5",
        subtitle="Ekosistem, Gizi & Bangun Datar",
        board_bg="#E0E7FF",
        frame_color="#312E81",
        banner_color="#4338CA",
        banner_accent="#FDE047",
        footer_text="SDN Cimpon  •  Cerdas, Sehat, Peduli Lingkungan",
        cards=(
            CardSpec(
                title="Rantai Makanan",
                lines=("Padi -> Belalang", "Katak -> Ular -> Elang", "Pengurai: jamur"),
                bg="#ECFDF5",
                header_bg="#15803D",
                pin_color="#F97316",
                icon="leaf",
            ),
            CardSpec(
                title="Isi Piringku",
                lines=("1/2 sayur & buah", "1/2 nasi & lauk sehat", "Minum 6-8 gelas air"),
                bg="#FFF1F2",
                header_bg="#E11D48",
                pin_color="#0EA5E9",
                icon="pie",
            ),
            CardSpec(
                title="Bangun Datar",
                lines=("Luas segitiga: a x t / 2", "Keliling persegi: 4 x s", "Cek satuan cm / m"),
                bg="#EFF6FF",
                header_bg="#0369A1",
                pin_color="#FACC15",
                icon="blocks",
            ),
            CardSpec(
                title="Sawah Sehat",
                lines=("Capung & katak membantu", "menjaga hama padi", "Hemat air irigasi"),
                bg="#FEFCE8",
                header_bg="#B45309",
                pin_color="#10B981",
                icon="sun",
            ),
        ),
    ),
    MadingSpec(
        key="mading_kelas_6",
        title="MADING KELAS 6",
        subtitle="Tata Surya, Sejarah & Siap Ujian",
        board_bg="#F1F5F9",
        frame_color="#1E293B",
        banner_color="#0F172A",
        banner_accent="#38BDF8",
        footer_text="SDN Cimpon  •  Fokus, Jujur & Percaya Diri!",
        cards=(
            CardSpec(
                title="Tata Surya",
                lines=("Merkurius - Venus", "Bumi - Mars - Jupiter", "Saturnus - Uranus - Nept."),
                bg="#EEF2FF",
                header_bg="#3730A3",
                pin_color="#FACC15",
                icon="planet",
            ),
            CardSpec(
                title="Tokoh Pahlawan",
                lines=("Pangeran Diponegoro", "Perang Jawa 1825-1830", "Berani & cinta rakyat"),
                bg="#FEF2F2",
                header_bg="#991B1B",
                pin_color="#0284C7",
                icon="diamond",
            ),
            CardSpec(
                title="Batik Klasik",
                lines=("Parang: pantang menyerah", "Kawung: hati yang bersih", "Warisan budaya dunia"),
                bg="#FFFBEB",
                header_bg="#92400E",
                pin_color="#16A34A",
                icon="star",
            ),
            CardSpec(
                title="Tips Fokus Ujian",
                lines=("Baca soal dua kali", "Jawab yang mudah dulu", "Istirahat & doa cukup"),
                bg="#ECFDF5",
                header_bg="#0F766E",
                pin_color="#EF4444",
                icon="clock",
            ),
        ),
    ),
    MadingSpec(
        key="mading_perpus",
        title="POJOK PERPUSTAKAAN",
        subtitle="Buku Baru, Jam Baca & Tantangan 15 Menit",
        board_bg="#FDE68A",
        frame_color="#78350F",
        banner_color="#0F766E",
        banner_accent="#FEF08A",
        footer_text="Perpustakaan SDN Cimpon  •  Membaca Membuka Jendela Dunia",
        cards=(
            CardSpec(
                title="12 Buku Pilihan",
                lines=("Legenda Rawa Pening", "Tata Surya & Hujan", "Kamus Unggah-Ungguh"),
                bg="#FFFBEB",
                header_bg="#0F766E",
                pin_color="#DC2626",
                icon="book",
            ),
            CardSpec(
                title="Jam Buka Perpus",
                lines=("Senin - Kamis: 07.30", "Istirahat 1 & 2 ramai", "Jumat: 07.30 - 11.00"),
                bg="#EFF6FF",
                header_bg="#1D4ED8",
                pin_color="#F59E0B",
                icon="clock",
            ),
            CardSpec(
                title="Tantangan Baca",
                lines=("Baca 15 menit sehari", "Catat 3 kata baru", "Ceritakan ke temanmu"),
                bg="#FDF2F8",
                header_bg="#BE185D",
                pin_color="#16A34A",
                icon="star",
            ),
            CardSpec(
                title="Rawat Buku Kita",
                lines=("Balik halaman pelan", "Jangan dilipat ujungnya", "Kembalikan ke rak asal"),
                bg="#ECFDF5",
                header_bg="#047857",
                pin_color="#F97316",
                icon="heart",
            ),
        ),
    ),
)


def load_font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    candidates = BOLD_FONTS if bold else REGULAR_FONTS
    for candidate in candidates:
        if Path(candidate).exists():
            try:
                return ImageFont.truetype(candidate, size=size)
            except OSError:
                continue
    return ImageFont.load_default()


def hex_to_rgb(value: str) -> tuple[int, int, int]:
    value = value.lstrip("#")
    return (int(value[0:2], 16), int(value[2:4], 16), int(value[4:6], 16))


def mix_color(c1: tuple[int, int, int], c2: tuple[int, int, int], t: float) -> tuple[int, int, int]:
    return (
        int(c1[0] + (c2[0] - c1[0]) * t),
        int(c1[1] + (c2[1] - c1[1]) * t),
        int(c1[2] + (c2[2] - c1[2]) * t),
    )


def draw_star(
    draw: ImageDraw.ImageDraw,
    cx: float,
    cy: float,
    r_outer: float,
    r_inner: float,
    fill: tuple[int, int, int],
    outline: tuple[int, int, int] | None = None,
) -> None:
    pts: list[tuple[float, float]] = []
    for i in range(10):
        ang = -math.pi / 2 + i * math.pi / 5
        r = r_outer if i % 2 == 0 else r_inner
        pts.append((cx + math.cos(ang) * r, cy + math.sin(ang) * r))
    draw.polygon(pts, fill=fill, outline=outline)


def draw_icon(draw: ImageDraw.ImageDraw, name: str, cx: int, cy: int, color: tuple[int, int, int]) -> None:
    accent = (255, 255, 255)
    if name == "star":
        draw_star(draw, cx, cy, 11, 5, fill=accent, outline=color)
    elif name == "heart":
        draw.ellipse((cx - 8, cy - 7, cx + 1, cy + 2), fill=accent)
        draw.ellipse((cx - 1, cy - 7, cx + 8, cy + 2), fill=accent)
        draw.polygon([(cx - 8, cy - 1), (cx + 8, cy - 1), (cx, cy + 9)], fill=accent)
    elif name == "clock":
        draw.ellipse((cx - 9, cy - 9, cx + 9, cy + 9), fill=accent, outline=color, width=2)
        draw.line((cx, cy, cx, cy - 5), fill=color, width=2)
        draw.line((cx, cy, cx + 4, cy + 1), fill=color, width=2)
    elif name == "leaf":
        draw.polygon([(cx - 8, cy + 6), (cx - 2, cy - 7), (cx + 9, cy - 8), (cx + 3, cy + 5)], fill=accent)
        draw.line((cx - 6, cy + 5, cx + 6, cy - 5), fill=color, width=2)
    elif name == "drop":
        draw.ellipse((cx - 6, cy - 1, cx + 6, cy + 9), fill=accent)
        draw.polygon([(cx - 6, cy + 2), (cx + 6, cy + 2), (cx, cy - 9)], fill=accent)
    elif name == "sun":
        draw.ellipse((cx - 5, cy - 5, cx + 5, cy + 5), fill=accent)
        for i in range(8):
            ang = i * math.pi / 4
            draw.line(
                (cx + math.cos(ang) * 7, cy + math.sin(ang) * 7, cx + math.cos(ang) * 10, cy + math.sin(ang) * 10),
                fill=accent,
                width=2,
            )
    elif name == "pie":
        draw.ellipse((cx - 9, cy - 9, cx + 9, cy + 9), fill=accent)
        draw.pieslice((cx - 9, cy - 9, cx + 9, cy + 9), start=270, end=360, fill=mix_color(color, accent, 0.35))
        draw.line((cx, cy, cx, cy - 9), fill=color, width=2)
        draw.line((cx, cy, cx + 9, cy), fill=color, width=2)
    elif name == "blocks":
        draw.rectangle((cx - 9, cy - 8, cx - 1, cy), fill=accent)
        draw.rectangle((cx + 1, cy - 8, cx + 9, cy), fill=mix_color(color, accent, 0.6))
        draw.rectangle((cx - 4, cy + 2, cx + 4, cy + 10), fill=accent)
    elif name == "diamond":
        draw.polygon([(cx, cy - 9), (cx + 9, cy), (cx, cy + 9), (cx - 9, cy)], fill=accent)
        draw.polygon([(cx, cy - 4), (cx + 4, cy), (cx, cy + 4), (cx - 4, cy)], fill=color)
    elif name == "compass":
        draw.ellipse((cx - 9, cy - 9, cx + 9, cy + 9), outline=accent, width=2)
        draw.polygon([(cx, cy - 7), (cx + 3, cy), (cx, cy + 7), (cx - 3, cy)], fill=accent)
        draw.polygon([(cx, cy - 7), (cx + 3, cy), (cx - 3, cy)], fill=color)
    elif name == "planet":
        draw.ellipse((cx - 6, cy - 6, cx + 6, cy + 6), fill=accent)
        draw.arc((cx - 12, cy - 3, cx + 12, cy + 4), start=170, end=370, fill=accent, width=2)
        draw.arc((cx - 12, cy - 2, cx + 12, cy + 5), start=0, end=180, fill=accent, width=2)
    elif name == "book":
        draw.rectangle((cx - 9, cy - 7, cx - 1, cy + 7), fill=accent)
        draw.rectangle((cx + 1, cy - 7, cx + 9, cy + 7), fill=mix_color(color, accent, 0.8))
        draw.line((cx, cy - 7, cx, cy + 8), fill=color, width=2)


def draw_board_background(img: Image.Image, spec: MadingSpec) -> None:
    draw = ImageDraw.Draw(img)
    frame_rgb = hex_to_rgb(spec.frame_color)
    board_rgb = hex_to_rgb(spec.board_bg)
    dot_rgb = mix_color(board_rgb, frame_rgb, 0.14)

    # Outer wood frame
    draw.rectangle((0, 0, WIDTH - 1, HEIGHT - 1), fill=frame_rgb)
    # Inner bevel
    draw.rectangle((10, 10, WIDTH - 11, HEIGHT - 11), fill=mix_color(frame_rgb, (255, 255, 255), 0.25))
    # Main board cloth/cork area
    draw.rectangle((16, 16, WIDTH - 17, HEIGHT - 17), fill=board_rgb)

    # Subtle uniform pinboard dots
    for y in range(28, HEIGHT - 20, 22):
        for x in range(28, WIDTH - 20, 22):
            draw.ellipse((x - 1, y - 1, x + 1, y + 1), fill=dot_rgb)

    # Corner brass rivets on wooden frame
    rivet = (245, 208, 122)
    rivet_dark = mix_color(frame_rgb, (0, 0, 0), 0.2)
    for rx, ry in ((9, 9), (WIDTH - 10, 9), (9, HEIGHT - 10), (WIDTH - 10, HEIGHT - 10)):
        draw.ellipse((rx - 4, ry - 4, rx + 4, ry + 4), fill=rivet, outline=rivet_dark, width=1)


def wrap_line(draw: ImageDraw.ImageDraw, text: str, font: ImageFont.ImageFont, max_width: int) -> list[str]:
    if draw.textlength(text, font=font) <= max_width:
        return [text]
    words = text.split()
    lines: list[str] = []
    current = ""
    for word in words:
        candidate = word if not current else f"{current} {word}"
        if draw.textlength(candidate, font=font) <= max_width:
            current = candidate
        else:
            if current:
                lines.append(current)
            current = word
    if current:
        lines.append(current)
    return lines


def render_mading(spec: MadingSpec) -> Image.Image:
    img = Image.new("RGB", (WIDTH, HEIGHT), hex_to_rgb(spec.frame_color))
    draw_board_background(img, spec)
    draw = ImageDraw.Draw(img)

    banner_rgb = hex_to_rgb(spec.banner_color)
    accent_rgb = hex_to_rgb(spec.banner_accent)
    dark_ink = (30, 41, 59)

    # Header banner with drop shadow
    bx0, by0, bx1, by1 = 36, 28, WIDTH - 36, 98
    draw.rounded_rectangle((bx0 + 3, by0 + 4, bx1 + 3, by1 + 4), radius=14, fill=mix_color(hex_to_rgb(spec.board_bg), (15, 23, 42), 0.22))
    draw.rounded_rectangle((bx0, by0, bx1, by1), radius=14, fill=banner_rgb, outline=(255, 255, 255), width=2)

    # Decorative accent tabs on banner
    draw_star(draw, bx0 + 34, (by0 + by1) // 2, 16, 7, fill=accent_rgb)
    draw_star(draw, bx1 - 34, (by0 + by1) // 2, 16, 7, fill=accent_rgb)

    title_font = load_font(28, bold=True)
    sub_font = load_font(15, bold=False)
    tw = draw.textlength(spec.title, font=title_font)
    sw = draw.textlength(spec.subtitle, font=sub_font)
    draw.text(((WIDTH - tw) / 2, by0 + 10), spec.title, font=title_font, fill=(255, 255, 255))
    draw.text(((WIDTH - sw) / 2, by0 + 45), spec.subtitle, font=sub_font, fill=accent_rgb)

    # Four pinned cards in a clean 2x2 grid
    card_w = 272
    card_h = 116
    gap_x = 24
    gap_y = 14
    start_x = (WIDTH - (card_w * 2 + gap_x)) // 2
    start_y = 112

    card_title_font = load_font(17, bold=True)
    card_body_font = load_font(15, bold=False)

    for idx, card in enumerate(spec.cards):
        col = idx % 2
        row = idx // 2
        x0 = start_x + col * (card_w + gap_x)
        y0 = start_y + row * (card_h + gap_y)
        x1 = x0 + card_w
        y1 = y0 + card_h

        bg_rgb = hex_to_rgb(card.bg)
        hdr_rgb = hex_to_rgb(card.header_bg)
        pin_rgb = hex_to_rgb(card.pin_color)
        shadow_rgb = mix_color(hex_to_rgb(spec.board_bg), (15, 23, 42), 0.20)

        # Card shadow & body
        draw.rounded_rectangle((x0 + 4, y0 + 5, x1 + 4, y1 + 5), radius=10, fill=shadow_rgb)
        draw.rounded_rectangle((x0, y0, x1, y1), radius=10, fill=bg_rgb, outline=mix_color(hdr_rgb, (255, 255, 255), 0.35), width=2)

        # Card header strip
        hdr_h = 36
        draw.rounded_rectangle((x0, y0, x1, y0 + hdr_h), radius=10, fill=hdr_rgb)
        draw.rectangle((x0, y0 + hdr_h - 10, x1, y0 + hdr_h), fill=hdr_rgb)

        # Icon badge & card title
        draw_icon(draw, card.icon, x0 + 22, y0 + 18, hdr_rgb)
        draw.text((x0 + 40, y0 + 8), card.title, font=card_title_font, fill=(255, 255, 255))

        # Pushpin at top center
        px, py = (x0 + x1) // 2, y0 - 2
        draw.ellipse((px - 6, py - 5, px + 6, py + 7), fill=mix_color(pin_rgb, (0, 0, 0), 0.3))
        draw.ellipse((px - 6, py - 7, px + 6, py + 5), fill=pin_rgb, outline=(255, 255, 255), width=1)

        # Card bullet lines with safe wrapping
        text_y = y0 + hdr_h + 8
        max_tw = card_w - 30
        for raw_line in card.lines:
            for line in wrap_line(draw, raw_line, card_body_font, max_tw):
                if text_y > y1 - 20:
                    break
                draw.ellipse((x0 + 13, text_y + 7, x0 + 18, text_y + 12), fill=hdr_rgb)
                draw.text((x0 + 24, text_y), line, font=card_body_font, fill=dark_ink)
                text_y += 21

    # Footer ribbon
    fx0, fy0, fx1, fy1 = 36, HEIGHT - 46, WIDTH - 36, HEIGHT - 22
    draw.rounded_rectangle((fx0, fy0, fx1, fy1), radius=8, fill=mix_color(banner_rgb, (255, 255, 255), 0.85), outline=banner_rgb, width=1)
    footer_font = load_font(12, bold=True)
    fw = draw.textlength(spec.footer_text, font=footer_font)
    draw.text(((WIDTH - fw) / 2, fy0 + 4), spec.footer_text, font=footer_font, fill=mix_color(banner_rgb, (15, 23, 42), 0.35))

    return img.quantize(colors=64, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)


def main() -> None:
    parser = argparse.ArgumentParser(description="Generate compressed 8-bit PNG Mading posters.")
    parser.add_argument("--out-dir", type=Path, default=DEFAULT_OUT_DIR, help="Output directory for PNG posters.")
    args = parser.parse_args()

    out_dir: Path = args.out_dir
    out_dir.mkdir(parents=True, exist_ok=True)

    for spec in MADING_SPECS:
        quantized = render_mading(spec)
        out_path = out_dir / f"{spec.key}.png"
        quantized.save(out_path, format="PNG", optimize=True)
        size_kb = out_path.stat().st_size / 1024
        print(f"{out_path.name}: {size_kb:.2f} KB ({WIDTH}x{HEIGHT}, 8-bit 64 colors)")


if __name__ == "__main__":
    main()
