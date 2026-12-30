# VPS 10-Phase Master Plan (Batch v4) — Kompetisi, Quest Cerita, Progresi & Kurikulum Ekstrem

Dokumen ini adalah panduan **self-contained** untuk **Batch v4** pengembangan **Simulasi Ujian SD (SD Negeri Cimpon, Bantul, DIY)** yang dijalankan otomatis oleh agent di **Linux VPS (headless)**.

> **Ringkasan Mode Eksekusi:**
> - **10 fase berat × 5 sub-agent paralel (`SA-1..SA-5`)** dengan kepemilikan file yang **saling eksklusif (0 overlap)**.
> - **Jeda cooldown timer `60 detik`** setelah setiap fase selesai.
> - **Commit & push ke GitHub hanya 1× di akhir Fase 10** (`commit_mode: "every_10_phases"`), **bukan per fase**. Fase 1–9 hanya menyimpan progres ke `docs/vps_cron_state.json` di lokal VPS dan melewati seluruh CLI gate.
> - **Author Git:** `ade781 <adabtasi.baru@Gmail.com>`.
> - Arsip plan lama dan MD audit kadaluarsa sudah **dihapus** (tidak lagi diarsip).

---

## 1. Aturan Wajib & Batasan Headless VPS

1. **Headless Linux VPS:** TIDAK ADA Roblox Studio, GUI, browser, atau `Roblox_Studio` MCP. Jangan pernah menjalankan Studio, Wine, Xvfb, `screen_capture`, playtest, atau upload ke Asset Manager.
2. **Jangan sentuh/commit file terlarang:** `raw_photos_private/`, `*.rbxl`, `*.rbxl.lock`, `docs/references/rencana_map_cimpon/*.png`, dan `assets/store_listing/raw_references/`.
3. **Standar Kode & Performa 60 FPS Mobile (Ketat):**
   - "Lebih berat dan banyak" berarti **berat di sistem, logika, konten, data, dan interaksi**, **BUKAN spam part 3D**.
   - Semua file `.luau` wajib `--!strict`.
   - **DILARANG:** `Enum.Material.Rubber`, `Enum.Material.CorrugatedMetal`, `BlurEffect`, `while true` liar, atau `transition-all`/re-layout berat.
   - Pertahankan **`STUDS_PER_METER = 4.25`** (jangan pernah hardcode `3.57`).
   - `QuestionsData` wajib server-only (client hanya menerima soal aktif satu per satu / tanpa kunci jawaban penuh).
4. **Fitur Roblox Studio Modern (Stabil Tanpa Lintas-Server):**
   - Gunakan: `UpdateAsync` atomic + retry (DataStore v2 pattern), `OrderedDataStore` persisten (+ fallback in-memory), `TextChatService` custom commands/bubbles, `ProximityPrompt` modern + `Highlight` feedback, `CollectionService` + `Attributes` reaktif, `SocialService:PromptGameInvite`, `BadgeService`, `UIStroke`/`UIGradient`/`TweenService` ringan, dan `Attachment`/`WeldConstraint` ringan untuk aksesoris.
   - **SKIP** `MemoryStoreService` dan `MessagingService` (tetap stabil tanpa ketergantungan lintas-server).
   - **TANPA Robux / `MarketplaceService` live dulu** — semua katalog kosmetik berjalan 100% dengan **Koin & Bintang Disiplin** in-game. Cukup siapkan skema placeholder ID (`GamePassId = 0`, `DevProductId = 0`) di `Config.luau` untuk masa depan.
5. **Toko Mbak Sati:** Tetap **`UNDER CONSTRUCTION`** (`Config.TOKO_SATI_UNDER_CONSTRUCTION = true`, pagar seng depan + belakang utuh). Jangan bangun 6 kios final sebelum pengguna memberi ACC.
6. **Validasi Wajib Tiap Fase (dilakukan otomatis oleh `tools/run_vps_phase.sh`):**
   - `stylua --check src` (0 diff)
   - `selene src` (0 errors, 0 warnings, 0 parse errors)
   - `python3 tools/validate_data.py --strict` (0 error, 0 warning)
   - `node tools/check_batch_v3.js` (PASS)
   - `python3 tools/check_map_v6_overlaps.py` (0 ERROR)
   - `python3 tools/check_road_continuity.py` (4/4 PASS)
   - `python3 -m py_compile` pada file `tools/*.py` yang berubah
   - `rojo build default.project.json -o build/SimulasiUjianSD.rbxl` (lalu hapus `build/`)
   - Jika ada file `tools/check_batch_v4.js` (dibuat di Fase 10), wajib ikut lulus.

---

## 2. Temuan Map v6 Overlap yang WAJIB Diperbaiki di Fase 1

Dari audit koordinat terhadap `data/map/dusun_cimpon_expanded.json` dan `src/server/MapBuilder/ExpansionShops.luau`:

1. **Pagar Seng Barat `Toko Mbak Sati` memotong diagonal `gang_masjid` (KRITIS):**
   - `gang_masjid` miring ke timur laut dari `G1_SOUTH = (61.95, 95.5)` ke `G1_NORTH = (65.05, 55.0)` (lebar `2.9 m`, polygon timur di `Z=75.8` adalah `X=64.908`, di `Z=67.4` adalah `X=65.551`).
   - Pagar seng barat di `ExpansionShops.luau` (`WestSouth`/`WestNorth`) dipasang lurus vertikal di `LOT_X1 = 64.0`.
   - Mulai `Z ≈ 87.66` ke utara, pagar seng memotong pelat beton `gang_masjid` hingga **`0.91 m`** (di `Z=75.8`) dan **`1.55 m`** (di `Z=67.4`).
   - **Solusi Fase 1:** Miringkan / geser segmen pagar seng barat (`WestSouth`, `WestNorth`, dan bounding `toko_mbak_sati_latar_proyek` bila perlu) mengikuti tepi timur `gang_masjid` dengan clearance minimal `+0.25 m`, sambil memastikan sisi dalam konstruksi tetap tertutup rapi dan **`Toko Mbak Sati` tetap `UNDER CONSTRUCTION`**.
2. **Tepi Timur `LOT_X2 = 82.8` vs `sawah_kecil_nana`:**
   - Zona latar proyek (`x_max=82.0`) dan pagar seng timur aktual (`LOT_X2=82.8`) masuk **`1.5–2.3 m`** ke tepi barat zona `sawah_kecil_nana` (`x_min=80.5`).
   - **Solusi Fase 1:** Pastikan di `ExpansionVegetation.luau` / `ExpansionSamasSouth.luau` tidak ada tanaman/bedengan sawah yang tembus ke dalam pagar seng timur (berikan margin aman atau rapikan batas zona `sawah_kecil_nana`).
3. **Sudut Tenggara `masjid_darussalam` vs `gang_masjid`:**
   - Pada `Z = 56.5`, polygon barat `gang_masjid` (`X = 63.485`) menyentuh tipis `masjid_darussalam` (`X = 63.5`, overlap **`-0.015 m`**).
   - **Solusi Fase 1:** Geser titik ujung utara `gang_masjid` tipis `+0.15 m` ke timur (atau cek margin sudut pagar masjid) agar `0` sentuhan sambil menjaga `check_road_continuity.py` tetap lulus `4/4`.
4. **Vegetasi `mie_ayam_merapi_belakang` ↔ `lahan_kosong_timur`:**
   - Overlap zonasi (`5.0 m × 5.5 m`): pastikan tidak ada pohon/semak yang menembus dinding belakang bangunan.
5. **Catatan Studio:** File `simulasi_ujian_sd.rbxl.lock` hanya ada lokal di Windows saat Studio terbuka (sudah di-ignore `.gitignore`). Bake `.rbxl` final dilakukan manual di Windows setelah seluruh Batch v4 di-pull.

---

## 3. Rincian 10 Fase Berat Batch v4 (5 Sub-Agent Paralel / Fase)

### Fase 1 — Cleanup Overlap Map v6 & Fondasi Arsitektur v4
- **SA-1 (`ExpansionShops.luau`, `ExpansionConstructionProps.luau`):** Perbaiki sudut/posisi pagar seng barat `Toko Mbak Sati` mengikuti diagonal `gang_masjid` (clearance ≥ `0.25 m`, tetap `UNDER CONSTRUCTION`), rapikan sudut barat laut latar belakang.
- **SA-2 (`data/map/dusun_cimpon_expanded.json`, `ExpansionVegetation.luau`, `ExpansionSamasSouth.luau`):** Rapikan batas `sawah_kecil_nana` vs pagar timur `LOT_X2`, cek vegetasi `mie_ayam_merapi_belakang`, dan bersihkan sentuhan `-0.015 m` `gang_masjid` ↔ `masjid_darussalam`.
- **SA-3 (`src/shared/Types.luau`):** Definisikan tipe data lengkap Batch v4 (ProfileV2, DuelMatch, TournamentState, WeeklyRankEntry, QuestState, DialogNode, LockerConfig, AdaptiveTopicStats, CosmeticItem, MonetizationPlaceholder).
- **SA-4 (`src/shared/Config.luau`, `src/shared/SchoolPalette.luau`):** Konfigurasi Katalog Kosmetik non-Robux (tas, sepatu, topi, tema UI, efek jejak), placeholder ID monetisasi (`GamePassId = 0`, `DevProductId = 0`), XP/Level curve, parameter Duel & Turnamen, dan palet warna UI modern v4.
- **SA-5 (`src/shared/Remotes.luau`, `tools/check_map_v6_overlaps.py`):** Daftarkan seluruh RemoteEvent/RemoteFunction v4 dengan dokumentasi arah & validasi, serta tingkatkan `check_map_v6_overlaps.py` agar ikut memverifikasi **diagonal `polygon_m` `gang_masjid`** vs `LOT_X1`.

### Fase 2 — Data Persistence v2 & Sistem Ekonomi/Katalog Progresi
- **SA-1 (`src/server/Services/DataPersistenceService.luau`):** Wrapper DataStore v2 atomic (`UpdateAsync` + exponential backoff retry + session-safe lock token ringan + migrasi kompatibel dari schema v1 + fallback in-memory jika API dimatikan di Studio).
- **SA-2 (`src/server/Services/ProgressionService.luau`):** Sistem XP & Level Siswa (`Lv 1–50`), Daily Login Streak (`1–7 hari` reward berjenjang), Title/Gelar siswa (mis. *Juara Kelas*, *Penjelajah Cimpon*, *Bintang Literasi*).
- **SA-3 (`src/server/Services/CosmeticCatalogService.luau`):** Katalog tas, sepatu, topi/aksesoris, tema UI, efek jejak ringan (100% dibeli pakai **Koin & Bintang Disiplin**, 0 Robux live; placeholder ID siap pakai untuk rilis mendatang), validasi server anti-exploit.
- **SA-4 (`src/server/Services/EconomyService.luau`, `src/server/Services/UniformService.luau`):** Integrasikan `EconomyService` & `UniformService` dengan `DataPersistenceService` v2 & `ProgressionService` tanpa merusak kompatibilitas API Batch v3.
- **SA-5 (`src/server/init.server.luau`, `tools/audit_economy_v4.py`):** Wire service Fase 2 + buat validator keseimbangan harga kosmetik, reward XP, dan streak harian.

### Fase 3 — Engine Duel Kuis 1v1 Real-Time
- **SA-1 (`src/server/Services/DuelService.luau`):** Core state machine duel (`idle → invited → countdown → playing → sudden_death → finished`), anti-spam invite cooldown, timeout otomatis, penanganan `PlayerRemoving` / disconnect adil.
- **SA-2 (`src/server/Services/DuelQuestionProvider.luau`):** Pengambil soal server-only lintas kelas/mapel seimbang (dukungan mode adil berdasarkan level/kelas yang dipilih), timer per soal server-authoritative, validasi jawaban & kecepatan (anti-tamper client).
- **SA-3 (`src/server/Services/DuelMatchmakingService.luau`):** Sistem tantang teman langsung, antrean cepat 1v1 di server, opsi rematch, serta log riwayat menang/kalah/streak duel per pemain.
- **SA-4 (`src/server/Services/ReportService.luau`, `src/server/Services/ExamService.luau`):** Tambah lencana Duel (*Penantang Ulung*, *Juara Duel 5×*) & hook XP/statistik agar konsisten dengan progresi utama.
- **SA-5 (`src/server/init.server.luau`, `tools/check_duel_logic.js`):** Wire remote duel di server + buat unit-check statis state machine & anti-exploit duel.

### Fase 4 — Turnamen Kelas Server & Ranking Mingguan Persisten
- **SA-1 (`src/server/Services/TournamentService.luau`):** Event turnamen/lomba cepat papan tulis se-server (semua pemain online bisa ikut, 5–10 ronde cepat, papan peringkat real-time per ronde, hadiah Koin/XP/Piala), terintegrasi jadwal sekolah tapi bisa dipicu admin/minimal pemain.
- **SA-2 (`src/server/Services/WeeklyLeaderboardService.luau`):** Ranking mingguan **persisten** menggunakan **`OrderedDataStore`** (kunci week-ID `YYYY_WXX`, auto-reset minggu baru, **TANPA `MemoryStoreService`/`MessagingService`**) + cache & fallback in-memory yang aman.
- **SA-3 (`src/server/MapBuilder/TournamentBoardBuilder.luau`):** Papan Juara Sekolah fisik di halaman/koridor depan SDN Cimpon (`SurfaceGui` ringan + jumlah part minimal) yang menampilkan top pemain mingguan & juara turnamen terbaru.
- **SA-4 (`src/server/Services/SocialInviteService.luau`):** Integrasi `SocialService:PromptGameInvite` (client-triggered dengan rate limit server) + bonus kecil mabar jika bermain bersama teman di server yang sama.
- **SA-5 (`src/server/Services/SchoolScheduleService.luau`, `src/server/init.server.luau`):** Sinkronisasi slot jadwal event Turnamen Kelas (0 tabrakan dengan Upacara/Olahraga/Pramuka) & wiring remote Turnamen/Ranking/Invite.

### Fase 5 — Engine Quest Berantai & Cerita Dusun Cimpon
- **SA-1 (`data/quests/quests_v4.json`):** Data terstruktur **30+ quest**: Harian (12), Mingguan (6), dan **Main Story Arc Dusun Cimpon** (12+ quest berantai multi-tahap melintasi SDN Cimpon → Perpustakaan → Kantin → Mushola/Masjid Darussalam → Toko Mbak Sati WIP → Nana Pancing).
- **SA-2 (`src/server/Services/QuestService.luau`):** Engine pelacak progres server-authoritative (event-driven: `onExamDone`, `onBookRead`, `onCanteenBuy`, `onWorship`, `onScout`, `onDuelWin`, `onTournamentJoin`, `onNpcTalk`, `onLandmarkVisit`), klaim reward idempoten anti-double-claim.
- **SA-3 (`src/server/Services/StoryArcService.luau`):** Pengelola chapter cerita berantai, syarat buka chapter berikutnya, cutscene kamera ringan berbasis data (marker opsional tanpa blokir kontrol permanen), dan badge penamat cerita (*Penjaga Dusun Cimpon*).
- **SA-4 (`src/server/Services/DailyChallengeService.luau`, `src/server/Services/LibraryService.luau`, `src/server/Services/CanteenService.luau`, `src/server/Services/WorshipService.luau`):** Tambah hook event bersih ke `QuestService` tanpa mengubah perilaku aktivitas sebelumnya.
- **SA-5 (`src/server/init.server.luau`, `tools/validate_quests.py`):** Wire quest & story service di server + buat validator skema/ID/reward/siklus prerequisite `data/quests/quests_v4.json`.

### Fase 6 — Dialog Bercabang NPC & Fitur Modern Roblox Studio
- **SA-1 (`data/dialogs/dialogs_v4.json`):** Naskah dialog bercabang ramah anak SD (Bahasa Indonesia + sisipan sapaan sopan Bahasa Jawa) untuk minimal **10 NPC kunci** (Kepala Sekolah, Guru Kelas, Ibu Kantin, Petugas Perpus, Pembina Pramuka, Mandor Proyek Toko Mbak Sati, Penjaga Masjid, Pemilik Nana Pancing, dll.).
- **SA-2 (`src/server/Services/DialogService.luau`):** Resolver pohon dialog server-side (mendukung kondisi quest/level/seragam, aksi langsung seperti memberi quest, buka kantin, atau hadiah trivia kecil anti-repeat-exploit).
- **SA-3 (`src/server/Services/TextChatCommandService.luau`):** Integrasi **`TextChatService`** modern (custom slash command ramah SD: `/jadwal`, `/misi`, `/seragam`, `/emote` seperti `/salam`, `/semangat`, `/angkat_tangan`) dengan rate limit & filter teks bawaan Roblox.
- **SA-4 (`src/server/Services/InteractiveHighlightService.luau`):** Feedback modern **`ProximityPrompt` + `Highlight` + `CollectionService` + `Attributes`** reaktif saat pemain mendekati NPC/objek quest/aktivitas (hemat memori, reuse 1–2 `Highlight` di client!).
- **SA-5 (`src/server/init.server.luau`, `tools/validate_dialogs.py`):** Wire dialog & command service di server + validator node/dead-end/broken-next-id `data/dialogs/dialogs_v4.json`.

### Fase 7 — Sistem Loker/Ruang Pribadi & Kustomisasi Visual Siswa
- **SA-1 (`src/server/MapBuilder/LockerRoomBuilder.luau`):** Bangun deretan loker siswa super ringan (di koridor/area yang bebas overlap) dengan `ProximityPrompt` modern + `SurfaceGui` nama pemilik loker & indikator trofi.
- **SA-2 (`src/server/Services/LockerService.luau`):** Klaim loker otomatis per pemain di server, simpan layout dekorasi loker, pajangan trofi turnamen/duel, preset seragam + aksesoris (100% server-validated & persisten via `DataPersistenceService` v2).
- **SA-3 (`src/server/Services/AccessoryVisualService.luau`):** Pemasangan aksesoris ringan (tas sekolah, topi, sepatu/warna, pin lencana, efek jejak partikel halus capped low-rate) memakai `Attachment`/`WeldConstraint` dengan budget part ketat agar **60 FPS mobile**.
- **SA-4 (`src/server/MapBuilder/MapUtils.luau`, `src/server/MapBuilder/init.luau`):** Daftarkan `LockerRoomBuilder` & `TournamentBoardBuilder` dengan aman (cek anti-overlap & toggle bersih).
- **SA-5 (`src/server/init.server.luau`, `tools/check_scene_budgets.py`):** Wire `LockerService` & `AccessoryVisualService`, perbarui `check_scene_budgets.py` untuk mengawasi budget part tambahan Batch v4.

### Fase 8 — Upgrade Ekstrem Bank Soal (4.128 Soal) & Adaptive Practice Engine
- **SA-1 (`tools/enrich_questions_v4.py` — dry-run/deterministik & idempoten):** Audit seluruh 159 paket (`4.128 soal`), tambahkan field **`difficulty`** (`"easy" | "medium" | "hard"`) berbasis struktur soal & jenjang kelas secara konsisten, dan identifikasi `explanation` yang kosong atau terlalu singkat (`< 30 karakter`).
- **SA-2 (`data/questions/kelas_1..3/`):** Lengkapi/perkaya `explanation` yang tipis atau kosong pada paket Kelas 1–3 dengan penjelasan singkat ramah anak SD, pastikan 0 kesalahan jawaban/format & lolos `validate_data.py --strict`.
- **SA-3 (`data/questions/kelas_4..6/`):** Lengkapi/perkaya `explanation` yang tipis atau kosong (khususnya `aspd_tka`, Matematika, IPAS, Bahasa Indonesia, Bahasa Jawa) dan verifikasi `difficulty` proporsional (seimbang `easy`/`medium`/`hard`).
- **SA-4 (`src/server/Services/AdaptivePracticeService.luau`):** Mesin latihan adaptif server-side yang melacak akurasi per `(grade, subject, topic, difficulty)` via `DataPersistenceService` v2, merekomendasikan mode **Remidial** (topik lemah) atau **Pengayaan** (topik dikuasai → soal `hard`), serta memberi pembahasan langkah demi langkah setelah menjawab.
- **SA-5 (`tools/validate_data.py`, `src/server/init.server.luau`):** Tambah mode validasi opsional/ketat untuk field `difficulty` & kualitas minimum `explanation` (tetap backward-compatible agar `--strict` exit `0`), dan wire `AdaptivePracticeService` di server.

### Fase 9 — Ensiklopedia/Buku Baru, Audio SFX & UI Polish Batch v4
- **SA-1 (`data/books/ensiklopedia_bantul_dan_sd.json`, `data/books/tips_ujian_dan_trik_belajar.json`, `data/books/library_books.json`):** Tambah minimal **12 buku baru** berkualitas tinggi (budaya/sejarah Bantul-Kretek-Yogyakarta, rangkuman rumus cepat Matematika, eksperimen sederhana IPAS, tata krama/aksara Jawa, tips menghadapi ASPD/TKA).
- **SA-2 (`src/client/DuelUI.luau`, `src/client/TournamentUI.luau`):** UI Duel 1v1 & Turnamen Kelas modern (countdown tajam, progress bar lawan real-time, skor ronde, rematch, tombol Ajak Teman Mabar), `UDim2.fromScale` bersih (0 Selene warning), **tanpa `BlurEffect`**, **tanpa `transition-all`/lag input**.
- **SA-3 (`src/client/QuestTrackerUI.luau`, `src/client/DialogUI.luau`):** Tracker quest ringkas di HUD (expandable) + modal dialog NPC bercabang dengan tombol pilihan responsif & indikator reward.
- **SA-4 (`src/client/LockerUI.luau`, `src/client/AdaptivePracticeUI.luau`):** UI kustomisasi loker/aksesoris/preset/trofi + UI Latihan Adaptif (grafik penguasaan topik berbasis bar UI sederhana, filter Remidial/Pengayaan, pembahasan soal lengkap).
- **SA-5 (`src/client/AudioController.luau`, `src/client/init.client.luau`, `src/client/ReportUI.luau`):** Integrasi SFX ringan v4 (duel tick, menang/kalah, quest selesai, level up, dialog blip) memakai kunci aman di `AssetIds.luau`, wire seluruh UI v4 & update daftar lencana terbaru.

### Fase 10 — Audit Total Batch v4, Budget Check & Final Commit (1× Commit + Push)
- **SA-1 (`tools/check_batch_v4.js`):** Suite pengecekan menyeluruh Batch v4 (eksistensi semua file, `--!strict` 100%, 0 API terlarang, 0 `MemoryStoreService`/`MessagingService`, 0 live Robux charge, seluruh remote v4 ter-wire server↔client, anti-double-claim quest, `Toko Mbak Sati` tetap `UNDER CONSTRUCTION`).
- **SA-2 (`tools/audit_security_v4.py`):** Audit keamanan seluruh handler remote baru (validasi tipe argumen, rate limit, server authority duel/turnamen/quest/dialog/cosmetic/locker/adaptive, 0 kebocoran kunci jawaban).
- **SA-3 (`tools/audit_performance_v4.py`):** Audit budget mobile 60 FPS (estimasi part tambahan, 0 `BlurEffect`, cap efek partikel, reuse `Highlight`, efisiensi loop/event, 0 memory leak koneksi `PlayerRemoving`/`Destroying`).
- **SA-4 (`README.md`, `docs/FINAL_RELEASE_CHECKLIST.md`):** Sinkronisasi dokumentasi fitur Batch v4, jumlah soal/buku/quest/dialog terbaru, dan checklist playtest manual Windows Studio (termasuk verifikasi visual pagar seng barat `Toko Mbak Sati` vs `Gang Masjid`, Loker, Papan Turnamen, Duel, Quest, Dialog, dan Latihan Adaptif).
- **SA-5 (Integrasi & Kebersihan Akhir):** Pastikan seluruh hasil `stylua --check src`, `selene src`, `validate_data.py --strict`, `validate_quests.py`, `validate_dialogs.py`, `check_batch_v3.js`, `check_batch_v4.js`, `check_map_v6_overlaps.py`, `check_road_continuity.py`, `py_compile`, dan `rojo build` **hijau (`exit 0`)**. Hentikan seluruh sub-agent (`kill_all`). Wrapper script `tools/run_vps_phase.sh` akan melakukan **1× `git commit` + `git push origin main`** pada akhir Fase 10!

---

## 4. Cara Menjalankan di VPS (1 Perintah Otomatis)

```bash
git pull origin main
AGENT_CMD="gemini -p" COOLDOWN_SEC=60 bash tools/run_vps_all_phases.sh
```

Atau untuk `claude` CLI:

```bash
git pull origin main
AGENT_CMD="claude -p" COOLDOWN_SEC=60 bash tools/run_vps_all_phases.sh
```

> **Catatan:** Jangan jalankan `git pull` manual di tengah Fase 2–9 karena perubahan fase sebelumnya sengaja **belum di-commit** sampai Fase 10 selesai.
