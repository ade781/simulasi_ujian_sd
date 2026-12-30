# VPS 10-Phase Master Plan (Batch v3) — Kehidupan Sekolah & NPC Dinamis Terjadwal

Dokumen ini adalah panduan **self-contained** untuk **Batch v3** pengembangan **Simulasi Ujian SD (SD Negeri Cimpon, Bantul, DIY)** dengan **10 tahap × 5 sub-agent paralel**, jeda timer **60 detik** antar tahap, commit sebagai `ade781` `<adabtasi.baru@Gmail.com>`, dan push otomatis ke `origin main`.

> Batch v1 diarsipkan di [`docs/references/VPS_CRON_10_PHASE_PLAN_V1_ARCHIVE.md`](docs/references/VPS_CRON_10_PHASE_PLAN_V1_ARCHIVE.md).
> Batch v2 (Map v6) diarsipkan di [`docs/references/VPS_CRON_10_PHASE_PLAN_V2_ARCHIVE.md`](docs/references/VPS_CRON_10_PHASE_PLAN_V2_ARCHIVE.md).

## 1. Keputusan Desain Terkunci (Hasil `/grill-me`)
- **Pilar Utama:** Kehidupan Sekolah & Roleplay Harian (Upacara Bendera, Kantin & Jajan, Wudhu & Shalat di Mushola/Masjid Darussalam, Pramuka & Olahraga, Perpustakaan) + **NPC Dinamis Terjadwal Anti-Tabrakan**.
- **Jadwal Harian (`6 Menit` / siklus `07:00–13:30`) — Hybrid:**
  - Slot lapangan **eksklusif (0 tabrakan)**:
    1. `07:00–07:30` — **Upacara Bendera** (Lapangan: Upacara)
    2. `07:30–09:30` — **Jam Pelajaran 1** (Kelas 1–6 + sebagian Perpustakaan)
    3. `09:30–10:00` — **Istirahat & Kantin** (Kantin, Halaman Bebas, Perpustakaan)
    4. `10:00–11:30` — **Jam Pelajaran 2 & Olahraga** (Lapangan: Olahraga/Senam)
    5. `11:30–12:15` — **Wudhu & Shalat Dzuhur** (Mushola & Masjid Darussalam)
    6. `12:15–13:30` — **Ekstrakurikuler Pramuka** (Lapangan: Pramuka)
  - Semua aktivitas tetap **dapat dipicu pemain kapan saja** tanpa harus menunggu slot jamnya.
- **Pergerakan NPC:** Smooth waypoint walking lewat **1 loop `Workspace:BulkMoveTo`** (`CanCollide = false` agar 0 macet & 0 tabrakan).
- **Ekonomi & Seragam:** **Koin / Uang Saku** + **Bintang Disiplin** (DataStore + fallback in-memory) untuk beli jajanan kantin khas Bantul dan membuka/ganti 4 seragam SD (**Merah-Putih**, **Pramuka**, **Batik Bantul**, **Olahraga**).
- **Detail Visual:** Mode kaya detail (`berat` diperbolehkan), namun tetap wajib `--!strict`, 0 `BlurEffect`, 0 `Enum.Material.Rubber`/`CorrugatedMetal`, 0 `while true` liar, `STUDS_PER_METER = 4.25`.
- **Toko Mbak Sati:** Tetap `UNDER CONSTRUCTION` (`Config.TOKO_SATI_UNDER_CONSTRUCTION = true`, pagar seng depan + belakang utuh).

## 2. Rencana 10 Tahap Batch v3 (5 Sub-Agent Paralel per Tahap)
1. **Tahap 1 — Audit Fix v6 & Wiring Penuh**: Bereskan temuan `security_audit_v6.md` & `client_ui_audit_v6.md`, samakan kunci `AudioController` ↔ `AssetIds`, rapikan z-fighting `ExpansionMosqueProps`, dan wire remote `GetDailyChallenge`/`RecordLandmarkVisit`/`GetExplorationBadges` di server.
2. **Tahap 2 — Mesin Jadwal Harian (6 Menit) & Slot Lapangan Anti-Tabrakan**: `Types.luau`, `Config.luau`, `SchoolScheduleService.luau` (`CourtyardSlotManager`), `Remotes.luau`, sinkronisasi `AtmosphereService.luau`.
3. **Tahap 3 — Ekonomi Siswa (`Koin`, `Bintang Disiplin`) & Sistem 4 Seragam SD**: `EconomyService.luau`, `UniformService.luau`, reward ujian `ExamService.luau`, integrasi server `init.server.luau`, & alat audit ekonomi `tools/audit_economy_config.py`.
4. **Tahap 4 — NPC Dinamis Terjadwal (`Smooth Waypoint BulkMoveTo`)**: `NpcWaypointGraph.luau`, `DynamicNpcScheduleService.luau`, sinkronisasi `NpcService.luau` & `AmbientNpcService.luau`, & checker graf waypoint `tools/check_npc_waypoints.py`.
5. **Tahap 5 — Upacara Bendera & Pengibaran Merah Putih**: `CeremonyBuilder.luau`, `CeremonyService.luau`, wiring `MapBuilder/init.luau` & `init.server.luau`, audio/animasi tiang bendera.
6. **Tahap 6 — Kantin Sekolah & Jajan Khas SD Bantul**: `CanteenBuilder.luau` (etalase, gorengan, cilok, soto, es teh, meja makan), `CanteenService.luau` (transaksi Koin + tool jajanan interaktif), wiring server & manifest prop kantin.
7. **Tahap 7 — Wudhu, Shalat Berjamaah (Mushola & Masjid) & Perpustakaan Interaktif**: `WorshipService.luau`, `LibraryService.luau`, polish prop Mushola/Perpustakaan, wiring server & lencana ibadah/literasi.
8. **Tahap 8 — Ekstrakurikuler Pramuka & Olahraga Lapangan (Eksklusif per Slot)**: `ActivityPropsBuilder.luau` (swap otomatis prop Olahraga vs Pramuka di lapangan agar 0 tabrakan!), `ScoutSportService.luau` (mini-game Sandi Morse/Semaphore & Senam/Lari Lapangan), wiring server.
9. **Tahap 9 — HUD Jadwal, UI Kantin/Seragam & Panel Mini-Aktivitas**: `SchoolScheduleUI.luau`, `WardrobeCanteenUI.luau`, `ActivityMiniUI.luau`, update `AudioController.luau` & `init.client.luau`.
10. **Tahap 10 — Audit Total Batch v3, Anti-Konflik Lapangan & Final Release v7**: `tools/audit_batch_v3.py`, update `docs/FINAL_RELEASE_CHECKLIST.md`, `README.md`, `docs/vps_cron_state.json` (`completed: true`).
