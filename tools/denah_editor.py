#!/usr/bin/env python3
"""Interactive top-down floorplan (denah) editor for SDN Cimpon 1:1 Roblox map.

Draws, moves, resizes, labels, and annotates buildings/rooms/zones directly over
raw_photos_private/sdn_cimpon/01_satelit_google_maps.jpg and saves clean metric
blueprints to data/map/sdn_cimpon_denah.json for the Roblox Luau map builder.

Usage:
    python tools/denah_editor.py
    python tools/denah_editor.py --init-draft   # create starter JSON without GUI
"""

from __future__ import annotations

import argparse
import copy
import json
import math
import sys
import tkinter as tk
from pathlib import Path
from tkinter import colorchooser, filedialog, messagebox, ttk
from typing import Any

from PIL import Image, ImageDraw, ImageFont, ImageTk

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_IMAGE = ROOT / "raw_photos_private" / "sdn_cimpon" / "01_satelit_google_maps.jpg"
DEFAULT_JSON = ROOT / "data" / "map" / "sdn_cimpon_denah.json"
DEFAULT_EXPORT = ROOT / "raw_photos_private" / "sdn_cimpon" / "denah_labeled_preview.png"

# Verified from the white 10 m Google Maps scale bar (x=1748..1840, y=944..945 -> 93 px)
DEFAULT_PIXELS_PER_METER = 7.0
# Default origin at the east gate opening on the road edge
DEFAULT_ORIGIN_PX = (892.0, 508.0)

# Category -> (hex color, default height in meters, default build_mode)
CATEGORIES: dict[str, tuple[str, float, str]] = {
    "kelas": ("#22c55e", 3.4, "interior"),
    "kantor": ("#3b82f6", 3.4, "interior"),
    "perpustakaan": ("#06b6d4", 3.4, "interior"),
    "mushola": ("#10b981", 4.2, "interior"),
    "lab": ("#8b5cf6", 3.4, "interior"),
    "uks": ("#f43f5e", 3.2, "interior"),
    "toilet": ("#0ea5e9", 2.8, "interior"),
    "kantin": ("#f59e0b", 3.0, "interior"),
    "gudang": ("#78716c", 3.0, "interior"),
    "selasar": ("#a3e635", 3.2, "open_roof"),
    "parkir": ("#94a3b8", 2.8, "open_roof"),
    "halaman": ("#cbd5e1", 0.0, "ground"),
    "gerbang": ("#14b8a6", 3.5, "structure"),
    "jalan": ("#475569", 0.0, "ground"),
    "rumah_warga": ("#d97706", 4.0, "exterior_only"),
    "warung": ("#ea580c", 3.5, "exterior_only"),
    "sawah": ("#65a30d", 0.0, "ground"),
    "lainnya": ("#e11d48", 3.2, "exterior_only"),
}

BUILD_MODES = ["interior", "exterior_only", "open_roof", "structure", "ground"]

EXTRA_ZONE_FIELDS = (
    "floor_elevation_m",
    "facing",
    "status",
    "rotation_deg",
    "polygon_m",
    "anchor_dome_m",
    "access",
    "grade",
)


def make_starter_zones() -> list[dict[str, Any]]:
    """Rough editable starter zones aligned to 01_satelit_google_maps.jpg (1862x996)."""
    raw = [
        # (id, label, category, x1, y1, x2, y2, height_m, build_mode, note)
        ("sayap_barat_1", "Sayap Barat (Pecah jadi Kelas)", "kelas", 740, 300, 806, 480, 3.4, "interior", "Pecah/duplikat sesuai ruang Kelas 1-6, Kantor, dll."),
        ("selasar_tengah", "Selasar Tengah (Bercermin)", "selasar", 740, 480, 806, 518, 3.2, "open_roof", "Lorong tembus ke belakang kelas (papan SD CIMPON BERCERMIN)"),
        ("sayap_barat_2", "Sayap Barat Selatan (Pecah)", "kelas", 740, 518, 806, 688, 3.4, "interior", "Pecah sesuai urutan ruang sebenarnya"),
        ("belakang_kelas", "Area Belakang (Toilet/Kantin?)", "toilet", 710, 310, 740, 650, 2.8, "interior", "Edit & pecah area belakang untuk toilet, kantin, gudang, dll."),
        ("bangunan_utara", "Bangunan Utara (Cek Fungsi)", "gudang", 756, 238, 845, 288, 3.0, "interior", "Atap terang di utara mushola — edit label sesuai fungsi asli"),
        ("mushola", "Mushola", "mushola", 812, 298, 874, 366, 4.2, "interior", "Atap tajug tingkat 2 + menara toren air biru di sisi barat"),
        ("sayap_selatan", "Sayap Selatan (Perpus/R.Lain?)", "perpustakaan", 808, 580, 888, 666, 3.4, "interior", "Bangunan dekat label SDN CIMPON & pagar depan selatan"),
        ("halaman", "Halaman Upacara", "halaman", 806, 368, 890, 580, 0.0, "ground", "Paving blok segi enam + podium + tiang bendera + lapangan"),
        ("gerbang_utama", "Gerbang Utama", "gerbang", 884, 486, 896, 526, 3.5, "structure", "SELAMAT DATANG DI SDN CIMPON (pintu besi 2 daun)"),
        ("jalan_depan", "Jalan Depan", "jalan", 896, 180, 928, 760, 0.0, "ground", "Jalan aspal utara-selatan"),
        ("seberang_rumah_1", "Rumah Warga Seberang", "rumah_warga", 942, 300, 1020, 420, 4.0, "exterior_only", "Rumah warga timur seberang gerbang"),
        ("suro_garage", "Suro garage", "warung", 946, 200, 1018, 280, 3.8, "exterior_only", "Referensi Google Maps seberang utara-timur"),
        ("sawah_barat", "Sawah Belakang", "sawah", 620, 340, 710, 690, 0.0, "ground", "Area persawahan berpetak di belakang sekolah"),
    ]
    zones: list[dict[str, Any]] = []
    for zid, label, cat, x1, y1, x2, y2, h_m, mode, note in raw:
        color = CATEGORIES[cat][0]
        zones.append(
            {
                "id": zid,
                "label": label,
                "category": cat,
                "color": color,
                "px_rect": [float(x1), float(y1), float(x2), float(y2)],
                "height_m": float(h_m),
                "build_mode": mode,
                "note": note,
            }
        )
    return zones


def px_to_meter_rect(
    px_rect: list[float], origin_px: tuple[float, float], ppm: float
) -> dict[str, float]:
    """Convert pixel bbox to metric rect relative to origin (east=+X, south=+Z)."""
    x1, y1, x2, y2 = px_rect
    lx1, lx2 = sorted((x1, x2))
    ly1, ly2 = sorted((y1, y2))
    ox, oy = origin_px
    mx1 = (lx1 - ox) / ppm
    mz1 = (ly1 - oy) / ppm
    mx2 = (lx2 - ox) / ppm
    mz2 = (ly2 - oy) / ppm
    return {
        "x_min": round(mx1, 2),
        "z_min": round(mz1, 2),
        "x_max": round(mx2, 2),
        "z_max": round(mz2, 2),
        "width_m": round(mx2 - mx1, 2),
        "depth_m": round(mz2 - mz1, 2),
        "center_x_m": round((mx1 + mx2) / 2.0, 2),
        "center_z_m": round((mz1 + mz2) / 2.0, 2),
    }


def build_payload(
    zones: list[dict[str, Any]],
    ppm: float,
    origin_px: tuple[float, float],
    image_size: tuple[int, int],
    image_path: Path,
) -> dict[str, Any]:
    out_zones: list[dict[str, Any]] = []
    for z in zones:
        x1, y1, x2, y2 = z["px_rect"]
        norm = [round(min(x1, x2), 1), round(min(y1, y2), 1), round(max(x1, x2), 1), round(max(y1, y2), 1)]
        entry: dict[str, Any] = {
            "id": z["id"],
            "label": z["label"],
            "category": z["category"],
            "color": z["color"],
            "height_m": round(float(z["height_m"]), 2),
            "build_mode": z["build_mode"],
            "note": z.get("note", ""),
            "px_rect": norm,
            "meters": px_to_meter_rect(norm, origin_px, ppm),
        }
        for key in EXTRA_ZONE_FIELDS:
            if key in z:
                entry[key] = z[key]
        out_zones.append(entry)
    try:
        rel_img = str(image_path.resolve().relative_to(ROOT)).replace("\\", "/")
    except ValueError:
        rel_img = str(image_path)

    return {
        "schema_version": 1,
        "school": "SD Negeri Cimpon",
        "npsn": "20400659",
        "source_image": rel_img,
        "image_size_px": [image_size[0], image_size[1]],
        "scale": {
            "pixels_per_meter": round(ppm, 4),
            "studs_per_meter": 4.25,
            "note": "Default 7.0 px/m diukur dari batang scale bar 10 m Google Maps (70 px).",
        },
        "origin": {
            "px": [round(origin_px[0], 1), round(origin_px[1], 1)],
            "description": "Titik (0, 0) di tengah Gerbang Utama; +X ke timur, +Z ke selatan.",
        },
        "zones": out_zones,
    }


def save_json(
    path: Path,
    zones: list[dict[str, Any]],
    ppm: float,
    origin_px: tuple[float, float],
    image_size: tuple[int, int],
    image_path: Path,
) -> dict[str, Any]:
    path.parent.mkdir(parents=True, exist_ok=True)
    payload = build_payload(zones, ppm, origin_px, image_size, image_path)
    path.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    return payload


def load_json(path: Path) -> tuple[list[dict[str, Any]], float, tuple[float, float]]:
    data = json.loads(path.read_text(encoding="utf-8"))
    ppm = float(data.get("scale", {}).get("pixels_per_meter", DEFAULT_PIXELS_PER_METER))
    orig = data.get("origin", {}).get("px", list(DEFAULT_ORIGIN_PX))
    zones: list[dict[str, Any]] = []
    for z in data.get("zones", []):
        cat = z.get("category", "lainnya")
        color = z.get("color") or CATEGORIES.get(cat, ("#e11d48", 3.2, "exterior_only"))[0]
        entry: dict[str, Any] = {
            "id": z.get("id", f"zone_{len(zones)+1}"),
            "label": z.get("label", "Ruangan"),
            "category": cat,
            "color": color,
            "px_rect": [float(v) for v in z["px_rect"]],
            "height_m": float(z.get("height_m", CATEGORIES.get(cat, ("#e11d48", 3.2, "exterior_only"))[1])),
            "build_mode": z.get("build_mode", CATEGORIES.get(cat, ("#e11d48", 3.2, "exterior_only"))[2]),
            "note": z.get("note", ""),
        }
        for key in EXTRA_ZONE_FIELDS:
            if key in z:
                entry[key] = z[key]
        zones.append(entry)
    return zones, ppm, (float(orig[0]), float(orig[1]))


def hex_to_rgba(hex_color: str, alpha: int) -> tuple[int, int, int, int]:
    h = hex_color.lstrip("#")
    if len(h) != 6:
        return (225, 29, 72, alpha)
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), alpha)


def slugify(text: str) -> str:
    out = []
    for ch in text.lower():
        if ch.isalnum():
            out.append(ch)
        elif ch in " -_/":
            out.append("_")
    slug = "".join(out).strip("_")
    while "__" in slug:
        slug = slug.replace("__", "_")
    return slug or "zona"


class DenahEditorApp:
    def __init__(self, root: tk.Tk, image_path: Path, json_path: Path) -> None:
        self.root = root
        self.root.title("Editor Denah 1:1 — SD Negeri Cimpon")
        self.root.geometry("1380x840")

        self.image_path = image_path
        self.json_path = json_path

        if not self.image_path.exists():
            messagebox.showerror("Foto tidak ditemukan", f"File tidak ada:\n{self.image_path}")
            sys.exit(1)

        self.base_image = Image.open(self.image_path).convert("RGB")
        self.img_w, self.img_h = self.base_image.size

        self.zones: list[dict[str, Any]] = []
        self.ppm = DEFAULT_PIXELS_PER_METER
        self.origin_px = DEFAULT_ORIGIN_PX
        self.dirty = False

        if self.json_path.exists():
            try:
                self.zones, self.ppm, self.origin_px = load_json(self.json_path)
            except Exception as exc:
                messagebox.showwarning("Gagal baca JSON", f"Memakai draft awal.\nError: {exc}")
                self.zones = make_starter_zones()
        else:
            self.zones = make_starter_zones()

        # Viewport state
        self.zoom = 1.9
        self.offset_x = 0.0
        self.offset_y = 0.0
        self._photo_ref: ImageTk.PhotoImage | None = None

        # Interaction state
        self.tool = tk.StringVar(value="select")
        self.show_labels = tk.BooleanVar(value=True)
        self.show_sizes = tk.BooleanVar(value=True)
        self.alpha_pct = tk.IntVar(value=35)
        self.selected_idx: int | None = None
        self.undo_stack: list[list[dict[str, Any]]] = []

        self._drag_mode: str | None = None  # "draw" | "move" | "resize" | "pan"
        self._resize_corner: str | None = None
        self._drag_start_canvas: tuple[float, float] = (0.0, 0.0)
        self._drag_start_img: tuple[float, float] = (0.0, 0.0)
        self._drag_orig_rect: list[float] | None = None
        self._drag_orig_offset: tuple[float, float] = (0.0, 0.0)
        self._temp_rect: list[float] | None = None
        self._calib_pts: list[tuple[float, float]] = []
        self._space_held = False
        self._updating_form = False

        self._build_ui()
        self._center_on_school()
        self._refresh_list()
        self._render()

    def _build_ui(self) -> None:
        # Top toolbar
        bar = ttk.Frame(self.root, padding=(8, 6))
        bar.pack(side=tk.TOP, fill=tk.X)

        for label, value in [
            ("Pilih / Geser", "select"),
            ("Gambar Kotak", "draw"),
            ("Set Titik (0,0)", "origin"),
            ("Kalibrasi 10 m", "calibrate"),
        ]:
            ttk.Radiobutton(bar, text=label, value=value, variable=self.tool, command=self._on_tool_change).pack(
                side=tk.LEFT, padx=4
            )

        ttk.Separator(bar, orient=tk.VERTICAL).pack(side=tk.LEFT, fill=tk.Y, padx=8)
        ttk.Button(bar, text="Duplikat", command=self._duplicate_selected).pack(side=tk.LEFT, padx=2)
        ttk.Button(bar, text="Hapus", command=self._delete_selected).pack(side=tk.LEFT, padx=2)
        ttk.Button(bar, text="Undo", command=self._undo).pack(side=tk.LEFT, padx=2)

        ttk.Separator(bar, orient=tk.VERTICAL).pack(side=tk.LEFT, fill=tk.Y, padx=8)
        ttk.Checkbutton(bar, text="Label", variable=self.show_labels, command=self._render).pack(side=tk.LEFT, padx=3)
        ttk.Checkbutton(bar, text="Ukuran (m)", variable=self.show_sizes, command=self._render).pack(side=tk.LEFT, padx=3)
        ttk.Label(bar, text="Transparansi:").pack(side=tk.LEFT, padx=(6, 2))
        ttk.Scale(bar, from_=10, to=85, variable=self.alpha_pct, length=90, command=lambda _: self._render()).pack(
            side=tk.LEFT
        )

        ttk.Separator(bar, orient=tk.VERTICAL).pack(side=tk.LEFT, fill=tk.Y, padx=8)
        ttk.Button(bar, text="Simpan JSON (Ctrl+S)", command=self._save).pack(side=tk.LEFT, padx=2)
        ttk.Button(bar, text="Export PNG", command=self._export_png).pack(side=tk.LEFT, padx=2)
        ttk.Button(bar, text="Reset Draft", command=self._reset_draft).pack(side=tk.LEFT, padx=2)

        # Main split
        main = ttk.Frame(self.root)
        main.pack(side=tk.TOP, fill=tk.BOTH, expand=True)

        # Canvas area
        canvas_wrap = ttk.Frame(main)
        canvas_wrap.pack(side=tk.LEFT, fill=tk.BOTH, expand=True)
        self.canvas = tk.Canvas(canvas_wrap, bg="#1e293b", cursor="arrow", highlightthickness=0)
        self.canvas.pack(fill=tk.BOTH, expand=True)

        # Right sidebar
        side = ttk.Frame(main, width=320, padding=10)
        side.pack(side=tk.RIGHT, fill=tk.Y)
        side.pack_propagate(False)

        ttk.Label(side, text="Daftar Ruang / Zona", font=("Segoe UI", 10, "bold")).pack(anchor=tk.W)
        list_frame = ttk.Frame(side)
        list_frame.pack(fill=tk.BOTH, expand=True, pady=(4, 8))
        self.listbox = tk.Listbox(list_frame, activestyle="dotbox", exportselection=False)
        sb = ttk.Scrollbar(list_frame, orient=tk.VERTICAL, command=self.listbox.yview)
        self.listbox.configure(yscrollcommand=sb.set)
        self.listbox.pack(side=tk.LEFT, fill=tk.BOTH, expand=True)
        sb.pack(side=tk.RIGHT, fill=tk.Y)
        self.listbox.bind("<<ListboxSelect>>", self._on_list_select)

        ttk.Separator(side, orient=tk.HORIZONTAL).pack(fill=tk.X, pady=6)
        ttk.Label(side, text="Properti Item Terpilih", font=("Segoe UI", 10, "bold")).pack(anchor=tk.W)

        form = ttk.Frame(side)
        form.pack(fill=tk.X, pady=4)
        form.columnconfigure(1, weight=1)

        ttk.Label(form, text="Label:").grid(row=0, column=0, sticky=tk.W, pady=3)
        self.var_label = tk.StringVar()
        self.entry_label = ttk.Entry(form, textvariable=self.var_label)
        self.entry_label.grid(row=0, column=1, sticky=tk.EW, pady=3)
        self.var_label.trace_add("write", lambda *_: self._apply_form())

        ttk.Label(form, text="Kategori:").grid(row=1, column=0, sticky=tk.W, pady=3)
        self.var_cat = tk.StringVar()
        self.combo_cat = ttk.Combobox(form, textvariable=self.var_cat, values=list(CATEGORIES.keys()), state="readonly")
        self.combo_cat.grid(row=1, column=1, sticky=tk.EW, pady=3)
        self.combo_cat.bind("<<ComboboxSelected>>", self._on_category_change)

        ttk.Label(form, text="Tinggi (m):").grid(row=2, column=0, sticky=tk.W, pady=3)
        self.var_height = tk.StringVar()
        self.entry_height = ttk.Entry(form, textvariable=self.var_height)
        self.entry_height.grid(row=2, column=1, sticky=tk.EW, pady=3)
        self.var_height.trace_add("write", lambda *_: self._apply_form())

        ttk.Label(form, text="Tipe Bangunan:").grid(row=3, column=0, sticky=tk.W, pady=3)
        self.var_mode = tk.StringVar()
        self.combo_mode = ttk.Combobox(form, textvariable=self.var_mode, values=BUILD_MODES, state="readonly")
        self.combo_mode.grid(row=3, column=1, sticky=tk.EW, pady=3)
        self.combo_mode.bind("<<ComboboxSelected>>", lambda *_: self._apply_form())

        ttk.Label(form, text="Warna:").grid(row=4, column=0, sticky=tk.W, pady=3)
        color_row = ttk.Frame(form)
        color_row.grid(row=4, column=1, sticky=tk.EW, pady=3)
        self.var_color = tk.StringVar(value="#22c55e")
        self.color_swatch = tk.Label(color_row, text="    ", bg="#22c55e", relief=tk.SUNKEN)
        self.color_swatch.pack(side=tk.LEFT, padx=(0, 6))
        ttk.Button(color_row, text="Pilih Warna", command=self._pick_color).pack(side=tk.LEFT)

        ttk.Label(form, text="Ukuran:").grid(row=5, column=0, sticky=tk.W, pady=3)
        self.lbl_size = ttk.Label(form, text="-")
        self.lbl_size.grid(row=5, column=1, sticky=tk.W, pady=3)

        ttk.Label(form, text="Catatan:").grid(row=6, column=0, sticky=tk.NW, pady=3)
        self.txt_note = tk.Text(form, height=4, wrap=tk.WORD)
        self.txt_note.grid(row=6, column=1, sticky=tk.EW, pady=3)
        self.txt_note.bind("<KeyRelease>", lambda _: self._apply_form())

        self.lbl_scale = ttk.Label(side, text="", foreground="#475569", wraplength=295)
        self.lbl_scale.pack(anchor=tk.W, pady=(8, 0))
        self._update_scale_label()

        # Status bar
        self.status = tk.StringVar(
            value="Scroll: Zoom | Klik-kanan/tengah + drag (atau Space+drag): Geser peta | Ctrl+S: Simpan | Delete: Hapus"
        )
        ttk.Label(self.root, textvariable=self.status, relief=tk.SUNKEN, anchor=tk.W, padding=(6, 3)).pack(
            side=tk.BOTTOM, fill=tk.X
        )

        # Canvas bindings
        self.canvas.bind("<ButtonPress-1>", self._on_left_down)
        self.canvas.bind("<B1-Motion>", self._on_left_drag)
        self.canvas.bind("<ButtonRelease-1>", self._on_left_up)
        self.canvas.bind("<ButtonPress-2>", self._on_pan_down)
        self.canvas.bind("<B2-Motion>", self._on_pan_drag)
        self.canvas.bind("<ButtonRelease-2>", self._on_pan_up)
        self.canvas.bind("<ButtonPress-3>", self._on_pan_down)
        self.canvas.bind("<B3-Motion>", self._on_pan_drag)
        self.canvas.bind("<ButtonRelease-3>", self._on_pan_up)
        self.canvas.bind("<MouseWheel>", self._on_wheel)
        self.canvas.bind("<Configure>", lambda _: self._render())

        # Shortcuts
        self.root.bind("<Control-s>", lambda _: self._save())
        self.root.bind("<Control-z>", lambda _: self._undo())
        self.root.bind("<Delete>", self._on_delete_key)
        self.root.bind("<KeyPress-space>", self._on_space_down)
        self.root.bind("<KeyRelease-space>", self._on_space_up)
        self.root.protocol("WM_DELETE_WINDOW", self._on_close)

    def _center_on_school(self) -> None:
        self.root.update_idletasks()
        cw = max(self.canvas.winfo_width(), 960)
        ch = max(self.canvas.winfo_height(), 720)
        # Center around SDN Cimpon (x=835, y=460)
        self.zoom = 1.65
        self.offset_x = cw / 2.0 - 835.0 * self.zoom
        self.offset_y = ch / 2.0 - 460.0 * self.zoom

    def _img_to_canvas(self, ix: float, iy: float) -> tuple[float, float]:
        return ix * self.zoom + self.offset_x, iy * self.zoom + self.offset_y

    def _canvas_to_img(self, cx: float, cy: float) -> tuple[float, float]:
        return (cx - self.offset_x) / self.zoom, (cy - self.offset_y) / self.zoom

    def _push_undo(self) -> None:
        self.undo_stack.append(copy.deepcopy(self.zones))
        if len(self.undo_stack) > 40:
            self.undo_stack.pop(0)

    def _undo(self) -> None:
        if not self.undo_stack:
            self.status.set("Tidak ada aksi untuk di-undo.")
            return
        self.zones = self.undo_stack.pop()
        if self.selected_idx is not None and self.selected_idx >= len(self.zones):
            self.selected_idx = None
        self.dirty = True
        self._refresh_list()
        self._populate_form()
        self._render()
        self.status.set("Undo berhasil.")

    def _on_tool_change(self) -> None:
        self._calib_pts.clear()
        t = self.tool.get()
        if t == "draw":
            self.canvas.config(cursor="crosshair")
            self.status.set("Mode Gambar: klik & tarik di peta untuk membuat ruangan/zona baru.")
        elif t == "origin":
            self.canvas.config(cursor="tcross")
            self.status.set("Klik posisi Gerbang Utama untuk titik koordinat (0, 0) meter.")
        elif t == "calibrate":
            self.canvas.config(cursor="tcross")
            self.status.set("Kalibrasi: klik ujung KIRI lalu ujung KANAN garis '10 m' di pojok kanan bawah peta.")
        else:
            self.canvas.config(cursor="arrow")
            self.status.set("Mode Pilih: klik kotak untuk edit, tarik tengah untuk geser, tarik sudut untuk ubah ukuran.")

    def _on_space_down(self, event: tk.Event) -> None:
        if event.widget in (self.entry_label, self.entry_height, self.txt_note):
            return
        self._space_held = True
        self.canvas.config(cursor="fleur")

    def _on_space_up(self, _event: tk.Event) -> None:
        self._space_held = False
        self._on_tool_change()

    def _on_pan_down(self, event: tk.Event) -> None:
        self._drag_mode = "pan"
        self._drag_start_canvas = (event.x, event.y)
        self._drag_orig_offset = (self.offset_x, self.offset_y)

    def _on_pan_drag(self, event: tk.Event) -> None:
        if self._drag_mode == "pan":
            self.offset_x = self._drag_orig_offset[0] + (event.x - self._drag_start_canvas[0])
            self.offset_y = self._drag_orig_offset[1] + (event.y - self._drag_start_canvas[1])
            self._render()

    def _on_pan_up(self, _event: tk.Event) -> None:
        if self._drag_mode == "pan":
            self._drag_mode = None

    def _on_wheel(self, event: tk.Event) -> None:
        ix, iy = self._canvas_to_img(event.x, event.y)
        factor = 1.15 if event.delta > 0 else 1 / 1.15
        self.zoom = max(0.45, min(6.0, self.zoom * factor))
        self.offset_x = event.x - ix * self.zoom
        self.offset_y = event.y - iy * self.zoom
        self._render()

    def _hit_corner(self, cx: float, cy: float, rect: list[float]) -> str | None:
        x1, y1, x2, y2 = rect
        lx1, lx2 = sorted((x1, x2))
        ly1, ly2 = sorted((y1, y2))
        corners = {
            "nw": self._img_to_canvas(lx1, ly1),
            "ne": self._img_to_canvas(lx2, ly1),
            "sw": self._img_to_canvas(lx1, ly2),
            "se": self._img_to_canvas(lx2, ly2),
        }
        for name, (kx, ky) in corners.items():
            if abs(cx - kx) <= 9 and abs(cy - ky) <= 9:
                return name
        return None

    def _hit_zone(self, ix: float, iy: float) -> int | None:
        # Pick smallest matching zone first so rooms nested inside yard/back area are easy to click
        hits: list[tuple[float, int]] = []
        for idx, z in enumerate(self.zones):
            x1, y1, x2, y2 = z["px_rect"]
            lx1, lx2 = sorted((x1, x2))
            ly1, ly2 = sorted((y1, y2))
            if lx1 <= ix <= lx2 and ly1 <= iy <= ly2:
                hits.append(((lx2 - lx1) * (ly2 - ly1), idx))
        if not hits:
            return None
        hits.sort(key=lambda t: t[0])
        return hits[0][1]

    def _on_left_down(self, event: tk.Event) -> None:
        self.canvas.focus_set()
        if self._space_held:
            self._on_pan_down(event)
            return

        ix, iy = self._canvas_to_img(event.x, event.y)
        tool = self.tool.get()

        if tool == "origin":
            self.origin_px = (ix, iy)
            self.dirty = True
            self._update_scale_label()
            self._populate_form()
            self._render()
            self.status.set(f"Titik (0, 0) dipindah ke ({ix:.1f}, {iy:.1f}) px.")
            self.tool.set("select")
            self._on_tool_change()
            return

        if tool == "calibrate":
            self._calib_pts.append((ix, iy))
            if len(self._calib_pts) == 1:
                self.status.set("Titik pertama tercatat. Klik ujung satunya dari garis '10 m'.")
                self._render()
            else:
                (ax, ay), (bx, by) = self._calib_pts
                dist_px = math.hypot(bx - ax, by - ay)
                if dist_px > 5:
                    self.ppm = dist_px / 10.0
                    self.dirty = True
                    self._update_scale_label()
                    self._populate_form()
                    self.status.set(f"Kalibrasi berhasil: 10 m = {dist_px:.1f} px ({self.ppm:.2f} px/m).")
                else:
                    self.status.set("Jarak terlalu pendek, kalibrasi dibatalkan.")
                self._calib_pts.clear()
                self.tool.set("select")
                self._on_tool_change()
                self._render()
            return

        if tool == "draw":
            self._drag_mode = "draw"
            self._drag_start_img = (ix, iy)
            self._temp_rect = [ix, iy, ix, iy]
            return

        # Select / move / resize
        if self.selected_idx is not None:
            corner = self._hit_corner(event.x, event.y, self.zones[self.selected_idx]["px_rect"])
            if corner:
                self._push_undo()
                self._drag_mode = "resize"
                self._resize_corner = corner
                x1, y1, x2, y2 = self.zones[self.selected_idx]["px_rect"]
                self._drag_orig_rect = [min(x1, x2), min(y1, y2), max(x1, x2), max(y1, y2)]
                return

        hit = self._hit_zone(ix, iy)
        self.selected_idx = hit
        self._refresh_list()
        self._populate_form()
        if hit is not None:
            self._push_undo()
            self._drag_mode = "move"
            self._drag_start_img = (ix, iy)
            self._drag_orig_rect = list(self.zones[hit]["px_rect"])
        self._render()

    def _on_left_drag(self, event: tk.Event) -> None:
        if self._drag_mode == "pan":
            self._on_pan_drag(event)
            return

        ix, iy = self._canvas_to_img(event.x, event.y)
        if self._drag_mode == "draw" and self._temp_rect is not None:
            self._temp_rect = [self._drag_start_img[0], self._drag_start_img[1], ix, iy]
            self._render()
        elif self._drag_mode == "move" and self.selected_idx is not None and self._drag_orig_rect is not None:
            dx = ix - self._drag_start_img[0]
            dy = iy - self._drag_start_img[1]
            ox1, oy1, ox2, oy2 = self._drag_orig_rect
            self.zones[self.selected_idx]["px_rect"] = [ox1 + dx, oy1 + dy, ox2 + dx, oy2 + dy]
            self.dirty = True
            self._populate_form()
            self._render()
        elif self._drag_mode == "resize" and self.selected_idx is not None and self._drag_orig_rect is not None:
            x1, y1, x2, y2 = self._drag_orig_rect
            c = self._resize_corner
            if c == "nw":
                x1, y1 = ix, iy
            elif c == "ne":
                x2, y1 = ix, iy
            elif c == "sw":
                x1, y2 = ix, iy
            elif c == "se":
                x2, y2 = ix, iy
            self.zones[self.selected_idx]["px_rect"] = [x1, y1, x2, y2]
            self.dirty = True
            self._populate_form()
            self._render()

    def _on_left_up(self, _event: tk.Event) -> None:
        if self._drag_mode == "pan":
            self._drag_mode = None
            return
        if self._drag_mode == "draw" and self._temp_rect is not None:
            x1, y1, x2, y2 = self._temp_rect
            self._temp_rect = None
            if abs(x2 - x1) >= 6 and abs(y2 - y1) >= 6:
                self._push_undo()
                idx_num = len(self.zones) + 1
                cat = "kelas"
                color, default_h, default_mode = CATEGORIES[cat]
                new_zone = {
                    "id": f"zona_{idx_num}",
                    "label": f"Ruangan Baru {idx_num}",
                    "category": cat,
                    "color": color,
                    "px_rect": [min(x1, x2), min(y1, y2), max(x1, x2), max(y1, y2)],
                    "height_m": default_h,
                    "build_mode": default_mode,
                    "note": "",
                }
                self.zones.append(new_zone)
                self.selected_idx = len(self.zones) - 1
                self.dirty = True
                self._refresh_list()
                self._populate_form()
                self.entry_label.focus_set()
                self.entry_label.select_range(0, tk.END)
                self.status.set("Ruangan baru ditambahkan — ubah Label & Kategori di panel kanan.")
            self._render()
        elif self._drag_mode in ("move", "resize") and self.selected_idx is not None:
            x1, y1, x2, y2 = self.zones[self.selected_idx]["px_rect"]
            self.zones[self.selected_idx]["px_rect"] = [min(x1, x2), min(y1, y2), max(x1, x2), max(y1, y2)]
            self._refresh_list()
        self._drag_mode = None
        self._resize_corner = None
        self._drag_orig_rect = None

    def _refresh_list(self) -> None:
        self.listbox.delete(0, tk.END)
        for i, z in enumerate(self.zones):
            m = px_to_meter_rect(z["px_rect"], self.origin_px, self.ppm)
            self.listbox.insert(tk.END, f"{i+1}. {z['label']} [{z['category']}] ({m['width_m']}×{m['depth_m']}m)")
        if self.selected_idx is not None and 0 <= self.selected_idx < len(self.zones):
            self.listbox.selection_clear(0, tk.END)
            self.listbox.selection_set(self.selected_idx)
            self.listbox.see(self.selected_idx)

    def _on_list_select(self, _event: tk.Event) -> None:
        sel = self.listbox.curselection()
        if not sel:
            return
        self.selected_idx = int(sel[0])
        self._populate_form()
        self._render()

    def _populate_form(self) -> None:
        self._updating_form = True
        try:
            if self.selected_idx is None or not (0 <= self.selected_idx < len(self.zones)):
                self.var_label.set("")
                self.var_cat.set("")
                self.var_height.set("")
                self.var_mode.set("")
                self.lbl_size.config(text="-")
                self.txt_note.delete("1.0", tk.END)
                return
            z = self.zones[self.selected_idx]
            self.var_label.set(z["label"])
            self.var_cat.set(z["category"])
            self.var_height.set(str(z["height_m"]))
            self.var_mode.set(z["build_mode"])
            self.var_color.set(z["color"])
            self.color_swatch.config(bg=z["color"])
            m = px_to_meter_rect(z["px_rect"], self.origin_px, self.ppm)
            self.lbl_size.config(
                text=f"{m['width_m']:.1f} m × {m['depth_m']:.1f} m  (pusat: {m['center_x_m']:.1f}, {m['center_z_m']:.1f})"
            )
            self.txt_note.delete("1.0", tk.END)
            self.txt_note.insert("1.0", z.get("note", ""))
        finally:
            self._updating_form = False

    def _apply_form(self) -> None:
        if self._updating_form or self.selected_idx is None:
            return
        z = self.zones[self.selected_idx]
        lbl = self.var_label.get().strip() or z["label"]
        z["label"] = lbl
        z["id"] = f"{slugify(lbl)}_{self.selected_idx + 1}"
        try:
            z["height_m"] = float(self.var_height.get())
        except ValueError:
            pass
        if self.var_mode.get() in BUILD_MODES:
            z["build_mode"] = self.var_mode.get()
        z["note"] = self.txt_note.get("1.0", tk.END).strip()
        self.dirty = True
        self._refresh_list()
        self._render()

    def _on_category_change(self, _event: tk.Event) -> None:
        if self._updating_form or self.selected_idx is None:
            return
        cat = self.var_cat.get()
        if cat in CATEGORIES:
            color, default_h, default_mode = CATEGORIES[cat]
            z = self.zones[self.selected_idx]
            z["category"] = cat
            z["color"] = color
            z["height_m"] = default_h
            z["build_mode"] = default_mode
            self._updating_form = True
            self.var_color.set(color)
            self.color_swatch.config(bg=color)
            self.var_height.set(str(default_h))
            self.var_mode.set(default_mode)
            self._updating_form = False
            self.dirty = True
            self._refresh_list()
            self._render()

    def _pick_color(self) -> None:
        if self.selected_idx is None:
            return
        chosen = colorchooser.askcolor(color=self.zones[self.selected_idx]["color"])
        if chosen and chosen[1]:
            self.zones[self.selected_idx]["color"] = chosen[1]
            self.var_color.set(chosen[1])
            self.color_swatch.config(bg=chosen[1])
            self.dirty = True
            self._render()

    def _duplicate_selected(self) -> None:
        if self.selected_idx is None:
            return
        self._push_undo()
        src = copy.deepcopy(self.zones[self.selected_idx])
        x1, y1, x2, y2 = src["px_rect"]
        src["px_rect"] = [x1 + 12, y1 + 12, x2 + 12, y2 + 12]
        src["label"] = src["label"] + " (copy)"
        src["id"] = f"{slugify(src['label'])}_{len(self.zones) + 1}"
        self.zones.append(src)
        self.selected_idx = len(self.zones) - 1
        self.dirty = True
        self._refresh_list()
        self._populate_form()
        self._render()

    def _delete_selected(self) -> None:
        if self.selected_idx is None:
            return
        self._push_undo()
        del self.zones[self.selected_idx]
        self.selected_idx = None
        self.dirty = True
        self._refresh_list()
        self._populate_form()
        self._render()
        self.status.set("Zona dihapus (Ctrl+Z untuk batal).")

    def _on_delete_key(self, event: tk.Event) -> None:
        if event.widget in (self.entry_label, self.entry_height, self.txt_note):
            return
        self._delete_selected()

    def _update_scale_label(self) -> None:
        self.lbl_scale.config(
            text=(
                f"Skala: {self.ppm:.2f} px/m (1 m = 4.25 studs)\n"
                f"Titik (0,0) Gerbang: ({self.origin_px[0]:.0f}, {self.origin_px[1]:.0f}) px\n"
                f"File JSON: {self.json_path.relative_to(ROOT)}"
            )
        )

    def _render_pil(self, full_res: bool = False) -> Image.Image:
        """Render background + translucent zones into a PIL image for screen or PNG export."""
        if full_res:
            crop_box = (580, 170, 1140, 770)
            base = self.base_image.crop(crop_box).convert("RGBA")
            ox_shift, oy_shift = crop_box[0], crop_box[1]
            scale = 1.5
            base = base.resize((int(base.width * scale), int(base.height * scale)), Image.Resampling.LANCZOS)
        else:
            cw = max(self.canvas.winfo_width(), 200)
            ch = max(self.canvas.winfo_height(), 200)
            base = Image.new("RGBA", (cw, ch), (30, 41, 59, 255))
            nw = max(1, int(self.img_w * self.zoom))
            nh = max(1, int(self.img_h * self.zoom))
            # Only resize visible slice for snappy pan/zoom
            sx1 = max(0, int(-self.offset_x / self.zoom) - 2)
            sy1 = max(0, int(-self.offset_y / self.zoom) - 2)
            sx2 = min(self.img_w, int((cw - self.offset_x) / self.zoom) + 2)
            sy2 = min(self.img_h, int((ch - self.offset_y) / self.zoom) + 2)
            if sx2 > sx1 and sy2 > sy1:
                tile = self.base_image.crop((sx1, sy1, sx2, sy2))
                tw = max(1, int((sx2 - sx1) * self.zoom))
                th = max(1, int((sy2 - sy1) * self.zoom))
                tile = tile.resize((tw, th), Image.Resampling.NEAREST if self.zoom >= 2.2 else Image.Resampling.BILINEAR)
                px = int(sx1 * self.zoom + self.offset_x)
                py = int(sy1 * self.zoom + self.offset_y)
                base.paste(tile, (px, py))
            ox_shift, oy_shift = 0.0, 0.0
            scale = self.zoom

        overlay = Image.new("RGBA", base.size, (0, 0, 0, 0))
        draw = ImageDraw.Draw(overlay)
        fill_alpha = int(self.alpha_pct.get() * 2.55)

        def to_pt(ix: float, iy: float) -> tuple[float, float]:
            if full_res:
                return ((ix - ox_shift) * scale, (iy - oy_shift) * scale)
            return (ix * self.zoom + self.offset_x, iy * self.zoom + self.offset_y)

        for idx, z in enumerate(self.zones):
            x1, y1, x2, y2 = z["px_rect"]
            p1 = to_pt(min(x1, x2), min(y1, y2))
            p2 = to_pt(max(x1, x2), max(y1, y2))
            rgba = hex_to_rgba(z["color"], fill_alpha)
            is_sel = (not full_res) and (idx == self.selected_idx)
            outline = (255, 255, 0, 255) if is_sel else hex_to_rgba(z["color"], 240)
            draw.rectangle([p1[0], p1[1], p2[0], p2[1]], fill=rgba, outline=outline, width=3 if is_sel else 2)

            if is_sel:
                for kx, ky in [(p1[0], p1[1]), (p2[0], p1[1]), (p1[0], p2[1]), (p2[0], p2[1])]:
                    draw.rectangle([kx - 5, ky - 5, kx + 5, ky + 5], fill=(255, 255, 0, 255), outline=(0, 0, 0, 255))

        if (not full_res) and self._temp_rect is not None:
            tx1, ty1, tx2, ty2 = self._temp_rect
            p1 = to_pt(min(tx1, tx2), min(ty1, ty2))
            p2 = to_pt(max(tx1, tx2), max(ty1, ty2))
            draw.rectangle([p1[0], p1[1], p2[0], p2[1]], fill=(56, 189, 248, 80), outline=(56, 189, 248, 255), width=2)

        # Draw origin crosshair
        ox, oy = to_pt(self.origin_px[0], self.origin_px[1])
        draw.line([(ox - 10, oy), (ox + 10, oy)], fill=(255, 80, 80, 255), width=2)
        draw.line([(ox, oy - 10), (ox, oy + 10)], fill=(255, 80, 80, 255), width=2)
        draw.ellipse([ox - 4, oy - 4, ox + 4, oy + 4], outline=(255, 255, 255, 255), width=2)

        # Draw calibration point if active
        for px_c, py_c in self._calib_pts:
            cx, cy = to_pt(px_c, py_c)
            draw.ellipse([cx - 5, cy - 5, cx + 5, cy + 5], fill=(255, 0, 255, 255), outline=(255, 255, 255, 255))

        combined = Image.alpha_composite(base, overlay)
        tdraw = ImageDraw.Draw(combined)
        try:
            font = ImageFont.truetype("arial.ttf", 13 if full_res else 12)
        except Exception:
            font = ImageFont.load_default()

        if self.show_labels.get() or full_res:
            for z in self.zones:
                x1, y1, x2, y2 = z["px_rect"]
                p1 = to_pt(min(x1, x2), min(y1, y2))
                p2 = to_pt(max(x1, x2), max(y1, y2))
                cx = (p1[0] + p2[0]) / 2.0
                cy = (p1[1] + p2[1]) / 2.0
                text = z["label"]
                if self.show_sizes.get() or full_res:
                    m = px_to_meter_rect(z["px_rect"], self.origin_px, self.ppm)
                    text = f"{text}\n{m['width_m']:.1f}×{m['depth_m']:.1f}m"
                bbox = tdraw.multiline_textbbox((cx, cy), text, font=font, anchor="mm", align="center")
                pad = 2
                tdraw.rectangle([bbox[0] - pad, bbox[1] - pad, bbox[2] + pad, bbox[3] + pad], fill=(15, 23, 42, 185))
                tdraw.multiline_text((cx, cy), text, font=font, fill=(255, 255, 255, 255), anchor="mm", align="center")

        return combined.convert("RGB")

    def _render(self) -> None:
        img = self._render_pil(full_res=False)
        self._photo_ref = ImageTk.PhotoImage(img)
        self.canvas.delete("all")
        self.canvas.create_image(0, 0, anchor=tk.NW, image=self._photo_ref)

    def _save(self) -> None:
        save_json(self.json_path, self.zones, self.ppm, self.origin_px, (self.img_w, self.img_h), self.image_path)
        self.dirty = False
        self.status.set(f"Tersimpan ke {self.json_path} ({len(self.zones)} zona).")

    def _export_png(self) -> None:
        out_path = filedialog.asksaveasfilename(
            title="Simpan Preview Denah (simpan di raw_photos_private agar aman dari Git!)",
            initialdir=str(DEFAULT_EXPORT.parent),
            initialfile=DEFAULT_EXPORT.name,
            defaultextension=".png",
            filetypes=[("PNG Image", "*.png")],
        )
        if not out_path:
            return
        img = self._render_pil(full_res=True)
        img.save(out_path)
        self.status.set(f"Preview PNG tersimpan: {out_path}")

    def _reset_draft(self) -> None:
        if not messagebox.askyesno("Reset Draft Awal", "Ganti semua kotak sekarang dengan draft awal?"):
            return
        self._push_undo()
        self.zones = make_starter_zones()
        self.ppm = DEFAULT_PIXELS_PER_METER
        self.origin_px = DEFAULT_ORIGIN_PX
        self.selected_idx = None
        self.dirty = True
        self._update_scale_label()
        self._refresh_list()
        self._populate_form()
        self._render()

    def _on_close(self) -> None:
        if self.dirty:
            ans = messagebox.askyesnocancel("Simpan perubahan?", "Ada perubahan belum disimpan. Simpan ke JSON dulu?")
            if ans is None:
                return
            if ans:
                self._save()
        self.root.destroy()


def main() -> None:
    parser = argparse.ArgumentParser(description="Interactive denah editor for SDN Cimpon")
    parser.add_argument("--image", type=Path, default=DEFAULT_IMAGE, help="Satellite image path")
    parser.add_argument("--json", type=Path, default=DEFAULT_JSON, help="Output/input blueprint JSON path")
    parser.add_argument("--init-draft", action="store_true", help="Write starter draft JSON without opening GUI")
    args = parser.parse_args()

    if args.init_draft:
        if not args.image.exists():
            raise SystemExit(f"Image not found: {args.image}")
        with Image.open(args.image) as im:
            size = im.size
        payload = save_json(args.json, make_starter_zones(), DEFAULT_PIXELS_PER_METER, DEFAULT_ORIGIN_PX, size, args.image)
        print(f"Wrote {len(payload['zones'])} starter zones to {args.json}")
        return

    root = tk.Tk()
    DenahEditorApp(root, args.image, args.json)
    root.mainloop()


if __name__ == "__main__":
    main()
