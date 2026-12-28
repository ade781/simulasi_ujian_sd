# VPS Cronjob 10-Phase Master Plan — Simulasi Ujian SD (SDN Cimpon)

Dokumen ini adalah panduan **self-contained** untuk melanjutkan pengembangan **Simulasi Ujian SD Kelas 1–6 (SD Negeri Cimpon, Bantul, DIY)** secara otomatis di **VPS Linux (headless)** menggunakan **cronjob setiap 40 menit sekali** dengan **5 subagent paralel per fase**.

> **Instruksi cepat untuk AI Agent yang membaca file ini:**
> 1. Baca [`docs/vps_cron_state.json`](docs/vps_cron_state.json) terlebih dulu untuk melihat `current_phase` dan status fase terakhir.
> 2. Kerjakan **tepat 1 fase** yang sedang berstatus `pending` atau `retry` (jika sebelumnya gagal).
> 3. Pecah tugas ke **5 subagent paralel (`SA-1` s.d. `SA-5`)** sesuai pembagian file agar **tidak ada konflik tulis**.
> 4. Setelah semua subagent selesai, **wajib** matikan seluruh subagent (`kill_all`) lalu jalankan semua **Verification Gates** (bagian 3).
> 5. **WAJIB cek status collaborator GitHub & identitas author** terlebih dulu sebelum push (lihat bagian **2.C**): pastikan akun VPS sudah menjadi collaborator di `ade781/simulasi_ujian_sd` dan setiap commit memakai nama & email **terverifikasi** milik **Master Arya Ade Wiguna (`ade781`)** agar grafik kontribusi GitHub tetap hijau.
> 6. **Commit & push ke `main` HANYA jika seluruh gate lolos.** Jika gagal, jangan push — catat error di `docs/vps_cron_state.json` (`status: "failed"`, `last_error: "..."`) dan keluar dengan exit code non-zero.

---

## 1. Baseline Proyek Saat Ini (Commit `50c41fe`, v4)

| Komponen | Nilai Terkunci |
| :--- | :--- |
| Sekolah | **SD Negeri Cimpon** (NPSN `20400659`), Dusun Cimpon, Kalurahan Tirtosari, Kretek, Bantul, DIY `55772` |
| Skala Peta | **`7.0 px/m`** (diukur dari batang `10 m` Google Maps = `70 px`), **`3.57 studs/m`** (1:1 resmi Roblox) |
| Elevasi | Halaman **`Y = 0.00 m`** · Jalan aspal **`Y = +0.40 m`** (lebih tinggi dari halaman) · Lantai kelas **`Y = +0.65 m`** (4 anak tangga) |
| Orientasi Kelas | **ALL 6 classrooms face SOUTH (`+Z`)** — papan tulis, Garuda/Presiden/Wapres, jam dinding, dan meja guru di dinding Selatan |
| Kapasitas Kelas | **63 meja ganda = 126 `ExamSeat`** (`K1=18, K2=18, K3=24, K4=24, K5=24, K6=18`), **48 siswa NPC + 6 guru pengawas** |
| Masjid Selatan | **DIHAPUS TOTAL (`HasMasjid=false`)** — tidak ada masjid di selatan sekolah |
| Kredit Pembuat | **`MADE BY ADE7`** (plakat pilar gerbang, footer papan pengumuman, pill kiri bawah HUD) |
| Bank Soal Starter | **22 paket / 246 soal** (sebagian S1 STS + K6 `aspd_tka`) di `data/questions/` |
| Part Count Peta | `~9,205` parts (bake `< 0.25s` via `MapBuilder.buildAll(true)`) |

### Aturan Ketat (WAJIB Dipatuhi Setiap Fase)
1. **Privasi & Keamanan**:
   - JANGAN pernah commit `raw_photos_private/` atau `*.rbxl` ke GitHub Public.
   - Semua JSON soal berada di `ServerStorage.QuestionsData` — `correct_index` & `explanation` **dilarang** dikirim ke client sebelum submit.
2. **Kompatibilitas Selene & Roblox**:
   - Dilarang memakai `Enum.Material.Rubber` (gunakan `Enum.Material.Plastic`) atau `Enum.Material.CorrugatedMetal` (gunakan `Enum.Material.Metal`).
   - Dilarang memakai `BlurEffect` / `backdrop-filter` di UI saat ada input aktif.
   - Gunakan `Config.STUDS_PER_METER`, `Config.FLOOR_ELEVATION_M`, `Config.ROAD_ELEVATION_M` — jangan hardcode skala lama.
   - Semua zona perluasan map (`Toko Mbak Sati`, `Nana Pancing`, dll.) yang koordinat pastinya belum diverifikasi user **WAJIB diberi tag `[ESTIMATED]`** di field `note` agar mudah digeser user nanti lewat `tools/denah_editor.py` atau screenshot Google Maps.
3. **Browser Testing Ban**: Jangan pernah gunakan browser otomatis untuk pengujian; seluruh verifikasi di VPS wajib berbasis CLI.
4. **Konflik File**: Dalam satu fase, setiap file hanya boleh diedit oleh **tepat 1 subagent**.

### Batasan Lingkungan VPS (HEADLESS — TANPA Roblox Studio)
> **PENTING untuk AI Agent di VPS:** Kamu berjalan di **server Linux tanpa GUI dan tanpa Roblox Studio**. Jangan pernah membuang waktu mencoba memasang/menjalankan Roblox Studio, Wine, Xvfb, atau mencari koneksi MCP `Roblox_Studio`.

| Tidak Bisa Dilakukan di VPS | Yang WAJIB Dilakukan Sebagai Gantinya |
| :--- | :--- |
| **MCP `Roblox_Studio`** (`execute_luau`, `screen_capture`, `start_stop_play`, `save_place`) | Edit langsung file `.luau` / `.json` / `.py` di repo dan validasi via CLI (`stylua`, `selene`, `validate_data.py --strict`, `rojo build`). |
| **Bake peta ke `simulasi_ujian_sd.rbxl`** | JANGAN modifikasi file `.rbxl` biner dan JANGAN commit `*.rbxl`. `rojo build` hanya dipakai sementara di `build/` untuk cek kompilasi lalu dihapus. Bake dilakukan user nanti di laptop Windows. |
| **Playtest (`F5`), inspeksi visual 3D/UI, Device Emulator (HP/PC)** | Tulis kode `--!strict` yang bersih & terukur secara matematis (derive dari `denah`, cek overlap koordinat lewat Python/static check), serta catat daftar hal yang perlu dicek visual oleh user di `docs/FINAL_RELEASE_CHECKLIST.md`. |
| **Upload PNG / Audio ke Roblox Asset Manager** | Simpan hasil generator PNG (Aksara Jawa, diagram) di repo/manifest (`docs/references/generated_images_manifest.json`), biarkan `AssetIds.luau` kosong/placeholder dengan *graceful fallback* agar UI/audio tidak error saat ID belum diisi. |
| **Uji `DataStoreService` / `OrderedDataStore` cloud asli** | Selalu bungkus dengan `pcall` dan siapkan fallback in-memory yang aman untuk Studio lokal. |
| **Publish ke Roblox / aktifkan API Services** | Di luar cakupan VPS — cukup siapkan panduan lengkapnya di Fase 10 (`docs/FINAL_RELEASE_CHECKLIST.md`). |
| **Browser otomatis** | Dilarang dipakai untuk pengujian/scraping. |

**Prinsip kerja VPS:** Karena tidak ada runtime Roblox di VPS, **jangan mengklaim sudah diuji visual atau *playtest***. Laporkan hasil verifikasi secara jujur hanya dari output CLI (`stylua`, `selene`, `validate_data.py`, `py_compile`, `rojo build`), dan tulis catatan *pending manual verification* untuk diuji user di Roblox Studio Windows.

---

## 2. Setup VPS Linux & Cronjob (Setiap 40 Menit Sekali)

### A. Dependensi VPS
```bash
# 1. Sistem dasar
sudo apt-get update && sudo apt-get install -y git curl python3 python3-pip python3-venv util-linux jq

# 2. Pillow (untuk generator PNG Aksara Jawa & diagram di Fase 6)
python3 -m pip install --user pillow

# 3. Rokit + toolchain Roblox (rojo, stylua, selene)
curl -sSf https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.sh | bash
export PATH="$HOME/.rokit/bin:$PATH"
cd /path/to/simulasi_ujian_sd
rokit install --no-trust-check
```

### B. Konfigurasi Crontab (Tiap 40 Menit)
Jadikan script eksekusi executable:
```bash
chmod +x tools/run_vps_phase.sh
```
Tambahkan ke crontab (`crontab -e`):
```cron
# Jalankan 1 fase penuh setiap 40 menit (dengan flock mutex agar tidak tumpang tindih)
*/40 * * * * cd /path/to/simulasi_ujian_sd && AGENT_CMD="gemini -p" /usr/bin/bash tools/run_vps_phase.sh >> logs/vps_cron.log 2>&1
```
> **Catatan cron:** pada cron standar, `*/40 * * * *` berjalan di menit `:00` dan `:40` tiap jam (bukan interval 40 menit persis lintas pergantian jam). Jika butuh interval tepat 40 menit, gunakan `systemd` timer (`OnUnitActiveSec=40min`).
> Ganti `AGENT_CMD` sesuai CLI agent yang terpasang di VPS (`gemini -p`, `codex exec`, `claude -p`, dll.). Script `tools/run_vps_phase.sh` otomatis:
> - mengunci proses memakai `flock` agar dua cron tidak bertabrakan,
> - `git pull --ff-only origin main`,
> - mengecek `docs/vps_cron_state.json` (berhenti otomatis jika `completed: true`),
> - menjalankan prompt fase berikutnya untuk **5 subagent paralel**,
> - memvalidasi **seluruh gate CLI** (`stylua`, `selene`, `validate_data.py --strict`, `rojo build`),
> - **hanya melakukan `git commit && git push`** jika seluruh gate hijau.

### C. Cek Collaborator & Identitas Author GitHub (Agar Grafik Tetap Hijau)
Sebelum menjalankan cronjob pertama atau melakukan `git push`, agent VPS **WAJIB** memeriksa dua hal ini:

1. **Cek apakah akun VPS sudah masuk collaborator repo `ade781/simulasi_ujian_sd`:**
   ```bash
   # Cek akses push ke remote origin (tanpa mengubah repo)
   git push --dry-run origin main

   # Jika gh CLI terpasang, cek juga daftar collaborator & status login
   gh auth status
   gh repo view ade781/simulasi_ujian_sd --json viewerPermission
   ```
   - Jika `viewerPermission` bukan `ADMIN`/`WRITE`/`MAINTAIN`, atau `git push --dry-run origin main` gagal (`403` / permission denied), **BERHENTI**, jangan memaksa push, catat di `docs/vps_cron_state.json`, dan minta pemilik repo menambahkan akun VPS sebagai collaborator (serta menerima undangan collaborator).

2. **Pastikan identitas commit atas nama Master Arya Ade Wiguna (`ade781`) agar GitHub tetap hijau:**
   - GitHub menghitung kotak hijau (*contribution graph*) dari **`user.email` commit yang sudah terverifikasi** di akun GitHub target dan di-push ke branch default (`main`).
   - Konfigurasi di VPS (sesuaikan `GIT_AUTHOR_EMAIL` jika akun **Master Arya Ade Wiguna** memakai email terverifikasi berbeda / noreply GitHub):
     ```bash
     git config user.name "ade781"
     git config user.email "adabtasi.baru@Gmail.com"
     ```
   - Di `tools/run_vps_phase.sh`, override bisa dipasang lewat env var `GIT_AUTHOR_NAME` & `GIT_AUTHOR_EMAIL` (juga otomatis dipakai sebagai `GIT_COMMITTER_NAME` & `GIT_COMMITTER_EMAIL`), contoh di crontab:
     ```cron
     */40 * * * * cd /path/to/simulasi_ujian_sd && GIT_AUTHOR_NAME="ade781" GIT_AUTHOR_EMAIL="adabtasi.baru@Gmail.com" AGENT_CMD="gemini -p" /usr/bin/bash tools/run_vps_phase.sh >> logs/vps_cron.log 2>&1
     ```

---

## 3. Verification Gates (Wajib Lolos Sebelum Commit/Push)

```bash
stylua --check src
selene src
python3 tools/validate_data.py --strict
rojo build default.project.json -o build/SimulasiUjianSD.rbxl
rm -rf build
```
*(Jika ada file `tools/*.py` baru, wajib jalankan `python3 -m py_compile tools/*.py` juga.)*

---

## 4. Rencana 10 Fase Panjang (5 Subagent Paralel per Fase)

---

### Fase 1 — Fondasi VPS, CI GitHub Actions & Skema Perluasan Map Tenggara
**Tujuan:** Menyiapkan pipeline otomatis VPS/GitHub Actions, memperketat validator, dan merancang data zona perluasan Dusun Cimpon Timur & Tenggara (sampai estimasi `Toko Mbak Sati`, `Nana Pancing`, dan pertigaan desa).

- **SA-1 (`CI & Repo Hygiene`)**: Buat `.github/workflows/ci.yml` (menjalankan `stylua --check src`, `selene src`, `python3 tools/validate_data.py --strict`, dan `rojo build` di tiap push/PR) + perbarui `README.md` agar menautkan `VPS_CRON_10_PHASE_PLAN.md`.
- **SA-2 (`Expanded Map Data`)**: Buat `data/map/dusun_cimpon_expanded.json` berisi zona **`exterior_only`** ke Timur & Tenggara (`x = 18..95 m`, `z = -55..+95 m`): `jalan_selatan_lanjutan`, `pertigaan_cimpon_selatan`, `toko_mbak_sati` (`[ESTIMATED]`), `nana_pancing` (`[ESTIMATED]`), `warung_pojok_cimpon` (`[ESTIMATED]`), `pos_ronda_cimpon` (`[ESTIMATED]`), `sawah_timur_selatan`, `gang_kampung_timur_1..3`, dan 12+ kavling rumah kampung tambahan — pastikan **0 overlap** & **tanpa masjid di selatan sekolah**.
- **SA-3 (`Validator Upgrade`)**: Perbarui `tools/validate_data.py` agar ikut memvalidasi `data/map/dusun_cimpon_expanded.json`, mendeteksi tag `[ESTIMATED]`, mengecek jumlah soal minimum per paket, dan melaporkan statistik cakupan mapel per kelas (`--report`).
- **SA-4 (`MapData Wiring`)**: Perbarui `src/shared/Config.luau` (tambah konstanta `EXPANSION_ENABLED`, batas streaming map baru, dan metadata mapel/paket) + pastikan `default.project.json` tetap mengecualikan file non-runtime dan memuat `data/map/dusun_cimpon_expanded.json` bila siap.
- **SA-5 (`Asset & Upload Manifest`)**: Buat `docs/references/asset_upload_manifest.md` & `src/shared/AssetIds.luau` (lengkapi key terstruktur untuk gambar Aksara Jawa, diagram MTK/IPAS, dan slot audio SFX/ambience).

**Kriteria Selesai:** CI YAML valid, `validate_data.py --strict --report` PASS, `dusun_cimpon_expanded.json` lolos overlap check, `stylua`/`selene`/`rojo build` hijau.

---

### Fase 2 — Bank Soal Penuh Bagian 1 (Kelas 1 & Kelas 2)
**Tujuan:** Melengkapi **seluruh 9 mapel × 2 semester (STS & SAS)** untuk **Kelas 1 & Kelas 2**, masing-masing **25–30 soal orisinal** sesuai Kurikulum Merdeka SD Bantul/DIY (`bahasa_jawa` muatan lokal DIY).

- **SA-1 (`Kelas 1 Core`)**: `data/questions/kelas_1/` — `matematika`, `bahasa_indonesia`, `pendidikan_pancasila` (S1 STS ≥25 q, S1 SAS ≥25 q, S2 STS ≥25 q, S2 SAS ≥25 q).
- **SA-2 (`Kelas 1 Non-Core & Mulok`)**: `data/questions/kelas_1/` — `ipas`, `pai`, `bahasa_inggris`, `bahasa_jawa`, `sbdp`, `pjok` (minimal S1 STS & S2 SAS ≥25 q/paket).
- **SA-3 (`Kelas 2 Core`)**: `data/questions/kelas_2/` — `matematika`, `bahasa_indonesia`, `pendidikan_pancasila` (S1 STS/SAS & S2 STS/SAS ≥25 q/paket).
- **SA-4 (`Kelas 2 Non-Core & Mulok`)**: `data/questions/kelas_2/` — `ipas`, `pai`, `bahasa_inggris`, `bahasa_jawa`, `sbdp`, `pjok` (minimal S1 STS & S2 SAS ≥25 q/paket).
- **SA-5 (`QA & Pedagodik K1-K2`)**: Audit seluruh ID unik, bahasa ramah anak SD kelas rendah (kalimat pendek, jelas), pembahasan akurat, distractor masuk akal, lalu jalankan `validate_data.py --strict`.

**Kriteria Selesai:** Tidak ada ID duplikat, semua paket K1–K2 punya ≥25 soal lengkap dengan `explanation` & `topic`, validator strict PASS.

---

### Fase 3 — Bank Soal Penuh Bagian 2 (Kelas 3 & Kelas 4)
**Tujuan:** Melengkapi seluruh **9 mapel × Semester 1 & 2 (STS & SAS)** untuk **Kelas 3 & Kelas 4** dengan **25–30 soal/paket** berkualitas HOTS ringan–sedang.

- **SA-1 (`Kelas 3 Core`)**: `matematika`, `bahasa_indonesia`, `ipas` (S1 STS/SAS & S2 STS/SAS ≥25 q/paket).
- **SA-2 (`Kelas 3 Complement`)**: `pendidikan_pancasila`, `bahasa_inggris`, `bahasa_jawa`, `pai`, `sbdp`, `pjok` (S1 & S2 ≥25 q/paket).
- **SA-3 (`Kelas 4 Core`)**: `matematika`, `bahasa_indonesia`, `ipas` (S1 STS/SAS & S2 STS/SAS ≥25 q/paket).
- **SA-4 (`Kelas 4 Complement`)**: `pendidikan_pancasila`, `bahasa_inggris`, `bahasa_jawa`, `pai`, `sbdp`, `pjok` (S1 & S2 ≥25 q/paket).
- **SA-5 (`QA & Consistency`)**: Audit ejaan PUEBI/EYD, kesesuaian kunci jawaban `correct_index` (0–3), distribusi huruf jawaban merata, dan `validate_data.py --strict`.

**Kriteria Selesai:** Seluruh paket Kelas 3 & 4 terisi ≥25 soal/paket, validator strict PASS, `rojo build` hijau.

---

### Fase 4 — Bank Soal Penuh Bagian 3 (Kelas 5 + Kelas 6 Inti & TKA/TKAD)
**Tujuan:** Melengkapi seluruh mapel **Kelas 5** serta menaikkan kapasitas paket inti **Kelas 6** termasuk **Try Out / TKA / TKAD (ASPD) 30–40 soal/paket**.

- **SA-1 (`Kelas 5 Core`)**: `matematika`, `bahasa_indonesia`, `ipas` (S1 STS/SAS & S2 STS/SAS ≥25–30 q/paket).
- **SA-2 (`Kelas 5 Complement`)**: `pendidikan_pancasila`, `bahasa_inggris`, `bahasa_jawa`, `pai`, `sbdp`, `pjok` (S1 & S2 ≥25 q/paket).
- **SA-3 (`Kelas 6 Core S1/S2`)**: `matematika`, `bahasa_indonesia`, `ipas` (S1 STS/SAS & S2 STS/SAS ≥30 q/paket).
- **SA-4 (`Kelas 6 TKA / TKAD / ASPD`)**: Perluas `matematika_s2_aspd_tka.json`, `bahasa_indonesia_s2_aspd_tka.json`, dan `ipas_s2_aspd_tka.json` menjadi **35–40 soal** berstandar literasi & numerasi DIY/Bantul lengkap dengan pembahasan bertahap.
- **SA-5 (`Fact-Check Matematika & IPA`)**: Tulis & jalankan script verifikasi Python sementara di `tools/` untuk mengecek perhitungan numerik soal MTK/IPA dan distribusi `correct_index`, lalu `validate_data.py --strict`.

**Kriteria Selesai:** Kelas 5 lengkap & K6 TKA/TKAD ≥35 soal/paket, 0 error validator, `rojo build` hijau.

---

### Fase 5 — Bank Soal Penuh Bagian 4 (Kelas 6 Pelengkap & Audit Total K1–K6)
**Tujuan:** Menuntaskan sisa mapel Kelas 6 dan membuat laporan statistik cakupan bank soal nasional + lokal DIY.

- **SA-1 (`Kelas 6 Mulok & Bahasa`)**: `bahasa_jawa` (S1/S2 STS & SAS ≥30 q/paket, mencakup unggah-ungguh krama/ngoko, tembang macapat, wayang/budaya Yogyakarta, pasangan aksara Jawa deskriptif).
- **SA-2 (`Kelas 6 Pancasila & PAI`)**: `pendidikan_pancasila` & `pai` (S1/S2 STS & SAS ≥25–30 q/paket).
- **SA-3 (`Kelas 6 English, SBdP, PJOK`)**: `bahasa_inggris`, `sbdp`, `pjok` (S1/S2 STS & SAS ≥25 q/paket).
- **SA-4 (`Question Deduplication & Balancing`)**: Audit lintas semua file `data/questions/` untuk soal yang mirip/duplikat, seimbangkan `topic` dan distribusi `correct_index` (25% A/B/C/D).
- **SA-5 (`Catalog Report & Doc Sync`)**: Buat generator ringkasan `tools/report_question_bank.py` dan perbarui `CURRICULUM_AND_QUESTION_BANK.md` dengan tabel total paket & jumlah soal aktual per kelas.

**Kriteria Selesai:** 100% mapel K1–K6 terisi penuh, laporan cakupan tertulis otomatis, validator strict PASS.

---

### Fase 6 — Generator Aset 2D Otomatis (Aksara Jawa & Diagram Soal)
**Tujuan:** Menghasilkan aset PNG transparan siap upload ke Roblox Asset Manager untuk soal yang butuh gambar (Aksara Jawa, pecahan, bangun datar, sudut, jam, arah mata angin).

- **SA-1 (`Aksara Jawa Generator`)**: Buat `tools/generate_aksara_jawa.py` (Pillow) untuk merender PNG transparan `512×512` untuk 20 aksara nglegena (`ha..nga`) + sandhangan dasar + pasangan contoh, dengan fallback bersih jika font TTF Jawa tidak ada (gambar path/instruksi download Noto Sans Javanese).
- **SA-2 (`Math Diagram Generator`)**: Buat `tools/generate_math_diagrams.py` untuk diagram lingkaran pecahan, bangun datar berdimensi (cm), sudut busur derajat, dan jam dinding analog.
- **SA-3 (`IPAS & Map Diagram Generator`)**: Buat `tools/generate_ipas_diagrams.py` untuk rantai makanan sederhana, kompas arah mata angin, siklus air, dan denah lokasi sekolah.
- **SA-4 (`Client Image Support`)**: Perbarui `src/shared/Types.luau`, `src/server/Services/ExamService.luau`, dan `src/client/ExamUI.luau` agar soal berfield `image_ref` menampilkan `ImageLabel` responsif (dengan fallback rapi jika ID di `AssetIds.luau` masih kosong).
- **SA-5 (`Upload Checklist & Manifest Sync`)**: Buat `docs/references/generated_images_manifest.json` berisi mapping `image_ref -> file_path -> question_ids` dan panduan upload massal ke Roblox Asset Manager.

**Kriteria Selesai:** Semua script Python lolos `py_compile` & berjalan sukses di VPS (output folder `build/generated_assets/` atau `assets/generated_2d/` terverifikasi), Luau lolos `stylua` & `selene`.

---

### Fase 7 — Perluasan Besar Peta Dusun Cimpon (Timur & Tenggara: Toko Mbak Sati & Nana Pancing)
**Tujuan:** Membangun modul baru `ExpansionBuilder.luau` yang membaca `data/map/dusun_cimpon_expanded.json` agar pemain bisa jalan-jalan lebih jauh ke selatan-timur melewati `Toko Mbak Sati`, `Nana Pancing`, pertigaan desa, `pos ronda`, dan hamparan sawah Bantul (`exterior_only`, ringan & ramah 60 FPS).

- **SA-1 (`ExpansionBuilder Core & Roads`)**: Buat `src/server/MapBuilder/ExpansionBuilder.luau` — sambungan jalan aspal desa polos ke selatan/timur (`Y = Config.ROAD_ELEVATION_M`), pertigaan T/Y Cimpon, bahu tanah, selokan beton, dan tiang listrik berlanjut mulus tanpa gap.
- **SA-2 (`Toko Mbak Sati & Warung Pojok`)**: Bangun fasad detail **`Toko Mbak Sati`** (`[ESTIMATED]`): kanopi biru/hijau, papan nama toko kelontong, etalase kaca luar, rak galon/tabung gas melon hijau, bangku kayu depan, motor terparkir, dan `Warung Pojok Cimpon`.
- **SA-3 (`Nana Pancing & Pos Ronda`)**: Bangun fasad detail **`Nana Pancing`** (`[ESTIMATED]`): papan nama biru/putih bergambar ikon pancing sederhana, teras beratap seng/galvalum, rak joran pajangan depan, ember umpan, ditambah **`Pos Ronda Cimpon`** dari bambu/kayu beratap genteng lengkap dengan kentongan.
- **SA-4 (`Outer Village & Sawah Timur`)**: Bangun klaster rumah kampung tambahan di sepanjang gang timur & selatan, gapura kecil gang kampung, sawah hijau berpetak di sisi timur-selatan, dan pohon kelapa/pisang/mangga di horizon.
- **SA-5 (`MapBuilder Integration & Wayfinding`)**: Integrasikan `ExpansionBuilder` di `src/server/MapBuilder/init.luau` (dengan flag `Config.EXPANSION_ENABLED`), tambahkan papan penunjuk arah kayu di pertigaan (`← SDN Cimpon | → Toko Mbak Sati / Nana Pancing`), dan pastikan **tidak ada tabrakan** dengan zona lama.

**Kriteria Selesai:** `rojo build` hijau, `stylua` & `selene` 0 error/warning, semua landmark berlabel `[ESTIMATED]` pada `note` JSON, part count perluasan tetap ringan (`< 4,500` parts tambahan).

---

### Fase 8 — Dunia Hidup & Suasana Pagi Desa Bantul
**Tujuan:** Membuat lingkungan sekolah & sekitar terasa hidup namun tetap super ringan di HP (`BulkMoveTo` single loop).

- **SA-1 (`Village Ambient NPCs`)**: Buat `src/server/Services/AmbientNpcService.luau` — 1 guru piket penyambut di gerbang sekolah, 3–4 warga desa santai di sekitar jalan/toko (`Toko Mbak Sati`, `Nana Pancing`, `Suro Garage`), dan 2 siswa bermain ringan di halaman/gazebo (tidak mengganggu ruang ujian).
- **SA-2 (`Environmental Motion`)**: Animasi ringan kipas angin plafon kelas, kibaran bendera Merah Putih di `TiangBendera`, dan efek kupu-kupu/burung pagi sederhana dengan 1 loop hemat CPU.
- **SA-3 (`Dynamic Time-of-Day Mood`)**: Buat `src/server/Services/AtmosphereService.luau` — siklus suasana pagi→siang hangat (`07:00–11:30 WIB`) yang halus dan opsi di Pengaturan untuk mengunci suasana Pagi Cerah.
- **SA-4 (`Audio Hooks & Bell Schedule`)**: Perluas `src/client/AudioController.luau` dengan bunyi bel masuk/selesai ujian, audio suasana pagi desa (volume mengikuti slider Pengaturan), tetap graceful-skip jika `AssetIds.luau` kosong.
- **SA-5 (`Interactive Sign Inspection`)**: Tambah `ProximityPrompt` ringan (`Baca Info Lokasi`) pada papan nama landmark utama (`Toko Mbak Sati`, `Nana Pancing`, `Suro Garage`, `Bengkel LAS`, `Perpustakaan Tunas Ilmu`, `Mushola`) yang menampilkan toast singkat informasi Dusun Cimpon.

**Kriteria Selesai:** Semua service terhubung rapi di `init.server.luau` / `init.client.luau`, tidak ada loop `while true` liar, `stylua`/`selene`/`rojo build` hijau.

---

### Fase 9 — Fitur Gameplay Ujian & Analitik Rapor Tingkat Lanjut
**Tujuan:** Memperkaya loop inti ujian agar benar-benar bermanfaat untuk siswa SD belajar menghadapi STS, SAS, dan TKA/TKAD.

- **SA-1 (`Practice Mode / Mode Latihan`)**: Tambah mode `"practice"` di `Config.luau`, `Types.luau`, dan `ExamService.luau` — tanpa batas waktu ketat, siswa dapat langsung melihat benar/salah + pembahasan setelah menjawab tiap soal.
- **SA-2 (`Topic Mastery & Weakest Topics`)**: Perluas `ReportService.luau` untuk melacak akurasi per `topic` (mis. `Pecahan`, `Aksara Jawa`, `Teks Bacaan`) dan rekomendasi topik yang perlu diulang.
- **SA-3 (`ExamUI Polish & Accessibility`)**: Tambah pintasan keyboard PC (`1–4` / `A–D` pilih jawaban, `←/→` pindah soal, `R` ragu-ragu), penyesuaian `textScale` real-time pada seluruh teks soal/opsi, serta indikator progres visual yang ramah layar HP kecil.
- **SA-4 (`ReportUI Analytics & Charts`)**: Tambah tab **Statistik** di `ReportUI.luau` dengan bar grafik sederhana (pure UI Frame, zero library berat) nilai per mapel, riwayat 10 ujian terakhir, dan topik terlemah.
- **SA-5 (`Server Leaderboard`)**: Buat `src/server/Services/LeaderboardService.luau` (in-memory + `OrderedDataStore` fallback aman untuk Studio lokal) dan tampilkan **Papan Nilai Terbaik** mingguan per kelas di `ReportUI` dan papan fisik dekat `Ruang Guru`.

**Kriteria Selesai:** Alur `pick -> answer -> submit -> review -> stats -> leaderboard` type-safe (`--!strict`), 0 `BlurEffect`, semua target sentuh `≥ 44px`.

---

### Fase 10 — Optimasi Performa 60 FPS Mobile, Audit Keamanan & Final Release
**Tujuan:** Mengaudit dan mengoptimalkan seluruh proyek sebelum *bake* & *publish* di laptop Windows.

- **SA-1 (`Performance & Physics Audit`)**: Audit `MapBuilder/*.luau` untuk mematikan `CanCollide` & `CastShadow` pada part dekoratif/daun/atap tinggi, pastikan `StreamingEnabled` siap (`ModelStreamingMode = Atomic` hanya pada model kecil penting), dan pangkas part redundan.
- **SA-2 (`Security & Anti-Cheat Audit`)**: Audit `ExamService.luau`, `ReportService.luau`, `LeaderboardService.luau`, dan `Remotes.luau` — validasi tipe argumen dari client, rate-limiting request remote, pastikan `correct_index`/`explanation` tidak pernah bocor sebelum submit, dan cegah manipulasi skor.
- **SA-3 (`Client Memory & INP Audit`)**: Audit `ExamUI.luau`, `ReportUI.luau`, `AudioController.luau`, dan `init.client.luau` — pastikan tidak ada memory leak koneksi event, tidak ada `transition-all` / blur lag, dan cleanup rapi saat modal ditutup.
- **SA-4 (`Full Codebase Cleanliness`)**: Perbaiki semua dead code, komentar tidak perlu, dan ketidaksesuaian `--!strict` / dokumentasi pada `src/`.
- **SA-5 (`Release & Studio Bake Checklist`)**: Buat `docs/FINAL_RELEASE_CHECKLIST.md` berisi langkah exact saat kembali ke laptop Windows (`git pull`, `rojo build`, `MapBuilder.buildAll(true)`, upload PNG/audio ke Asset Manager, isi `AssetIds.luau`, test Device Emulator HP/PC, aktifkan API Services, catatan privasi nama sekolah asli sebelum publish).

**Kriteria Selesai:** `stylua --check src`, `selene src`, `python3 tools/validate_data.py --strict`, `rojo build` seluruhnya hijau; `docs/vps_cron_state.json` ditandai `"completed": true`.
