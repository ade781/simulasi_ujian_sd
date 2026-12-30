# VPS 10-Phase Master Plan (Batch v2) — Simulasi Ujian SD (SDN Cimpon)

Dokumen ini adalah panduan **self-contained & AGENT-ONLY** untuk AI Agent di **VPS Linux (headless)**: **agent menjalankan SEMUANYA sendiri** dari Tahap 1 sampai Tahap 10 (**5 sub-agent paralel per tahap**), **tetap RINGAN (ramah HP 60 FPS)**, memverifikasi via CLI, melakukan commit & push ke `main`, lalu **memberi jeda timer 1 menit (`60 detik`)** setelah tiap tahap selesai — **cukup 1 kali prompt saja**.

> ### Prompt Singkat untuk Kamu Kirim di VPS (Copy-Paste 1×)
> ```text
> Baca VPS_CRON_10_PHASE_PLAN.md, docs/vps_cron_state.json, dan docs/references/rencana_map_cimpon/MAP_V6_COORDS.md lalu kerjakan semuanya otomatis dari current_phase sampai Tahap 10 dengan 5 subagent paralel per tahap, pastikan hasil tetap ringan (60 FPS mobile), Toko Mbak Sati mode Under Construction (termasuk pagar seng area belakang), cek semua gate CLI, commit & push jika lolos, beri jeda timer 60 detik setelah setiap tahap selesai, dan matikan semua subagent setelah selesai.
> ```

> **Instruksi Cepat untuk AI Agent yang Membaca File Ini:**
> 1. Baca [`docs/vps_cron_state.json`](docs/vps_cron_state.json) terlebih dulu (`plan_version: 2`, `current_phase`, `completed`, `delay_seconds_between_phases: 60`).
> 2. Baca [`docs/references/rencana_map_cimpon/MAP_V6_COORDS.md`](docs/references/rencana_map_cimpon/MAP_V6_COORDS.md) untuk seluruh koordinat satelit **presisi & aman** (tanpa foto pribadi `raw_photos_private/`).
> 3. Kerjakan **tepat 1 tahap** yang sedang berstatus `pending` / `failed` (`current_phase`) menggunakan **5 sub-agent paralel (`SA-1` s.d. `SA-5`)** sesuai pembagian file agar **0 konflik tulis**.
> 4. **WAJIB RINGAN:** patuhi *Budget Part & Performa Mobile* di Bagian **1.B** — jangan membuat geometri berlebihan, tekstur berat, atau loop liar.
> 5. Setelah ke-5 sub-agent selesai, **wajib matikan seluruh sub-agent (`kill_all`)** lalu jalankan seluruh **Verification Gates** (Bagian 3).
> 6. **Cek collaborator & identitas author GitHub** sebelum push (`ade781` / `adabtasi.baru@Gmail.com`).
> 7. **Commit & push ke `main` HANYA jika seluruh gate hijau.** Jika gagal, jangan push — catat error di `docs/vps_cron_state.json` (`status: "failed"`, `last_error`) dan berhenti.
> 8. **PENTING — Auto-Loop & Timer 1 Menit:** Setelah tahap `< 10` berhasil di-commit & di-push, **tunggu timer 60 detik (`sleep 60` atau tool timer 60 detik)** lalu otomatis lanjut ke tahap `current_phase + 1` hingga Tahap 10 berstatus `done` (`completed: true`)!

---

## 1. Baseline Proyek Saat Ini (Batch v2 — Commit `09cc179`)

> Batch v1 (Fase 1–10 lama) sudah selesai pada commit `7a8e3df` dan diarsipkan di [`docs/references/VPS_CRON_10_PHASE_PLAN_V1_ARCHIVE.md`](docs/references/VPS_CRON_10_PHASE_PLAN_V1_ARCHIVE.md).

| Komponen | Nilai / Status Terkunci |
| :--- | :--- |
| Sekolah | **SD Negeri Cimpon** (NPSN `20400659`), Dusun Cimpon, Tirtosari, Kretek, Bantul, DIY `55772` |
| Skala Dunia Roblox | **`4.25 studs/m`** (`Config.STUDS_PER_METER`, `data/map/scale_config.json`, `locked_v5_spacious_2026`) |
| Elevasi Standar | Halaman **`Y = 0.00 m`** · Jalan aspal **`Y = +0.40 m`** · Lantai bangunan **`Y = +0.55–0.65 m`** |
| Origin `(0, 0)` | Tengah **Gerbang Utama SDN Cimpon** (`+X` Timur, `-X` Barat, `+Z` Selatan, `-Z` Utara) |
| Aset 2D Uploaded | **183/183 aset** sudah memiliki `rbxassetid://` di `src/shared/AssetIds.luau` |
| Bank Soal | **159 paket / 4.128 soal** (K1–K6 lengkap, server-only `ServerStorage.QuestionsData`) |
| **Masjid Darussalam** | **BELUM ADA di Roblox** → **WAJIB DIBUAT** pada Tahap 3 di `X = 46.5..63.5 m, Z = 37.5..56.5 m` (rotasi **`+7.5°` searah jarum jam**, sesuai foto Street View) |
| **`Jl. Samas Kretek`** | **BELUM ADA di Roblox** → **WAJIB DIBUAT** pada Tahap 2 (`X = -52..132 m, Z = 95.5..102.5 m`, lebar `7.0 m`) |
| **`Toko Mbak Sati`** | **DITUNDA → MODE `UNDER CONSTRUCTION`!** Dibangun sebagai **lokasi proyek konstruksi** di koordinat satelit asli (`X = 64.0..82.8 m, Z = 75.8..95.5 m` + **area latar belakang `Z = 67.4..75.8 m` IKUT DIPAGARI SENG PROYEK**). Blueprint 6 kios final diarsipkan di `docs/references/rencana_map_cimpon/` untuk diaktifkan nanti setelah ACC user. |
| Kredit Pembuat | **`MADE BY ADE7`** |

### 1.B Budget Ringan & Standar Performa HP (60 FPS — WAJIB!)
| Area / Sistem | Batas Maksimal (Ringan) | Aturan Optimasi Wajib |
| :--- | :--- | :--- |
| **`Masjid Darussalam`** | `≤ 900` parts | Kubah diamond pakai segmen hemat, `CanCollide=false` & `CastShadow=false` pada ornamen/ventilasi/pagar kecil |
| **`Toko Mbak Sati` (Under Construction)** | `≤ 450` parts | Pagar seng panel lebar (bukan per-papan kecil!), perancah bambu secukupnya, material tumpuk hemat |
| **Jalan (`J1`, `J2`, `G1`)** | `≤ 350` parts | Slab panjang + marka sederhana (`CanCollide=false` pada marka/bahu tipis) |
| **Tetangga `Jl. Samas` (`exterior_only`)** | `≤ 600` parts total | Blok fasad bersih tanpa interior kosong |
| **Vegetasi Tambahan** | `≤ 700` parts total | `CanCollide=false` & `CastShadow=false` untuk seluruh daun/semak |
| **NPC & Trafik** | `≤ 4` NPC baru, `≤ 3` motor trafik | **1 loop `Heartbeat` / `BulkMoveTo`**, motor `CanCollide=false`, tanpa AI pathfinding berat |
| **Total Tambahan Batch v2** | **`≤ 3,500` parts** (total map tetap ringan `< 14,000` parts) | `Anchored=true`, tanpa `BlurEffect`, tanpa `Union`/mesh berat, tanpa `while true` liar |
| **Git Repo VPS** | Ringan & cepat | Jangan commit `docs/references/rencana_map_cimpon/*.png`, `raw_photos_private/`, atau `*.rbxl` |

### 1.C Aturan Keras (WAJIB Dipatuhi Setiap Tahap)
1. **Skala wajib `4.25 studs/m`:** Perbaiki sisa metadata stale `3.57` di `data/map/dusun_cimpon_expanded.json` & `tools/denah_editor.py` pada Tahap 1. Dilarang hardcode `3.57`.
2. **Privasi & Keamanan:**
   - **DILARANG KERAS** commit `raw_photos_private/` atau `*.rbxl` ke GitHub.
   - Jangan bocorkan `correct_index` atau `explanation` sebelum submit jawaban.
   - Pastikan file referensi `docs/references/rencana_map_cimpon/*.json` dan `MAP_V6_COORDS.md` **tidak menyertakan** foto pribadi `raw_photos_private/`.
3. **Kompatibilitas Roblox & Selene:**
   - Dilarang memakai `Enum.Material.Rubber` (pakai `Plastic`) atau `Enum.Material.CorrugatedMetal` (pakai `Metal`).
   - Dilarang memakai `BlurEffect` / `backdrop-filter` di UI aktif.
   - Semua file `.luau` wajib `--!strict` dan lolos `stylua --check src` & `selene src`.
   - Tidak boleh ada `transition-all` / loop `while true` liar; gunakan `BulkMoveTo` / single `Heartbeat`.
4. **Toko Mbak Sati = `UNDER CONSTRUCTION`:**
   - JANGAN membangun 6 kios final, booth `Teh Idaman`, atau rumah jadi dulu — gunakan flag `Config.TOKO_SATI_UNDER_CONSTRUCTION = true` dan tampilkan sebagai proyek konstruksi lengkap (termasuk **latar belakang `Z = 67.4..75.8 m` ikut dipagari seng proyek**!).
5. **Batasan VPS Linux Headless:**
   - Tidak ada GUI, tidak ada Roblox Studio, tidak ada MCP `Roblox_Studio`, tidak ada Wine/Xvfb, tidak ada browser otomatis.
   - Jangan pernah memodifikasi file biner `*.rbxl`.
   - Jangan mengklaim sudah *playtest* visual — laporkan hasil secara jujur hanya dari gate CLI (`stylua`, `selene`, `validate_data.py --strict`, `py_compile`, `rojo build`).
6. **Zero Konflik File:** Dalam 1 tahap, setiap file hanya boleh diedit oleh **tepat 1 sub-agent**.

---

## 2. Cara Menjalankan Otomatis Sekali Perintah di VPS (Timer Jeda 1 Menit)

### Opsi A — Script Wrapper Auto-Loop (PALING DIREKOMENDASIKAN)
Jalankan 1 perintah saja di VPS — otomatis mengerjakan Tahap 1 → **jeda 60 detik** → Tahap 2 → ... → Tahap 10, berhenti otomatis jika ada gate gagal atau semua 10 tahap selesai:

```bash
chmod +x tools/run_vps_phase.sh tools/run_vps_all_phases.sh

# Pastikan push collaborator & author GitHub sudah benar:
git push --dry-run origin main
export GIT_AUTHOR_NAME="ade781"
export GIT_AUTHOR_EMAIL="adabtasi.baru@Gmail.com"

# Jalankan seluruh 10 tahap otomatis dengan jeda timer 60 detik antar tahap:
AGENT_CMD="gemini -p" COOLDOWN_SEC=60 bash tools/run_vps_all_phases.sh 2>&1 | tee -a logs/vps_v2_all.log
```
*(Ganti `AGENT_CMD` sesuai CLI agent di VPS, misalnya `codex exec`, `claude -p`, atau `gemini -p`.)*

### Opsi B — Copy-Paste **1 Kali Prompt** Langsung ke AI Agent di VPS
Jika kamu menjalankan agent interaktif (tanpa wrapper bash), cukup kirim **1 prompt ini**:

```text
Baca VPS_CRON_10_PHASE_PLAN.md, docs/vps_cron_state.json, dan docs/references/rencana_map_cimpon/MAP_V6_COORDS.md secara lengkap.
Kamu berjalan HEADLESS di VPS Linux TANPA Roblox Studio/GUI/MCP/browser. Jangan edit *.rbxl dan jangan commit raw_photos_private/.
Jalankan OTOMATIS dari current_phase sampai Tahap 10:
- Setiap tahap: bagi ke tepat 5 subagent paralel (SA-1..SA-5) sesuai tabel file (0 konflik tulis).
- Setelah ke-5 subagent selesai: matikan semua subagent (kill_all), jalankan semua Verification Gates (stylua --check src, selene src, python3 tools/validate_data.py --strict, py_compile file .py yang berubah, rojo build sementara lalu hapus build/).
- Jika ada gate GAGAL: jangan push, catat last_error di docs/vps_cron_state.json, dan BERHENTI.
- Jika LOLOS: update docs/vps_cron_state.json (advance current_phase atau completed=true di Tahap 10), cek git push --dry-run origin main, lalu commit (author ade781 <adabtasi.baru@Gmail.com>) dan push ke origin main.
- Setelah selesai 1 tahap (sebelum tahap 10): beri jeda timer 1 menit (sleep 60 atau schedule 60s), lalu otomatis lanjut ke tahap berikutnya sampai seluruh 10 tahap selesai!
```

### Cek Identitas & Collaborator GitHub (Agar Grafik Kontribusi Tetap Hijau)
```bash
git config user.name "ade781"
git config user.email "adabtasi.baru@Gmail.com"
git push --dry-run origin main
```

---

## 3. Verification Gates (Wajib Lolos di Setiap Tahap)

```bash
stylua --check src
selene src
python3 tools/validate_data.py --strict
# jika ada file .py berubah/baru:
python3 -m py_compile tools/*.py
# uji kompilasi Rojo sementara lalu bersihkan:
mkdir -p build && rojo build default.project.json -o build/SimulasiUjianSD.rbxl && rm -rf build
```

---

## 4. Rencana 10 Tahap Batch v2 (5 Sub-Agent Paralel per Tahap)

> **Catatan Arsitektur Peta v6:** Seluruh posisi sudah diselaraskan ke citra satelit SIFT (`0.066 m` median error, rotasi `0.0076°`). Rincian lengkap tiap angka `(X, Z, W×D, rotasi, elevasi)` ada di [`docs/references/rencana_map_cimpon/MAP_V6_COORDS.md`](docs/references/rencana_map_cimpon/MAP_V6_COORDS.md).

---

### Tahap 1 — Fondasi Data Map v6, Fix Skala `4.25` & Validator
**Tujuan:** Menyelaraskan seluruh data peta dan konfigurasi ke koordinat satelit v6 dan skala terkunci `4.25 studs/m`.

- **SA-1 (`dusun_cimpon_expanded.json`)**: Perbarui `data/map/dusun_cimpon_expanded.json` ke layout satelit v6 (`studs_per_meter: 4.25`): `jalan_depan_selatan`, `jl_samas_kretek`, `gang_masjid`, `masjid_darussalam` (`+7.5°`), `toko_mbak_sati` (`status: "under_construction"`, `X=64.0..82.8, Z=75.8..95.5`), `toko_mbak_sati_latar_proyek` (`X=64.4..82.0, Z=67.4..75.8`, ikut dipagari seng!), `mie_ayam_bakso_merapi_2`, `nana_pancing`, `toko_putra_cell`, `rumah_messi`, `sawah_selatan_sd`, `lahan_kosong_timur`, `sawah_kecil_nana`. Hapus entri fiktif lama (`pertigaan_cimpon_selatan`, `warung_pojok_cimpon`, `pos_ronda_cimpon`, `rumah_warga_timur_09..14`, `sawah_timur_selatan`).
- **SA-2 (`Config.luau`)**: Perluas `EXPANSION_BOUNDS_M` ke `{ xMin = -55.0, xMax = 135.0, zMin = -75.0, zMax = 112.0 }`, tambah flag `TOKO_SATI_UNDER_CONSTRUCTION = true`, `MOSQUE_ENABLED = true`, dan `MAP_VERSION = "v6"`.
- **SA-3 (`validate_data.py`)**: Perbarui `tools/validate_data.py` agar memvalidasi skala wajib `4.25`, mendukung zona poligon/rotasi (`gang_masjid`, `masjid_darussalam`), mengenali `status: "under_construction"`, dan lolos overlap check v6.
- **SA-4 (`denah_editor.py`)**: Perbaiki hardcode `studs_per_meter = 3.57` menjadi `4.25` dan pastikan `build_payload()` mempertahankan field ekstra JSON (`floor_elevation_m`, `facing`, `status`, `rotation_deg`).
- **SA-5 (`Static Checker Tool`)**: Buat `tools/check_map_v6_overlaps.py` (Python stdlib) untuk memeriksa tabrakan 2D AABB antar seluruh bangunan, `Masjid Darussalam`, `Toko Mbak Sati (Proyek)`, `Jalan Depan`, `Jl. Samas Kretek`, dan `Gang Masjid`.

**Kriteria Selesai:** Skala seluruh repo konsisten `4.25`, `validate_data.py --strict` PASS, `check_map_v6_overlaps.py` 0 tabrakan kritis, semua gate hijau.

---

### Tahap 2 — Pembersihan Rumah Fiktif & Jaringan Jalan Full Map v6
**Tujuan:** Menghapus seluruh bangunan fiktif/tabrakan lama dan membangun jaringan jalan penuh (`Jalan Depan` lurus → **`Jl. Samas Kretek`** + **`Gang Masjid`** serong).

- **SA-1 (`NeighborhoodBuilder.luau`)**:
  - Hapus rumah fiktif yang menabrak kebun/Masjid: `SouthEastKampung_1`, `SouthEastKampung_2`, `EastR2_S1`, `EastR2_S2`, `EastR3_M4`, `EastR3_S1`, `EastR3_S2`, `EastR4_BackdropS`.
  - Perpanjang `BaseGround` / `SouthVillageGround` mencakup `X = -55..135 m, Z = -75..112 m`.
  - Perpanjang `KebunSelatanBarat` s.d. `Z = 76.5 m` (0 bangunan di selatan SD barat jalan).
  - Potong `GangDalamSurface` berhenti di `Z = 20.0 m` dan `GangTimurSurface` berhenti di `X = 22.0 m`.
  - Hapus komentar lama `ZERO Mosque`.
- **SA-2 (`ExpansionBuilder.luau`)**:
  - Hapus `pertigaan_cimpon_selatan` fiktif.
  - Perpanjang **`Jalan Depan` (`J1`)** lurus `X = 0.57..5.14 m` sampai `Z = 95.5 m` (menyambung mulus ke `Jl. Samas Kretek`, tanpa duplikasi slab!).
  - Bangun **`Jl. Samas Kretek` (`J2`)**: `X = -52..132 m, Z = 95.5..102.5 m` (lebar `7.0 m`, elevasi `Y = +0.40 m`), marka garis putus-putus kuning/putih, bahu jalan, & tiang listrik tepi utara.
  - Bangun **`Gang Masjid` (`G1`)**: jalan cor beton serong lebar `2.9 m` dari `(63.6..66.5, Z = 55.0)` turun ke `(60.5..63.4, Z = 95.5)` di barat `Toko Mbak Sati` (sehingga ada **2 jalur akses** menuju Toko Mbak Sati!).
- **SA-3 (`HorizonBuilder.luau`)**: Pindahkan gapura `Gate_South` ke selatan `Jl. Samas Kretek` (`Z = 108 m`) dan geser bukit/treeline selatan & timur agar tidak memotong `J2` maupun `toko putra Cell`.
- **SA-4 (`MapBuilder/init.luau`)**: Rapikan struktur folder (hilangkan double-nesting `Shops/ExpansionShops` & `Landmarks/Landmarks`), tambahkan urutan build `ExpansionMosque`, `ExpansionSamasSouth`, `ExpansionVegetation`, dan set attribute `MapVersion = "v6"`.
- **SA-5 (`Wayfinding Check`)**: Buat `tools/check_road_continuity.py` untuk memverifikasi sambungan kontinu `J1 ↔ J2`, `G1 ↔ J2`, dan `G1 ↔ Masjid` tanpa celah koordinat.

**Kriteria Selesai:** 0 rumah fiktif di selatan SD/kebun timur, 2 jalur akses menuju lokasi proyek Toko Mbak Sati terhubung penuh, semua gate hijau.

---

### Tahap 3 — Masjid Darussalam (Sesuai Street View, Rotasi `+7.5°`)
**Tujuan:** Membangun **Masjid Darussalam** autentik mengikuti foto Street View asli di **`(55.55, 44.05)` rotasi `+7.5°` searah jarum jam**.

- **SA-1 (`ExpansionMosque.luau` [NEW])**: Core builder — halaman kerikil/beton `19.6×21.0 m`, ruang shalat utama `10.4×10.0×3.65 m` (`floorY = +0.60 m`), **lantai keramik putih-krem glossy**, 8 shaf karpet hijau menghadap Barat (`-X` Kiblat), mihrab menjorok ke Barat (`1.4×3.6 m`), mimbar kayu jati, 4 tiang soko guru tengah, serambi beton putih klasik (`SR1` timur `2.4×10.0 m`, `SR2` selatan `9.0×3.6 m`), lalu rotasikan seluruh `Model` **`+7.5°` searah jarum jam**.
- **SA-2 (`ExpansionMosqueRoof.luau` [NEW])**: Atap limas **genteng keramik berglasur hijau-putih** (`12.2×11.8 m`) di atas cornice/lisplank beton putih bertingkat, leher kubah oktagonal putih (`DR1`), **kubah bawang (`onion dome`) keramik diamond hijau emerald & putih** (`Ø4.56 m`, puncak `Y = 11.50 m`) + finial/bulan sabit emas, serta **pendopo/serambi pelana kayu `PD1`** (`4.1×5.1 m`) beratap **genteng tanah liat cokelat** dengan kuda-kuda kayu ekspos di sisi depan selatan-barat!
- **SA-3 (`ExpansionMosqueProps.luau` [NEW])**: **Jendela kaca persegi tinggi berkusen kayu jati** + **3 lubang ventilasi vertikal** di atas tiap panel, **pintu ganda jati besar + ornamen kaligrafi/rooster lengkung hijau-emas**, **pagar besi putih motif silang (X-cross)** + pilar beton bertopi limas di atas plinth rendah, **gerbang terbuka tanpa atap gapura besar**, tempat wudhu 5 kran + 2 WC (`W1`), rak sandal, **tiang toa ramping putih (`MN1`)** di barat-utara, papan nama `"MASJID DARUSSALAM"`, parkir motor (`P1`), 3 pohon kelapa selatan + 3 pisang samping pendopo.
- **SA-4 (`SchoolPalette.luau`)**: Tambahkan token palet baru (`MosqueCeramicGreen`, `MosqueEmeraldDome`, `MosqueCeramicWhite`, `MosqueTeak`, `MosqueCalligraphyGold`, `ConstructionZinc`, `BambooScaffold`, `HazardYellow`, `HazardBlack`, `BrickStackRed`, `CementBagGrey`, `SandPileTan`).
- **SA-5 (`audit_luau_syntax.py`)**: Script Python untuk cek cepat `--!strict`, material ilegal (`Rubber`/`CorrugatedMetal`), `BlurEffect`, dan memastikan seluruh part dekoratif kecil `CanCollide = false` / `CastShadow = false`.

**Kriteria Selesai:** Model `MasjidDarussalam` lengkap, detail identik Street View, diputar `+7.5°`, semua gate hijau.

---

### Tahap 4 — `Toko Mbak Sati` Mode `UNDER CONSTRUCTION` (Termasuk Latar Belakang Dipagari Seng!)
**Tujuan:** Membangun **area proyek konstruksi `Toko Mbak Sati`** yang tampak hidup & realistis di lokasi satelit asli (`X = 64.0..82.8 m, Z = 75.8..95.5 m` **DAN area latar belakang `X = 64.4..82.0 m, Z = 67.4..75.8 m` ikut dipagari seng proyek!**), serta membersihkan landmark fiktif lama.

- **SA-1 (`ExpansionShops.luau`)**:
  - Hapus `WarungPojokCimpon` fiktif.
  - Ganti `buildTokoMbakSati` dengan builder **`UNDER CONSTRUCTION`** (dikendalikan flag `Config.TOKO_SATI_UNDER_CONSTRUCTION`):
    - **Pagar seng gelombang / spandek proyek** (`Enum.Material.Metal`, tinggi `2.0 m`, tiang kayu/besi) mengelilingi **SELURUH kavling depan + belakang** (`X = 64.0..82.8 m, Z = 67.4..95.5 m` — jadi **area latar `Z = 67.4..75.8 m` IKUT DIPAGARI SENG!**), dengan **gerbang proyek terbuka sebagian** di sisi Selatan (`Jl. Samas Kretek`) agar pemain tetap bisa mengintip/masuk melihat proyek.
    - Di dalam kavling depan: pelat fondasi cor beton + **`6 bay` kolom & sloof beton setengah jadi** (rebar besi mencuat di puncak kolom, lebar `K1=3.6, K2=3.6, K3=2.9, K4=2.9, K5=2.9, K6=2.9 m` = `18.8 m` menandakan calon 6 pintu kios!).
    - Di dalam kavling belakang (`Z = 67.4..75.8 m`): papan patok galian, fondasi rencana gazebo/kandang ayam bertali benang sipil, terpal biru penutup material, dan sisa tanah galian.
- **SA-2 (`ExpansionConstructionProps.luau` [NEW])**: Properti konstruksi detail & ringan: **perancah bambu (`steger`)**, tumpukan bata merah berpallet, gundukan pasir & kerikil (`WedgePart`), tumpukan sak semen abu-abu, gerobak dorong (`angkong`), molen semen kecil kuning, **kerucut lalu lintas oranye**, **pita kuning-hitam hazard** di sepanjang tepi `Jl. Samas Kretek` & `Gang Masjid`, selokan barat (`SL1`) + jembatan cor sementara, dan tiang lampu sorot proyek.
- **SA-3 (`ExpansionLandmarks.luau`)**:
  - Hapus `PosRondaCimpon` (yang dulu menabrak kubah masjid) dan `PertigaanSignpost` lama.
  - Pindahkan **`NanaPancing`** ke koordinat satelit asli **`X = 90.0..106.0 m, Z = 80.5..94.5 m`** (hadap **Selatan** ke `Jl. Samas Kretek`).
  - Tambahkan papan proyek besar berbingkai kayu di depan pagar seng: **`"TOKO MBAK SATI — SEDANG DALAM PEMBANGUNAN (SEGERA HADIR)"`** + `ProximityPrompt` info singkat (juga menyebut `"Tahap berikutnya: 6 kios, Teh Idaman, rumah, gazebo & kandang ayam"`).
- **SA-4 (`ExpansionVillage.luau`)**: Hapus `rumah_warga_timur_09..14` & `sawah_timur_selatan` lama. Bangun **`SawahKecilNana`** (`X = 80.5..94.0 m, Z = 56.0..75.5 m`) dengan alur bedengan hijau N–S, serta pelat rumput & tanah dasar bersih di **`LahanKosongTimur`** (`X = 5.5..46.0 m, Z = 29.0..74.0 m`).
- **SA-5 (`TOKO_MBAK_SATI_WIP_NOTES.md`)**: Buat `docs/references/TOKO_MBAK_SATI_WIP_NOTES.md` berisi catatan arsip blueprint 6 kios (`K1–K6`, `Teh Idaman`, `Puri Laundry`, `Drh. Septi`, `R1/R2`, `L1` Gazebo & Kandang Ayam) dan cara toggle `Config.TOKO_SATI_UNDER_CONSTRUCTION = false` saat user sudah ACC nanti.

**Kriteria Selesai:** Toko Mbak Sati tampil realistis sebagai proyek *Under Construction* berpagar seng sampai ke belakang (`Z = 67.4..95.5 m`), `PosRonda` & `WarungPojok` hilang, `NanaPancing` berada di `Jl. Samas Kretek`, semua gate hijau.

---

### Tahap 5 — Tetangga `Jl. Samas Kretek`, Vegetasi & Jalan Lengkap
**Tujuan:** Mengisi sisi utara `Jl. Samas Kretek` sesuai satelit asli, menanam pepohonan alami di lahan kosong, dan melengkapi detail jalan/parkir.

- **SA-1 (`ExpansionSamasSouth.luau` [NEW])**: Bangun fasad `exterior_only` ringan untuk seluruh tetangga nyata di utara `Jl. Samas Kretek`: **`MieAyamBaksoMerapi2`** (`X = 34.0..55.5, Z = 78.5..94.0` + sayap belakang `41.0..56.5, 68.5..76.5`), **`TokoPutraCell`** (`X = 106.5..122.0, Z = 83.0..94.5`), **`RumahMessiCluster`** (`X = -31.0..-5.0, Z = 76.5..93.5`), serta bangunan penghubung antara area Toko Sati dan Nana Pancing (`X = 83.5..89.5, Z = 82.5..94.5`).
- **SA-2 (`ExpansionVegetation.luau` [NEW])**: Isi pohon kelapa, pisang, mangga, semak, dan rumput liar secara prosedural (seed deterministik!) di `LahanKosongTimur` (`X = 6..45, Z = 29..74`), sekitar `SawahSelatanSD`, dan tepi `Gang Masjid` — **cek jarak aman** agar 0 pohon menembus jalan, masjid, atau pagar seng proyek!
- **SA-3 (`VehicleBuilder.luau`)**: Rapikan parkir motor di `Masjid Darussalam`, `Nana Pancing`, `Mie Ayam Merapi 2`, dan tepi `Jl. Samas Kretek` (pastikan roda menempel rata di elevasi jalan/paving).
- **SA-4 (`PropBuilder.luau`)**: Tambah rambu jalan baru di pertigaan `J1 × Jl. Samas Kretek` (`← SDN Cimpon / Utara | → Toko Mbak Sati (Proyek) / Nana Pancing`), lampu jalan sudut `Gang Masjid`, jembatan cor masuk proyek dari `Gang Masjid`, dan bangku/tong sampah warga.
- **SA-5 (`check_scene_budgets.py`)**: Script Python audit estimasi part count seluruh `MapBuilder/*.luau` (target total `< 16,000` parts agar tetap ringan di HP).

**Kriteria Selesai:** Seluruh koridor `SDN Cimpon → Masjid Darussalam → Toko Mbak Sati (Proyek) → Jl. Samas Kretek` terasa utuh sesuai satelit, semua gate hijau.

---

### Tahap 6 — Peningkatan Detail Aset 3D, Sekolah & Generator Papan Nama v6
**Tujuan:** Menaikkan kualitas visual seluruh peta (termasuk sekolah inti) dan menyiapkan PNG papan nama baru siap upload.

- **SA-1 (`SchoolBuilder.luau`)**: Polish detail arsitektur fasad sekolah (lisplank, ventilasi, kusen, talang hujan, aksen warna dinding) tanpa menggeser footprint.
- **SA-2 (`InteriorBuilder.luau`)**: Tambah detail mikro ruang kelas K1–K6, Ruang Guru, UKS, Kantin, & Perpustakaan (pot tanaman sudut, tumpukan buku tambahan, papan jadwal piket, hiasan dinding rapi).
- **SA-3 (`ExteriorBuilder.luau`)**: Polish halaman upacara, planter bunga, marka lapangan, selokan pinggir pagar, & plakat gerbang `MADE BY ADE7`.
- **SA-4 (`AssetIds.luau`)**: Tambah key slot opsional (`BannersDanPapanV6`) untuk `papan_proyek_toko_sati`, `papan_masjid_darussalam`, `papan_mie_ayam_merapi`, `papan_toko_putra_cell`, `rambu_jl_samas_kretek` (fallback teks UI rapi jika masih kosong).
- **SA-5 (`generate_signboards_v6.py` [NEW])**: Script Pillow Python yang menghasilkan 5 PNG papan nama tajam bergaya Bantul/Indonesia di `assets/generated_2d/banners_dan_papan_v6/` + update manifest `docs/references/generated_images_manifest.json`.

**Kriteria Selesai:** `generate_signboards_v6.py` berjalan sukses & menghasilkan 5 PNG valid, semua gate hijau.

---

### Tahap 7 — Dunia Hidup: NPC Proyek, Jemaah Masjid, Trafik `Jl. Samas` & Atmosfer
**Tujuan:** Menghidupkan desa Cimpon & `Jl. Samas Kretek` tetap super ringan (1 loop `Heartbeat` / `BulkMoveTo`).

- **SA-1 (`AmbientNpcService.luau`)**: Pindahkan `Warga_NanaPancing` ke `Jl. Samas Kretek`, hapus NPC `PosRonda` fiktif, tambahkan **2 Pekerja Proyek** berhelm kuning di dekat pagar seng `Toko Mbak Sati` (dialog sapaan `"Sedang dibangun nih, nanti kalau jadi ada 6 kios & Teh Idaman!"`), **1 Marbot / Jemaah** di serambi `Masjid Darussalam`, dan **1 Penjual/Warga** di `Mie Ayam & Bakso Merapi 2`.
- **SA-2 (`EnvironmentMotionService.luau`)**: Tambah animasi ringan pita hazard proyek berkibar pelan, terpal bergoyang tipis, dan siluet burung pagi terbang melintasi sawah selatan via 1 loop efisien.
- **SA-3 (`TrafficService.luau` [NEW])**: Trafik dekoratif ultra-ringan: 3 motor warga melaju pelan 2 arah di `Jl. Samas Kretek` (`X = -50..130 m`), `CanCollide = false` agar tidak menabrak pemain, pakai `BulkMoveTo` single loop (bisa dimatikan via atribut server).
- **SA-4 (`AtmosphereService.luau`)**: Tambah pencahayaan hangat otomatis pada **lampu sorot proyek `Toko Mbak Sati`** dan **lampu serambi `Masjid Darussalam`** saat suasana sore/menjelang maghrib.
- **SA-5 (`init.server.luau`)**: Daftarkan `TrafficService` & `DailyChallengeService` stub aman dengan `pcall` dan urutan boot bersih.

**Kriteria Selesai:** Semua service terhubung tanpa `while true` liar, 0 error selene/stylua/rojo.

---

### Tahap 8 — Fitur Gameplay & Edukasi Baru (Tantangan Harian, Kuis Kilat & Lencana)
**Tujuan:** Menambah kedalaman permainan edukasi untuk siswa SD.

- **SA-1 (`Types.luau`)**: Tambah definisi `--!strict` untuk `DailyChallengeState`, `LandmarkVisit`, `BadgeProgress`, dan `MinimapPin`.
- **SA-2 (`DailyChallengeService.luau` [NEW])**: Tantangan Harian 5 soal acak lintas mapel sesuai kelas pemain, bonus streak harian, & fallback in-memory aman jika DataStore lokal nonaktif.
- **SA-3 (`ReportService.luau`)**: Tambah pelacakan lencana eksplorasi Dusun Cimpon (`Penjelajah Cimpon`, `Ziarah Masjid Darussalam`, `Pengawas Proyek`, `Pejuang Harian`) + validasi batas nilai server-side.
- **SA-4 (`ExamService.luau`)**: Tambah mode **`"quick_5"` (Kuis Kilat 5 Soal)** untuk bermain cepat saat jalan-jalan, lengkap dengan validasi tipe argumen & rate-limit per pemain.
- **SA-5 (`Remotes.luau`)**: Tambah definisi RemoteEvent/RemoteFunction baru secara type-safe (kunci jawaban tetap 100% di server!).

**Kriteria Selesai:** Seluruh kontrak tipe server↔client bersih, `--!strict` 0 warning, `validate_data.py --strict` PASS.

---

### Tahap 9 — Polish UI: Minimap Dusun Cimpon, Tab Lencana & Audio Hooks
**Tujuan:** Menyediakan navigasi mudah (mengingat map kini jauh lebih luas sampai `Jl. Samas Kretek`!) dan pengalaman audio/UI mulus di HP & PC.

- **SA-1 (`MinimapUI.luau` [NEW])**: Minimap interaktif sudut kanan atas (toggle on/off, **tanpa `BlurEffect`**, target sentuh `≥44px`) menampilkan posisi pemain real-time + pin **`SDN Cimpon`**, **`Masjid Darussalam`**, **`Toko Mbak Sati (Proyek)`**, **`Nana Pancing`**, **`Mie Ayam`**, **`Jl. Samas Kretek`**, dan **`Gang Masjid`**.
- **SA-2 (`ExamUI.luau`)**: Tambah tombol/tampilan **Kuis Kilat 5 Soal** & **Tantangan Harian** (tanpa `transition-all` / lag input).
- **SA-3 (`ReportUI.luau`)**: Tambah tab **Lencana & Jelajah** menampilkan progres penjelajahan landmark Dusun Cimpon + streak Tantangan Harian.
- **SA-4 (`AudioController.luau`)**: Hook audio opsional (graceful skip bila `AssetIds` kosong) untuk suasana proyek halus di dekat `Toko Mbak Sati`, suara desa/sawah pagi, dan bunyi notifikasi landmark/bedug lembut.
- **SA-5 (`init.client.luau`)**: Integrasikan tombol toggle Minimap, toast notifikasi *"Kamu menemukan: ..."* saat pertama kali mendekati `Masjid Darussalam`, `Toko Mbak Sati (Proyek)`, atau `Jl. Samas Kretek`, serta pastikan pill **`MADE BY ADE7`** tetap rapi.

**Kriteria Selesai:** UI responsif HP/PC, 0 `BlurEffect`, 0 memory leak listener, semua gate hijau.

---

### Tahap 10 — Optimasi 60 FPS Mobile, Audit Keamanan & Final Release v6
**Tujuan:** Audit akhir menyeluruh sebelum user melakukan bake & playtest di Roblox Studio Windows.

- **SA-1 (`audit_performance_v6.py` [NEW])**: Audit otomatis seluruh `src/server/MapBuilder/*.luau` (pastikan `CanCollide=false` & `CastShadow=false` pada dekorasi, tidak ada part dobel, total part budget mobile aman).
- **SA-2 (`LeaderboardService.luau` & `VehicleService.luau`)**: Audit keamanan, anti-exploit, rate-limit, dan pembersihan koneksi/state saat pemain keluar.
- **SA-3 (`BookReaderUI.luau` & `PosterViewerUI.luau`)**: Audit lifecycle event & memory cleanup client UI.
- **SA-4 (`FINAL_RELEASE_CHECKLIST.md`)**: Perbarui panduan Windows Studio bake v6, daftar PNG v6 baru untuk di-upload ke Asset Manager, daftar pengecekan visual (termasuk `Masjid Darussalam`, pagar seng proyek `Toko Mbak Sati` sampai belakang, `Jl. Samas Kretek`, `Gang Masjid`, `MinimapUI`), **dan panduan transisi Toko Mbak Sati dari *Under Construction* → 6 Kios Final setelah ACC**.
- **SA-5 (`vps_cron_state.json` & `README.md`)**: Tandai `completed: true`, sinkronkan ringkasan fitur v6 di `README.md`, pastikan seluruh gate CLI hijau & bersih.

**Kriteria Selesai:** `stylua --check src`, `selene src`, `python3 tools/validate_data.py --strict`, `py_compile`, dan `rojo build` seluruhnya hijau; `docs/vps_cron_state.json` → `completed: true`.
