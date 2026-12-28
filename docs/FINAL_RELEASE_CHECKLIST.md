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
