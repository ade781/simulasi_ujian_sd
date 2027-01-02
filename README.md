<div align="center">

<img src="./assets/store_listing/icon_512x512.png" alt="Logo Simulasi Ujian SD Negeri Cimpon" width="140" />

# 🏫 Simulasi Ujian SD Kelas 1–6 — SDN Cimpon (Bantul, DIY)

**Game edukasi & roleplay kehidupan sekolah dasar 1:1 di Roblox** yang mereplikasi suasana SD di **Bantul, Daerah Istimewa Yogyakarta** beserta Dusun Cimpon di sekitarnya — lengkap dengan ujian K1–K6, 44 buku perpustakaan, 54 NPC berkeluarga, ekonomi kebun–koperasi–dapur, koran harian, drama warga kooperatif, surat preset aman, dan 26 misi rahasia.

[![Luau Strict](https://img.shields.io/badge/Luau---!strict-00A2FF?style=for-the-badge&logo=roblox&logoColor=white)](#-arsitektur--pemetaan-rojo)
[![Files](https://img.shields.io/badge/src%20files-131%20(.luau)-1E40AF?style=for-the-badge)](#-struktur-direktori)
[![Remotes](https://img.shields.io/badge/Remotes-103%20(85%20RF%20%2B%2018%20RE)-0F766E?style=for-the-badge)](#-arsitektur--pemetaan-rojo)
[![Bank Soal](https://img.shields.io/badge/Bank%20Soal-4.128%20Soal%20Unik-15803D?style=for-the-badge)](#-fitur-gameplay-utama)
[![Node Gates](https://img.shields.io/badge/Node%20Gates-20%2F20%20PASS-16A34A?style=for-the-badge)](#-validasi--pengujian)
[![60 FPS Mobile](https://img.shields.io/badge/Target-60%20FPS%20Mobile-EA580C?style=for-the-badge)](#-keamanan-anti-dupe--performa-60-fps)
[![No Live Robux](https://img.shields.io/badge/Monetisasi-100%25%20Koin%20In--Game-B45309?style=for-the-badge)](#-keamanan-anti-dupe--performa-60-fps)
[![Latest Commit](https://img.shields.io/badge/Commit%20Terakhir-ebf5b63-4F46E5?style=for-the-badge)](#-riwayat-pengembangan-lengkap-v1v7)

[🎮 Fitur](#-fitur-gameplay-utama) · [🗺️ Peta & Diagram](#-diagram-arsitektur--dusun) · [📦 Riwayat Batch](#-riwayat-pengembangan-lengkap-v1v7) · [⚙️ Setup & Rojo](#-panduan-cepat-setup--rojo) · [✅ Validasi](#-validasi--pengujian) · [❓ FAQ](#-faq--troubleshooting) · [📚 Dokumen](#-peta-dokumen)

</div>

---

## 🖼️ Cuplikan Visual (Store Listing Assets)

| Halaman Sekolah & Lapangan | Ruang Kelas & Perpustakaan | Interior Perpustakaan *Tunas Ilmu* |
| :---: | :---: | :---: |
| <img src="./assets/store_listing/thumb_1_courtyard_1920x1080.png" alt="Halaman SDN Cimpon" width="280" /> | <img src="./assets/store_listing/thumb_2_classroom_library_1920x1080.png" alt="Kelas & Perpustakaan" width="280" /> | <img src="./assets/store_listing/thumb_3_perpustakaan_1920x1080.png" alt="Perpustakaan Tunas Ilmu" width="280" /> |

---

## 📊 Ringkasan Angka (Terverifikasi dari Repo)

| Metrik | Nilai | Keterangan |
| :--- | :---: | :--- |
| Skala Dunia 1:1 | **`4.25 studs/m`** | Terkunci di `Config.luau` & `data/map/scale_config.json` |
| Area Peta (`EXPANSION_BOUNDS_M`) | **`233 m × 231 m`** | `x = -55..178 m`, `z = -75..156 m` (`VillageWaypointGraph`: **56** simpul) |
| Basis Kode (`src/**/*.luau`) | **`131` file** | **`132.979` baris** (`3.401,1 KB`), `100% --!strict`, LF-only |
| Distribusi Modul | **`37` / `56` / `32` / `5`** | `client` / `server/Services` / `server/MapBuilder` / `shared` (+`init.server.luau`) |
| Bank Soal K1–K6 | **`4.128` soal** | **159** paket JSON, `0` grup duplikat, `159/159` seimbang |
| Buku Perpustakaan | **`44` buku** | **8** file JSON di `data/books/` |
| NPC & Keluarga | **`54` NPC / `15` kel** | Pool LOD **`MAX_ACTIVE_NPC_RIGS = 18`** (`BulkMoveTo`) |
| Dialog Bercabang | **`288` node / `726` pilihan** | Cakupan **`54/54` NPC**, interpolasi memori & status akrab |
| Misi & Rahasia | **`32` quest + `26` rahasia** | `7` tipe trigger rahasia, **100% anti-spoiler** |
| Lencana (*Badges*) | **`26` lencana** | Tersinkron di `ReportService` & `ReportUIHelpers` |
| Remotes | **`103` total** | **`85` RemoteFunction + `18` RemoteEvent** |
| Gate Validasi Otomatis | **`20/20` JS PASS** | + **`30`** skrip Python 3.7+ untuk VPS Linux / CI |

---

## 📑 Daftar Isi

- [Fitur Gameplay Utama](#-fitur-gameplay-utama)
- [Diagram Arsitektur & Dusun](#-diagram-arsitektur--dusun)
- [Perintah Chat Interaktif](#-perintah-chat-interaktif)
- [Keamanan, Anti-Dupe & Performa 60 FPS](#-keamanan-anti-dupe--performa-60-fps)
- [Struktur Direktori & Pemetaan Rojo](#-struktur-direktori--pemetaan-rojo)
- [Riwayat Pengembangan Lengkap (v1–v7)](#-riwayat-pengembangan-lengkap-v1v7)
- [Panduan Cepat: Setup, Rojo & Alur PC ↔ VPS](#-panduan-cepat-setup--rojo)
- [Validasi & Pengujian](#-validasi--pengujian)
- [FAQ & Troubleshooting](#-faq--troubleshooting)
- [Checklist Rilis Saat Ini](#-checklist-rilis-saat-ini)
- [Peta Dokumen](#-peta-dokumen)

---

## 🎮 Fitur Gameplay Utama

### 1. Akademik, Ujian & Perpustakaan
- **Ujian K1–K6 Lengkap:** Duduk di bangku kelas 1–6 → pilih **Mata Pelajaran → Semester → Jenis Ujian → Mode (`Cepat` 5 soal / `Asli`)** → nilai & rapor tersimpan otomatis + pembahasan lengkap **hanya setelah submit**.
- **Kompetisi & Latihan:** **Duel 1v1**, **Turnamen Papan (`TournamentBoard`)**, **Latihan Adaptif** per kelemahan mapel, dan **Loker Siswa (`StudentLockers`)** dengan preset seragam.
- **Perpustakaan *Tunas Ilmu*:** **44 buku** unik (cerita rakyat DIY, ensiklopedia Bantul, pelajaran K1–K6, dan trik belajar) dengan penanda baca & buku tamu.

### 2. Kehidupan Sekolah, Cuaca & Mini-Game
- **Siklus Hari Sekolah 6 Menit (`07:00–13:30 WIB`):** 6 slot jadwal eksklusif lapangan (`SchoolScheduleService`) yang menukar `OlahragaProps` ↔ `PramukaProps` secara otomatis tanpa tabrakan.
- **Cuaca Dinamis 5-Status:** `cerah`, `berawan`, `gerimis`, `hujan_ringan`, dan `pelangi` (**0** `BlurEffect`, partikel hujan `Rate = 18/45`, pelangi 7-beam, payung NPC 2-part saat hujan).
- **4 Klub Ekstrakurikuler:** `olahraga`, `pramuka`, `sains_mipa`, dan `seni_karawitan` (`OrderedDataStore` mingguan `CLUB_YYYY_WXX`, jenjang `anggota`/`pengurus`/`kapten`).
- **4 Mini-Game Edukasi:** `aksara_jawa`, `math_sprint`, `ipas_chain`, dan `bind_spell` (**64** soal kurasi, sistem *combo*, dan batas harian).
- **Roleplay Harian:** Upacara Bendera (+ pengibaran Merah Putih 10 detik), Kantin SD (6 jajanan 3D + boost `WalkSpeed`), Wudhu & Shalat (`Mushola` & `Masjid Darussalam`), Olahraga & Pramuka (Sandi Morse), serta **Gotong Royong** kooperatif.

### 3. Ekonomi Dusun (100% Koin In-Game)
| Sistem | Layanan | Ringkasan |
| :--- | :--- | :--- |
| **Kebun Sekolah & Sawah** | `FarmService` | **8** tanaman, 6 petak, bonus siram `1.35×` |
| **Koperasi SDN Cimpon** | `KoperasiService` | **14** item Koin, bonus XP belajar `≤ 15%` |
| **Dapur DIY Bantul** | `KitchenService` | **10** resep masakan, bonus hangat saat hujan `1.2×` |
| **Antar Paket Warga** | `DeliveryService` | **20** template di `v6_economy_data.json`, anti-teleport `12.0 m/s`, restore job jika gagal simpan |
| **Memancing** | `FishingService` | **12** spesies di **Nana Pancing**, **3** joran Koin, `sellAll` atomik |
| **Taman Bermain & Voli** | `PlaygroundService` | `voli_rally` + `ayunan_santai` di Timur Selatan |

### 4. Sosial Batch v7 — Relasi NPC, Koran, Drama & Surat Aman
- **`NpcMemoryService` + `NpcMemoryUI` (`DisplayOrder = 29`):** **4** tier kedekatan (`kenal` → `akrab` → `sahabat` → `keluarga`), hadiah favorit **`54/54` valid** (`crop`/`dish`/`fish`, `0` item Koperasi), siklus ulang tahun **14** hari (`birthdayClaimedToday` persisten saat rejoin), dan diskon kantin/koperasi/dapur dibatasi **`[0, 0.15]`**.
- **`NewspaperService` + `NewspaperUI` (`DisplayOrder = 27`):** **36** template artikel (`data/newspaper/templates_v7.json`), **9** petunjuk (`clueId`), edisi harian **4** artikel deterministik, dan sinkronisasi live **`HeadlineLabel`** di Balai Dusun.
- **`VillageDramaService` + `VillageDramaUI` (`DisplayOrder = 16`):** **6** skenario kooperatif di luar area WIP Toko Mbak Sati (`kucing_hilang`, `gerobak_mogok`, `pohon_tumbang_kecil`, `lomba_layangan`, `arisan_balai`, `hujan_dadakan`), maks **`6` prop**, target **10** aksi bersama, proximity fail-closed **`≤ 14 m` (`59.5 studs`)**, dan beacon live di **`MinimapUI`**.
- **`VillageMailService` + `VillageMailUI` (`DisplayOrder = 28`):** **6** preset ucapan aman **SAJA** (`sapa_pagi`, `terima_kasih`, `semangat_ujian`, `ajak_main`, `salam_kangen`, `selamat_hari_ini`) — **0 `TextBox` free-text**.
- **`SecretMissionService` (26 Misi Anti-Spoiler):** `dialog_choice` (5), `weather_talk` (3), `clue_inspect` (7), `time_talk` (1), `newspaper_clue` (5), `affinity_talk` (3), `cook_gift` (2) → seluruh **26/26** terjangkau untuk lencana **`master_rahasia_26`** & gelar **`Detektif Legenda Cimpon`**.

<details>
<summary><b>👨‍👩‍👧‍👦 Klik untuk lihat daftar lengkap 15 Keluarga & 54 NPC Dusun Cimpon</b></summary>

| Keluarga | Jumlah Anggota | Keluarga | Jumlah Anggota | Keluarga | Jumlah Anggota |
| :--- | :---: | :--- | :---: | :--- | :---: |
| `kel_darmawan` | 4 | `kel_slamet` | 4 | `kel_tani` *(v7)* | 4 |
| `kel_sari` | 4 | `kel_lestari` | 4 | `kel_balai` *(v7)* | 3 |
| `kel_nana` | 4 | `kel_budi` | 4 | `kel_taman` *(v7)* | 3 |
| `kel_ahmad` | 4 | `kel_messi` | 4 | `kel_koperasi` *(v7)* | 3 |
| `kel_rini` | 3 | `kel_sekolah` | 3 | `kel_wartawan` *(v7)* | 3 |

> Seluruh **54 NPC** disimulasikan ringan lewat jadwal kontigu & `VillageWaypointGraph` (**56** simpul), namun rig 3D aktif di dunia selalu dibatasi **`MAX_ACTIVE_NPC_RIGS = 18`** (hysteresis `52 m / 64 m`).

</details>

---

## 🗺️ Diagram Arsitektur & Dusun

### 1. Arsitektur Runtime & Pemisahan Data (Server-Only Security)

```mermaid
flowchart TD
    subgraph RS["ReplicatedStorage (Bisa Dibaca Client)"]
        SH["Shared (5 .luau): Config, Types, Remotes, SchoolPalette, AssetIds"]
        MD["MapData (data/map/*.json)"]
        BD["BooksData (data/books/*.json - 44 buku)"]
    end

    subgraph SS["ServerStorage (RAHASIA - Server Only)"]
        QD["QuestionsData (159 file / 4.128 soal)"]
        QU["QuestsData (32 quest + 26 rahasia)"]
        DL["DialogsData (288 node / 726 pilihan)"]
        NL["NpcLifeData (15 kel / 54 NPC)"]
        MG["MiniGamesData (4 game / 64 soal)"]
        EC["EconomyV6Data (Kebun, Koperasi, Dapur, Kurir)"]
        NW["NewspaperData (36 template / 9 clue)"]
    end

    subgraph SV["ServerScriptService (89 .luau)"]
        SR["init.server.luau + 56 Services + 32 MapBuilders"]
        DS["DataStore (UpdateAsync + Lock + Fallback Memori)"]
    end

    subgraph CL["StarterPlayerScripts (37 .luau)"]
        UI["init.client.luau + MainMenuUI + ActivityRundownHUD + Modal/HUD UIs"]
    end

    UI <-->|"103 Remotes (85 RF + 18 RE) + Rate Limit"| SR
    SR --> SS
    SR --> RS
    UI --> RS
    SR <--> DS
```

### 2. Denah Skematik Dusun Cimpon (Koordinat Meter)

```mermaid
flowchart LR
    SD["SDN Cimpon (Gerbang x=-1.5, z=-0.3)"] --- J1["Jl. Utama"]
    SD --- KP["Koperasi (-2.2, 8.2)"]
    SD --- KB["Kebun Sekolah (12.5, 26)"]
    J1 --- G1["Gang Masjid (Diagonal)"]
    G1 --- MS["Masjid Darussalam (+7.5 deg)"]
    J1 --- J2["Jl. Samas Kretek (J2)"]
    J2 --- RM["Rumah Messi"]
    J2 --- MR["Mie Ayam Merapi 2"]
    J2 --- ST["Toko Mbak Sati (UNDER CONSTRUCTION)"]
    J2 --- NP["Nana Pancing (98, 106.5)"]
    J2 --- BL["Balai Dusun & Koran (48, 122)"]
    J2 --- TB["Taman Bermain & Voli (136, 122)"]
    J2 --- SW["Sawah Besar (150, 76)"]
```

> **Catatan WIP:** Area **`Toko Mbak Sati`** (`x = 64..82.8 m, z = 67.4..95.5 m`) dipertahankan dalam mode **`UNDER CONSTRUCTION`** dengan pagar seng depan + belakang utuh serta pagar barat sejajar diagonal terhadap `Gang Masjid` (`GANG_EAST_NORTH = 66.50`).

### 3. Alur Kerja Kolaborasi PC ↔ GitHub ↔ Linux VPS

```mermaid
flowchart LR
    VPS["Linux VPS (Headless): Luau, JSON, Audit, Rojo Build, Python 3.7+"] -->|"git push"| GH["GitHub (origin/main)"]
    GH -->|"git pull"| PC["PC Windows + Rojo Serve"]
    PC -->|"Connect"| ST["Roblox Studio (Visual, Lighting, Playtest, Publish)"]
    ST -->|"Asset IDs / Feedback"| GH
```

---

## 💬 Perintah Chat Interaktif

Tersedia langsung melalui `TextChatService` saat bermain:

| Perintah | Fungsi |
| :--- | :--- |
| `/jadwal` | Menampilkan slot jadwal sekolah saat ini (`07:00–13:30 WIB`) |
| `/misi` | Ringkasan progres misi aktif |
| `/seragam` | Membuka / mengganti seragam SD |
| `/salam` | Emote menyapa sopan |
| `/semangat` | Emote penyemangat |
| `/angkat_tangan` | Emote mengangkat tangan di kelas |
| `/emote` | Daftar emote siswa yang tersedia |

---

## 🛡️ Keamanan, Anti-Dupe & Performa 60 FPS

| Aspek | Standar Terkunci di Kode |
| :--- | :--- |
| **Kunci Jawaban Aman** | `QuestionsData` hanya di `ServerStorage`; `correctIndex` tidak pernah dikirim sebelum submit. |
| **Anti-Dupe DataStore** | `UpdateAsync` dengan retry & session lock (`allowLockTakeoverOnLast = false`); `load()` gagal tidak menandai fallback `isDirty = true`; `update()` melewati transform saat gagal transient; seluruh reward/badge/OrderedDataStore **fail-closed** (`saveOk == true`). |
| **Anti-Exploit Jarak & Mail** | `JoinVillageDrama` wajib proximity (`≤ 18 studs` ke prop / `≤ 14 m` ke node); `DeliveryService` anti-teleport `12.0 m/s`; `VillageMailService` **100% preset-only** (`0 TextBox`). |
| **Monetisasi & API Aman** | **`LIVE_ROBUX_ENABLED = false`** (placeholder ID `0`), **`CROSS_SERVER_APIS_ENABLED = false`**, **`0`** `MemoryStoreService`, **`0`** `MessagingService`, **`0`** `MarketplaceService` live. |
| **Anggaran 60 FPS Mobile** | `MAX_ACTIVE_NPC_RIGS = 18`, `BulkMoveTo`, **`0`** `BlurEffect`, **`0`** `Enum.Material.Rubber`, **`0`** `CorrugatedMetal`, **`0`** `while true`, `CastShadow = false` pada prop kecil/dekoratif. |
| **UI Mobile `360px`** | Seluruh modal memakai `MinSize.Y <= 290`, touch target `>= 44 px` (`QuickActionBar`/`V5` `52 px`, close `DuelUI`/`TournamentUI` `78×44`), `RemoteInvokeHelper.invokeWithTimeout`, dan cleanup `gui.Destroying`. |

---

## 📁 Struktur Direktori

```text
simulasi_ujian_sd/
├── default.project.json          # Pemetaan Rojo (9 folder data/ + src/)
├── rokit.toml                    # Versi toolchain (Rojo, StyLua, Selene)
├── src/
│   ├── shared/                   # 5 file: Config, Types, Remotes, SchoolPalette, AssetIds
│   ├── client/                   # 37 file: init.client.luau + MainMenuUI + ActivityRundownHUD + UI/FX
│   └── server/
│       ├── init.server.luau      # Bootloader & wiring remote
│       ├── Services/             # 56 file layanan gameplay, NPC, ekonomi & DataStore
│       └── MapBuilder/           # 32 file generator peta 1:1 Dusun Cimpon
├── data/
│   ├── map/                      # 3 file (sdn_cimpon_denah, dusun_cimpon_expanded, scale_config)
│   ├── questions/                # 159 paket JSON (4.128 soal K1–K6)
│   ├── books/                    # 8 file JSON (44 buku perpustakaan)
│   ├── quests/                   # quests_v4.json (32) & secret_missions_v5.json (26)
│   ├── dialogs/                  # dialogs_v4.json & dialogs_v5.json (288 node / 726 pilihan)
│   ├── npcs/                     # npc_families_v5.json (15 keluarga / 54 NPC)
│   ├── minigames/                # minigames_v5.json (4 game / 64 soal)
│   ├── economy/                  # v6_economy_data.json (Kebun, Koperasi, Dapur, 20 Kurir)
│   └── newspaper/                # templates_v7.json (36 artikel / 9 clue)
├── assets/store_listing/         # Icon 512x512 & 3 thumbnail 1920x1080 + PUBLISH_INFO.md
├── tools/                        # 20 skrip Node.js + 30 skrip Python 3.7+
└── docs/                         # Checklist rilis & laporan audit
```

---

## 📦 Riwayat Pengembangan Lengkap (v1–v7)

<details>
<summary><b>Klik untuk membuka detail setiap Batch (v2 → v7 + Audit Wave 3)</b></summary>

| Tahap / Batch | Commit | Sorotan Utama |
| :--- | :---: | :--- |
| **Batch v2 — Map v6 & Aset** | *(hist)* | Skala `4.25 studs/m`, **183/183** aset 2D, `Masjid Darussalam`, `Jl. Samas Kretek`, `Gang Masjid`, `Toko Mbak Sati` WIP, `TrafficService`, `DailyChallengeService`, `MinimapUI`. |
| **Batch v3 — Kehidupan Sekolah** | *(hist)* | Siklus **6 menit** (`6` slot lapangan), **18** NPC dinamis terjadwal, Upacara, Kantin 6 jajanan, Wudhu/Shalat, Olahraga/Pramuka, 4 seragam, 8 lencana. |
| **Batch v4 — Kompetisi & Quest** | `b767f5e` | **4.128** soal lengkap `difficulty`, **44** buku, **32** quest DAG, **41** node dialog, **15** kosmetik Koin, Level 1–50, `TournamentBoard`, `StudentLockers`, `TextChatService`, **11** lencana. |
| **Batch v5 — Dusun Cimpon & Cuaca** | `643f63a` | Refaktor 5 helper, **0** duplikat soal, **38** NPC / **10** kel (`MAX_ACTIVE_NPC_RIGS = 18`), **203** node dialog, **12** misi rahasia, **5** cuaca, Memancing, Gotong Royong, **4** klub, **4** mini-game, **67** remotes, **16** lencana. |
| **Total Audit v5** | `598dbd5` | Audit menyeluruh pasca-v5 + fix JSON/palette/dirty-cache/`FishingBuyRod`/`ExamUI`/Python 3.7+. |
| **Batch v6 — Ekspansi Peta & Ekonomi** | `48e8407` | Peta `233×231 m`, **3 landmark baru** (Balai Dusun, Taman Bermain, Sawah Besar) + Kebun + Koperasi, **56** simpul jalan, `Farm`/`Koperasi`/`Kitchen`/`Delivery`/`Playground`, **86** remotes, **21** lencana. |
| **Batch v7 — Relasi NPC, Koran, Drama & Surat** | `cb20d97` | **54** NPC / **15** kel (`≤18` rig), **288** node / **726** pilihan dialog, `NpcMemory`, `Newspaper` (**36** artikel), `VillageDrama` (**6** skenario), `VillageMail` (**6** preset, `0 TextBox`), **26** misi rahasia, **100** remotes, **26** lencana, +4 gelar, +5 alias SFX. |
| **Audit Total & Hardening v1–v7 (Wave 3)** | `7c4c201` | Fix dirty-cache `DataPersistenceService.load()`, proximity `JoinVillageDrama`, `DialogService` → `NpcMemoryService`, closure resets & fail-closed rewards, remap `18/54` hadiah favorit, wire `recordAffinityTalk`/`recordCookGift`, elevasi `ExpansionConstructionProps`, `CastShadow = false` 5 MapBuilder, `DisplayOrder = 29`, touch target `>= 44 px`, `stress_test_all_v7.js` (`23/23 PASS`), **20/20** gate Node.js `EXIT 0`. |
| **Perbaikan Selene/StyLua & Validator** | `9c1074d` | Fix 2 bug multi-return Luau, 81 warning `selene`, format `stylua`, & 4 validator Python. |
| **MainMenuUI & Rundown Kegiatan** | `4cc7d31` | Tambah `MainMenuUI`, `ActivityRundownHUD`, `ActivityDirectorService`, lapangan bersih, NPC 20 Hz anti-blink, & rundown upacara/kegiatan dinamis. |
| **Roster Upacara SD & Audio Resmi** | `ebf5b63` | Roster SD asli, auto-seragam, cap **26** NPC upacara, koreografi hidup, tempo realistis, & **12** audio Roblox resmi (**196** `rbxassetid://`, sisa `16` placeholder kosong). |

</details>

---

## ⚙️ Panduan Cepat: Setup & Rojo

### Status Lingkungan PC (Catatan Setup)
- **Toolchain Roblox (via Rokit `1.2.0`):** `Rojo 7.8.1`, `StyLua 2.7.0`, `selene 0.33.0`, plugin Studio `RojoManagedPlugin.rbxm`.
- **Toolchain CLI-Anything (via `uv tool`):** `cli-anything-hub 0.4.1` & `cli-anything-blender 1.0.0`.
- **Opsional:** Roblox Studio (`RobloxStudioInstaller.exe`) & Blender `>= 4.2` untuk render/ekspor mesh `.glb`.

<details>
<summary><b>▶️ Cara Menjalankan & Sinkronisasi ke Roblox Studio (PC Windows)</b></summary>

```powershell
# 1. Pastikan berada di versi terbaru
git pull origin main

# 2. Jalankan server Rojo
rojo serve default.project.json

# 3. Di Roblox Studio:
#    Plugins -> Rojo -> klik "Connect"
#    Semua folder src/ dan data/ otomatis tersinkron ke DataModel!
```

</details>

<details>
<summary><b>🧩 Rekomendasi Metode Aset 3D (Hybrid)</b></summary>

- **Struktur utama** (lantai, dinding, pagar, jalan, atap): gunakan **Roblox Parts** dari `data/map/*.json` via `MapBuilder/*.luau` — collision presisi & super ringan untuk HP.
- **Prop organik/khas** (pohon beringin, motor, sepeda, gerobak): gunakan **Mesh `.glb`/`.fbx`** di bawah `5.000–10.000 tris` per prop (batas keras Roblox `20.000 tris/mesh`).

</details>

---

## ✅ Validasi & Pengujian

### 1. Gate Lokal Node.js (**20/20 PASS**, `EXIT 0`)

Jalankan seluruh 20 skrip validator & stress test sekaligus di Windows PowerShell:

```powershell
$scripts = Get-ChildItem -Path tools -Filter "*.js" | Sort-Object Name
foreach ($s in $scripts) { Write-Host ">>> $($s.Name)"; node $s.FullName }
```

<details>
<summary><b>📋 Lihat daftar lengkap 20 skrip Node.js (`tools/*.js`)</b></summary>

| Skrip | Cakupan | Status |
| :--- | :--- | :---: |
| `audit_deep_v5.js` | `--!strict`, LF, forbidden tokens, cleanup heuristic, leak `correctIndex`, sintaks Luau | `PASS` (0 critical) |
| `audit_economy_v6.js` | Konsistensi harga, bonus, XP & anti-eksploit ekonomi v6 | `PASS` |
| `check_batch_v3.js` | Invarian kehidupan sekolah & jadwal Batch v3 | `PASS` |
| `check_batch_v4.js` | Invarian 159 file / 4.128 soal, quest, kosmetik & remote v4 | `PASS` |
| `check_batch_v5.js` | Invarian 25 file, remote, minigame & anti-spoiler v5 | `PASS` |
| `check_batch_v6.js` | Invarian Batch v6 (ekspansi, remotes, `>= 21` badge) | `PASS` |
| `check_batch_v7.js` | Invarian Batch v7 (100 remotes, preset-only mail, 26 misi, 54 NPC) | `PASS` (`10/10`) |
| `check_duel_logic.js` | Logika Duel 1v1 & Turnamen | `PASS` |
| `check_map_v5_props.js` | Validasi prop `FishingSpot` & `ClubCorner` | `PASS` |
| `check_npc_families_v5.js` | 15 keluarga, 54 NPC, 22 escort, 56/56 node, 0 pelanggaran pagar | `PASS` |
| `check_question_balance.js` | Distribusi jawaban benar A–D di 159 paket soal | `PASS` |
| `check_question_dupes.js` | Pengecekan duplikat prompt di 4.128 soal | `PASS` (`0` dupes) |
| `check_v6_coords.js` | Koordinat & batas landmark Batch v6 | `PASS` (`63/63`) |
| `check_v6_graph.js` | Konektivitas BFS & exclusion WIP Toko Mbak Sati | `PASS` (`16/16`) |
| `qa_questions.js` | Validasi skema, ID unik & panjang pembahasan soal | `PASS` |
| `simulate_v5_logic.js` | Simulasi LOD pool, anti-spoiler, cuaca & mini-game | `PASS` (`6/6`) |
| `simulate_v6_logic.js` | Simulasi Kebun, Koperasi, Dapur, Kurir & Taman | `PASS` (`6/6`) |
| `simulate_v7_logic.js` | Simulasi Memori, Koran, Drama, Surat & 26 Rahasia | `PASS` (`5/5`) |
| `stress_test_all_v7.js` | Regresi lintas-skema, 60.000 tick LOD (`peak=18/18`), 1.000 klaim duplikat (`payouts=1`) | `PASS` (`23/23`) |
| `validate_dialogs_v5.js` | 54/54 NPC, 288 node, 726 pilihan, 0 orphan/dead-end | `PASS` |

</details>

### 2. Gate Wajib di Linux VPS / CI (Belum Dijalankan di Windows)

```bash
stylua --check src
selene src
rojo build default.project.json -o build/SimulasiUjianSD.rbxl && rm -rf build
python3 -m py_compile tools/*.py
python3 tools/validate_data.py --strict --report
python3 tools/check_map_v6_overlaps.py
python3 tools/check_road_continuity.py
python3 tools/check_scene_budgets.py
python3 tools/validate_quests.py
python3 tools/validate_dialogs.py
```

---

## ❓ FAQ & Troubleshooting

<details>
<summary><b>Kenapa <code>Toko Mbak Sati</code> masih berupa proyek pagar seng (<code>UNDER CONSTRUCTION</code>)?</b></summary>

Sengaja dipertahankan sesuai spesifikasi peta 1:1 dan rencana rilis (`Config.TOKO_SATI_UNDER_CONSTRUCTION = true`). Pagar seng depan & belakang utuh di `x = 64..82.8 m, z = 67.4..95.5 m`, dengan sisi barat miring mengikuti tepi timur `Gang Masjid`. Tidak ada landmark, node drama, atau petunjuk misi yang menaruh pemain di dalam pagar proyek.

</details>

<details>
<summary><b>Kenapa efek suara (SFX) belum terdengar saat dites di Studio?</b></summary>

Seluruh key SFX (termasuk 5 alias v7: `paper_rustle`, `gift_sparkle`, `drama_alert`, `mail_chime`, `birthday_tune`) sudah terhubung aman. **12 audio Roblox resmi** sudah terpasang di commit `ebf5b63` (**196** entri `rbxassetid://` aktif); tersisa **`16` slot kosong `""`** di `src/shared/AssetIds.luau` untuk aset lanjutan (zero ID palsu).

</details>

<details>
<summary><b>Apakah aman memakai <code>git add -A</code> di repo ini?</b></summary>

Ya, `.gitignore` sudah memblokir file sensitif/lokal: `*.rbxl`, `*.rbxl.lock`, `raw_photos_private/`, `docs/references/rencana_map_cimpon/*.png`, `assets/incoming_gemini/`, dan **`assets/store_listing/raw_references/`** (ditambahkan di Audit Wave 3).

</details>

<details>
<summary><b>Apakah game ini memakai Robux asli atau layanan cross-server?</b></summary>

**Tidak.** `LIVE_ROBUX_ENABLED = false` dan `CROSS_SERVER_APIS_ENABLED = false`. Seluruh progres, kosmetik, joran, koperasi, dan hadiah memakai **Koin & Bintang Disiplin** in-game dengan `OrderedDataStore` mingguan + fallback in-memory.

</details>

---

## 🚀 Checklist Rilis Saat Ini

- [x] Batch v1–v5 (Akademik K1–K6, 4.128 soal, 44 buku, jadwal sekolah, cuaca, klub, mini-game)
- [x] Batch v6 (`48e8407`) — Ekspansi peta, Balai Dusun, Taman Bermain, Sawah Besar, Kebun, Koperasi, Dapur, Kurir
- [x] Batch v7 (`cb20d97`) — 54 NPC / 15 kel, Memori, Koran, 6 Drama, Surat Preset Aman, 26 Rahasia, 100 Remotes
- [x] Audit Total & Hardening v1–v7 (`7c4c201`) — `20/20` Node.js gates PASS + `stress_test_all_v7.js` (`23/23`)
- [x] Perbaikan `selene`/`stylua`/validator Python (`9c1074d`), `MainMenuUI` & rundown kegiatan (`4cc7d31`), roster upacara SD & 12 audio Roblox resmi (`ebf5b63`)
- [ ] Jalankan ulang gate Linux VPS / CI setelah pull terbaru (`stylua`, `selene`, `rojo build`, Python 3.7+)
- [ ] Playtest manual Roblox Studio Windows (`360px`, WIP Toko Mbak Sati, posisi `Cone_W_*`, rejoin ultah NPC, proximity drama, upacara SD)
- [ ] Unggah `16` placeholder tersisa di `src/shared/AssetIds.luau`
- [ ] *(Opsional)* Tambahkan pemanggil client untuk `GetVillageHallState` & `SecretV7Sync` (sudah aktif di server)

---

## 📚 Peta Dokumen

| Dokumen | Isi |
| :--- | :--- |
| [`PROJECT_SPEC.md`](./PROJECT_SPEC.md) | Spesifikasi lengkap hasil wawancara: gameplay, UI, kurikulum, NPC, audio, DataStore, & privasi |
| [`PHOTO_AND_DATA_CHECKLIST.md`](./PHOTO_AND_DATA_CHECKLIST.md) | Daftar foto, ukuran, denah, lingkungan luar, & detail ruangan referensi |
| [`ARCHITECTURE_AND_SETUP.md`](./ARCHITECTURE_AND_SETUP.md) | Panduan install Roblox Studio, Rojo, struktur repo, alur GitHub, & VPS vs PC |
| [`CURRICULUM_AND_QUESTION_BANK.md`](./CURRICULUM_AND_QUESTION_BANK.md) | Cakupan kurikulum Yogyakarta/Bantul, mapel, format JSON soal, Mode Cepat vs Asli |
| [`VPS_CRON_10_PHASE_PLAN.md`](./VPS_CRON_10_PHASE_PLAN.md) | Rencana pengembangan otomatis headless di VPS Linux |
| [`docs/FINAL_RELEASE_CHECKLIST.md`](./docs/FINAL_RELEASE_CHECKLIST.md) | Checklist rilis final Bagian 1–13 (v1–v7 & Audit Wave 3) |
| [`docs/audit_batch_v7_final.md`](./docs/audit_batch_v7_final.md) | Laporan audit total & hardening akhir v1–v7 (29 item `FIXED`, 6 item ditunda sadar) |
| [`docs/audit_batch_v5.md`](./docs/audit_batch_v5.md) | Laporan audit forensik awal v1–v4 (Batch v5 Fase 1) |
| [`assets/store_listing/PUBLISH_INFO.md`](./assets/store_listing/PUBLISH_INFO.md) | Informasi publikasi & aset store listing |
