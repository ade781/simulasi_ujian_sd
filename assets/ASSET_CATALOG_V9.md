# Katalog Aset 2D v9 (Hasil Pemisahan 40 File Gemini)

- **Sumber mentah:** `assets/incoming_gemini/sesi_1..4/` (40 file, `37.31 MB`, di-ignore dari GitHub)
- **Output terkompresi:** `assets/generated_2d/` (**152 PNG** baru/diperbarui, total **10.93 MB**)
- **Format kompresi:** PNG 8-bit `MEDIANCUT` 128 warna tanpa dithering grain (`optimize=True, compress_level=9`), tajam untuk teks Indonesia dan ringan di HP/PC.
- **Script pemroses ulang:** `python tools/split_gemini_assets.py`
- **Manifest JSON:** `assets/generated_2d/asset_manifest_v9.json`

## Ringkasan per Folder

| Folder | Jumlah PNG | Total Ukuran | Prioritas Upload Roblox |
| :--- | :---: | :---: | :--- |
| `assets/generated_2d/book_covers/` | 32 | 1758.5 KB | Prioritas 1 (Perpustakaan Tunas Ilmu) |
| `assets/generated_2d/library_signs/` | 5 | 342.9 KB | Prioritas 2 (Label Rak & Banner Perpus) |
| `assets/generated_2d/mading/` | 7 | 1204.5 KB | Prioritas 1 (7 Papan Mading Kelas & Perpus) |
| `assets/generated_2d/karya_siswa/` | 27 | 1319.4 KB | Prioritas 3 (Tempelan Karya Siswa) |
| `assets/generated_2d/posters_kelas/` | 16 | 1411.3 KB | Prioritas 2 (Dinding Kelas 1–6) |
| `assets/generated_2d/posters_ruangan/` | 20 | 1804.9 KB | Prioritas 2 (Mushola, UKS, Kantin, Guru, Lab, Budaya) |
| `assets/generated_2d/banners_dan_papan/` | 11 | 945.6 KB | Prioritas 1 (Gerbang, Mural ADE7 & Papan Desa) |
| `assets/generated_2d/ilustrasi_buku/` | 18 | 792.0 KB | Prioritas 3 (Ilustrasi Isi Halaman Buku) |
| `assets/generated_2d/textures_seamless/` | 12 | 1394.1 KB | Prioritas 3 (Tekstur Lantai, Atap, Dinding & Alam) |
| `assets/generated_2d/props_2d/` | 4 | 219.4 KB | Prioritas 3 (Jam, Kalender, Papan Tulis, Pelat AB) |

## Catatan QA Visual

- Semua **152/152 panel** terpotong presisi tanpa huruf terpotong dan tanpa margin putih bocor (diverifikasi lewat contact sheet latar magenta).
- `book_covers/` mencakup **seluruh 32 `cover_key` eksak** di `data/books/*.json` (menggantikan 12 sampul placeholder lama).
- `poster_k3_tabel_perkalian.png` dicek manual: seluruh angka `1×1` s/d `10×10` akurat.
- `aksara_jawa/` (20 PNG dari font `javatext.ttf`) **tetap dipertahankan utuh** untuk akurasi soal ujian.
- Catatan kecil untuk revisi opsional nanti: pada `papan_batas_dusun.png`, subteks kecil tertulis *KALURAHAN CIMPON* (aslinya *KALURAHAN TIRTOSARI*, Kapanewon Kretek, Bantul).

## Cara Pakai di Roblox Studio

1. Buka **Asset Manager → Bulk Import** di Roblox Studio dan unggah folder sesuai urutan prioritas di atas.
2. Salin `rbxassetid://...` ke tabel yang sesuai di `src/shared/AssetIds.luau` (`BookCovers`, `Mading`, `LibrarySigns`, `PostersKelas`, `PostersRuangan`, `BannersDanPapan`, `IlustrasiBuku`, `KaryaSiswa`, `TexturesSeamless`, `Props2D`).
3. Jalankan `rojo build default.project.json -o build/SimulasiUjianSD.rbxl` lalu uji di Device Emulator (HP + PC).
