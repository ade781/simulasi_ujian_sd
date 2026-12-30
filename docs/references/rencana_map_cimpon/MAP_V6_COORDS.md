# Referensi Koordinat Presisi Map v6 (Bebas Foto Pribadi — Aman untuk VPS)

> Semua angka di bawah diturunkan dari registrasi SIFT citra satelit (`938/965 inliers`, error median **`0.066 m`**, rotasi `0.0076°`) ke skala terkunci **`1 m = 4.25 studs`** (`data/map/scale_config.json`, `Config.STUDS_PER_METER`).
> **Origin `(0, 0) m`:** Tengah Gerbang Utama SDN Cimpon (`+X` Timur, `-X` Barat, `+Z` Selatan, `-Z` Utara).

---

## 1. Jaringan Jalan & Gang (Full Map `X = -52..132 m`, `Z = -70..102.5 m`)

| Kode | Nama | Koordinat `(m)` | Lebar × Panjang `(m)` | Studs `@ 4.25` | Elevasi | Aksi |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `J1` | **Jalan Depan SDN Cimpon** | `X=0.57..5.14, Z=-70.0..95.5` | `4.57 × 165.5` | `19.4 × 703.4` | `+0.40 m` | Perpanjang lurus hingga `Z=95.5` (tanpa duplikasi slab) |
| `J2` | **Jl. Samas Kretek** | `X=-52.0..132.0, Z=95.5..102.5` | `7.0 × 184.0` | `29.8 × 782.0` | `+0.40 m` | **BARU** — jalan raya 2 lajur T–B, marka kuning/putih putus |
| `G1` | **Gang Masjid** (cor beton) | Poligon: `(60.5,95.5)–(63.4,95.5)–(66.5,55.0)–(63.6,55.0)` | `2.9 × ~40.6` | `12.3 × ~172.6` | `+0.15 m` | **REBUILD** — akses ke-2 dari Masjid ke samping/depan Toko Sati |
| `G2` | Gang Utara (`Suro garage`) | `X=5.14..34.0, Z=-32.2..-29.8` | `2.4 × 28.9` | `10.2 × 122.8` | `+0.35 m` | Pertahankan |
| `G3` | Gang Dalam Utara | `X=32.4..34.8, Z=-64.0..20.0` | `2.4 × 84.0` | `10.2 × 357.0` | `+0.35 m` | **POTONG** berhenti di `Z=20.0` |
| `G4` | Gang Timur Pendek | `X=5.14..22.0, Z=23.6..26.2` | `2.6 × 16.9` | `11.1 × 71.8` | `+0.35 m` | **POTONG** berhenti di `X=22.0` |

**Simpul Persimpangan:**
- `S1` `(2.85, 0.0) m` — Gerbang Utama SDN Cimpon
- `S2` `(2.85, 99.0) m` — Pertigaan `J1 × J2` (`Jl. Samas Kretek`)
- `S3` `(62.0, 99.0) m` — Ujung selatan `Gang Masjid × J2`
- `S4` `(70.0, 99.0) m` — Depan lokasi proyek `Toko Mbak Sati`

---

## 2. Landmark Utama (Baru & Geser)

### A. `Masjid Darussalam` — **BARU (Rotasi `+7.5°` searah jarum jam)**
- **Anchor Pusat Kubah Dunia:** `(55.55, 44.05) m` = `(236.1, 187.2) studs` (anchor lokal di dalam halaman `19.6×21.0 m`: `(7.4, 6.8) m`).
- **Kiblat:** Barat (`-X` lokal), Hadap/Serambi: Timur (`+X`) & Selatan (`+Z`), Akses: `Gang Masjid` di Tenggara.
- **Ukuran Komponen (lokal meter, putar seluruh `Model` `+7.5°` saat placement):**
  - Halaman kerikil/beton: `19.6 × 21.0 m` (`83.3 × 89.3 st`, `Y=0.00`)
  - Ruang shalat utama (`M1`): `10.4 × 10.0 × 3.65 m` (`floorY=+0.60`, lantai keramik putih-krem glossy, 8 shaf karpet hijau, 4 soko guru)
  - Mihrab & mimbar kayu (`MH1`): `1.4 × 3.6 × 3.05 m` (menjorok Barat `-X`)
  - Atap limas keramik hijau-putih (`AT1`): `12.2 × 11.8 m` (`Y=+4.10..6.42`, cornice putih bertingkat)
  - Leher kubah oktagonal putih (`DR1`): `Ø4.3 × 1.30 m` (`Y=+6.28..7.58`)
  - **Kubah bawang keramik diamond hijau emerald & putih (`KB1`)**: `Ø4.56 × 2.72 m` + finial emas (puncak `Y=+11.50 m`)
  - Serambi putih klasik (`SR1` timur `2.4×10.0 m`, `SR2` selatan `9.0×3.6 m`, `floorY=+0.45`)
  - **Pendopo pelana kayu genteng cokelat (`PD1`)**: `4.1 × 5.1 × 4.18 m` (sisi depan selatan-barat, kuda-kuda kayu ekspos, dinding samping rendah hijau-abu)
  - Kusen: **jendela kaca persegi tinggi kayu jati + 3 lubang ventilasi vertikal** di atas tiap panel; **pintu ganda jati + ornamen kaligrafi/rooster hijau-emas** melengkung
  - Tempat wudhu (`5 kran`) + 2 WC (`W1`): `3.2 × 5.8 × 2.45 m`
  - **Pagar besi putih motif silang (X-cross) + pilar bertopi limas** (`h=1.28–1.76 m`), **gerbang terbuka tanpa atap gapura besar**
  - Tiang toa ramping putih (`MN1`): `0.48 × 0.48 × 9.35 m` (sudut barat-utara)
  - Vegetasi: 3 pohon kelapa selatan + 3 pohon pisang di barat pendopo.

### B. `Toko Mbak Sati` — **MODE `UNDER CONSTRUCTION` (DITUNDA)**
- **Kavling Depan (Calon 6 Kios + Rumah):** `X = 64.0..82.8 m, Z = 75.8..95.5 m` (`18.8 × 19.7 m` / `79.9 × 83.7 st`), hadap Selatan ke `Jl. Samas Kretek`.
- **Kavling Belakang / Latar (Calon Gazebo + Kandang Ayam):** `X = 64.4..82.0 m, Z = 67.4..75.8 m` (`17.6 × 8.4 m` / `74.8 × 35.7 st`) — **IKUT DIPAGARI SENG PROYEK!**
- **Total Area Pagar Seng Gelombang Proyek:** `X = 64.0..82.8 m, Z = 67.4..95.5 m` (`18.8 × 28.1 m`, tinggi pagar `2.0 m`, bukaan gerbang proyek di sisi Selatan menghadap `Jl. Samas Kretek` + akses samping kecil dari `Gang Masjid`).
- **Tampilan Konstruksi Wajib:**
  - Pagar seng/spandek abu-abu gelombang (`Enum.Material.Metal` — **bukan** `CorrugatedMetal`!) dengan rangka kayu/besi
  - **6 bay fondasi & kolom beton setengah jadi** (rebar besi mencuat di puncak kolom) mengikuti lebar rencana final: **`K1=3.6, K2=3.6, K3=2.9, K4=2.9, K5=2.9, K6=2.9 m`** (`18.8 m`)
  - Perancah bambu (`steger`), tumpukan bata merah, gundukan pasir/kerikil, sak semen, gerobak dorong, molen kecil, kerucut lalu lintas, pita kuning-hitam hazard, lampu sorot proyek
  - Papan proyek besar menghadap `Jl. Samas Kretek`: **`"TOKO MBAK SATI — SEDANG DALAM PEMBANGUNAN (SEGERA HADIR)"`** + `ProximityPrompt` info.
  - Selokan barat (`SL1`: `X=63.4..64.0, Z=71.8..95.5`) + jembatan cor sementara dari `Gang Masjid`.
- *(Arsip desain final 6 kios + Teh Idaman + rumah + gazebo + kandang ayam tetap disimpan di `docs/references/rencana_map_cimpon/toko_mbak_sati_editable.json` & `rumah_toko_sati_editable.json`.)*

### C. Tetangga Nyata & Lahan Hijau
| ID | Label | Bounds Meter `(X, Z)` | Hadap | Catatan |
| :--- | :--- | :--- | :--- | :--- |
| `mie_ayam_merapi` | **Mie Ayam & Bakso Merapi 2** | `X=34.0..55.5, Z=78.5..94.0` | `S` | + sayap belakang `41.0..56.5, 68.5..76.5` |
| `bangunan_antara` | Ruko/Bangunan Antara Sati–Nana | `X=83.5..89.5, Z=82.5..94.5` | `S` | `exterior_only` |
| `nana_pancing` | **Nana Pancing** (GESER) | `X=90.0..106.0, Z=80.5..94.5` | `S` | Dari `(22..34, 42..52)` geser ke `Jl. Samas` |
| `toko_putra_cell` | **toko putra Cell** | `X=106.5..122.0, Z=83.0..94.5` | `S` | Timur Nana Pancing |
| `rumah_messi` | **Rumah messi & Sudut Barat** | `X=-31.0..-5.0, Z=76.5..93.5` | `S` | Sudut NW pertigaan `J1 × J2` |
| `sawah_selatan_sd` | Sawah Selatan SD | `X=-42.0..-0.2, Z=29.5..76.0` | — | **0 bangunan rumah** |
| `lahan_kosong_timur` | Lahan Kosong & Pohon Timur | `X=5.5..46.0, Z=29.0..74.0` | — | Rumput, pisang, kelapa, semak (**0 rumah**) |
| `sawah_kecil_nana` | Sawah Kecil NW Nana Pancing | `X=83.2..94.0, Z=56.0..75.5` | — | Bedengan hijau N–S |

---

## 3. Daftar Model & Zona Lama yang WAJIB Dihapus
- `pertigaan_cimpon_selatan` (`ExpansionBuilder.luau`, `dusun_cimpon_expanded.json`)
- `PertigaanSignpost`, `PosRondaCimpon` (`ExpansionLandmarks.luau`)
- `WarungPojokCimpon` (`ExpansionShops.luau`)
- `sawah_timur_selatan` lama (`ExpansionVillage.luau`, `dusun_cimpon_expanded.json`)
- `rumah_warga_timur_01..18` duplikat/fiktif (`ExpansionVillage.luau`, `dusun_cimpon_expanded.json`)
- `SouthEastKampung_1`, `SouthEastKampung_2`, `EastR2_S1`, `EastR2_S2`, `EastR3_M4`, `EastR3_S1`, `EastR3_S2`, `EastR4_BackdropS` (`NeighborhoodBuilder.luau`)
- Duplikasi slab `jalan_selatan_lanjutan` yang tumpang tindih dengan `JalanDepan`

## 4. Area yang WAJIB Dipertahankan
- Seluruh kompleks inti **`SDN Cimpon`** (`SchoolBuildings`, `CourtyardAndGate`, `Interiors`, `Props`, `Vehicles`)
- **`Sawah Barat`** (`X < -28.2 m`)
- **`Suro garage`**, **`Bengkel LAS`**, `seberang_rumah_1`, `seberang_rumah_2`, `seberang_kanopi_galvalum`, `NeighborhoodNorth` (`Z < -42 m`), serta klaster padat utara `EastR2_N2..M4`, `EastR3_M1..M2`.

---

## 5. Batch v6 Ekspansi

| Item | ID / Label | Koordinat Meter `(X, Z)` | Pusat `(m)` | Elevasi / Catatan |
| :--- | :--- | :--- | :--- | :--- |
| Batas Ekspansi | `EXPANSION_BOUNDS_M` | `X=-55..178, Z=-75..156` | — | Batas area ekspansi Batch v6 |
| Jalan Ekstensi | `jl_samas_timur_ext` | `X=132.0..170.0, Z=95.5..102.5` | `(151.0, 99.0)` | `+0.40 m` — lanjutan timur `Jl. Samas Kretek` |
| Balai Dusun | `balai_dusun_cimpon` (`Balai Dusun Cimpon`) | `X=39.0..57.0, Z=116.0..128.0` | `(48.0, 122.0)` | `+0.37 m` — selatan `Jl. Samas Kretek` |
| Taman & Lapangan | `taman_bermain_dusun` (`Taman Bermain & Voli/Badminton`) | `X=125.0..147.0, Z=114.0..130.0` | `(136.0, 122.0)` | `+0.37 m` — area bermain, voli & badminton |
| Sawah Besar | `hamparan_sawah_besar` (`Hamparan Sawah Besar & Gubuk`) | `X=132.0..168.0, Z=60.0..92.0` | `(150.0, 76.0)` | `+0.15 m` — hamparan sawah & gubuk |
| Titik Mancing | `FishingSpot` | — | `(98.0, 106.5)` | Sisi selatan `Jl. Samas Kretek` |
| Sudut Klub | `ClubCorner` | — | `(-1.48, -15.70)` | Area dalam/sekitar kompleks sekolah |

> Catatan: **`Toko Mbak Sati`** tetap dalam status **`UNDER CONSTRUCTION`** (pagar seng proyek & kolom fondasi, tidak diubah pada Batch v6 Ekspansi).
