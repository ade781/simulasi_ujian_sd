# PROJECT_SPEC.md — Spesifikasi Desain & Teknis

Dokumen ini merangkum seluruh keputusan desain hasil wawancara `/grill-me` untuk proyek **Simulasi Ujian SD Kelas 1–6 (Roblox)**.

---

## 1. Identitas Proyek
- **Judul kerja:** Simulasi Ujian SD (Bantul, DIY)
- **Genre:** Edukasi / Simulasi Realistis 1:1
- **Lokasi proyek lokal:** `C:\ad\Roblox\simulasi_ujian_sd`
- **Repository GitHub:** Public (dibuat saat user siap init & push)
- **Target perangkat:** **HP & PC** (responsif, ringan, tombol besar ramah sentuh)
- **Mode pemain (MVP):** **Singleplayer** (dengan NPC teman sekelas & guru pengawas). Multiplayer disimpan untuk tahap lanjutan.

## 2. Alur Gameplay Inti (Core Loop)
1. Pemain spawn di area gerbang/halaman sekolah pada pagi hari cerah (~`07.30 WIB`).
2. Pemain bebas menjelajahi sekolah & lingkungan luar sekitar (jalan depan, gang, warung seberang, rumah warga dekat sekolah).
3. Pemain masuk ke ruang kelas **Kelas 1 sampai Kelas 6** (semua **terbuka bebas sejak awal**, tidak dikunci progres naik kelas).
4. Pemain berinteraksi dengan **bangku kosong** (`ProximityPrompt` → *Duduk & Mulai Ujian*).
5. Saat duduk, muncul panel pemilihan ujian:
   - **Mata Pelajaran** (semua mapel SD + Bahasa Jawa + PAI)
   - **Semester** (`Semester 1` / `Semester 2`)
   - **Jenis Ujian** (`UTS / STS`, `UAS / SAS`, serta slot khusus **`Try Out / ASPD / TKA Daerah`** untuk Kelas 6)
   - **Mode Durasi:**
     - **Mode Cepat:** `10 soal`, timer ringkas.
     - **Mode Asli:** jumlah soal & durasi timer mengikuti format ujian nyata per kelas/mapel.
6. Selama ujian berlangsung:
   - Format soal: **Pilihan Ganda 4 opsi (A/B/C/D)** + dukungan **gambar diagram/ilustrasi** (termasuk Aksara Jawa, bangun datar, pecahan, peta/denah).
   - Timer berjalan di layar; navigasi nomor soal tersedia (bisa loncat & tandai ragu-ragu).
   - NPC teman sekelas duduk menulis fokus; NPC guru pengawas berjalan pelan di lorong bangku dan memberi sapaan pembuka/penutup.
7. Pemain menekan **Kumpulkan / Selesai** (atau waktu habis):
   - Sistem menghitung **nilai (0–100)**, jumlah benar/salah/kosong, dan durasi.
   - **Pembahasan lengkap tiap soal muncul SETELAH dikumpulkan** (bukan saat masih mengerjakan).
   - Nilai tersimpan permanen ke **Roblox DataStore** dan memperbarui **Rapor Digital** & stiker/penghargaan (bisa juga dibuka lewat papan nilai/rapor fisik di sekolah).

## 3. Cakupan Map 1:1
- **Cakupan penuh:** seluruh area sekolah **1:1** **+ lingkungan luar sekitarnya**:
  - Jalan depan sekolah (aspal/paving, bahu jalan, tiang listrik, rambu, trotoar jika ada).
  - Gang samping/sekitar sekolah yang terlihat dari sekolah.
  - Warung/toko seberang & rumah-rumah warga terdekat.
  - Area dalam sekolah sesuai denah asli (gerbang, halaman/lapangan upacara, tiang bendera, semua ruang kelas 1–6, kantor guru/kepsek, mushola, kantin, UKS, perpustakaan, WC, parkir sepeda/motor, taman/pohon).
- **Skala & Konversi Roblox:**
  - `1 meter dunia nyata ≈ 3.57 studs` (atau pendekatan praktis `1 m = 3.5 studs` / `4 studs` agar pintu & tinggi langit-langit nyaman bagi karakter R15 Roblox yang tingginya ~`5.5 studs`). Konvensi skala pasti akan dikunci di `data/map/scale_config.json` setelah denah & ukuran asli diterima.
- **Strategi Optimasi (HP + PC):**
  - Aktifkan **`StreamingEnabled`** agar lingkungan luar & detail jauh tidak membebani RAM HP.
  - Rumah warga & warung jauh dibuat **exterior shell** (tidak perlu interior penuh kecuali yang memang bisa dimasuki).
  - Gunakan **Roblox Parts** dengan `Anchored = true` & `CanCollide` dimatikan pada detail dekorasi tipis.
  - Mesh prop dekoratif menggunakan `CollisionFidelity = Box` atau `Hull`.

## 4. NPC & Suasana Lingkungan
- **Perilaku NPC (Atmosferik Realistis):**
  - **Murid NPC:** duduk di bangku sekitar, animasi menulis/menunduk/sesekali menoleh halus (tanpa dialog rumit).
  - **Guru Pengawas NPC:** berjalan pelan menyusuri lorong bangku (path/waypoint sederhana) + sapaan singkat di awal & akhir sesi ujian.
- **Waktu & Audio:**
  - Waktu default: **pagi cerah jam ujian (`07.30–09.30 WIB`)**, cahaya hangat realistis, bayangan bersih.
  - Audio ambient khas sekolah:
    - Bel sekolah (tanda masuk, mulai ujian, selesai)
    - Kicau burung & angin pagi
    - Dengung kipas angin kelas
    - Sesekali suara motor lewat di jalan depan
    - Efek klik halus kertas/pensil/tombol UI saat mengerjakan soal

## 5. Penyimpanan Data (DataStore)
Disimpan per `UserId` di Roblox DataStore:
- Riwayat nilai terbaik & terakhir per `(kelas, mapel, semester, jenis_ujian, mode)`
- Ringkasan **Rapor** tiap kelas 1–6
- Koleksi **stiker / lencana pencapaian** (misal: *Nilai 100 Pertama*, *Tuntas Semua Mapel Kelas 1*, *Pejuang ASPD Kelas 6*, dll.)
- Preferensi dasar (volume audio, ukuran teks soal)

## 6. Kurikulum & Mata Pelajaran
Mengacu pada **Kurikulum Merdeka — Kabupaten Bantul, DIY** (detail lengkap di [`CURRICULUM_AND_QUESTION_BANK.md`](./CURRICULUM_AND_QUESTION_BANK.md)):
- **Matematika**
- **Bahasa Indonesia**
- **IPAS** (atau IPA/IPS untuk kelas tinggi / label familiar)
- **Pendidikan Pancasila (PPKn)**
- **Bahasa Inggris**
- **Bahasa Jawa** *(Muatan Lokal DIY/Bantul, termasuk Aksara Jawa dasar)*
- **PAI — Pendidikan Agama Islam** *(MVP mulai dari PAI; struktur JSON dirancang siap ditambah agama lain)*
- **SBdP / Seni Budaya**
- **PJOK / Penjas**
- **Slot khusus Kelas 6:** Try Out / Ujian Akhir Daerah (**ASPD / TKA DIY-Bantul**)

## 7. Catatan Penting: Privasi & Aturan Moderasi Roblox
> **Peringatan sebelum Publish Publik / Repo Public:**
> User memilih menampilkan **nama asli sekolah & alamat lengkap** secara publik (akan dicek ulang kesesuaiannya terhadap TOS Roblox sebelum rilis).
>
> Hal yang **wajib dicek** nanti sebelum tombol *Publish*:
> 1. **Roblox Community Standards — Privacy / Personal Information:** Roblox dapat memoderasi konten yang mengekspos alamat spesifik/identitas sekolah dasar nyata jika dianggap membahayakan keamanan anak di bawah umur (*real-world location of minors*).
> 2. **GitHub Public:** Jangan pernah meng-upload foto yang memuat **wajah jelas anak/siswa/warga tanpa izin**, **plat nomor kendaraan**, **nomor HP pribadi di spanduk**, atau **dokumen sekolah bernomor resmi** ke repo Public. Simpan foto mentah yang belum disensor di folder lokal `raw_photos_private/` (sudah masuk `.gitignore`).
> 3. **Hak Cipta Soal:** Untuk bank soal, jangan menyalin mentah PDF berhak cipta penuh; gunakan referensi kisi-kisi/materi resmi Bantul-DIY untuk menyusun soal terverifikasi yang akurat dan orisinal.
