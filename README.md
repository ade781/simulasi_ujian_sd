# Simulasi Ujian SD Kelas 1–6 (Roblox)

Proyek game edukasi **realistis 1:1** di Roblox yang mereplikasi suasana sekolah dasar (SD) di **Bantul, Daerah Istimewa Yogyakarta**, beserta lingkungan luar sekitarnya (jalan depan, gang, warung seberang, rumah warga dekat sekolah).

Pemain dapat berjalan masuk ke kelas 1 sampai 6 secara bebas, **duduk di bangku**, memilih **Mata Pelajaran → Semester → Jenis Ujian → Mode (Cepat / Asli)**, mengerjakan soal sesuai standar Yogyakarta/Bantul, mendapatkan **nilai & rapor tersimpan**, dan membaca **pembahasan lengkap** setelah mengumpulkan jawaban.

---

## Jawaban Penting: Rojo, VPS, dan GitHub

### 1. Apa itu Rojo?
**Rojo** merupakan alat jembatan (plugin Roblox Studio + CLI lokal) yang menyinkronkan file kode di folder komputer (`.luau`, `.json`) langsung ke dalam proyek Roblox Studio (`ServerScriptService`, `StarterPlayerScripts`, `ReplicatedStorage`, dll.).
- Tanpa Rojo: kode hanya hidup di dalam file `.rbxl` tertutup, susah dilacak di Git, susah dikerjakan AI di VPS.
- Dengan Rojo: kode adalah file teks biasa di folder proyek ini, bisa di-versioning di **GitHub**, diedit pakai VS Code/AI di PC maupun VPS, lalu otomatis masuk ke Roblox Studio saat menekan tombol **Connect** di plugin Rojo.

### 2. Apakah di VPS cuma bisa bikin aset?
**Tidak benar — VPS bisa mengerjakan jauh lebih banyak dari sekadar aset!**

| Bisa dikerjakan di VPS (headless / Linux) | Wajib di Roblox Studio PC |
|---|---|
| Menulis & refaktor seluruh kode gameplay **Luau** (`.luau`) | Melihat visual asli, mengatur pencahayaan (`Lighting`, `Atmosphere`, bayangan) |
| Menyusun & memvalidasi **bank soal JSON** (kelas 1–6, semua mapel) | Playtest pergerakan, rasa duduk di kelas, UI di layar HP/PC |
| Menulis **skrip generator map 1:1** dari file koordinat denah JSON (menghasilkan struktur Roblox Parts otomatis saat di-run/sync!) | Fine-tuning posisi prop kecil & material akhir di Studio |
| Membuat **aset 3D prop** (`.glb` / `.obj` via **CLI-Anything Blender** / Blender script / Sculta) | Mengunggah gambar diagram, audio ambient, & mesh ke Roblox Asset Manager untuk mendapat `rbxassetid://` |
| Validasi sintaks, format JSON, & automated check (Selene/StyLua/Lune) | Mengaktifkan DataStore API, konfigurasi Game Settings, & Publish ke Roblox |

### 3. Mekanisme alur kerja PC ↔ GitHub ↔ VPS
1. **PC (atau VPS)** membuat perubahan kode Luau, bank soal JSON, skrip generator map, atau aset 3D di folder lokal.
2. Perubahan di-`git commit` dan `git push` ke repo **GitHub (Public)**.
3. Sisi lain (VPS atau PC) menjalankan `git pull` untuk mendapat versi terbaru.
4. Di PC, jalankan `rojo serve` di folder proyek ini → buka **Roblox Studio** → klik **Connect** di plugin Rojo → semua kode & data soal otomatis tersinkron ke dalam place Roblox.
5. Untuk bangunan 1:1, data denah disimpan di `data/map/` lalu dibangun lewat script generator di Studio (atau plugin/command bar) sehingga bangunan presisi mengikuti ukuran meter asli.

### 4. Rekomendasi jujur metode 3D (tanpa memaksa Sculta)
Untuk replikasi **bangunan sekolah 1:1 + lingkungan sekitar** di Roblox, standar terbaik dan paling awet adalah **Hybrid**:
- **Struktur utama (lantai, dinding, jendela/pintu modular, pagar, atap, jalan, gang, trotoar, tembok rumah warga):** gunakan **Roblox Parts** yang dibangkitkan dari data denah (`data/map/*.json`) via skrip Luau. Alasan: collision 100% presisi, super ringan untuk HP, mudah diedit/revisi di Studio, tekstur `Material` Roblox rapi tanpa UV error.
- **Prop khas/organik (pohon tropis/beringin, motor parkir, meja-kursi kayu detail, sepeda, gerobak warung, gapura berornamen, kipas angin baling, tas sekolah):** gunakan **Mesh `.glb`/`.fbx`** (bisa dibuat via **CLI-Anything `cli-anything-blender`**, skrip Blender `bpy`, atau Sculta) lalu diimport ke Roblox. Batas aman: usahakan di bawah `5.000–10.000` tris per prop (batas keras Roblox `20.000` tris/mesh).

---

## Status Lingkungan PC Saat Ini
Hasil pengecekan & setup:
- Folder proyek: `C:\ad\Roblox\simulasi_ujian_sd` (sudah dipisahkan dari proyek Rust/Godot, Git repo `main` aktif).
- **Toolchain Roblox terpasang (via Rokit `1.2.0`):** `Rojo 7.8.1`, `StyLua 2.7.0`, `selene 0.33.0`, serta plugin Studio `RojoManagedPlugin.rbxm`.
- **Toolchain CLI-Anything terpasang (via `uv tool`):** `cli-anything-hub 0.4.1` (`cli-hub`) dan `cli-anything-blender 1.0.0`.
- **Belum terpasang (opsional/lanjutan):**
  - **Roblox Studio:** jalankan installer di `C:\Users\ad\AppData\Local\Roblox\Versions\RobloxStudioInstaller.exe`.
  - **Blender `>= 4.2`:** diperlukan agar `cli-anything-blender render execute` dapat melakukan render/ekspor mesh asli (`winget install --id BlenderFoundation.Blender --exact`).

---

## Status Map v6 & Fitur Terbaru (Batch v2)

- **Skala & Aset:** Skala terkunci `4.25 studs/m` (`data/map/scale_config.json`), **183/183** aset 2D uploaded, dan **159 paket / 4.128 soal** (K1–K6 lengkap).
- **Map v6:** **`Masjid Darussalam`** (rotasi `+7.5°`), **`Jl. Samas Kretek` (`J2`)**, **`Gang Masjid` (`G1`)**, **`Toko Mbak Sati` mode `UNDER CONSTRUCTION`** (pagar seng depan + belakang utuh `Z=67.4..95.5 m`, pagar seng barat sudah diselaraskan diagonal terhadap `Gang Masjid`), `Nana Pancing`, `Mie Ayam & Bakso Merapi 2`, `Toko Putra Cell`, dan `Rumah Messi`.
- **Fitur Baru:** `TrafficService` (`BulkMoveTo`, 3 motor), `AmbientNpcService` (Pekerja Proyek, Marbot, dll.), `DailyChallengeService`, mode `quick_5` (Kuis Kilat 5 Soal), `MinimapUI`, dan tab **`Jelajah`**.

---

## Status Kehidupan Sekolah & NPC Dinamis (Batch v3)

- **Siklus Hari Sekolah:** Durasi **6 menit** (`07:00–13:30 WIB`) dengan **6 slot eksklusif lapangan anti-tabrakan** (`SchoolScheduleService` + `ActivityPropsBuilder` yang otomatis menukar `OlahragaProps` ↔ `PramukaProps`).
- **NPC Dinamis Terjadwal:** **18 NPC dinamis** berjalan mengikuti `NpcWaypointGraph` (11 simpul) melalui `DynamicNpcScheduleService` (`BulkMoveTo` 20 Hz, `CanCollide=false`).
- **Roleplay Harian Hybrid:** Bisa dipicu kapan saja lewat prompt lokasi atau panel **`Kegiatan`** — mencakup Upacara Bendera (+ pengibaran Merah Putih 10 detik), Kantin SD Bantul (6 jajanan 3D bisa dimakan + boost `WalkSpeed`), Wudhu & Shalat (Mushola & Masjid Darussalam), Perpustakaan *Tunas Ilmu*, serta Olahraga & Pramuka (Sandi Morse).
- **Ekonomi & Seragam:** Koin Uang Saku + Bintang Disiplin (`EconomyService`), 4 seragam SD (`UniformService`), dan **8 lencana** di tab **`Jelajah`** (Batch v4 menambah +3 menjadi **11 lencana**).

---

## Status Batch v4 — Kompetisi, Quest, Kosmetik & Fitur Modern Studio

- **Basis Kode & Bank Konten:** **83** file `.luau` ber-`--!strict` di `src/`, **159** paket / **4.128** soal unik (seluruhnya dilengkapi `difficulty`: 1.380 `easy` / 1.798 `medium` / 950 `hard`, **0** pembahasan `< 30` karakter, 159/159 seimbang), serta **44** buku perpustakaan unik (**+12 baru** di `ensiklopedia_bantul_dan_sd.json` & `tips_ujian_dan_trik_belajar.json`).
- **Quest, Dialog NPC & Lencana:** **32** quest (12 harian, 6 mingguan, 14 cerita dalam 5 bab — DAG terverifikasi, 0 siklus), **10** NPC kunci / **41** node dialog bercabang / **6** hadiah trivia unik (0 *orphan*), dan **11** lencana eksplorasi/aktivitas (+3 Batch v4: `penantang_ulung`, `juara_duel_5`, `penjaga_dusun_cimpon`).
- **Kosmetik, Progresi & Remotes:** **15** item kosmetik non-Robux (masing-masing 3: tas, sepatu, topi, tema, trail), XP Level 1–50, streak login 7 hari, **6** gelar (*titles*), serta **28** remote Batch v4 (25 handler C→S + 3 event S→C).
- **Prop Fisik Baru:** `TournamentBoard` (10 parts di `(-2.15, 0, -4.35)` m) & `StudentLockers` (20 parts, 6 loker di `(-6.0, 0, 5.85)` m).
- **Fitur Modern Studio:** `UpdateAsync` + *backoff* + *lock*, `OrderedDataStore` mingguan (`YYYY_WXX`), perintah `TextChatService` (`/jadwal`, `/misi`, `/seragam`, `/salam`, `/semangat`, `/angkat_tangan`, `/emote`), `ProximityPrompt` + `CollectionService` + *pooled* maks. 2 `Highlight`, serta `SocialService:PromptGameInvite`.
- **Status Layanan & Monetisasi (Jujur):** `MemoryStoreService`, `MessagingService`, dan transaksi **Robux live** tetap **dinonaktifkan/dilewati** (100% menggunakan **Koin & Bintang Disiplin** in-game dengan placeholder ID `0`). `Toko Mbak Sati` tetap **`UNDER CONSTRUCTION`** (pagar seng depan + belakang utuh, pagar seng barat diselaraskan diagonal terhadap `Gang Masjid`).

---

## Status Batch v5 (Tahap 4) — Kehidupan Dusun Cimpon, Cuaca Dinamis, Klub & Mini-Game

- **Basis Kode, Helper & Bank Soal:** **103** file `.luau` `--!strict` ber-line-ending LF di `src/` (termasuk helper hasil ekstraksi: `BookReaderHelpers`, `ExamUIHelpers`, `ReportUIHelpers`, `CompetitionUIHelpers`, `RemoteInvokeHelper`), **159** paket / **4.128** soal (**0** grup duplikat prompt persis, **159/159** seimbang, **0** pembahasan `< 30` karakter).
- **Remotes & Pemetaan Rojo:** **67** total remotes (**48** v1–v4 + **19** v5); `default.project.json` kini memetakan `QuestsData`, `DialogsData`, `NpcLifeData`, dan `MiniGamesData` ke `ServerStorage`.
- **Kehidupan 38 NPC / 10 Keluarga Dusun Cimpon:** **225** slot aktivitas kontigu, **16** pasangan *escort* antar-jemput, `VillageWaypointGraph` **42** simpul, pool LOD `MAX_ACTIVE_NPC_RIGS = 18`, pembaruan via `BulkMoveTo`, dan payung hujan 2-part.
- **Dialog Bercabang 38 NPC:** **203** node dialog, **481** pilihan, template dinamis (`{nama_npc}`, `{keluarga}`, `{aktivitas}`, `{cuaca}`, `{waktu}`), serta metadata `npcMeta`.
- **12 Misi Rahasia Tersembunyi:** desain anti-spoiler, **3** `ProximityPrompt` petunjuk fisik, gelar `detektif_dusun_cimpon`, dan lencana `pemburu_rahasia`.
- **Cuaca Dinamis 5-Status:** `cerah`, `berawan`, `gerimis`, `hujan_ringan`, dan `pelangi` (**0** `BlurEffect`, partikel hujan `Rate = 18/45`, pelangi 7-beam).
- **Memancing & Gotong Royong:** spot pancing di **Nana Pancing** (`FishingSpotBuilder`, **16** parts di `(98.0, 0.37, 106.5)` m, **12** spesies ikan, **3** joran Koin) dan aktivitas **Gotong Royong** (≤12 prop daun/kertas, target bersama **18**).
- **4 Klub Sekolah & 4 Mini-Game Edukasi:** `ClubCornerBuilder` (**14** parts di `(-1.48, 0.0, -15.70)` m, `OrderedDataStore` `CLUB_YYYY_WXX`, jenjang `anggota`/`pengurus`/`kapten`) serta mini-game `aksara_jawa`, `math_sprint`, `ipas_chain`, dan `bind_spell` (**64** soal kurasi, combo, dan batas harian).
- **16 Lencana & Status Layanan:** **+5** lencana baru Batch v5 (`pemburu_rahasia`, `pemancing_cimpon`, `kapten_klub`, `master_minigame`, `warga_teladan`). `Toko Mbak Sati` tetap **`UNDER CONSTRUCTION`**; **0** Robux live; **0** `MemoryStoreService`/`MessagingService`.

---

## Status Batch v6 — Ekspansi Peta, Ekonomi & Kehidupan Dusun

- **Basis Kode, Remotes & Rojo:** **120** file `.luau` `--!strict` ber-LF di `src/` (`client=31`, `server=84`, `shared=5`; **108.292** baris); **86** total remotes di `src/shared/Remotes.luau` (**68** v1–v5 + **18** v6: 17 RF C→S + 1 RE S→C `DeliveryUpdated`); `default.project.json` memetakan `EconomyV6Data` (`data/economy/v6_economy_data.json`) ke `ServerStorage`.
- **Ekspansi Peta & Graf Jalan:** `EXPANSION_BOUNDS_M` diperluas ke **`x = -55..178 m`**, **`z = -75..156 m`**; `VillageWaypointGraph` **56** simpul (+14 Batch v6). **3 landmark baru** (**Balai Dusun Cimpon** `(48, 122)` m, **Taman Bermain & Voli** `(136, 122)` m, **Sawah Besar Dusun Cimpon** `(150, 76)` m) + **Kebun Sekolah Cimpon** `(12.5, 26)` m + **Koperasi SDN Cimpon** `(-2.2, 8.2)` m + **5 ruas jalan penghubung** di `ExpansionRoadsV6.luau` (perpanjangan timur `Jl. Samas Kretek`, 2 akses selatan ke Balai Dusun & Taman Bermain, setapak timur & jalur utara Sawah Besar).
- **Layanan Baru (100% Koin In-Game):** `FarmService` (**8** tanaman, 6 petak, bonus siram `1.35×`), `KoperasiService` (**14** item Koin, bonus XP belajar `≤ 15%`), `KitchenService` (**10** resep DIY, bonus hangat saat hujan `1.2×`), `DeliveryService` (**20** template di `v6_economy_data.json` + 8 fallback, anti-teleport `12.0 m/s`), dan `PlaygroundService` (`voli_rally` + `ayunan_santai`).
- **21 Lencana & Status Layanan:** `ReportUIHelpers` memuat **21** lencana (**+5** Batch v6: `petani_cimpon`, `koki_bantul`, `kurir_teladan`, `kolektor_koperasi`, `atlet_taman`). `Toko Mbak Sati` tetap **`UNDER CONSTRUCTION`** (`TOKO_SATI_UNDER_CONSTRUCTION = true`); **0** Robux live; **0** `MemoryStoreService`/`MessagingService`. Gerbang CLI (`stylua`/`selene`/`rojo`/Python 3.7+) tetap dijalankan di VPS/CI.

---

## Status Batch v7 — Relasi NPC, Koran Dusun, Drama Warga & Surat Aman

- **Basis Kode, Remotes & Rojo:** **128** file `.luau` `--!strict` ber-LF di `src/` (`client=35`, `server=88`, `shared=5`; **128.566** baris); **100** total remotes di `src/shared/Remotes.luau` (**83** RF + **17** RE; **+14** v7: 12 RF + 2 RE `NewspaperUpdated` & `VillageDramaUpdated`); `default.project.json` memetakan `NewspaperData` (`data/newspaper`) ke `ServerStorage`.
- **54 NPC / 15 Keluarga & Dialog:** **54** NPC / **15** keluarga (`data/npcs/npc_families_v5.json`), pool LOD `MAX_ACTIVE_NPC_RIGS = 18`, serta **288** node dialog / **726** pilihan (**54/54** NPC di `data/dialogs/dialogs_v5.json`).
- **4 Sistem Sosial Baru (`NpcMemoryService`, `NewspaperService`, `VillageDramaService`, `VillageMailService`):**
  - `NpcMemoryService` + `NpcMemoryUI`: **4** tier kedekatan (`kenal`/`akrab`/`sahabat`/`keluarga`), hadiah crop/dish/fish, siklus ulang tahun **14** hari, dan diskon dibatasi **`[0, 0.15]`**.
  - `NewspaperService` + `NewspaperUI`: **36** template artikel (`data/newspaper/templates_v7.json`), **9** petunjuk (`clueId`), edisi harian **4** artikel, dan sinkronisasi live **`HeadlineLabel`** di Balai Dusun (`VillageHallBuilder`).
  - `VillageDramaService` + `VillageDramaUI`: **6** skenario kooperatif di luar area WIP Toko Mbak Sati (`kucing_hilang`, `gerobak_mogok`, `pohon_tumbang_kecil`, `lomba_layangan`, `arisan_balai`, `hujan_dadakan`), **`<= 6` prop**, target **10** aksi bersama.
  - `VillageMailService` + `VillageMailUI`: **6** preset aman **SAJA** (`sapa_pagi`, `terima_kasih`, `semangat_ujian`, `ajak_main`, `salam_kangen`, `selamat_hari_ini`), **0 `TextBox` free-text**.
- **26 Misi Rahasia, Lencana, Gelar & Audio:** **26** misi rahasia anti-spoiler (`7/12` `clue_inspect`, lencana **`master_rahasia_26`**, gelar `Detektif Legenda Cimpon`), **26** lencana di `ReportUIHelpers` (**+5** v7: `sahabat_cimpon`, `pembaca_koran`, `pahlawan_dusun`, `pengirim_surat`, `master_rahasia_26`), **+4** gelar v7 (`sahabat_dusun`, `pewarta_cimpon`, `penjaga_dusun_pro`, `detektif_legenda_cimpon`), dan **+5** alias SFX v7 (`paper_rustle`, `gift_sparkle`, `drama_alert`, `mail_chime`, `birthday_tune`).
- **Validasi & Status Layanan (Jujur):** **19** gerbang validasi Node.js (`check_batch_v7.js`, `simulate_v7_logic.js`, dll.); `stylua`, `selene`, `rojo build`, dan Python 3.7+ masih wajib dijalankan di **VPS Linux / CI** (tidak terpasang di host Windows ini). `Toko Mbak Sati` tetap **`UNDER CONSTRUCTION`** (`TOKO_SATI_UNDER_CONSTRUCTION = true`); **0** Robux live; **0** `MemoryStoreService`/`MessagingService`.

---

## Peta Dokumen

| Dokumen | Isi |
|---|---|
| [`PROJECT_SPEC.md`](./PROJECT_SPEC.md) | Spesifikasi lengkap hasil wawancara (`/grill-me`): gameplay, UI, kurikulum, NPC, audio, DataStore, optimasi, & catatan privasi |
| [`PHOTO_AND_DATA_CHECKLIST.md`](./PHOTO_AND_DATA_CHECKLIST.md) | Daftar lengkap foto, ukuran, denah, alamat, lingkungan luar, & detail ruangan yang perlu dikumpulkan user |
| [`ARCHITECTURE_AND_SETUP.md`](./ARCHITECTURE_AND_SETUP.md) | Panduan install Roblox Studio, Rojo, struktur repo, alur GitHub Public, & pembagian kerja VPS vs PC |
| [`CURRICULUM_AND_QUESTION_BANK.md`](./CURRICULUM_AND_QUESTION_BANK.md) | Cakupan kurikulum Yogyakarta/Bantul, daftar mapel, format JSON soal, Mode Cepat vs Mode Asli |
| [`VPS_CRON_10_PHASE_PLAN.md`](./VPS_CRON_10_PHASE_PLAN.md) | Rencana pengembangan otomatis 10 fase di VPS Linux (headless), 5 subagent paralel per fase, dengan jadwal cron 40 menit |

## Langkah Berikutnya
1. User mengumpulkan **denah, alamat/titik peta, ukuran kasar, dan foto-foto** mengikuti [`PHOTO_AND_DATA_CHECKLIST.md`](./PHOTO_AND_DATA_CHECKLIST.md).
2. User menjalankan `RobloxStudioInstaller.exe` (jika belum selesai terinstall).
3. Setelah data lokasi masuk, kita susun `data/map/` untuk peta 1:1 dan mulai mencari/memverifikasi referensi soal terbaru DIY/Bantul.
4. **Selesai:** Repo Git lokal (`main`), konfigurasi Rojo (`default.project.json`), Rokit (`rokit.toml`), serta CLI-Anything (`cli-hub` & `cli-anything-blender`) sudah disiapkan. Tinggal push ke GitHub Public & selesaikan instalasi Roblox Studio / Blender saat siap visualisasi.
