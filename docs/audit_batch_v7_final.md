# Laporan Audit Akhir — Batch v7 & Audit Total v1–v7 (Wave 3)

> **Status:** Hardening Fase 2 & Fase 3 selesai pada working tree (`35` file dimodifikasi, `+647 / -240` baris). Seluruh **19/19** validator Node.js yang tersedia di repo lulus (`EXIT 0`). Gate CLI Linux VPS/CI (`stylua`, `selene`, `rojo build`, Python 3.7+) dan playtest Roblox Studio Windows **belum** dijalankan pada host ini dan tetap wajib sebelum rilis final.

## 1. Ringkasan Eksekutif

Rangkaian pengembangan dan audit proyek **Simulasi Ujian SD (SD Negeri Cimpon)** mencakup **3 gelombang / 25 tahap**:

| Gelombang | Cakupan | Acuan Commit / Status | Ringkasan Hasil |
| :--- | :--- | :--- | :--- |
| **Wave 1** | Batch v6 (**10 fase**) | `48e8407` (`58` file, `+17.643 / -73`) | 3 landmark baru, kebun, koperasi, dapur DIY, dan antar paket; area `Toko Mbak Sati` tetap `UNDER CONSTRUCTION`. |
| **Wave 2** | Batch v7 (**10 fase**) | `cb20d97` (`46` file, `+17.044 / -246`) | 54 NPC / 15 keluarga (LOD `<= 18` rig aktif), memori NPC, koran dusun, 6 drama warga kooperatif, surat preset-only, dan 26 misi rahasia anti-spoiler (`128` file `.luau` `--!strict` di `src/`). |
| **Wave 3** | Audit Total v1–v7 (**5 fase**: Fase 1 Audit, Fase 2 Server/Data/Map, Fase 3 Client/UI, Fase 4 Laporan Final, + Verifikasi) | Working tree unstaged di atas `cb20d97` (`35` file dimodifikasi) | Perbaikan fail-closed DataStore/reward, reset closure, proximity `JoinVillageDrama`, sinkronisasi `DialogService` → `NpcMemoryService` → `SecretMissionService`, remap 18 `favoriteGiftId`, inner `table.freeze` di `Config.luau`, elevasi `ExpansionConstructionProps`, `CastShadow = false`, perapian `.gitignore`, serta hardening UI `360px`/touch target/`DisplayOrder`/`closeCompetingModals()`. |

> [!NOTE]
> `Toko Mbak Sati` tetap berstatus **`UNDER CONSTRUCTION`**, `cross_server_apis_enabled = false`, dan `live_robux_enabled = false`. Tidak ada panggilan `MemoryStoreService`, `MessagingService`, maupun pembelian Robux live.

---

## 2. Temuan Audit Fase 1 & Perbaikan Fase 2 (Server / Security / DataStore / MapBuilder / Data / `.gitignore`)

| # | Area | Lokasi (`file:line`) | Temuan & Perbaikan | Status |
| :-: | :--- | :--- | :--- | :---: |
| 1 | DataStore | `src/server/Services/DataPersistenceService.luau:943` | Fallback `load()` sebelumnya menandai cache sebagai *dirty* (`true`); diubah menjadi `false` agar snapshot fallback tidak menimpa data asli. | `FIXED` |
| 2 | DataStore | `src/server/Services/DataPersistenceService.luau:1029-1041` | `update()` saat gagal sebelumnya tetap memutasi state lokal meski `result.apiDisabled` bernilai `false`; diubah menjadi fail-closed (`if not result.apiDisabled then return false, deepClone(localBase) end`). | `FIXED` |
| 3 | DataStore | `src/server/Services/DataPersistenceService.luau:29,1480-1488` | Penambahan batas `MAX_COMPLETED_QUESTS = 128` saat sanitasi `completedQuests` pada `sanitizeProfileV2()`. | `FIXED` |
| 4 | Ekonomi | `src/server/Services/EconomyService.luau:454,697` | `applyAtomicUpdate()` diubah fail-closed (`return false, current`) saat gagal simpan; `shortageMessage` di-reset ke `nil` di awal closure `spendCurrency()` agar pesan lama tidak terbawa antar retry `UpdateAsync`. | `FIXED` |
| 5 | Klub | `src/server/Services/ClubService.luau:656-659,801` | Reset variabel closure (`rejectedReason`, `cooldownRemaining`, `unlockedPin`, `updatedClub`) di `joinClub()`; `addPoints()` gagal secara eksplisit jika `not callOk or saveOk ~= true`. | `FIXED` |
| 6 | Loker | `src/server/Services/LockerService.luau:823` | Reset `limitExceeded = false` di awal closure `saveUniformPreset()`. | `FIXED` |
| 7 | Progresi | `src/server/Services/ProgressionService.luau:509` | Reset `alreadyUnlocked = false` di awal closure `unlockTitle()`. | `FIXED` |
| 8 | Pengantaran | `src/server/Services/DeliveryService.luau:1145-1157` | `complete()` sebelumnya hanya log warning saat simpan gagal; kini fail-closed mengembalikan `false, { ok = false, reason = "save_failed", ... }`. | `FIXED` |
| 9 | Duel | `src/server/Services/DuelService.luau:277-312` | Reward duel kini di-gate oleh `profileSaved = callOk and savedOk == true` sehingga hadiah tidak diberikan bila persistensi profil gagal. | `FIXED` |
| 10 | Gotong Royong | `src/server/Services/GotongRoyongService.luau:457` | `awardParticipant()` melakukan `return` awal bila `not callOk or saveOk ~= true` agar hadiah tidak diberikan saat simpan gagal. | `FIXED` |
| 11 | Dialog → Memori | `src/server/Services/DialogService.luau:1446-1471` | `tryIncrementAffinity()` menyinkronkan penambahan afinitas melalui `NpcMemoryService.addAffinityBonus()` dengan reservasi cooldown sebelum yield dan rollback jika gagal. | `FIXED` |
| 12 | Memori → Rahasia | `src/server/Services/NpcMemoryService.luau:26,196-212,368-393,541-607,660,725-727,785,931-936,1115` | Menambahkan field `birthdayClaimedToday` pada `NpcMemoryView` (berbasis `cycleIndex`), serta menghubungkan `notifySecretAffinityTalk()` dan `notifySecretCookGift()` ke `SecretMissionService` agar seluruh trigger v7 terhubung penuh. | `FIXED` |
| 13 | Drama Warga | `src/server/Services/VillageDramaService.luau:99,843-849,877-903,1131-1183` | `recordHelpInProfile()` diubah fail-closed bila DataPersistence absen; `awardParticipant()` menulis profil sukses terlebih dahulu sebelum set `rewardClaimedByUser[userId] = true`; `joinDrama()` menambahkan validasi proximity fail-closed (`MODAL_PROXIMITY_MAX_STUDS = 14 * Config.STUDS_PER_METER`) untuk aksi modal tanpa `propId`. | `FIXED` |
| 14 | Surat Warga | `src/server/Services/VillageMailService.luau:62-63,520` | Menghapus branch/konstanta `MBAK_SATI_REPLY` yang tidak lagi dispesialkan agar balasan menggunakan `NPC_REPLY_BY_PRESET[cleanPresetId] or preset.body`. | `FIXED` |
| 15 | Balai Dusun | `src/server/init.server.luau:1643-1670` | `GetVillageHallState.OnServerInvoke` membungkus keempat pemanggilan layanan (`newspaper`, `drama`, `mail`, `secret`) dengan `pcall` terpisah agar satu kegagalan tidak menjatuhkan seluruh respons. | `FIXED` |
| 16 | Immutability Config | `src/shared/Config.luau:306-308,312-328,368-412` | Penambahan **21** inner `table.freeze(...)` pada entri bersarang: `3` `EXAM_TYPES`, `9` `SUBJECTS`, dan `9` `ACHIEVEMENTS`. | `FIXED` |
| 17 | Data Hadiah NPC | `data/npcs/npc_families_v5.json:380,447,715,983,1184,1251,1318,1385,1452,1720,1787,1854,1921,2500,3388,3455,3522,3723` | Remap **18/54** `favoriteGiftId` dari item alat tulis/stiker lama ke item aktif (`nasi_pecel`, `thiwul`, `peyek_bayam`, `wader`, `soto_ayam`, `tomat`, `ikan_goreng_lele`, `cabai`, `jagung`, `lele`, `kangkung`, `gurame`, `bayam`, `terong`, `padi`, `nila`, `mujaer`, `tawes`). | `FIXED` |
| 18 | Elevasi Proyek Sati | `src/server/MapBuilder/ExpansionConstructionProps.luau:708,807-843,981-1025` | Menyamakan `DEFAULT_GANG_EAST_NORTH = 66.50` dengan `ExpansionShops.luau:32`, menyesuaikan `wallH`/`DitchFloor`/`DitchWater`, dan memisahkan elevasi `slabY` (`lot.floorY` / `0.55`) vs `ditchBaseY` (`lot.groundY` / `0.0`). | `FIXED` |
| 19 | Optimasi Bayangan | `src/server/MapBuilder/MapUtils.luau:103,120`, `ExpansionMosque.luau:66-1271`, `ExpansionShops.luau:32,164-743`, `NeighborhoodBuilder.luau:249-5141`, `PropBuilder.luau:163-1554`, `VehicleBuilder.luau:88-120,299,610,664,737` | Parameter opsional `castShadow: boolean?` pada helper `MapUtils` serta `CastShadow = false` untuk detail kecil/dekoratif/kaca/vegetasi/ornamen pada **5** modul `MapBuilder` (bagian utama kendaraan seperti ban, bodi, tameng, dan jok mempertahankan `CastShadow = true`). | `FIXED` |
| 20 | `.gitignore` | `.gitignore:17-18` | Menambahkan `assets/store_listing/raw_references/` agar gambar referensi mentah tidak masuk ke repo. | `FIXED` |

---

## 3. Temuan Audit Fase 1 & Perbaikan Fase 3 (Client / UI / `DisplayOrder` / `360px` / Touch Targets)

| # | Area | Lokasi (`file:line`) | Temuan & Perbaikan | Status |
| :-: | :--- | :--- | :--- | :---: |
| 1 | `DisplayOrder` & Ulang Tahun | `src/client/NpcMemoryUI.luau:38,42,286,302,695` | Memindahkan `DISPLAY_ORDER` dari `26` (bentrok dengan `MiniGameUI.luau:37`) ke **`29`**; mem-parse dan menampilkan status persisten `birthdayClaimedToday` agar tombol klaim ulang tahun terkunci setelah rejoin. | `FIXED` |
| 2 | Label Hadiah Favorit | `src/client/DialogUI.luau:8,113-143,383` | Menambahkan `GIFT_NAME_BY_ID` dari `Config.FARM_CONFIG.crops`, `Config.KITCHEN_CONFIG.recipes`, dan `Config.FISHING_CONFIG.species` beserta `formatGiftName()` agar chip hadiah favorit menampilkan nama ramah baca. | `FIXED` |
| 3 | Touch Target `DuelUI` | `src/client/DuelUI.luau:1086-1092` | Header ditetapkan `56px` (`body` offset `56px`), `titleLabel` diberi ruang aman `-112px`, dan `closeButton` distandarkan ke **`78×44`**. | `FIXED` |
| 4 | Touch Target `TournamentUI` | `src/client/TournamentUI.luau:937,944-946,958-959,974-975` | Header ditetapkan `56px` (`body` offset `56px`), `titleLabel` diberi `TextTruncate.AtEnd` & ruang aman `-112px`, dan `closeBtn` distandarkan ke **`78×44`**. | `FIXED` |
| 5 | Tinggi Minimum Modal (`360px` / pendek) | `src/client/AdaptivePracticeUI.luau:1201`, `CompetitionUIHelpers.luau:290`, `LockerUI.luau:1282`, `WardrobeCanteenUI.luau:633` | Menurunkan `UISizeConstraint.MinSize.Y` menjadi **`290`** (dan **`280`** pada default `CompetitionUIHelpers.createModalShell`) agar modal tidak terpotong pada viewport pendek/sempit. | `FIXED` |
| 6 | HUD Bar & Mutual Exclusion | `src/client/init.client.luau:349,367-402,521-537,622,631-640,803,1135-1339` | `QuickActionBar` & `QuickActionBarV5` dinaikkan ke tinggi **`52px`** (`PaddingTop`/`Bottom = 4px`, posisi `v5Bar` digeser ke `-68px` agar tidak bertumpuk); seluruh cabang `onUiHint` dan `PromptTriggered` disatukan memakai **`closeCompetingModals()`**. | `FIXED` |
| 7 | Minimap Drama Sync | `src/client/MinimapUI.luau:10,386-389,613-648` | Menambahkan `MinimapUI.setDramaMarker()` serta initial fetch `GetVillageDrama` (timeout `8s`, dibatalkan bila push `VillageDramaUpdated` sudah tiba lebih dulu) agar penanda drama tampil saat pemain baru masuk. | `FIXED` |
| 8 | Kebocoran Koneksi UI | `src/client/ReportUI.luau:1291-1302` | `trackHit.InputBegan:Connect(...)` pada panel settings dimasukkan ke tabel `connections` agar ikut dibersihkan saat destroy. | `FIXED` |
| 9 | UX Proximity Drama | `src/client/VillageDramaUI.luau:132-138,379-381,837-841` | Menambahkan `formatProximityHint()` saat modal dibuka untuk event aktif dan penanganan status `"warn"` khusus respons `reason == "too_far"`. | `FIXED` |

---

## 4. Catatan Item Diterima / Ditunda secara Sadar

| # | Item | Lokasi / Bukti | Keputusan & Alasan |
| :-: | :--- | :--- | :--- |
| 1 | `news_rp_06..09` | `data/newspaper/templates_v7.json:295-325` | **Diterima.** Keempat artikel kategori `rahasia_petunjuk` berfungsi sebagai petunjuk koran harian (bonus klaim +20 koin / +25 XP) tanpa menambah misi rahasia baru di luar 26 misi saat ini. |
| 2 | `GetVillageHallState` & `SecretV7Sync` | `src/shared/Remotes.luau:129-130,253-254,434-435,599-604`, `src/server/init.server.luau:1639-1681` | **Ditunda secara sadar.** Keduanya sudah siap dan di-rate-limit di server (`GetVillageHallState` sudah dibungkus `pcall`), namun belum dipanggil dari `src/client/`; disiapkan untuk ekstensi UI Balai Dusun berikutnya. |
| 3 | **`25`** placeholder kosong `AssetIds.luau` | `src/shared/AssetIds.luau:7-22,60-67,199-205` | **Ditunda (menunggu upload aset).** Rincian: **`14`** `Audio`, **`6`** `Models`, dan **`5`** `BannersDanPapanV6` bernilai `""`. Semua pemanggil wajib/sudah memakai fallback aman. |
| 4 | Shared `DisplayOrder` lama (`22` / `23` / `25` / `40`) | `22`: `DialogUI:677`, `DuelUI:976`, `LockerUI:1228`; `23`: `AdaptivePracticeUI:1147`, `TournamentUI:903`; `25`: `ClubUI:28`, `DeliveryUI:29`, `FarmUI:42`, `FishingUI:24`, `KitchenUI:22`, `KoperasiUI:22`, `NpcRoutineUI:906`, `PlaygroundUI:20`; `40`: `BookReaderUI:3372`, `PosterViewerUI:1276` | **Diterima dengan mitigasi.** Pre-existing; dimitigasi oleh `closeCompetingModals()` di `src/client/init.client.luau` agar modal yang berbagi `DisplayOrder` tidak terbuka bersamaan. |
| 5 | `Cone_W_*` di utara `FRONT_Z1` | `src/server/MapBuilder/ExpansionConstructionProps.luau:768-773` (`westZs = { 71.0, 75.6, 80.5, 92.5 }`), `ExpansionShops.luau:23` (`FRONT_Z1 = 75.8`) | **Perlu cek visual Studio.** Dua kerucut barat berada di utara `FRONT_Z1`; perlu inspeksi langsung di Roblox Studio untuk memastikan elevasi dan posisinya selaras dengan pagar proyek & `Gang Masjid`. |
| 6 | Lebar visual `> 100` kolom pada file lama | `src/server/MapBuilder/*.luau` & `src/client/*.luau` | **Advisory non-blocking.** Pengukuran lokal pada working tree menunjukkan **181** baris raw char `> 100` (**230** baris bila tab diekspansi 4 spasi; laporan advisory sebelumnya mencatat ~250 baris). Difokuskan dirapikan bertahap saat file terkait disentuh atau dicek ulang oleh `stylua --check src` di VPS/CI. |

---

## 5. Gate Validasi Node.js & Gate Wajib Linux VPS/CI / Studio Windows

### 5.1 Hasil Eksekusi Node.js di Working Tree (Node `v26.15.1`)

Seluruh **20/20** skrip validator/simulasi Node.js di `tools/` termasuk `tools/stress_test_all_v7.js` (`23/23 PASS`, 413ms) lulus dengan `EXIT 0`:

| Skrip | Status | Skrip | Status |
| :--- | :---: | :--- | :---: |
| `tools/audit_deep_v5.js` | `EXIT 0` | `tools/check_question_balance.js` | `EXIT 0` |
| `tools/audit_economy_v6.js` | `EXIT 0` | `tools/check_question_dupes.js` | `EXIT 0` |
| `tools/check_batch_v3.js` | `EXIT 0` | `tools/check_v6_coords.js` | `EXIT 0` |
| `tools/check_batch_v4.js` | `EXIT 0` | `tools/check_v6_graph.js` | `EXIT 0` |
| `tools/check_batch_v5.js` | `EXIT 0` | `tools/qa_questions.js` | `EXIT 0` |
| `tools/check_batch_v6.js` | `EXIT 0` | `tools/simulate_v5_logic.js` | `EXIT 0` |
| `tools/check_batch_v7.js` | `EXIT 0` | `tools/simulate_v6_logic.js` | `EXIT 0` |
| `tools/check_duel_logic.js` | `EXIT 0` | `tools/simulate_v7_logic.js` | `EXIT 0` |
| `tools/check_map_v5_props.js` | `EXIT 0` | `tools/validate_dialogs_v5.js` | `EXIT 0` |
| `tools/check_npc_families_v5.js` | `EXIT 0` | `tools/stress_test_all_v7.js` | `EXIT 0` |

> [!NOTE]
> **Perbaikan Re-Audit Fase 4:** Setelah re-audit read-only (`SA-2`), 5 perbaikan tambahan langsung diterapkan sebelum Fase 5: `buildPerimeterSafety` memakai `ditchBaseY = 0.0` (mencegah 5 cone melayang), komentar `GANG_EAST_NORTH` diselaraskan ke `66.50`, `DeliveryService.complete` memulihkan `activeJobs`/cooldown saat `updateProfileV4` gagal, `ClubService.joinClub` fail-closed saat `saveOk ~= true`, dan `DuelService` membatasi `recordDuelOutcome`/`quest.recordEvent` di dalam `profileSaved`.

### 5.2 Gate Wajib Linux VPS / CI (Belum Dijalankan di Windows)

> [!IMPORTANT]
> `stylua`, `selene`, `rojo build`, dan **Python 3.7+** tidak dijalankan pada sesi Windows ini. Seluruh perintah di bawah **wajib** lulus (`EXIT 0`) di Linux VPS / CI sebelum rilis:

- [ ] `stylua --check src`
- [ ] `selene src`
- [ ] `rojo build default.project.json -o build/SimulasiUjianSD.rbxl && rm -rf build`
- [ ] `python3 -m py_compile tools/*.py`
- [ ] `python3 tools/validate_data.py --strict --report`
- [ ] `python3 tools/check_map_v6_overlaps.py`
- [ ] `python3 tools/check_road_continuity.py`
- [ ] `python3 tools/check_scene_budgets.py`
- [ ] `python3 tools/validate_quests.py`
- [ ] `python3 tools/validate_dialogs.py`
- [ ] Audit Python pendukung (`audit_economy_v4.py`, `audit_security_v4.py`, `audit_performance_v4.py`, `audit_performance_v6.py`, `audit_luau_syntax.py`)

### 5.3 Checklist Playtest Roblox Studio Windows (Belum Dijalankan)

- [ ] **Cek layar `360px` & touch targets:** pastikan `QuickActionBar` / `QuickActionBarV5` (`52px`), tombol tutup `DuelUI` & `TournamentUI` (`78×44`), `MinSize.Y <= 290`, dan `closeCompetingModals()` tidak saling menumpuk atau terpotong.
- [ ] **Cek WIP `Toko Mbak Sati` & `Cone_W_*`:** pastikan area `Toko Mbak Sati` tetap `UNDER CONSTRUCTION`, pagar seng barat sejajar diagonal dengan `Gang Masjid`, elevasi `slabY` vs `ditchBaseY` tidak melayang/tenggelam, dan `Cone_W_1..4` (khususnya `71.0` & `75.6` di utara `FRONT_Z1 = 75.8`) tampak wajar secara visual.
- [ ] **Cek bayangan (`CastShadow = false`):** verifikasi performa visual di 5 modul `MapBuilder` yang diubah dan pastikan bayangan utama kendaraan tetap utuh.
- [ ] **Cek ulang tahun NPC & rejoin:** klaim hadiah ulang tahun di `NpcMemoryUI` (`DisplayOrder = 29`), lakukan rejoin, dan pastikan `birthdayClaimedToday` tetap terkunci.
- [ ] **Cek proximity `JoinVillageDrama`:** pastikan aksi modal drama warga ditolak (`too_far`) saat pemain jauh dan diterima saat dekat node aktif; verifikasi marker minimap muncul segera setelah rejoin lewat initial fetch `GetVillageDrama`.
- [ ] **Cek regresi keamanan & layanan:** `0` Robux live, `0` panggilan `MemoryStoreService`/`MessagingService`, dan Output Studio bebas error merah.
