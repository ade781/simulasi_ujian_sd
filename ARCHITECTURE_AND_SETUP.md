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
├── default.project.json             # (Nanti) konfigurasi Rojo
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

## 4. Contoh Rancangan `default.project.json` (Nanti Saat Inisialisasi)
```json
{
  "name": "SimulasiUjianSD",
  "tree": {
    "$className": "DataModel",
    "ReplicatedStorage": {
      "$className": "ReplicatedStorage",
      "Shared": { "$path": "src/shared" },
      "QuestionsData": { "$path": "data/questions" },
      "MapData": { "$path": "data/map" }
    },
    "ServerScriptService": {
      "$className": "ServerScriptService",
      "Server": { "$path": "src/server" }
    },
    "StarterPlayer": {
      "$className": "StarterPlayer",
      "StarterPlayerScripts": {
        "$className": "StarterPlayerScripts",
        "Client": { "$path": "src/client" }
      }
    }
  }
}
```
> **Catatan:** Untuk bank soal yang sangat besar (banyak file JSON), nanti kita bisa pisahkan ke **ServerStorage** (agar jawaban benar tidak mudah diintip dari client / exploit!) dan mengirim soal aktif ke client lewat `RemoteFunction`. Validasi jawaban & perhitungan skor **selalu di server**.

---

## 5. Pembagian Kerja Optimal: VPS vs PC

### Tugas yang sangat cocok di VPS (Otomatisasi 24/7)
- Menulis & memvalidasi **bank soal JSON** (Kelas 1–6 × semua mapel × Semester 1/2 × Mode Cepat & Mode Asli).
- Membuat **modul & sistem Luau** (`ExamService`, `ReportService`, `DataStoreService`, `NpcPatrolService`, UI generator).
- Menulis **skrip builder map 1:1** yang membaca `data/map/*.json` (hasil bacaan denah & foto) dan membangun part sekolah + jalan + gang + warung secara presisi.
- Membuat **prop 3D khusus** (misal meja-kursi kayu SD, tiang bendera, gerobak warung, gapura) memakai Sculta atau Blender CLI.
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
