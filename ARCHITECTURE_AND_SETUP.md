# ARCHITECTURE_AND_SETUP.md — Setup Tools, Rojo & Alur PC ↔ GitHub ↔ VPS

---

## 1. Struktur Folder Proyek

```text
C:\ad\Roblox\simulasi_ujian_sd\
├── README.md                        # Ringkasan proyek & konsep Rojo/VPS/GitHub
├── PROJECT_SPEC.md                  # Spesifikasi lengkap hasil wawancara
├── PHOTO_AND_DATA_CHECKLIST.md      # Checklist foto, denah, ukuran & lingkungan
├── ARCHITECTURE_AND_SETUP.md        # Dokumen ini
├── CURRICULUM_AND_QUESTION_BANK.md  # Kurikulum DIY/Bantul & format JSON soal
├── .gitignore                       # Mengabaikan build lokal & raw_photos_private/
├── rokit.toml                       # Toolchain Roblox (Rojo, StyLua, selene)
├── stylua.toml                      # Aturan format kode Luau
├── selene.toml                      # Aturan linting Luau
├── default.project.json             # Konfigurasi Rojo DataModel
├── src/
│   ├── client/                      # LocalScript (UI ujian, kamera duduk, prompt, audio)
│   ├── server/                      # Script server (DataStore rapor, validasi skor, NPC)
│   └── shared/                      # ModuleScript bersama (konstanta, skema, utilitas)
├── data/
│   ├── map/                         # Blueprint denah 1:1 dalam JSON (input generator map)
│   └── questions/                   # Bank soal JSON (kelas/mapel/semester/ujian)
├── assets/
│   ├── models/                      # Prop 3D (.glb/.fbx) pilihan (Sculta / Blender)
│   ├── textures/                    # Gambar papan nama, poster kelas, diagram soal
│   └── audio/                       # Audio ambient & SFX (referensi lokal)
├── docs/
│   ├── references/                  # Screenshot maps, sketsa denah, catatan ukuran
│   └── photos/                      # Foto referensi aman (sudah disensor bila perlu)
└── raw_photos_private/              # Foto mentah pribadi (DI-IGNORE GIT, jangan di-push!)
```

---

## 2. Langkah Install Roblox Studio di PC
Dari pengecekan awal, file installer sudah tersedia di PC kamu:
```powershell
C:\Users\ad\AppData\Local\Roblox\Versions\RobloxStudioInstaller.exe
```
1. Jalankan file tersebut (dobel klik di File Explorer atau jalankan via terminal).
2. Tunggu instalasi selesai dan login menggunakan akun Roblox kamu.
3. Buka **Create New Experience** → template **Baseplate** kosong → simpan lokal dulu sebagai `simulasi_ujian_sd.rbxl` (file `.rbxl` di-ignore Git agar repo tetap ringan).

---

## 3. Langkah Install Rojo (Saat Mulai Tahap Coding)
**Cara termudah (via Rokit — manajer tool standar Roblox modern):**
```powershell
# Di PowerShell (cek dokumentasi resmi https://github.com/rojo-rbx/rokit)
# Setelah Rokit terpasang, masuk ke folder proyek:
cd C:\ad\Roblox\simulasi_ujian_sd
rokit init
rokit add rojo-rbx/rojo
rojo --version
```
Kemudian pasang plugin **Rojo** di Roblox Studio:
- Jalankan `rojo plugin install` (atau install dari Creator Store Roblox Studio).

Saat coding aktif:
```powershell
cd C:\ad\Roblox\simulasi_ujian_sd
rojo serve
```
Di Roblox Studio: tab **Plugins → Rojo → Connect**.

*(Alternatif bila tidak ingin pakai Rokit: unduh binary `rojo.exe` langsung dari halaman rilis GitHub `rojo-rbx/rojo` dan taruh di PATH Windows.)*

---

## 4. Konfigurasi `default.project.json` (Aktif)
Konfigurasi aktif di repo ini memetakan:
- `ReplicatedStorage.Shared` → `src/shared`
- `ReplicatedStorage.MapData` → `data/map`
- `ServerStorage.QuestionsData` → `data/questions` *(dipisahkan ke `ServerStorage` agar `correct_index` tidak terekspos ke client / exploit; soal dikirim lewat `RemoteFunction` dan skor selalu dihitung di server)*
- `ServerScriptService.Server` → `src/server`
- `StarterPlayer.StarterPlayerScripts.Client` → `src/client`
- `$ignoreUnknownInstances: true` pada tiap service agar aset/lighting manual di Studio tidak terhapus saat sync, serta `globIgnorePaths` untuk mengabaikan `**/*.md`, `**/.gitkeep`, dan `**/_*.json`.

---

## 5. Pembagian Kerja Optimal: VPS vs PC

### Tugas yang sangat cocok di VPS (Otomatisasi 24/7)
- Menulis & memvalidasi **bank soal JSON** (Kelas 1–6 × semua mapel × Semester 1/2 × Mode Cepat & Mode Asli).
- Membuat **modul & sistem Luau** (`ExamService`, `ReportService`, `DataStoreService`, `NpcPatrolService`, UI generator).
- Menulis **skrip builder map 1:1** yang membaca `data/map/*.json` (hasil bacaan denah & foto) dan membangun part sekolah + jalan + gang + warung secara presisi.
- Membuat **prop 3D khusus** (misal meja-kursi kayu SD, tiang bendera, gerobak warung, gapura) memakai **CLI-Anything (`cli-anything-blender`)**, skrip Blender `bpy`, atau Sculta.
- Menjalankan **linting & uji skema** (`stylua`, `selene`, validator JSON/Python) sebelum push ke GitHub.

### Tugas yang harus dilakukan di PC (Roblox Studio)
- Menjalankan `rojo serve` + `Connect` di Studio.
- Menjalankan skrip pembangun map 1:1 & inspeksi visual kelurusan pintu, jendela, tangga, dan lingkungan sekitar.
- Mengatur `Lighting` pagi hari (~`07.30 WIB`), `Atmosphere`, `ColorCorrection`, dan `StreamingEnabled`.
- Upload gambar diagram/poster/Aksara Jawa, audio ambient, & mesh `.glb` ke Roblox Asset Manager untuk mendapatkan `rbxassetid://...` (lalu catat ID-nya di `src/shared/AssetIds.luau` dan commit ke GitHub!).
- Playtest di mode **PC** dan **Device Emulator HP** di Roblox Studio.
- Publish & aktifkan *Enable Studio Access to API Services* (untuk testing DataStore).

---

## 6. Setup Repo GitHub Public (Nanti Saat User Siap)
```powershell
cd C:\ad\Roblox\simulasi_ujian_sd
git init -b main
git add .
git commit -m "docs: initial project spec, photo checklist, and architecture"
# Buat repo Public kosong di GitHub (misal via web atau `gh repo create`), lalu:
git remote add origin https://github.com/<username>/simulasi_ujian_sd.git
git push -u origin main
```
Di VPS nantinya cukup:
```bash
git clone https://github.com/<username>/simulasi_ujian_sd.git
```
> **Penting sebelum push pertama:** pastikan `raw_photos_private/` benar-benar tidak ikut ter-commit (`git status` untuk cek).

---

## 7. Integrasi CLI-Anything (`HKUDS/CLI-Anything`)

Proyek ini memakai **CLI-Anything** sebagai pendamping **Rojo** untuk mengotomasi aplikasi kreatif (terutama pembuatan aset 3D prop & pengolahan media) lewat CLI terstruktur berformat `--json`, bukan klik GUI manual:
- **Rojo + `stylua` + `selene` + GitHub** tetap menjadi jalur utama untuk kode Luau, bank soal JSON, dan sinkronisasi DataModel ke Roblox Studio.
- **CLI-Anything (`cli-hub` & `cli-anything-blender`)** dipakai untuk pipeline prop 3D (meja-kursi kayu, gapura, gerobak warung, tiang bendera, dll.) dan opsi tambahan jika nanti perlu pengolahan gambar/vektor/audio (mis. `gimp`, `inkscape`, `audacity`).

### Instalasi (PC Windows maupun VPS)
Gunakan `uv tool` (direkomendasikan agar terisolasi):
```powershell
uv tool install cli-anything-hub
uv tool install cli-anything-blender
```
> **Catatan:** `cli-hub install <nama>` secara default memanggil `python -m pip` di venv internalnya sendiri. Jika `cli-hub` dipasang lewat `uv tool`, pasang harness individual langsung dengan `uv tool install cli-anything-<nama>` (misalnya `cli-anything-blender`). Karena itu `cli-hub info blender` tetap bisa menampilkan `Status: not installed` meski `cli-anything-blender` sudah aktif di `PATH`.

*(Alternatif bila memakai `pip` global: `pip install cli-anything-hub` lalu `cli-hub install blender`.)*

### Prasyarat Backend untuk Render & Ekspor Nyata
- **Blender `>= 4.2`** wajib terpasang agar perintah `render execute` dapat menjalankan `blender --background --python` secara headless:
  ```powershell
  winget install --id BlenderFoundation.Blender --exact
  ```
- Tanpa Blender pun, `cli-anything-blender` sudah bisa menyusun deskripsi scene `.blend-cli.json` dan membuat skrip `bpy` lewat `render script`.

### Contoh Alur Kerja Dasar (`cli-anything-blender`)
```powershell
# Buat file proyek scene JSON baru
cli-anything-blender --json scene new -o assets/models/meja_sd.blend-cli.json

# Tambahkan objek & cek bantuan subcommand
cli-anything-blender --json --project assets/models/meja_sd.blend-cli.json object add cube --name MejaSD

# Hasilkan skrip bpy (tanpa render) atau render lewat Blender headless
cli-anything-blender render --help
```
Hasil ekspor akhir (`.glb`/`.fbx`, target `< 5.000–10.000` tris per prop) disimpan di `assets/models/` lalu diimpor ke Roblox Asset Manager dan dicatat di `src/shared/AssetIds.luau`.

### Daftar CLI Tambahan yang Relevan (Opsional via `cli-hub`)
| CLI | Kegunaan di Proyek |
|---|---|
| `cli-anything-gimp` / `cli-anything-krita` | Olah tekstur, poster kelas, atau PNG transparan Aksara Jawa |
| `cli-anything-inkscape` | Aset vektor SVG (logo, diagram bangun datar, ikon UI) → PNG |
| `cli-anything-audacity` | Rapikan audio ambient & SFX bel sekolah (via `sox`) |
| `cli-anything-qgis` | Referensi geospasial/denah lokasi jika diperlukan |
