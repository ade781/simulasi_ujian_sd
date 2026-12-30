# CURRICULUM_AND_QUESTION_BANK.md — Kurikulum Bantul/DIY & Format Bank Soal

Dokumen ini menjadi acuan penyusunan bank soal untuk **Kelas 1 sampai Kelas 6** mengikuti **Kurikulum Merdeka — Kabupaten Bantul, Daerah Istimewa Yogyakarta**.

---

## 1. Struktur Penamaan & Jenis Ujian
Mengikuti istilah sekolah dasar di Bantul/DIY (dengan label familiar di UI agar mudah dipahami pemain umum):

| Kode | Nama di UI | Keterangan |
|---|---|---|
| `sts` | **UTS / STS** (Sumatif Tengah Semester) | Semester 1 & 2, semua kelas 1–6 |
| `sas` | **UAS / SAS** (Sumatif Akhir Semester) | Semester 1 & 2, semua kelas 1–6 |
| `aspd_tka` | **Try Out / Ujian Akhir Daerah (ASPD / TKA)** | Khusus **Kelas 6** (persiapan kelulusan SD di DIY/Bantul) |

> **Catatan riset soal:** Saat masuk tahap pengisian bank soal, kita akan memeriksa regulasi & format terbaru **Dinas Pendidikan, Kepemudaan, dan Olahraga (Disdikpora) Bantul / DIY** (tahun ini & tahun lalu), karena istilah penilaian daerah Kelas 6 di DIY (ASPD / TKA / evaluasi daerah terbaru) bisa mengalami penyesuaian tiap tahun ajaran.

---

## 2. Daftar Mata Pelajaran (Kelas 1–6)

| Kode Mapel | Mata Pelajaran | Catatan |
|---|---|---|
| `matematika` | Matematika | Hitung, pecahan, geometri (banyak diagram) |
| `bahasa_indonesia` | Bahasa Indonesia | Bacaan pendek, EYD, paragraf |
| `ipas` | IPAS *(IPA & IPS)* | Kelas 3–6 penuh; Kelas 1–2 diadaptasi materi pengenalan sekitar/tematik sederhana |
| `pendidikan_pancasila` | Pendidikan Pancasila *(PPKn)* | Nilai Pancasila, aturan rumah/sekolah, hak & kewajiban |
| `bahasa_inggris` | Bahasa Inggris | Kosakata dasar & dialog ringan sesuai fase |
| `bahasa_jawa` | **Bahasa Jawa** *(Muatan Lokal DIY/Bantul)* | Unggah-ungguh, kosakata Jawa, cerita, & **Aksara Jawa dasar** (umumnya mulai kelas 3–6) |
| `pai` | **PAI** *(Pendidikan Agama Islam)* | MVP mulai PAI; kode `agama_*` lain bisa ditambah kemudian tanpa ubah sistem |
| `sbdp` | SBdP / Seni Budaya | Musik, rupa, tari daerah (termasuk budaya Jawa/Yogyakarta) |
| `pjok` | PJOK / Penjas | Gerak dasar, kebugaran, hidup sehat |

---

## 3. Dua Mode Ujian
Saat duduk di bangku kelas, pemain memilih:
1. **Mode Cepat:**
   - Selalu **10 soal** acak terkurasi dari paket yang dipilih.
   - Timer ringkas (misal `10 menit` untuk kelas 1–3, `12 menit` untuk kelas 4–6).
2. **Mode Asli:**
   - Jumlah soal dan durasi timer mengikuti **kebiasaan ujian SD nyata di Yogyakarta/Bantul** (biasanya berkisar `20–40 soal` dan `45–90 menit` tergantung kelas & mapel; detail angka pasti akan dikunci setelah riset soal tahun ini/lalu).

> **Penting:** Jawaban benar **diacak ulang opsinya?** Opsional — untuk soal yang memuat *"A dan B benar"* atau *"Semua benar"*, kunci flag `shuffle_options: false` agar soal tidak rusak.

---

## 4. Tipe Soal & Dukungan Gambar (Termasuk Aksara Jawa)
- **Format utama:** Pilihan Ganda **4 opsi (`A`, `B`, `C`, `D`)**.
- **Dukungan visual:** Field `image_asset` opsional (`rbxassetid://...`) untuk:
  - Bangun datar, sudut, jam analog, diagram batang/gambar, pecahan
  - Peta Indonesia / DIY / denah
  - **Aksara Jawa** *(sangat penting! Roblox font bawaan belum tentu merender Unicode Aksara Jawa `U+A980..A9DF`, jadi Aksara Jawa WAJIB dirender sebagai PNG transparan jernih lalu di-upload sebagai Decal/ImageLabel!)*
- **Pembahasan:** Setiap soal wajib punya field `explanation` (penjelasan singkat ramah anak SD) yang ditampilkan **setelah** pemain klik *Kumpulkan / Selesai*.

---

## 5. Rancangan Skema JSON Bank Soal
Satu file per `(kelas, mapel, semester, jenis_ujian)`, contoh path:
`data/questions/kelas_5/matematika_s1_sts.json`

```json
{
  "schema_version": 1,
  "grade": 5,
  "subject": "matematika",
  "subject_label": "Matematika",
  "semester": 1,
  "exam_type": "sts",
  "exam_label": "UTS / STS",
  "region_ref": "Bantul, DIY",
  "curriculum_ref": "Kurikulum Merdeka (2025/2026)",
  "real_mode": {
    "question_count": 25,
    "duration_minutes": 60
  },
  "quick_mode": {
    "question_count": 10,
    "duration_minutes": 12
  },
  "questions": [
    {
      "id": "k5_mtk_s1_sts_001",
      "topic": "Pecahan",
      "prompt": "Hasil dari 1/2 + 1/4 adalah ...",
      "image_ref": null,
      "image_alt": null,
      "options": [
        "1/6",
        "2/6",
        "3/4",
        "1/8"
      ],
      "correct_index": 2,
      "shuffle_options": true,
      "explanation": "Samakan penyebut menjadi 4: 1/2 = 2/4. Maka 2/4 + 1/4 = 3/4.",
      "source_note": "Adaptasi kisi-kisi Matematika Kelas 5 Semester 1 DIY"
    }
  ]
}
```

> Catatan indeks: di JSON memakai `0..3` (standar umum validator Python/Node); di Luau saat membaca tinggal `+1` untuk array `1..4`. Validator otomatis di VPS akan memeriksa tidak ada `correct_index` di luar rentang, tidak ada opsi kosong, tidak ada ID duplikat, dan semua soal punya `explanation`.

---

## 6. Status Bank Soal Aktual (K1–K6 Lengkap — Pasca Fase 5)

Seluruh **9 mata pelajaran** telah terisi untuk **Kelas 1 sampai Kelas 6** dengan keseimbangan kunci jawaban **0 paket skewed** (`node tools/check_question_balance.js --strict` → `159 balanced, 0 skewed`):

| Kelas | Paket | Total Soal | Cakupan Mapel |
|---|---:|---:|---|
| Kelas 1 | 24 | 600 | 9/9 mapel (`matematika`, `bahasa_indonesia`, `pendidikan_pancasila` × 4; lainnya × 2) |
| Kelas 2 | 24 | 600 | 9/9 mapel (`matematika`, `bahasa_indonesia`, `pendidikan_pancasila` × 4; lainnya × 2) |
| Kelas 3 | 24 | 600 | 9/9 mapel (`matematika`, `bahasa_indonesia`, `ipas` × 4; lainnya × 2) |
| Kelas 4 | 24 | 600 | 9/9 mapel (`matematika`, `bahasa_indonesia`, `ipas` × 4; lainnya × 2) |
| Kelas 5 | 24 | 600 | 9/9 mapel (`matematika`, `bahasa_indonesia`, `ipas` × 4; lainnya × 2) |
| Kelas 6 | 39 | 1.128 | 9/9 mapel (`S1/S2 STS & SAS` lengkap + 3 paket `aspd_tka` × 36 soal) |
| **Total** | **159** | **4.128** | **100% mapel K1–K6, 0 error skema** |

Distribusi kunci jawaban keseluruhan (`correct_index` `0/1/2/3`): `A=1.137`, `B=1.015`, `C=989`, `D=987`.
Audit lanjutan (cek duplikasi & distribusi kunci jawaban): jalankan `node tools/check_question_dupes.js`, `node tools/check_question_balance.js`, dan `python tools/report_question_bank.py`.
