# Checklist Rilis Final & Bake Studio — Simulasi Ujian SD (SD Negeri Cimpon)

Checklist langkah demi langkah untuk saat kembali ke PC Windows: menarik perubahan terbaru, menjalankan seluruh gerbang QA, menghasilkan & mengunggah aset 2D, melakukan bake peta di Roblox Studio, menguji di PC & Device Emulator HP, lalu memublikasikan ke Roblox dengan aman.

> Kredit resmi game: **`MADE BY ADE7`** (terdefinisi di `src/shared/Config.luau`).

---

## 1. Sinkronisasi Repo & Instalasi Toolchain

- [ ] Buka PowerShell / terminal di root proyek `simulasi_ujian_sd`.
- [ ] Tarik commit terbaru dari `main`:
  ```powershell
  git pull origin main
  ```
- [ ] Pastikan toolchain Luau/Rojo terpasang sesuai `rokit.toml`:
  ```powershell
  rokit install --no-trust-check
  ```
  Verifikasi cepat versi:
  ```powershell
  rojo --version; stylua --version; selene --version
  ```
- [ ] Pastikan Python 3 dan Pillow (`PIL`) tersedia untuk skrip aset & denah:
  ```powershell
  python3 --version
  python3 -m pip install --upgrade pillow
  ```
  *(Jika di Windows hanya ada perintah `python`, ganti `python3` dengan `python` pada seluruh perintah di bawah.)*
- [ ] Pastikan Node.js tersedia untuk skrip QA bank soal:
  ```powershell
  node --version
  ```

---

## 2. Jalankan Seluruh CLI Quality Gates

Pastikan **semua** perintah di bawah keluar dengan exit code `0` tanpa error:

- [ ] Format Luau (`stylua`):
  ```powershell
  stylua --check src
  ```
- [ ] Lint Luau (`selene`):
  ```powershell
  selene src
  ```
- [ ] Validasi sintaks seluruh skrip Python:
  ```powershell
  python3 -m py_compile tools/*.py
  ```
- [ ] Validasi ketat bank data & soal:
  ```powershell
  python3 tools/validate_data.py --strict --report
  ```
- [ ] Buat laporan ringkas bank soal (Markdown):
  ```powershell
  python3 tools/report_question_bank.py --markdown
  ```
- [ ] Uji build Rojo & bersihkan artefak sementara:
  - PowerShell:
    ```powershell
    rojo build default.project.json -o build/SimulasiUjianSD.rbxl; if ($LASTEXITCODE -eq 0) { Remove-Item -Recurse -Force build }
    ```
  - Git Bash / POSIX:
    ```bash
    rojo build default.project.json -o build/SimulasiUjianSD.rbxl && rm -rf build
    ```
- [ ] QA Node untuk bank soal (kelas 1–6 minimal 25 soal, keseimbangan, dan duplikat):
  ```powershell
  node tools/qa_questions.js --grades=1,2,3,4,5,6 --min=25
  node tools/check_question_balance.js --strict
  node tools/check_question_dupes.js
  ```

---

## 3. Generate & Upload Aset 2D (Aksara Jawa & Diagram)

- [ ] Jalankan ketiga generator gambar 2D (output ke `assets/generated_2d/`):
  ```powershell
  python3 tools/generate_aksara_jawa.py
  python3 tools/generate_math_diagrams.py
  python3 tools/generate_ipas_diagrams.py
  ```
- [ ] Cek hasil PNG secara visual (tidak terpotong, kontras jelas, latar transparan/bersih sesuai `docs/references/generated_images_manifest.json`).
- [ ] Buka **Roblox Studio → View → Asset Manager → Images** (atau Creator Dashboard → Creations → Development Items → Decals/Images) dan unggah seluruh PNG hasil generate.
- [ ] Catat setiap `rbxassetid://...` yang berhasil diunggah & lulus moderasi.
- [ ] Isi seluruh ID di:
  - `src/shared/AssetIds.luau` (bagian `Images` untuk `aksara_*`, `math_*`, `ipas_*`, dan `map_sdn_cimpon_denah`; serta `Audio` / `Models` jika ikut diunggah).
  - `docs/references/generated_images_manifest.json` (field `asset_id` dan ubah `status` menjadi siap pakai/uploaded).
- [ ] Rujuk daftar lengkap aset pada `docs/references/asset_upload_manifest.md` agar tidak ada yang terlewat.
- [ ] Jalankan ulang `stylua --check src` dan `selene src` setelah mengedit `src/shared/AssetIds.luau`.

---

## 4. Bake Map di Roblox Studio

- [ ] Jalankan Rojo server dari root repo:
  ```powershell
  rojo serve default.project.json
  ```
- [ ] Buka Roblox Studio dengan place kosong (Baseplate) atau file place proyek, lalu klik **Plugins → Rojo → Connect**.
- [ ] Pastikan `src/server/MapBuilder` dan seluruh modul tersinkron tanpa warning.
- [ ] Jalankan bake peta lewat **Command Bar** Studio (ubah parameter `true` agar memaksa rebuild penuh):
  ```lua
  require(game.ServerScriptService.Server.MapBuilder).buildAll(true)
  ```
  *(Pada runtime normal di `src/server/init.server.luau`, server memanggil `MapBuilder.buildAll(false)` sehingga menggunakan map yang sudah di-bake di `Workspace`.)*
- [ ] Inspeksi visual landmark utama SD Negeri Cimpon **dan** landmark ekspansi berlabel `[ESTIMATED]`:
  - `Toko Mbak Sati`
  - `Nana Pancing`
  - `Warung Pojok Cimpon`
  - `Pos Ronda Cimpon`
- [ ] Periksa proporsi jalan, pagar, pintu masuk, jarak antarbangunan, pencahayaan, dan collision (tidak ada pemain tersangkut atau part melayang).
- [ ] Jika posisi/skala landmark `[ESTIMATED]` perlu disesuaikan, edit denah menggunakan:
  ```powershell
  python3 tools/denah_editor.py
  ```
  lalu sync ulang dan jalankan kembali `MapBuilder.buildAll(true)`.
- [ ] Simpan file place (`.rbxl` / Publish to Roblox sebagai draft privat) setelah peta baked terlihat rapi.

---

## 5. Playtest PC & Device Emulator HP

- [ ] Aktifkan akses DataStore untuk pengujian di Studio: **Game Settings → Security → Enable Studio Access to API Services = ON**.
- [ ] Aktifkan / cek **Workspace → StreamingEnabled** sesuai target performa mobile.
- [ ] Jalankan Playtest di **PC**:
  - Performa stabil mendekati **60 FPS** (cek `MicroProfiler` / `Shift+F5`).
  - Shortcut keyboard ujian & navigasi UI berfungsi normal.
  - Tab **Statistik** memuat data riwayat/nilai dengan benar (dan tersimpan via DataStore saat rejoin).
  - **Ambient NPCs** berjalan/bertindak wajar tanpa menghalangi jalur pemain.
  - Efek lingkungan hidup: burung, bendera berkibar, kipas angin berputar, dan suara ambient (jika `AssetIds.Audio` sudah terisi).
  - Notifikasi / **toast signs** muncul terbaca dan tidak menumpuk.
  - Gambar soal (`imageRef`) tampil tajam di layar ujian (Aksara Jawa, diagram Matematika & IPAS); fallback teks aman jika ada ID kosong.
- [ ] Ulangi Playtest dengan **Device Emulator HP** (Test → Device, mis. resolusi layar ponsel portrait & landscape):
  - Tidak ada tombol UI terpotong, terlalu kecil, atau tertutup notch/touch controls.
  - Scroll daftar soal, pilihan ganda, dan tab Statistik nyaman disentuh.
  - Frame rate tetap lancar saat `StreamingEnabled` aktif.
- [ ] Cek Output window: tidak ada error merah dari server maupun client.

---

## 6. Cek Privasi & Roblox Community Standards Sebelum Publish Publik

- [ ] **Moderasi nama & alamat sekolah asli**: pastikan penyebutan nama/identitas **SD Negeri Cimpon** dan teks papan/dialog tidak melanggar Roblox Community Standards terkait informasi pribadi (PII) atau lokasi sensitif.
- [ ] **Zero foto pribadi / pelat nomor di repo GitHub Public**: periksa ulang `docs/photos/` dan file referensi agar tidak ada wajah anak/siswa yang dapat dikenali, pelat nomor kendaraan, nomor telepon, atau alamat rumah pribadi yang ikut ter-commit.
- [ ] **Atribusi kreator**: pastikan kredit **`MADE BY ADE7`** tampil sesuai di UI/metadata game (`src/shared/Config.luau`).
- [ ] **Pengaturan Publish Roblox**:
  - Isi judul, deskripsi, ikon, dan thumbnail yang aman untuk semua umur.
  - Pastikan genre & kuesioner kematangan konten (*Maturity & Compliance*) diisi jujur (edukasi/simulasi sekolah).
  - Set `Studio Access to API Services` sesuai kebutuhan, simpan versi final, lalu ubah status ke **Public**.

---

## 7. Batch v2 — Map v6 (Masjid Darussalam, Koridor Jl. Samas Kretek & Toko Mbak Sati WIP)

Bagian ini melengkapi checklist rilis di atas untuk pembaruan **Batch v2 — Map v6**.

### 7.1 CLI Quality Gates (Map v6)

Pastikan **semua** perintah di bawah keluar dengan exit code `0`:

- [ ] Format & lint Luau:
  ```powershell
  stylua --check src
  selene src
  ```
- [ ] Validasi sintaks seluruh skrip Python:
  ```powershell
  python3 -m py_compile tools/*.py
  ```
- [ ] Validasi ketat bank data & soal:
  ```powershell
  python3 tools/validate_data.py --strict --report
  ```
- [ ] Audit spasial, kontinuitas jalan, budget scene, sintaks Luau & performa Map v6:
  ```powershell
  python3 tools/check_map_v6_overlaps.py
  python3 tools/check_road_continuity.py
  python3 tools/check_scene_budgets.py
  python3 tools/audit_luau_syntax.py
  python3 tools/audit_performance_v6.py
  ```
- [ ] Uji build Rojo & bersihkan artefak sementara:
  - PowerShell:
    ```powershell
    rojo build default.project.json -o build/SimulasiUjianSD.rbxl; if ($LASTEXITCODE -eq 0) { Remove-Item -Recurse -Force build }
    ```
  - Git Bash / POSIX:
    ```bash
    rojo build default.project.json -o build/SimulasiUjianSD.rbxl && rm -rf build
    ```

### 7.2 Generate & Upload 5 Papan/Rambu Map v6

- [ ] Jalankan generator papan/rambu Map v6 (output ke `assets/generated_2d/banners_dan_papan_v6/`):
  ```powershell
  python3 tools/generate_signboards_v6.py
  ```
- [ ] Buka **Roblox Studio → View → Asset Manager → Images** dan unggah 5 file PNG berikut:
  - `papan_proyek_toko_sati.png`
  - `papan_masjid_darussalam.png`
  - `papan_mie_ayam_merapi.png`
  - `papan_toko_putra_cell.png`
  - `rambu_jl_samas_kretek.png`
- [ ] Catat seluruh `rbxassetid://...` yang lulus moderasi, lalu isi ke `src/shared/AssetIds.luau` pada tabel `AssetIds.BannersDanPapanV6`:
  - `papan_proyek_toko_sati`
  - `papan_masjid_darussalam`
  - `papan_mie_ayam_merapi`
  - `papan_toko_putra_cell`
  - `rambu_jl_samas_kretek`
- [ ] Jalankan ulang `stylua --check src` dan `selene src` setelah mengedit `src/shared/AssetIds.luau`.

### 7.3 Verifikasi Visual & Fungsional di Roblox Studio (Map v6)

Setelah `MapBuilder.buildAll(true)` dan Playtest berjalan:

- [ ] **`Masjid Darussalam` (`+7.5°`)**: orientasi miring `+7.5°` rapi, tidak menabrak bangunan/jalan sekitar, akses masuk & papan nama terbaca jelas.
- [ ] **`Toko Mbak Sati` (`UNDER CONSTRUCTION`)**: pagar seng perimeter depan + belakang terpasang rapat pada rentang `Z = 67.4..95.5 m` (tidak ada part melayang/celah aneh), papan proyek tampil jelas.
- [ ] **`Jl. Samas Kretek`**: permukaan aspal, marka, lebar jalur, dan rambu penunjuk arah tersambung mulus tanpa celah atau *z-fighting*.
- [ ] **`Gang Masjid`**: tersambung rapi dari `Jl. Samas Kretek` menuju `Masjid Darussalam` dan sisi barat area proyek Toko Mbak Sati.
- [ ] **`Nana Pancing`**: bangunan, papan nama, dan posisi terhadap jalan utama rapi & bebas overlap.
- [ ] **`Mie Ayam & Bakso Merapi 2`**: fasad, papan nama, dan area depan proporsional serta tidak menghalangi jalur lalu lintas.
- [ ] **`Toko Putra Cell`**: fasad, papan nama, dan akses masuk jelas terbaca.
- [ ] **`Rumah Messi`**: posisi, proporsi, pagar, dan collision rapi tanpa part melayang.
- [ ] **`TrafficService` (motorbikes)**: motor melaju wajar mengikuti jalur jalan, tidak menembus bangunan/pagar seng, dan tidak menimbulkan lag.
- [ ] **`MinimapUI`**: tata letak Map v6 (koridor selatan, landmark baru, dan indikator posisi pemain) tampil akurat & mudah dibaca di PC maupun HP.
- [ ] **`Kuis Kilat 5 Soal`**: alur mulai, jawab, skor akhir, dan tombol keluar berjalan mulus tanpa error.
- [ ] **Tab `Jelajah`**: daftar lokasi/teleport atau panduan jelajah memuat landmark Map v6 dengan benar dan tidak terpotong di layar HP.

### 7.4 Mengaktifkan Build Final Toko Mbak Sati (Setelah ACC User)

Rujuk arsip lengkap denah 6 kios, `R1/R2`, dan latar belakang `L1` di [TOKO_MBAK_SATI_WIP_NOTES.md](file:///c:/Users/Administrator/Documents/ad/simulasi_ujian_sd/docs/references/TOKO_MBAK_SATI_WIP_NOTES.md).

- [ ] Pastikan ACC final user sudah diterima untuk denah final 6 kios (`K1–K6`, **Teh Idaman**, **Puri Laundry**, **Drh. Septi**, `R1/R2`, dan `L1`).
- [ ] Ubah flag di [Config.luau](file:///c:/Users/Administrator/Documents/ad/simulasi_ujian_sd/src/shared/Config.luau#L41):
  ```luau
  TOKO_SATI_UNDER_CONSTRUCTION = false,
  ```
- [ ] Pastikan `buildTokoMbakSati` di `src/server/MapBuilder/ExpansionShops.luau` menonaktifkan pagar seng *under construction* dan merender versi final 6 kios.
- [ ] Rebuild peta (`MapBuilder.buildAll(true)`), verifikasi visual tidak ada overlap/celah di `Z = 67.4..95.5 m`, lalu perbarui status pada `docs/references/TOKO_MBAK_SATI_WIP_NOTES.md`.

---

## 8. Batch v3 — Kehidupan Sekolah & NPC Dinamis Terjadwal

Bagian ini melengkapi checklist rilis untuk pembaruan **Batch v3 — Kehidupan Sekolah & NPC Dinamis Terjadwal**.

### 8.1 CLI Quality Gates (Batch v3)

Pastikan **semua** perintah audit Batch v3 di bawah keluar dengan exit code `0`:

- [ ] Audit konfigurasi ekonomi, waypoint NPC, slot lapangan, dan kontrak Batch v3 (Python):
  ```powershell
  python3 tools/audit_economy_config.py
  python3 tools/check_npc_waypoints.py
  python3 tools/check_courtyard_slots.py
  python3 tools/audit_batch_v3.py
  ```
- [ ] Verifikasi integrasi Batch v3 (Node.js):
  ```powershell
  node tools/check_batch_v3.js
  ```

### 8.2 Studio Playtest Checklist (Batch v3)

Setelah `MapBuilder.buildAll(true)` dan Playtest berjalan di Roblox Studio:

- [ ] **1. Siklus hari 6 menit (`07:00 → 13:30`)**: indikator jam & jadwal di `SchoolScheduleUI` (atas-tengah) berjalan akurat dan tersinkronisasi dengan `Lighting` dari `AtmosphereService`.
- [ ] **2. Anti-tabrakan lapangan**: cek pergantian slot `upacara` → `olahraga` (`OlahragaProps` muncul) → `pramuka` (`PramukaProps` muncul, `OlahragaProps` masuk stash) tanpa bentrok/overlap.
- [ ] **3. 18 NPC dinamis**: berjalan halus (`BulkMoveTo`) antar kelas, lapangan, kantin, mushola, dan perpustakaan tanpa macet atau menembus objek.
- [ ] **4. Upacara Bendera**: pengibaran bendera berlangsung 10 detik dengan mulus tanpa berebut `CFrame` (`IsFlagRaising`).
- [ ] **5. Kantin & 4 Seragam SD**: beli jajanan (`WardrobeCanteenUI` / `CanteenShopPrompt`), pegang & makan 3× gigit (+boost `WalkSpeed`), serta beli/ganti 4 seragam via `UniformService`.
- [ ] **6. Aktivitas Sekolah & 8 Lencana**: uji **Wudhu, Shalat (Mushola & Masjid Darussalam), Perpustakaan, Pramuka (Sandi Morse) & Olahraga** via `ProximityPrompt` maupun panel hybrid **`Kegiatan`** (`ActivityMiniUI`), serta pastikan progres **8 lencana** tercatat dengan benar di tab `Jelajah`.
- [ ] **7. `Toko Mbak Sati` tetap `UNDER CONSTRUCTION`**: pastikan pagar seng depan + belakang masih utuh dan belum beralih ke build final.
