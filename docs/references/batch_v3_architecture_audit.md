# Audit Arsitektur Batch v3 — Simulasi Ujian SD (Phase 10)

Ruang lingkup: audit *read-only* terhadap implementasi Batch v3 di `src/server/Services/`, `src/server/MapBuilder/ActivityPropsBuilder.luau`, `src/server/init.server.luau`, `src/shared/Config.luau`, dan `src/client/` (`SchoolScheduleUI.luau`, `WardrobeCanteenUI.luau`, `ActivityMiniUI.luau`, `init.client.luau`).

## Ringkasan Status

| Area Audit | Status | Bukti Utama |
| --- | --- | --- |
| Anti-Konflik Lapangan (`CourtyardSlotManager` + `ActivityPropsBuilder`) | **Lulus** | 6 slot waktu non-overlap dengan `assert`, mutex `CourtyardSlotManager`, dan swap prop fisik tunggal lewat `ServerStorage.ActivityPropsStash`. |
| NPC Dinamis (`NpcWaypointGraph` + `DynamicNpcScheduleService`) | **Lulus** | 18 NPC (16 siswa + 2 pembina/guru), 11 node terhubung penuh (BFS), spasi formasi `>= 1,5 m`, 1 loop `Heartbeat` 20 Hz `BulkMoveTo`, `CanCollide = false`. |
| Ekonomi, Seragam & Aktivitas Hybrid | **Lulus** | DataStore `SimulasiUjianSD_v1_Economy` + fallback in-memory, 4 seragam, 6 *edible* 3D canteen tools, 8 badge eksplorasi/aktivitas, pemicu hybrid (*ProximityPrompt* + remote *anytime*). |
| UI & Keamanan Klien | **Lulus** | 0 `BlurEffect` di seluruh `src/client/*.luau`, seluruh target sentuh interaktif `>= 44px`, cleanup `gui.Destroying` aktif di ketiga UI Batch v3. |

---

## 1. Anti-Konflik Lapangan (`CourtyardSlotManager` + `ActivityPropsBuilder`)

- **Pemisahan Slot Waktu (`Config.SCHOOL_SCHEDULE_SLOTS` & `SchoolScheduleService.luau`):**
  - Siklus harian berdurasi `DAY_CYCLE_SECONDS = 360` detik (`07:00–13:30 WIB`) dengan 6 slot berurutan:
    1. `upacara` (`07:00–07:30`, `courtyardOwner = "upacara"`)
    2. `pelajaran_1` (`07:30–09:30`, `courtyardOwner = "none"`)
    3. `istirahat` (`09:30–10:00`, `courtyardOwner = "none"`)
    4. `olahraga` (`10:00–11:30`, `courtyardOwner = "olahraga"`)
    5. `shalat_dzuhur` (`11:30–12:15`, `courtyardOwner = "none"`)
    6. `pramuka` (`12:15–13:30`, `courtyardOwner = "pramuka"`)
  - Fungsi `buildSlots()` (`SchoolScheduleService.luau:35-73`) memvalidasi setiap slot dan menjalankan `assert(not overlaps)` untuk seluruh pasangan slot dengan `courtyardOwner ~= "none"`, menjamin `upacara`, `olahraga`, dan `pramuka` tidak pernah tumpang tindih secara waktu.
  - `CourtyardSlotManager` (`SchoolScheduleService.luau:78-109`) mengelola kepemilikan lapangan tunggal (`activeOwner`) dan secara eksplisit melepas pemilik lama (`activeOwner = "none"`) sebelum mengakuisisi `nextOwner`.
- **Pemisahan Prop Fisik (`ActivityPropsBuilder.luau` & `ScoutSportService.luau`):**
  - `ActivityPropsBuilder.build()` (`ActivityPropsBuilder.luau:892-920`) membersihkan salinan lama lalu membangun `OlahragaProps` (8 cone slalom, 4 matras biru, 2 bola, `CoachEquipmentStand` + `SportPrompt`) dan `PramukaProps` (`TendaRegu`, `ScoutPoleRackAndSemaphore`, `ApiUnggunSimulasi`, `PramukaSignboard` + `ScoutPrompt`) langsung ke dalam `ServerStorage.ActivityPropsStash`, dengan status awal `owner = "none"`.
  - `ActivityPropsBuilder.setActiveOwner()` (`ActivityPropsBuilder.luau:859-890`) memindahkan hanya satu model aktif ke `SDNCimponMap.ActivitySlotProps` (`olahraga` → `OlahragaProps`, `pramuka` → `PramukaProps`) dan memastikan model lainnya berada di `ServerStorage.ActivityPropsStash`. Saat `owner == "upacara"` atau `"none"`, kedua model disimpan di stash sehingga halaman bersih untuk upacara bendera.
  - `ScoutSportService.start()` (`ScoutSportService.luau:445-490`) menyinkronkan `courtyardOwner` awal, berlangganan `SchoolScheduleService.onSlotChanged`, dan mengikat `SportPrompt`/`ScoutPrompt` di `ActivitySlotProps` maupun `ActivityPropsStash` (anti-duplikat via `connectedPrompts`).

---

## 2. NPC Dinamis (`NpcWaypointGraph` + `DynamicNpcScheduleService`)

- **Jumlah & Komposisi NPC (`DynamicNpcScheduleService.luau:23, 198-246`):** Total **18 NPC** dalam `SDNCimponMap.DynamicScheduledNPCs`, terdiri dari 16 siswa (`Siswa_Dinamis_01`–`Siswa_Dinamis_16`, variasi skala kelas 1–6) dan 2 pemimpin (`Pembina_Upacara_Pramuka`, `Guru_Olahraga`).
- **Graf Waypoint 11 Node Terhubung (`NpcWaypointGraph.luau:16-54, 71-131`):**
  - Terdiri dari **11 node** (`gerbang`, `lapangan_tengah`, `lapangan_utara`, `lapangan_selatan`, `teras_utara`, `teras_tengah`, `teras_selatan`, `selasar_barat`, `kantin`, `mushola_depan`, `perpus_depan`) dengan edge dua arah yang membentuk satu komponen terhubung penuh.
  - Pencarian rute menggunakan BFS jalur terpendek (`NpcWaypointGraph.findPath`).
- **Spasi Formasi `>= 1,5 m` (`NpcWaypointGraph.getFormationTarget`, baris 139–250):**
  - `upacara`: grid 3×6 berjarak `1,8 m × 1,8 m`.
  - `pelajaran_1`: teras utara/selatan `2,2 m`, depan perpustakaan `1,8 m × 1,6 m`.
  - `istirahat`: kantin `1,6 m × 1,6 m`, depan perpustakaan `1,8 m × 1,6 m`, klaster lapangan jari-jari `1,5 m` (jarak antar anggota `~2,60 m`).
  - `olahraga`: 2 baris berjarak `2,0 m × 1,8 m`.
  - `shalat_dzuhur`: shaf isi 6 berjarak `1,8 m × 1,5 m`.
  - `pramuka`: setengah lingkaran konsentris (`radius 3,6 m` + `1,8 m` per ring, busur `150°`; jarak chord ring 1 `~1,86 m`, ring 2 `~1,76 m`).
- **Loop Tunggal 20 Hz `BulkMoveTo` & Fisika Aman (`DynamicNpcScheduleService.luau:14, 255-269, 540-542, 636-645`):**
  - Satu koneksi `RunService.Heartbeat` ter-throttle pada `UPDATE_INTERVAL = 0.05` (~20 Hz) memindahkan seluruh 108 `BasePart` (18 NPC × 6 limb) sekaligus melalui satu panggilan `Workspace:BulkMoveTo`.
  - Seluruh limb NPC diatur `Anchored = true`, `CanCollide = false`, `CanTouch = false`, `CanQuery = false`, dan `CastShadow = false` sehingga tidak menghambat jalur pemain maupun membebani fisika/bayangan.

---

## 3. Ekonomi, Seragam & Aktivitas Hybrid

- **DataStore + Fallback In-Memory (`EconomyService.luau`):**
  - Memakai DataStore `SimulasiUjianSD_v1_Economy` (kunci `economy_<userId>`), saldo awal `STARTING_COINS = 20`, sanitasi profil, penyimpanan saat perubahan, `Players.PlayerRemoving`, serta `game:BindToClose(flushDirtyProfiles)`.
  - Jika API DataStore tidak aktif di Studio lokal / place belum dipublikasikan (`isApiAccessDisabledError`), layanan otomatis beralih ke in-memory (`useMemoryFallback = true`) dengan satu kali peringatan log.
- **4 Seragam SD (`Config.UNIFORMS` & `UniformService.luau`):**
  - `merah_putih` (0 koin, default), `olahraga` (25 koin), `batik_bantul` (40 koin), `pramuka` (50 koin).
  - `UniformService` menerapkan warna pada `BodyColors`, `Shirt`/`Pants`, dan part tubuh, menempelkan aksen `SDUniformAccent` (dasi SD / kacu pramuka, `Massless = true`, `CanCollide = false`, `WeldConstraint`), serta menyinkronkan ulang pada `CharacterAdded`.
- **6 Edible 3D Canteen Tools (`Config.CANTEEN_MENU` & `CanteenService.luau`):**
  - `es_teh` (5 koin), `cilok_bumbu` (8 koin), `bakwan_hangat` (6 koin), `soto_ayam` (15 koin), `nasi_kucing` (12 koin), `susu_cokelat` (10 koin).
  - Setiap item dibangun sebagai `Tool` 3D multi-part (`WeldConstraint`, `Massless = true`, `CanBeDropped = false`) dengan `MAX_BITES = 3`, debounce `0,7` detik, boost `WalkSpeed +2` selama `20` detik (dibersihkan saat `PlayerRemoving`), lalu otomatis `tool:Destroy()` saat habis.
- **8 Badge Eksplorasi & Aktivitas (`ReportService.getExplorationBadges`, `ReportService.luau:884-977`):**
  - 4 badge eksplorasi/harian: `penjelajah_cimpon` (4 landmark), `ziarah_masjid_darussalam`, `pengawas_proyek`, `pejuang_harian`.
  - 4 badge aktivitas sekolah: `rajin_ibadah` (`WorshipService`), `kutu_buku` (`LibraryService`), `bugar_olahraga` (`ScoutSportService`), `pramuka_siaga` (`ScoutSportService`).
- **Pemicu Hybrid (*In-World* & *Anytime Remote*):**
  - *In-world* `ProximityPrompt`: `CeremonyPrompt` (`CeremonyService`), `WorshipPrompt_wudhu` & `WorshipPrompt_shalat` (`WorshipService` di Mushola & Masjid Darussalam), `LibraryDeskPrompt` (`LibraryService`), `SportPrompt` & `ScoutPrompt` (`ScoutSportService`), serta prompt `OpenUI = "Canteen"` (membuka `WardrobeCanteenUI`).
  - *Anytime remote* (`remotes.TriggerSchoolActivity` via `ActivityMiniUI` & `src/server/init.server.luau:184-228`): memungkinkan pemain menjalankan 6 aktivitas kapan saja (`upacara`, `wudhu`, `shalat`, `perpustakaan`, `olahraga`, `pramuka` + opsi sandi Morse) dengan rate-limit server `0,4` detik dan cooldown hadiah `EconomyService` (`30–60` detik).

---

## 4. UI & Keamanan Klien

- **Zero `BlurEffect`:** Pemindaian seluruh `src/client/*.luau` mengonfirmasi **0** instansiasi `BlurEffect`. `WardrobeCanteenUI` dan `ActivityMiniUI` memakai backdrop gelap semi-transparan (`BackgroundTransparency = 0.45`), sementara `SchoolScheduleUI` adalah pill HUD tanpa backdrop.
- **Target Sentuh `>= 44px`:**
  - `SchoolScheduleUI.luau`: HUD pasif non-interaktif (`SchedulePill` tinggi `48px`, lebar `280–340px`).
  - `WardrobeCanteenUI.luau`: `BUTTON_HEIGHT = 44`, `TAB_HEIGHT = 46` — `ToggleButton` (`168×44`), `CloseButton` (`44×44`), tab `Kantin Sekolah`/`Seragam SD` (`46px`), `BuyButton` (`96×44`), `ActionButton` (`140×44`).
  - `ActivityMiniUI.luau`: `MIN_TOUCH_HEIGHT = 44` — `KegiatanToggleButton` (`112×44`), `CloseButton` (`78×44`), 6 tombol aktivitas `Btn_*` (`48px` tinggi), `MorseAnswerInput` (`44px` tinggi).
- **Cleanup `gui.Destroying`:**
  - `SchoolScheduleUI.luau:237` memutus `scheduleConn` dan mereset referensi UI.
  - `WardrobeCanteenUI.luau:813` memanggil `clearAllConnections()` (termasuk `itemConnections` dan `UserInputService.InputBegan`) serta mereset state.
  - `ActivityMiniUI.luau:556` memanggil `disconnectAll()` (termasuk `UserInputService.InputBegan`) serta mereset state.

---

## 5. Catatan Minor untuk Studio Playtest

1. **Akses `advance_slot` pada `TriggerSchoolActivity` (`src/server/init.server.luau:217-225`):** Saat ini klien mana pun dapat memanggil `TriggerSchoolActivity("advance_slot")` untuk memajukan jadwal satu server. Sangat membantu untuk pengujian cepat di Studio, namun sebaiknya dibatasi khusus Studio/admin sebelum rilis publik.
2. **Jarak HUD Kiri-Atas vs Tengah-Atas di Layar Sempit:** `WardrobeCanteenUI.ToggleButton` berakhir di `x = 180px` (`12 + 168`) dan `SchoolScheduleUI.SchedulePill` berpusat di atas dengan lebar minimal `280px`. Uji di Device Emulator layar sempit (`< 640px` lebar logis) untuk memastikan keduanya tidak bersinggungan.
3. **Elevasi Kaki NPC Dinamis di Teras & Kantin:** Verifikasi visual saat slot `pelajaran_1` (`teras_utara`/`teras_selatan` pada `y = 0,65 m`) dan `istirahat` (`kantin` pada `y = 0,45 m`) agar kaki NPC menapak pas di lantai tanpa melayang atau tenggelam.
4. **Warning Fallback DataStore di Studio Lokal:** Jika *Enable Studio Access to API Services* belum aktif, `EconomyService` dan `ReportService` masing-masing akan mencetak 1 warning fallback in-memory — perilaku yang diharapkan dan tidak mengganggu playtest.
