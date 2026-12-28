# Manifes Unggahan Aset — Simulasi Ujian SD (Bantul, DIY)

Dokumen ini menjadi daftar induk seluruh aset eksternal (audio, gambar diagram/Aksara Jawa, dan model 3D) yang dipetakan di [AssetIds.luau](file:///c:/Users/Administrator/Documents/ad/simulasi_ujian_sd/src/shared/AssetIds.luau). Selama nilai masih `""`, sistem akan memakai fallback aman (tanpa error runtime).

## Cara Mengunggah Aset di Roblox Studio (Windows)

1. Buka proyek **Simulasi Ujian SD** di **Roblox Studio** (pastikan tempat sudah dipublikasikan minimal sekali agar **Asset Manager** aktif).
2. Buka panel **View → Asset Manager**.
3. Pilih folder sesuai jenis aset:
   - **Audio** → unggah file `.ogg` atau `.mp3`
   - **Images** → unggah file `.png` (transparan bila perlu)
   - **Meshes** → unggah file `.glb` atau `.fbx` (atau gunakan **Import 3D** di tab *Home*/*Avatar*)
4. Klik tombol **Upload / Bulk Import**, pilih file lokal dari Windows, lalu tunggu proses moderasi/unggah selesai.
5. Klik kanan aset yang sudah terunggah → **Copy ID to Clipboard** (atau salin angkanya lalu tambahkan awalan `rbxassetid://`).
6. Tempelkan ID tersebut ke kunci yang sesuai di `src/shared/AssetIds.luau`, contoh:
   ```luau
   bell_start = "rbxassetid://1234567890",
   ```
7. Ubah kolom **Status** di dokumen ini dari `pending_upload` menjadi `uploaded`.
8. Jalankan uji singkat di Studio untuk memastikan audio berbunyi, gambar tajam, dan model memiliki skala/tabrakan yang wajar.

> **Catatan:** Jangan unggah aset yang melanggar hak cipta atau moderasi Roblox. Untuk audio ambient dan efek suara, gunakan rekaman sendiri atau pustaka bebas royalti.

---

## 1. Audio (`AssetIds.Audio`)

| Kunci | Deskripsi / Kegunaan | Format Target | Status |
| :--- | :--- | :--- | :--- |
| `bell_start` | Bel sekolah tanda mulai ujian | `OGG/MP3` | `pending_upload` |
| `bell_end` | Bel sekolah tanda selesai ujian | `OGG/MP3` | `pending_upload` |
| `morning_birds` | Suara kicau burung pagi di halaman sekolah | `OGG/MP3` | `pending_upload` |
| `village_ambience` | Ambience suasana pedesaan Bantul | `OGG/MP3` | `pending_upload` |
| `classroom_fan` | Dengung halus kipas angin ruang kelas | `OGG/MP3` | `pending_upload` |
| `ui_click` | Klik tombol UI ujian | `OGG/MP3` | `pending_upload` |
| `pencil_tick` | Suara centang/pensil saat memilih jawaban | `OGG/MP3` | `pending_upload` |
| `submit_success` | Nada konfirmasi berhasil mengumpulkan ujian | `OGG/MP3` | `pending_upload` |
| `motorcycle_pass` | Suara motor lewat pelan di jalan depan sekolah | `OGG/MP3` | `pending_upload` |

---

## 2. Gambar (`AssetIds.Images`)

### 2a. Aksara Jawa Nglegena

| Kunci | Karakter / Keterangan | Format Target | Status |
| :--- | :--- | :--- | :--- |
| `aksara_ha` | Aksara Jawa **ha** (ꦲ) | `PNG 512x512 transparent` | `pending_upload` |
| `aksara_na` | Aksara Jawa **na** (ꦤ) | `PNG 512x512 transparent` | `pending_upload` |
| `aksara_ca` | Aksara Jawa **ca** (ꦕ) | `PNG 512x512 transparent` | `pending_upload` |
| `aksara_ra` | Aksara Jawa **ra** (ꦫ) | `PNG 512x512 transparent` | `pending_upload` |
| `aksara_ka` | Aksara Jawa **ka** (ꦏ) | `PNG 512x512 transparent` | `pending_upload` |
| `aksara_da` | Aksara Jawa **da** (ꦢ) | `PNG 512x512 transparent` | `pending_upload` |
| `aksara_ta` | Aksara Jawa **ta** (ꦠ) | `PNG 512x512 transparent` | `pending_upload` |
| `aksara_sa` | Aksara Jawa **sa** (ꦱ) | `PNG 512x512 transparent` | `pending_upload` |
| `aksara_wa` | Aksara Jawa **wa** (ꦮ) | `PNG 512x512 transparent` | `pending_upload` |
| `aksara_la` | Aksara Jawa **la** (ꦭ) | `PNG 512x512 transparent` | `pending_upload` |
| `aksara_pa` | Aksara Jawa **pa** (ꦥ) | `PNG 512x512 transparent` | `pending_upload` |
| `aksara_dha` | Aksara Jawa **dha** (ꦝ) | `PNG 512x512 transparent` | `pending_upload` |
| `aksara_ja` | Aksara Jawa **ja** (ꦗ) | `PNG 512x512 transparent` | `pending_upload` |
| `aksara_ya` | Aksara Jawa **ya** (ꦪ) | `PNG 512x512 transparent` | `pending_upload` |
| `aksara_nya` | Aksara Jawa **nya** (ꦚ) | `PNG 512x512 transparent` | `pending_upload` |
| `aksara_ma` | Aksara Jawa **ma** (ꦩ) | `PNG 512x512 transparent` | `pending_upload` |
| `aksara_ga` | Aksara Jawa **ga** (ꦒ) | `PNG 512x512 transparent` | `pending_upload` |
| `aksara_ba` | Aksara Jawa **ba** (ꦧ) | `PNG 512x512 transparent` | `pending_upload` |
| `aksara_tha` | Aksara Jawa **tha** (ꦛ) | `PNG 512x512 transparent` | `pending_upload` |
| `aksara_nga` | Aksara Jawa **nga** (ꦔ) | `PNG 512x512 transparent` | `pending_upload` |

### 2b. Diagram Matematika

| Kunci | Deskripsi / Kegunaan | Format Target | Status |
| :--- | :--- | :--- | :--- |
| `math_fraction_half` | Diagram pecahan 1/2 (setengah) | `PNG 512x512 transparent` | `pending_upload` |
| `math_fraction_quarter` | Diagram pecahan 1/4 (seperempat) | `PNG 512x512 transparent` | `pending_upload` |
| `math_fraction_three_quarters` | Diagram pecahan 3/4 (tiga perempat) | `PNG 512x512 transparent` | `pending_upload` |
| `math_angle_right` | Diagram sudut siku-siku (90°) | `PNG 512x512 transparent` | `pending_upload` |
| `math_clock_0730` | Diagram jam analog menunjukkan pukul 07.30 | `PNG 512x512 transparent` | `pending_upload` |
| `math_triangle_area` | Diagram alas dan tinggi segitiga untuk luas | `PNG 512x512 transparent` | `pending_upload` |
| `math_rectangle_perimeter` | Diagram panjang dan lebar persegi panjang untuk keliling | `PNG 512x512 transparent` | `pending_upload` |

### 2c. Diagram IPAS & Denah Sekolah

| Kunci | Deskripsi / Kegunaan | Format Target | Status |
| :--- | :--- | :--- | :--- |
| `ipas_compass_directions` | Diagram arah mata angin (Utara, Timur, Selatan, Barat) | `PNG 512x512 transparent` | `pending_upload` |
| `ipas_food_chain` | Diagram rantai makanan ekosistem sawah/darat | `PNG 512x512 transparent` | `pending_upload` |
| `ipas_water_cycle` | Diagram siklus air (evaporasi, kondensasi, presipitasi) | `PNG 512x512 transparent` | `pending_upload` |
| `map_sdn_cimpon_denah` | Denah lokasi/ruangan SD Negeri Cimpon | `PNG 512x512 transparent` | `pending_upload` |

---

## 3. Model 3D (`AssetIds.Models`)

| Kunci | Deskripsi / Kegunaan | Format Target | Status |
| :--- | :--- | :--- | :--- |
| `meja_kursi_sd` | Set meja dan kursi kayu siswa SD | `.glb/.fbx < 10k tris` | `pending_upload` |
| `tiang_bendera` | Tiang bendera merah putih di halaman upacara | `.glb/.fbx < 10k tris` | `pending_upload` |
| `gerobak_warung` | Gerobak warung jajanan depan sekolah | `.glb/.fbx < 10k tris` | `pending_upload` |
| `pohon_glodokan` | Pohon glodokan tiang peneduh pinggir jalan/halaman | `.glb/.fbx < 10k tris` | `pending_upload` |
| `pohon_pisang` | Rumpun pohon pisang khas pekarangan Bantul | `.glb/.fbx < 10k tris` | `pending_upload` |
| `motor_parkir` | Sepeda motor parkir di area parkiran sekolah/warung | `.glb/.fbx < 10k tris` | `pending_upload` |
