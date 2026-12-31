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
- [ ] **`Toko Mbak Sati` (`UNDER CONSTRUCTION`)**: pagar seng perimeter depan + belakang terpasang rapat pada rentang `Z = 67.4..95.5 m`, pagar seng barat selaras diagonal terhadap `Gang Masjid` (tidak ada part melayang/celah aneh), papan proyek tampil jelas.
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

- [ ] Audit konfigurasi ekonomi, waypoint NPC, dan slot lapangan (Python):
  ```powershell
  python3 tools/audit_economy_config.py
  python3 tools/check_npc_waypoints.py
  python3 tools/check_courtyard_slots.py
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
- [ ] **7. `Toko Mbak Sati` tetap `UNDER CONSTRUCTION`**: pastikan pagar seng depan + belakang masih utuh, pagar seng barat selaras diagonal terhadap `Gang Masjid`, dan belum beralih ke build final.

---

## 9. Batch v4 — Kompetisi, Quest, Kosmetik & Fitur Modern Studio

Bagian ini melengkapi checklist rilis untuk pembaruan **Batch v4**.

### 9.1 Ringkasan Metrik Terverifikasi & Status Layanan

- **Kode & Bank Soal:** **83** file `.luau` `--!strict` di `src/`, **159** paket / **4.128** soal unik (`difficulty`: 1.380 `easy` / 1.798 `medium` / 950 `hard`, **0** pembahasan `< 30` karakter, 159/159 seimbang).
- **Perpustakaan:** **44** buku unik (**+12 baru** di `ensiklopedia_bantul_dan_sd.json` & `tips_ujian_dan_trik_belajar.json`).
- **Quest & Dialog:** **32** quest (12 harian, 6 mingguan, 14 cerita dalam 5 bab — DAG terverifikasi, 0 siklus); **10** NPC kunci / **41** node dialog bercabang / **6** hadiah trivia unik (0 *orphan*).
- **Kosmetik, Progresi & Remotes:** **15** item kosmetik non-Robux (masing-masing 3: tas, sepatu, topi, tema, trail) + XP Level 1–50 + streak login 7 hari + **6** gelar; **28** remote Batch v4 (25 handler C→S + 3 event S→C); **11** lencana (+3 v4: `penantang_ulung`, `juara_duel_5`, `penjaga_dusun_cimpon`).
- **Prop Fisik Baru:** `TournamentBoard` (10 parts, `(-2.15, 0, -4.35)` m) & `StudentLockers` (20 parts, 6 loker di `(-6.0, 0, 5.85)` m).
- **Layanan Dinonaktifkan/Dilewati:** `MemoryStoreService`, `MessagingService`, dan transaksi **Robux live** tetap **disabled/skipped** (100% Koin & Bintang Disiplin in-game + placeholder ID `0`).
- **`Toko Mbak Sati`:** tetap **`UNDER CONSTRUCTION`** (pagar seng depan + belakang utuh; pagar seng barat sudah diselaraskan diagonal terhadap `Gang Masjid`).

### 9.2 CLI Quality Gates (Wajib Dijalankan di VPS/CI)

> [!NOTE]
> Pada sesi Windows ini toolchain **Python, StyLua, Selene, dan Rojo** tidak tersedia secara lokal, sehingga seluruh gerbang CLI di bawah **wajib** dijalankan ulang di **VPS Linux / CI** sebelum rilis final.

- [ ] Format & lint Luau di VPS/CI:
  ```bash
  stylua --check src
  selene src
  ```
- [ ] Validasi Python, bank soal, DAG quest, dialog NPC, dan prop/peta di VPS/CI:
  ```bash
  python3 -m py_compile tools/*.py
  python3 tools/validate_data.py --strict --report
  python3 tools/check_map_v6_overlaps.py
  python3 tools/check_road_continuity.py
  python3 tools/check_scene_budgets.py
  ```
- [ ] Uji build Rojo di VPS/CI:
  ```bash
  rojo build default.project.json -o build/SimulasiUjianSD.rbxl && rm -rf build
  ```

### 9.3 Playtest Manual Roblox Studio Windows (Batch v4)

Setelah `MapBuilder.buildAll(true)` dan Playtest berjalan di Roblox Studio:

- [ ] **Pagar seng diagonal barat `Toko Mbak Sati` vs `Gang Masjid`**: pastikan pagar seng depan + belakang tetap utuh (`UNDER CONSTRUCTION`) dan sisi barat sejajar diagonal mengikuti `Gang Masjid` tanpa celah atau overlap.
- [ ] **Clearance `sawah_kecil_nana`**: pastikan jarak bebas sekitar `sawah_kecil_nana` rapi, tidak menabrak bangunan/jalan/pagar, dan tidak ada part melayang.
- [ ] **Loker (`StudentLockers`)**: 6 loker (20 parts) di `(-6.0, 0, 5.85)` m tampak proporsional, `ProximityPrompt` + *pooled* maks. 2 `Highlight` responsif, serta kosmetik non-Robux (15 item: tas, sepatu, topi, tema, trail) dapat dipasang/lepas.
- [ ] **Papan Turnamen (`TournamentBoard`)**: 10 parts di `(-2.15, 0, -4.35)` m terbaca jelas, tidak menghalangi jalur, dan `Highlight`/`ProximityPrompt` bekerja normal.
- [ ] **Duel & Turnamen**: uji alur tantang/terima duel, pengerjaan soal, pembaruan skor, dan klaim lencana `penantang_ulung` / `juara_duel_5` (tanpa bergantung pada `MemoryStoreService`/`MessagingService`).
- [ ] **Ranking Mingguan (`OrderedDataStore` `YYYY_WXX`)**: verifikasi tampilan papan peringkat mingguan, reset/penamaan kunci minggu, serta penyimpanan profil via `UpdateAsync` + *backoff* + *lock* tanpa error DataStore.
- [ ] **Quest & Progresi**: uji daftar **32** quest (12 harian, 6 mingguan, 14 cerita/5 bab), progres klaim hadiah, XP Level 1–50, streak login 7 hari, **6** gelar, dan lencana `penjaga_dusun_cimpon`.
- [ ] **Dialog NPC Bercabang**: uji percakapan dengan **10** NPC kunci (**41** node dialog bercabang) dan pastikan **6** hadiah trivia unik diterima sekali tanpa duplikasi atau error.
- [ ] **Perintah `TextChatService`**: uji `/jadwal`, `/misi`, `/seragam`, `/salam`, `/semangat`, `/angkat_tangan`, dan `/emote` — seluruhnya menampilkan respons/aksi yang benar di PC maupun emulator HP.
- [ ] **Latihan Adaptif & Perpustakaan**: uji pemilihan tingkat kesulitan adaptif (`easy`/`medium`/`hard` dari 4.128 soal, pembahasan `>= 30` karakter) serta baca **44** buku perpustakaan (termasuk 12 buku baru Bantul/SD & trik belajar).
- [ ] **Undang Teman (`SocialService:PromptGameInvite`)**: pastikan tombol ajak teman memanggil prompt resmi Roblox dengan aman (termasuk fallback rapi di Studio).
- [ ] **Verifikasi Monetisasi Non-Robux**: pastikan tidak ada pembelian Robux live yang aktif (seluruh kosmetik memakai Koin & Bintang Disiplin in-game, placeholder ID `0`).

---

## 10. Batch v5 (Tahap 4) — Kehidupan Dusun Cimpon, Cuaca Dinamis, Klub & Mini-Game

Bagian ini melengkapi checklist rilis untuk pembaruan **Batch v5 (Tahap 4)**.

### 10.1 Ringkasan Metrik Terverifikasi & Status Layanan

- **Kode, Helper & Bank Soal:** **103** file `.luau` `--!strict` ber-LF di `src/` (`BookReaderHelpers`, `ExamUIHelpers`, `ReportUIHelpers`, `CompetitionUIHelpers`, `RemoteInvokeHelper`); **159** paket / **4.128** soal (**0** grup duplikat prompt persis, **159/159** seimbang, **0** pembahasan `< 30` karakter).
- **Remotes & Rojo:** **67** total remotes (**48** v1–v4 + **19** v5); `default.project.json` memetakan `QuestsData`, `DialogsData`, `NpcLifeData`, dan `MiniGamesData` ke `ServerStorage`.
- **38 NPC / 10 Keluarga Dusun Cimpon:** **225** slot aktivitas kontigu, **16** pasangan *escort* antar-jemput, `VillageWaypointGraph` **42** simpul, pool LOD `MAX_ACTIVE_NPC_RIGS = 18`, `BulkMoveTo`, payung hujan 2-part.
- **Dialog Bercabang 38 NPC:** **203** node, **481** pilihan, template dinamis (`{nama_npc}`, `{keluarga}`, `{aktivitas}`, `{cuaca}`, `{waktu}`), serta `npcMeta`.
- **12 Misi Rahasia Tersembunyi:** anti-spoiler, **3** `ProximityPrompt` petunjuk fisik, gelar `detektif_dusun_cimpon`, lencana `pemburu_rahasia`.
- **Cuaca Dinamis 5-Status:** `cerah`, `berawan`, `gerimis`, `hujan_ringan`, `pelangi` (**0** `BlurEffect`, hujan `Rate = 18/45`, pelangi 7-beam).
- **Memancing & Gotong Royong:** `FishingSpotBuilder` (**16** parts di `(98.0, 0.37, 106.5)` m, **12** spesies, **3** joran Koin); Gotong Royong ≤12 prop daun/kertas, target bersama **18**.
- **4 Klub Sekolah:** `ClubCornerBuilder` (**14** parts di `(-1.48, 0.0, -15.70)` m, `OrderedDataStore` `CLUB_YYYY_WXX`, jenjang `anggota`/`pengurus`/`kapten`).
- **4 Mini-Game Edukasi:** `aksara_jawa`, `math_sprint`, `ipas_chain`, `bind_spell` (**64** soal kurasi, sistem combo, batas harian).
- **16 Lencana:** **+5** Batch v5 (`pemburu_rahasia`, `pemancing_cimpon`, `kapten_klub`, `master_minigame`, `warga_teladan`).
- **Status Layanan & WIP:** `Toko Mbak Sati` tetap **`UNDER CONSTRUCTION`**; **0** Robux live; **0** `MemoryStoreService`/`MessagingService`.

### 10.2 CLI Quality Gates (Wajib Dijalankan di VPS Linux / CI)

> [!NOTE]
> Pada host Windows ini **`stylua`, `selene`, `rojo`, dan Python 3.7+** tidak tersedia (perintah `python`/`python3` hanya mengarah ke stub Microsoft Store). Seluruh gerbang CLI di bawah **wajib** dijalankan di **VPS Linux / CI** sebelum rilis final.

- [ ] Format & lint Luau:
  ```bash
  stylua --check src
  selene src
  ```
- [ ] Validasi sintaks Python, bank soal, spasial peta, kontinuitas jalan, budget scene, quest, dan dialog:
  ```bash
  python3 -m py_compile tools/*.py
  python3 tools/validate_data.py --strict --report
  python3 tools/check_map_v6_overlaps.py
  python3 tools/check_road_continuity.py
  python3 tools/check_scene_budgets.py
  python3 tools/validate_quests.py
  python3 tools/validate_dialogs.py
  ```
- [ ] Audit ekonomi, keamanan, dan performa:
  ```bash
  python3 tools/audit_economy_v4.py
  python3 tools/audit_security_v4.py
  python3 tools/audit_performance_v4.py
  ```
- [ ] Uji build Rojo:
  ```bash
  rojo build default.project.json -o build/SimulasiUjianSD.rbxl && rm -rf build
  ```

### 10.3 Playtest Manual Roblox Studio Windows (Batch v5)

Setelah `rojo serve` tersambung, `MapBuilder.buildAll(true)` selesai, dan Playtest berjalan di Roblox Studio:

- [ ] **38 NPC & 10 Keluarga Dusun Cimpon**: cek pool LOD (`MAX_ACTIVE_NPC_RIGS = 18`), pergerakan `BulkMoveTo` di `VillageWaypointGraph` (42 simpul), 16 pasangan *escort* antar-jemput, dan payung hujan 2-part saat gerimis/hujan.
- [ ] **Dialog 38 NPC**: uji beberapa NPC keluarga baru (`npcMeta`) dan pastikan placeholder `{nama_npc}/{keluarga}/{aktivitas}/{cuaca}/{waktu}` terisi natural tanpa tag mentah atau error.
- [ ] **12 Misi Rahasia**: pastikan daftar misi tidak membocorkan spoiler, **3** `ProximityPrompt` petunjuk fisik dapat diinspeksi, serta gelar `detektif_dusun_cimpon` dan lencana `pemburu_rahasia` terbuka sesuai syarat.
- [ ] **Cuaca Dinamis 5-Status**: verifikasi transisi `cerah` → `berawan` → `gerimis` → `hujan_ringan` → `pelangi` (0 `BlurEffect`, hujan `Rate = 18/45`, pelangi 7-beam terlihat bersih di PC maupun HP).
- [ ] **Spot Pancing Nana Pancing (`FishingSpotBuilder`)**: cek **16** parts di `(98.0, 0.37, 106.5)` m, beli salah satu dari **3** joran Koin, lempar/tarik pancing (`FishingCast`/`FishingReel`/`FishingSellAll`), tangkap spesies dari daftar **12** ikan, dan verifikasi lencana `pemancing_cimpon`.
- [ ] **Gotong Royong**: pastikan maksimal 12 prop daun/kertas muncul di area yang tepat, progres bersama menuju target **18** tersinkron antar pemain, dan lencana `warga_teladan` tercatat.
- [ ] **Pojok Klub Sekolah (`ClubCornerBuilder`)**: cek **14** parts di `(-1.48, 0.0, -15.70)` m, gabung salah satu dari **4** klub, verifikasi `OrderedDataStore` `CLUB_YYYY_WXX`, jenjang `anggota`/`pengurus`/`kapten`, serta lencana `kapten_klub`.
- [ ] **4 Mini-Game Edukasi**: mainkan `aksara_jawa`, `math_sprint`, `ipas_chain`, dan `bind_spell` (**64** soal kurasi), cek perhitungan combo, batas harian (*daily cap*), dan lencana `master_minigame`.
- [ ] **Verifikasi Regresi & Layanan**: pastikan `Toko Mbak Sati` tetap **`UNDER CONSTRUCTION`**, **0** pembelian Robux live, **0** panggilan `MemoryStoreService`/`MessagingService`, dan Output Studio bebas error merah.

---

## 11. Batch v6 — Ekspansi Peta, Ekonomi & Kehidupan Dusun

Bagian ini melengkapi checklist rilis untuk pembaruan **Batch v6**.

### 11.1 Ringkasan Metrik Terverifikasi & Status Layanan

- **Kode & Remotes:** **120** file `.luau` `--!strict` ber-LF di `src/` (`client=31`, `server=84`, `shared=5`; **108.292** baris); **86** total remotes di `src/shared/Remotes.luau` (**68** v1–v5 [20 v1–v3 + 28 v4 + 20 v5] + **18** v6 [17 RF C→S + 1 RE S→C `DeliveryUpdated`]); `default.project.json` memetakan `EconomyV6Data` (`data/economy/v6_economy_data.json`).
- **Peta, Waypoint & Batas Ekspansi:** `EXPANSION_BOUNDS_M` **`x = -55..178 m`**, **`z = -75..156 m`**; `VillageWaypointGraph` **56** simpul (11 sekolah + 3 POI v5 + 28 desa + 14 ekspansi Batch v6).
- **Landmark & Jalan Baru (`ExpansionRoadsV6.luau`):**
  - **3 landmark baru:** **Balai Dusun Cimpon** (`VillageHallBuilder`, `(48.0, 0.37, 122.0)` m, `18×12` m), **Taman Bermain & Voli** (`PlaygroundBuilder`, `(136.0, 0.37, 122.0)` m, `22×16` m), **Sawah Besar Dusun Cimpon** (`BigRiceFieldBuilder`, `(150.0, 0.15, 76.0)` m, `36×32` m).
  - **Fasilitas tambahan:** **Kebun Sekolah Cimpon** (`SchoolGardenBuilder`, `(12.5, 0.0, 26.0)` m, `6×4` m) dan **Koperasi SDN Cimpon** (`KoperasiBoothBuilder`, `(-2.2, 0.0, 8.2)` m, `2.4×1.4` m).
  - **5 ruas jalan penghubung:** perpanjangan timur `Jl. Samas Kretek` (`x=132..170, z=95.5..102.5`), akses selatan Balai Dusun (`x=44.5..51.5, z=102.5..116`), akses selatan Taman Bermain & Voli (`x=132.5..139.5, z=102.5..114`), setapak timur Sawah Besar (`(124, 77.5) → (132, 77.5)`), dan jalur utara Sawah Besar (`(150, 95.5) → (150, 92)`).
- **5 Layanan Baru (100% Koin In-Game):**
  - `FarmService`: **8** tanaman (`kangkung` s.d. `melati`), 6 petak, bonus siram `1.35×`.
  - `KoperasiService`: **14** item Koin, batas bonus XP belajar `≤ 15%` (`maxStudyXpBonus = 0.15`).
  - `KitchenService`: **10** resep DIY (`geplak` s.d. `es_dawet`), bonus hangat saat hujan `1.2×`, durasi buff 60 detik.
  - `DeliveryService`: **20** template misi antar (`data/economy/v6_economy_data.json` + 8 fallback tertanam), validasi anti-teleport (`minTravelSpeedMps = 12.0 m/s`).
  - `PlaygroundService`: 2 aktivitas (`voli_rally` + `ayunan_santai`).
- **21 Lencana (`ReportUIHelpers`):** **+5** lencana baru Batch v6 (`petani_cimpon`, `koki_bantul`, `kurir_teladan`, `kolektor_koperasi`, `atlet_taman`).
- **Status Layanan & WIP:** `Toko Mbak Sati` tetap **`UNDER CONSTRUCTION`** (`Config.TOKO_SATI_UNDER_CONSTRUCTION = true`); **0** Robux live; **0** panggilan `MemoryStoreService`/`MessagingService`.

### 11.2 CLI Quality Gates (Wajib Dijalankan di VPS Linux / CI)

> [!NOTE]
> `stylua`, `selene`, `rojo`, dan Python 3.7+ tidak terpasang di host Windows ini (stub Microsoft Store), sehingga seluruh gerbang CLI tetap menjadi **VPS/CI gates** sebelum rilis final (lihat perintah lengkap pada Bagian 10.2).

### 11.3 Playtest Manual Roblox Studio Windows (Batch v6)

Setelah `rojo serve` tersambung, `MapBuilder.buildAll(true)` selesai, dan Playtest berjalan di Roblox Studio:

- [ ] **Landmark & Jalan Baru**: cek visual/collision **Balai Dusun Cimpon**, **Taman Bermain & Voli**, **Sawah Besar**, **Kebun Sekolah**, **Koperasi SDN Cimpon**, dan 5 ruas jalan `ExpansionRoadsV6` (tanpa celah, *z-fighting*, atau part melayang); verifikasi batas `EXPANSION_BOUNDS_M` di `MinimapUI`.
- [ ] **Bertani (`FarmService`)**: tanam, siram (`1.35×`), panen, dan jual minimal 1 dari **8** tanaman di Kebun Sekolah / Sawah Besar; cek progres lencana `petani_cimpon`.
- [ ] **Koperasi (`KoperasiService`)**: beli dan pasang item dari **14** item Koin di **Koperasi SDN Cimpon**; pastikan bonus XP belajar tidak melewati `15%` dan lencana `kolektor_koperasi` tercatat.
- [ ] **Dapur DIY (`KitchenService`)**: masak resep dari **10** resep DIY, uji makan/jual serta bonus hangat `1.2×` saat hujan; cek lencana `koki_bantul`.
- [ ] **Kurir Dusun (`DeliveryService`)**: ambil, antar, dan selesaikan misi dari **20** template; pastikan validasi anti-teleport (`12.0 m/s`) menolak penyelesaian instan, event `DeliveryUpdated` sinkron, dan lencana `kurir_teladan` tercatat.
- [ ] **Taman Bermain (`PlaygroundService`)**: uji `voli_rally` dan `ayunan_santai` di **Taman Bermain & Voli**; cek lencana `atlet_taman`.
- [ ] **Regresi & Keamanan**: pastikan `Toko Mbak Sati` tetap **`UNDER CONSTRUCTION`**, **0** pembelian Robux live, **0** `MemoryStoreService`/`MessagingService`, **56** simpul `VillageWaypointGraph` tanpa NPC tersangkut, dan Output Studio bebas error merah.

---

## 12. Batch v7 — Relasi NPC, Koran Dusun, Drama Warga & Surat Aman

Bagian ini melengkapi checklist rilis untuk pembaruan **Batch v7**.

### 12.1 Ringkasan Metrik Terverifikasi & Status Layanan

- **Kode, Remotes & Rojo:** **128** file `.luau` `--!strict` ber-LF di `src/` (`client=35`, `server=88`, `shared=5`; **128.566** baris); **100** total remotes di `src/shared/Remotes.luau` (**83** RF + **17** RE; **+14** Batch v7: 12 RF + 2 RE `NewspaperUpdated` & `VillageDramaUpdated`); `default.project.json` memetakan `NewspaperData` (`data/newspaper`) ke `ServerStorage`.
- **54 NPC / 15 Keluarga & Dialog:** **54** NPC / **15** keluarga (`data/npcs/npc_families_v5.json`), pool LOD **`MAX_ACTIVE_NPC_RIGS = 18`**, serta **288** node dialog / **726** pilihan (**54/54** NPC di `data/dialogs/dialogs_v5.json`).
- **4 Layanan Sosial Baru:**
  - `NpcMemoryService` (`NpcMemoryUI`): **4** tier (`kenal`/`akrab`/`sahabat`/`keluarga`), hadiah crop/dish/fish, siklus ulang tahun **14** hari (`birthdayCycleDays = 14`), diskon dibatasi **`[0, 0.15]`** (`maxDiscountRate = 0.15`).
  - `NewspaperService` (`NewspaperUI`): **36** template artikel (`data/newspaper/templates_v7.json`), **9** petunjuk (`clueId`), edisi harian **4** artikel (`articlesPerEdition = 4`), dan sinkronisasi live **`HeadlineLabel`** (`VillageHallBuilder`).
  - `VillageDramaService` (`VillageDramaUI`): **6** skenario kooperatif di luar area WIP Toko Mbak Sati (`kucing_hilang`, `gerobak_mogok`, `pohon_tumbang_kecil`, `lomba_layangan`, `arisan_balai`, `hujan_dadakan`), **`<= 6` prop** (`maxProps = 6`), target **10** aksi bersama (`goalActions = 10`).
  - `VillageMailService` (`VillageMailUI`): **6** preset aman **SAJA** (`sapa_pagi`, `terima_kasih`, `semangat_ujian`, `ajak_main`, `salam_kangen`, `selamat_hari_ini`), **0 `TextBox` free-text**, `maxInbox = 20`.
- **26 Misi Rahasia Anti-Spoiler:** `data/quests/secret_missions_v5.json` memuat **26** misi (`7/12` `clue_inspect`), lencana **`master_rahasia_26`**, dan gelar `Detektif Legenda Cimpon` (`detektif_legenda_cimpon`).
- **26 Lencana, +4 Gelar & +5 Alias SFX:**
  - **26** lencana di `ReportUIHelpers` (**+5** Batch v7: `sahabat_cimpon`, `pembaca_koran`, `pahlawan_dusun`, `pengirim_surat`, `master_rahasia_26`).
  - **+4** gelar v7 di `Config.STUDENT_TITLES`: `sahabat_dusun`, `pewarta_cimpon`, `penjaga_dusun_pro`, `detektif_legenda_cimpon`.
  - **+5** alias SFX v7 di `AudioController.luau`: `paper_rustle` (`pencil_tick`), `gift_sparkle` (`landmark_ping`), `drama_alert` (`scout_whistle`), `mail_chime` (`landmark_ping`), `birthday_tune` (`submit_success`).
- **Validasi & Status Layanan:** **19** gerbang validasi Node.js (`check_batch_v7.js`, `simulate_v7_logic.js`, dll.). `Toko Mbak Sati` tetap **`UNDER CONSTRUCTION`** (`Config.TOKO_SATI_UNDER_CONSTRUCTION = true`); **0** Robux live; **0** `MemoryStoreService`/`MessagingService`.

### 12.2 CLI Quality Gates (Wajib Dijalankan di VPS Linux / CI)

> [!NOTE]
> `stylua`, `selene`, `rojo build`, dan **Python 3.7+** belum terpasang pada host Windows ini, sehingga seluruh gerbang CLI tersebut tetap wajib dijalankan di **VPS Linux / CI** sebelum rilis final (lihat perintah lengkap pada Bagian 10.2).

- [ ] Jalankan seluruh **19** gerbang validasi Node.js (termasuk `check_batch_v7.js` dan `simulate_v7_logic.js`):
  ```bash
  node tools/check_batch_v7.js
  node tools/simulate_v7_logic.js
  ```
- [ ] Jalankan `stylua --check src`, `selene src`, validasi Python 3.7+, dan `rojo build` di VPS Linux / CI.

### 12.3 Playtest Manual Roblox Studio Windows (Batch v7)

Setelah `rojo serve` tersambung, `MapBuilder.buildAll(true)` selesai, dan Playtest berjalan di Roblox Studio:

- [ ] **54 NPC / 15 Keluarga & Dialog**: pastikan pool LOD **`MAX_ACTIVE_NPC_RIGS = 18`** menjaga performa tetap halus serta seluruh **54/54** NPC membuka percakapan dari **288** node / **726** pilihan tanpa tag mentah atau error.
- [ ] **Memori & Hadiah NPC (`NpcMemoryService`)**: uji pemberian hadiah crop/dish/fish, kenaikan **4** tier (`kenal`/`akrab`/`sahabat`/`keluarga`), klaim ulang tahun siklus **14** hari, batas diskon **`[0, 0.15]`**, lencana `sahabat_cimpon`, dan gelar `sahabat_dusun`.
- [ ] **Koran Dusun (`NewspaperService`)**: cek edisi harian **4** artikel dari **36** template, sinkronisasi live **`HeadlineLabel`** di Balai Dusun, klaim petunjuk (**9** clue), lencana `pembaca_koran`, dan gelar `pewarta_cimpon`.
- [ ] **Drama Warga (`VillageDramaService`)**: uji salah satu dari **6** skenario kooperatif di luar area WIP Toko Mbak Sati (`<= 6` prop, target **10** aksi bersama), verifikasi event `VillageDramaUpdated`, lencana `pahlawan_dusun`, dan gelar `penjaga_dusun_pro`.
- [ ] **Surat Aman (`VillageMailService`)**: pastikan hanya **6** preset aman yang tersedia (**0** `TextBox` free-text), uji kirim & klaim hadiah surat, serta verifikasi lencana `pengirim_surat`.
- [ ] **26 Misi Rahasia & Regresi**: verifikasi misi anti-spoiler (`7/12` `clue_inspect`), lencana **`master_rahasia_26`**, gelar `detektif_legenda_cimpon`, **+5** alias SFX v7, **100** remotes (`83` RF + `17` RE), `Toko Mbak Sati` tetap **`UNDER CONSTRUCTION`**, **0** Robux live, **0** `MemoryStoreService`/`MessagingService`, dan Output Studio bebas error merah.

---

## 13. Audit Total & Hardening Akhir v1–v7 (Wave 3)

Bagian ini menutup rangkaian audit total **v1–v7** dan hardening akhir pada **Wave 3**.

### 13.1 Cakupan Perbaikan Kritis & Tinggi

- **DataStore & Konsistensi Sesi:**
  - Perbaikan dirty-cache DataStore agar perubahan state yang gagal tersimpan tidak hilang atau tertimpa snapshot lama.
  - Reset closure pada perpindahan sesi/pemain serta reward gating fail-closed agar hadiah tidak bisa diklaim ganda atau saat state belum valid.
- **Keamanan & Sinkronisasi Server Sosial:**
  - `JoinVillageDrama`: validasi jarak (proximity) fail-closed sebelum menerima aksi peserta drama warga.
  - Sinkronisasi `DialogService` → `NpcMemoryService` sehingga interaksi dialog langsung tercatat pada memori & afinitas NPC.
  - `recordAffinityTalk` dan `recordCookGift` telah terhubung penuh sehingga seluruh **`26/26`** misi rahasia/pencapaian dapat dicapai (*reachable*).
- **Konten NPC & Integritas Konfigurasi:**
  - Remap `favoriteGiftId` untuk **`18/54`** NPC agar seluruh referensi hadiah sesuai dengan katalog item aktif.
  - `Config.luau`: **`21`** *inner freeze* (`table.freeze`) diterapkan untuk mencegah mutasi runtime pada tabel konfigurasi bersarang.
- **Properti Map, Rendering & Repositori:**
  - Perbaikan elevasi `ExpansionConstructionProps` agar properti konstruksi menapak benar di permukaan tanah.
  - `CastShadow = false` diterapkan pada **5** modul `MapBuilder` untuk efisiensi rendering.
  - `.gitignore`: penambahan pola `assets/store_listing/raw_references/` agar berkas referensi mentah tidak ikut ter-commit.
- **UI, Aksesibilitas & Tata Letak Layar Sempit:**
  - `NpcMemoryUI`: penyesuaian `DisplayOrder = 29` dan pelacakan status `birthdayClaimedToday`.
  - `QuickActionBar` / HUD `V5`: tinggi/ukuran kontrol distandarkan ke **`52px`**.
  - `DuelUI` & `TournamentUI`: tombol tutup diperbesar ke **`78×44`** untuk kenyamanan sentuh.
  - Batas tinggi minimum modal **`MinSize.Y <= 290`** untuk mencegah terpotong di layar pendek.
  - Mutual exclusion **`closeCompetingModals()`** diterapkan agar panel/modal yang saling bersaing tidak menumpuk bersamaan.

### 13.2 Referensi Laporan & Suite Stress Test

- **Laporan Audit Akhir:** `docs/audit_batch_v7_final.md`.
- **Suite Stress Test Terpadu:** `tools/stress_test_all_v7.js` — mengeksekusi total **20/20** gerbang validasi Node.js.
- [ ] Jalankan suite stress test penuh dan pastikan **20/20** gerbang Node.js lulus:
  ```bash
  node tools/stress_test_all_v7.js
  ```

### 13.3 Gate Wajib Linux VPS / CI & Playtest Studio

> [!NOTE]
> `stylua`, `selene`, `rojo build`, dan **Python 3.7+** belum tersedia di host Windows ini, sehingga seluruh gerbang CLI tersebut tetap wajib lulus di **VPS Linux / CI** sebelum rilis final (lihat perintah lengkap pada Bagian 10.2).

- [ ] **CLI Lint, Build & Validator Python (VPS Linux / CI):** jalankan dan pastikan exit code `0`:
  ```bash
  stylua --check src
  selene src
  rojo build
  # jalankan seluruh skrip validate_*.py dan check_*.py dengan Python 3.7+
  ```
- [ ] **Cek Visual `Cone_W_*` & WIP Toko Mbak Sati (Studio):** inspeksi elevasi & bayangan kerucut/properti `Cone_W_*` (`ExpansionConstructionProps` / 5 modul `MapBuilder` `CastShadow = false`) serta pastikan area **`Toko Mbak Sati`** tetap **`UNDER CONSTRUCTION`**.
- [ ] **Uji Layar `360px` & Mutual Exclusion Modal:** uji pada viewport sempit **`360px`** (`QuickActionBar`/`V5` `52px`, tombol tutup `DuelUI`/`TournamentUI` `78×44`, `MinSize.Y <= 290`, dan `closeCompetingModals()` menutup panel kompetitor tanpa tumpang tindih).
- [ ] **Uji Rejoin Ulang Tahun NPC (`birthdayClaimedToday`):** klaim hadiah ulang tahun NPC lewat `NpcMemoryUI` (`DisplayOrder = 29`), lakukan rejoin, dan pastikan hadiah tidak dapat diklaim dua kali pada hari yang sama.
