# Audit Forensik Total Batch v1–v4 (Batch v5 Fase 1)

Tanggal: `2026-12-30T18:35+07:00` | Scope: `83` file `.luau` (`87.049` baris), `159` paket / `4.128` soal, `24` MapBuilder, `default.project.json`, `data/`.

## Ringkasan Eksekutif

- **Statis (`tools/audit_deep_v5.js`):** 100% `--!strict` & LF, `0` token terlarang (`BlurEffect`, `Rubber`, `CorrugatedMetal`, `MemoryStoreService`, `MessagingService`, `while true`, `3.57`, live Robux). `257` baris `> 100` kol (advisory).
- **Pre-answer `correctIndex` leak:** **AMAN** (`ExamService`, `DuelQuestionProvider`, `AdaptivePracticeService` menghapus kunci jawaban sebelum kirim; 2 hit di `AdaptivePracticeUI.luau:504` & `ExamUI.luau:2370` hanya membaca respons pasca-jawab/review).
- **Git hygiene:** `0` file terlarang ter-track (`*.rbxl`, `raw_photos_private`, `raw_references`, `rencana_map_cimpon/*.png`).
- **Toko Mbak Sati WIP:** Aman (`Config.TOKO_SATI_UNDER_CONSTRUCTION = true`, pagar seng barat diagonal `+0.540 m` terhadap `gang_masjid`, `sawah_kecil_nana.x_min = 83.2` / `+0.34 m` terhadap pos timur `LOT_X2=82.8`).

## Temuan Prioritas (CRITICAL & HIGH — Wajib Fix di Fase 2)

### Server (`src/server/`)
1. **[CRITICAL] `DataPersistenceService.luau:295,438-441,579-582,662-665`:** `allowLockTakeoverOnLast = true` merebut session lock aktif server lain setelah `1.75s` (risiko overwrite data).
2. **[CRITICAL] `CosmeticCatalogService.luau:249,299-332`:** Race condition `buyCosmetic` (cek kepemilikan sebelum `spendCurrency` yield, tidak ada per-user lock / refund bila `updateProfileV2` gagal).
3. **[CRITICAL] `init.server.luau:232-240`:** `TriggerSchoolActivity("advance_slot")` tanpa cek Studio/admin — pemain mana pun bisa menggeser jadwal global.
4. **[HIGH] `DataPersistenceService.luau:276-340,477-542` & `EconomyService.luau:375-388,439-455`:** Tidak ada write-throttling DataStore per-key; `EconomyService` `PlayerRemoving` jalan setelah `DataPersistenceService` unlock sehingga memicu cache/lock leak baru; `BindToClose` sequential flush risiko timeout 30s.
5. **[HIGH] `EconomyService.luau:541-574`:** Cooldown `awardActivity` ditulis *setelah* `UpdateAsync` yield (race double-reward) dan mengembalikan `true` saat `updateOk == false`.
6. **[HIGH] `init.server.luau:100-115` & `ReportService.luau:873-887`:** `RecordLandmarkVisit` menerima string bebas tanpa allowlist/cap (eksploit badge/quest + bloat DataStore).
7. **[HIGH] `InteractiveHighlightService.luau:27-39,69-81,148`:** Assign `NpcId = inst.Name` (`GuruPiket`, dll.) padahal `DialogService` memakai ID kanonik huruf kecil (`kepala_sekolah`, dll.) — prompt dialog dunia nyata gagal ditemukan.
8. **[HIGH] `ReportService.luau:263`:** `sanitizeBestScore` menolak mode `"quick_5"`, menghapus skor terbaik `quick_5` saat rejoin.

### Client (`src/client/`)
9. **[CRITICAL] `ExamUI.luau:2751` & `init.client.luau:312,598-602,807-810`:** `ExamUI` `DisplayOrder = 10` tertumpuk di bawah HUD (`14..23`), `MinimapUI`/`BatchV4HudGui` tetap aktif saat ujian.
10. **[CRITICAL] `ReportUI.luau:1441-1444` vs `WardrobeCanteenUI.luau:575-576` & `init.client.luau:317-325` vs `MinimapUI.luau:305-308`:** `SchoolPill` menutupi tombol `Kantin & Seragam`, `QuickActionBar` bertabrakan dengan `MinimapAnchor`/`ReportUI.TopRightBar` di layar HP.
11. **[HIGH] `init.client.luau:252-270`:** `onUiHint("wardrobe")` membuka `LockerUI` alih-alih `WardrobeCanteenUI("uniform")`; `canteen`/`library` membiarkan `DialogUI` tetap terbuka di atasnya.
12. **[HIGH] Multiple UIs:** Tidak ada timeout pada `RemoteFunction:InvokeServer` (risiko `isBusy` macet permanen).
13. **[HIGH] `WardrobeCanteenUI.luau:462-470`:** Kolom teks kartu seragam menyusut ke `38px` di layar `300px`.

### Medium / Low & Data
- **[MEDIUM] Server:** Rate limit hilang di `GetDailyChallenge`, `GetExplorationBadges`, `GetReport`, `SavePreferences`; `SaveLockerConfig.themeId` validation mismatch (`init.server.luau:591`); `ExamService.lastCallAt` shared lintas aksi; cold-load race di `EconomyService.ensureProfile`; `AdaptivePracticeService` memberi 10 koin + 20 XP meski 0/3 benar tanpa cap; `DataPersistenceService.sanitizeProfileV2` kurang cap `lockerDecor`/`trophyIds`/`uniformPresets`.
- **[MEDIUM] Client:** Leak listener di `ExamUI` (`currentCameraConn`/`cameraViewportConn`) & `ReportUI` (`gui.Destroying`); `Heartbeat` kipas/landmark permanen di `init.client.luau`; prompt terhapus bertahan di highlight pool; touch target `< 44px` di HUD/tombol.
- **[MEDIUM] Rojo & Data:** `default.project.json` belum me-map `data/dialogs` & `data/quests` (dan **Rojo memetakan `.json` ke `ModuleScript`, bukan `StringValue`** — loader wajib dukung `ModuleScript`!).
- **[MEDIUM] Bank Soal:** `33` grup prompt duplikat (`36` entri ekstra) di `data/questions/kelas_1..6/` — target `0` di Fase 3.
- **[LOW] Asset/Book/Misc:** `12` ID buku ter-mirror antara `library_books.json` & 2 file split (`illustration` hanya di split files); `20` entry kosong di `AssetIds.luau` (`9` Audio, `6` Models, `5` BannersDanPapanV6); `VALID_DIFFICULTIES` intermediate constant di `tools/enrich_questions_v4.py`.
- **[LOW] Perf MapBuilder:** `MapUtils.makePart` default `CastShadow = true` (opt-in `false` untuk prop kecil/dekoratif non-colliding akan hemat GPU mobile besar).

## Koordinat Aman Batch v5 (terverifikasi Liang-Barsky, 0 overlap)

- **`FishingSpotBuilder` (Nana Pancing, selatan Jl. Samas Kretek — nol konflik pohon/utilitas):** `(98.00, 106.50) m`, `6.0 × 4.0 m`, yaw `0°` (menghadap utara ke Nana Pancing), akses via `fishing_spot_s` `(98.00, 104.00) m`. *(Alternatif belakang toko `(98.50, 76.50) m` perlu exclusion rect vegetasi.)*
- **`ClubCornerBuilder` (SDN Cimpon tepi timur-utara tenang):** `(-1.48, -15.70) m`, `0.60 × 2.80 m`, yaw `+90°` menghadap barat ke lapangan (`9.55 m` dari `TournamentBoard`, `> 20 m` dari `StudentLockers`).
- **`VillageWaypointGraph`:** 29 node terhubung (`gerbang` ↔ `Jl. Samas Kretek` ↔ `Gang Masjid` ↔ `Masjid Darussalam` ↔ `Nana Pancing` ↔ `Mie Ayam Merapi 2` ↔ kawasan rumah timur/selatan), **0** segmen memotong pagar proyek `Toko Mbak Sati` WIP atau bangunan.
