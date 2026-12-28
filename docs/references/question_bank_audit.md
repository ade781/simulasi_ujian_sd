# Audit Bank Soal — Simulasi Ujian SD (Fase 5)

> **Catatan Snapshot:** Angka jumlah file (`136`), jumlah soal (`3.480`), dan daftar duplikasi di dokumen ini merupakan **snapshot audit** sebelum pekerjaan paralel SA-1..SA-3 selesai. Sinkronisasi angka akhir K1–K6 dilakukan terpisah di `CURRICULUM_AND_QUESTION_BANK.md`.

## 1. Metodologi QA

Audit kualitas bank soal (`data/questions/**/*.json`) dijalankan dengan kombinasi skrip Node.js dan Python:

1. **Validasi skema & cakupan (Node.js — `tools/qa_questions.js`)**
   - Memeriksa JSON valid, field wajib paket (`subject`, `semester`, `exam_type`, konfigurasi mode), keunikan `id` soal secara global, dan ringkasan cakupan per kelas/mapel.
   - Hasil snapshot: **`PASS` — 136 file, 3.480 ID unik, 0 error**.
2. **Audit keseimbangan kunci jawaban (`tools/check_question_balance.js`)**
   - Memastikan sebaran `correct_index` (A/B/C/D → `0/1/2/3`) per paket memiliki `spread <= 3`, tidak ada indeks kosong untuk paket dengan `n >= 8`, dan seluruh indeks valid.
   - Hasil snapshot: **`136 balanced, 0 skewed` (136 total)**.
3. **Deteksi prompt duplikat (`tools/check_question_dupes.js`)**
   - Menormalisasi `prompt` (huruf kecil, tanda baca dihapus, spasi dirapikan) lalu mengelompokkan teks yang identik lintas seluruh file soal.
   - Hasil snapshot: **`30 duplicate group(s)` (`32` kemunculan tambahan), `0` read error**.
4. **Laporan ringkas Python untuk PC/CI (`tools/validate_data.py` & rencana `tools/report_question_bank.py`)**
   - `tools/validate_data.py` melakukan validasi ketat berbasis Python stdlib untuk denah peta dan JSON bank soal.
   - `tools/report_question_bank.py` direncanakan di `VPS_CRON_10_PHASE_PLAN.md` sebagai generator tabel ringkasan bank soal otomatis untuk dijalankan di PC/CI (saat snapshot ini file tersebut belum tersedia di repositori).

## 2. Daftar Grup Prompt Duplikat (Snapshot: 30 Grup)

Seluruh duplikasi yang terdeteksi berada **lintas kelas/lintas paket** (tidak ada duplikasi ID maupun duplikasi di dalam satu file yang sama):

| No | Jml | Ringkasan Prompt | Lokasi (`file :: id`) | Kategori |
|---:|---:|---|---|---|
| 1 | 3x | `Alat musik yang dimainkan dengan cara ditiup adalah ...` | `k1/sbdp_s1_sts :: k1_sbdp_s1_sts_017`, `k2/sbdp_s2_sas :: k2_sbdp_s2_sas_002`, `k3/sbdp_s1_sts :: k3_sbdp_s1_sts_007` | Variasi editorial |
| 2 | 3x | `Kalimat berikut yang merupakan FAKTA adalah ...` | `k4/bahasa_indonesia_s2_sas :: k4_bind_s2_sas_001`, `k5/bahasa_indonesia_s2_sts :: k5_bind_s2_sts_005`, `k6/bahasa_indonesia_s2_sas :: k6_bind_s2_sas_018` | Spiral (stem standar) |
| 3 | 2x | `Alat musik yang berfungsi mengatur irama dan tidak memiliki nada pasti disebut alat musik ...` | `k4/sbdp_s1_sts :: k4_sbdp_s1_sts_011`, `k5/sbdp_s1_sts :: k5_sbdp_s1_sts_013` | Spiral |
| 4 | 2x | `Anak pitik ing basa Jawa diarani ...` | `k1/bahasa_jawa_s2_sas :: k1_bjw_s2_sas_015`, `k2/bahasa_jawa_s1_sts :: k2_bjw_s1_sts_015` | Spiral |
| 5 | 2x | `Bangun datar yang memiliki 3 sisi dan 3 sudut disebut ...` | `k1/matematika_s1_sas :: k1_mtk_s1_sas_015`, `k2/matematika_s1_sas :: k2_mtk_s1_sas_016` | Spiral |
| 6 | 2x | `Basa kramane 'mripat' (mata) yaiku ...` | `k1/bahasa_jawa_s1_sts :: k1_bjw_s1_sts_006`, `k2/bahasa_jawa_s1_sts :: k2_bjw_s1_sts_004` | Spiral |
| 7 | 2x | `Garis yang bentuknya naik turun seperti ombak di laut disebut garis ...` | `k1/sbdp_s1_sts :: k1_sbdp_s1_sts_001`, `k3/sbdp_s1_sts :: k3_sbdp_s1_sts_003` | Variasi editorial |
| 8 | 2x | `Gerakan berpindah tempat dari satu titik ke titik lain disebut gerak ...` | `k2/pjok_s1_sts :: k2_pjok_s1_sts_001`, `k3/pjok_s1_sts :: k3_pjok_s1_sts_001` | Spiral |
| 9 | 2x | `Hari Lahir Pancasila diperingati setiap tanggal ...` | `k1/pendidikan_pancasila_s2_sas :: k1_ppkn_s2_sas_011`, `k4/pendidikan_pancasila_s1_sts :: k4_ppkn_s1_sts_001` | Variasi editorial |
| 10 | 2x | `Hasil dari 16 ÷ 4 adalah ...` | `k2/matematika_s2_sts :: k2_mtk_s2_sts_015`, `k3/matematika_s1_sts :: k3_mtk_s1_sts_019` | Variasi editorial |
| 11 | 2x | `Hasil dari 5 + 4 adalah ...` | `k1/matematika_s1_sts :: k1_mtk_s1_sts_019`, `k2/matematika_s2_sts :: k2_mtk_s2_sts_008` | Variasi editorial |
| 12 | 2x | `Jika semua anggota keluarga mematuhi aturan di rumah, suasana rumah akan menjadi ...` | `k1/pendidikan_pancasila_s1_sts :: k1_ppkn_s1_sts_012`, `k2/pendidikan_pancasila_s1_sas :: k2_ppkn_s1_sas_020` | Variasi editorial |
| 13 | 2x | `Judul lagu kebangsaan negara Indonesia yang dinyanyikan saat upacara bendera adalah ...` | `k1/pendidikan_pancasila_s1_sts :: k1_ppkn_s1_sts_008`, `k2/pendidikan_pancasila_s2_sas :: k2_ppkn_s2_sas_014` | Variasi editorial |
| 14 | 2x | `Kalimat berikut yang merupakan OPINI (pendapat) adalah ...` | `k4/bahasa_indonesia_s2_sas :: k4_bind_s2_sas_002`, `k5/bahasa_indonesia_s2_sts :: k5_bind_s2_sts_006` | Spiral (stem standar) |
| 15 | 2x | `Karya seni rupa yang memiliki panjang, lebar, dan tinggi sehingga dapat dilihat dari berbagai arah disebut karya ...` | `k3/sbdp_s2_sas :: k3_sbdp_s2_sas_001`, `k5/sbdp_s1_sts :: k5_sbdp_s1_sts_022` | Spiral |
| 16 | 2x | `Kosok balene (lawan kata) tembung 'gedhe' yaiku ...` | `k1/bahasa_jawa_s2_sas :: k1_bjw_s2_sas_021`, `k2/bahasa_jawa_s2_sas :: k2_bjw_s2_sas_003` | Spiral |
| 17 | 2x | `Kosok balene tembung 'resik' yaiku ...` | `k2/bahasa_jawa_s2_sas :: k2_bjw_s2_sas_004`, `k3/bahasa_jawa_s2_sas :: k3_bjw_s2_sas_009` | Spiral |
| 18 | 2x | `Lagu 'Gundhul-Gundhul Pacul' adalah lagu daerah yang berasal dari ...` | `k1/sbdp_s1_sts :: k1_sbdp_s1_sts_016`, `k2/sbdp_s2_sas :: k2_sbdp_s2_sas_020` | Variasi editorial |
| 19 | 2x | `Lambang negara Republik Indonesia adalah ...` | `k2/pendidikan_pancasila_s1_sas :: k2_ppkn_s1_sas_006`, `k3/pendidikan_pancasila_s2_sas :: k3_ppkn_s2_sas_008` | Spiral |
| 20 | 2x | `Lawan kata (antonim) dari kata "hemat" adalah ...` | `k3/bahasa_indonesia_s1_sts :: k3_bind_s1_sts_019`, `k4/bahasa_indonesia_s1_sts :: k4_bind_s1_sts_022` | Variasi editorial |
| 21 | 2x | `Lawan kata dari 'besar' adalah ...` | `k1/bahasa_indonesia_s1_sas :: k1_bind_s1_sas_022`, `k2/bahasa_indonesia_s2_sts :: k2_bind_s2_sts_006` | Variasi editorial |
| 22 | 2x | `Lawan kata dari 'mahal' adalah ...` | `k1/bahasa_indonesia_s2_sas :: k1_bind_s2_sas_018`, `k2/bahasa_indonesia_s2_sts :: k2_bind_s2_sts_007` | Variasi editorial |
| 23 | 2x | `Lawan kata dari 'tinggi' adalah ...` | `k1/bahasa_indonesia_s2_sts :: k1_bind_s2_sts_020`, `k3/bahasa_indonesia_s2_sas :: k3_bind_s2_sas_011` | Variasi editorial |
| 24 | 2x | `Matahari terbit di sebelah ...` | `k1/bahasa_indonesia_s2_sas :: k1_bind_s2_sas_004`, `k2/ipas_s1_sts :: k2_ipas_s1_sts_016` | Lintas mapel |
| 25 | 2x | `Menghormati teman yang sedang beribadah sesuai agamanya merupakan pengamalan Pancasila sila ke-...` | `k2/pendidikan_pancasila_s1_sts :: k2_ppkn_s1_sts_007`, `k3/pendidikan_pancasila_s1_sts :: k3_ppkn_s1_sts_022` | Spiral |
| 26 | 2x | `Orang yang memberikan informasi atau menjawab pertanyaan dalam kegiatan wawancara disebut ...` | `k3/bahasa_indonesia_s2_sas :: k3_bind_s2_sas_002`, `k5/bahasa_indonesia_s1_sas :: k5_bind_s1_sas_011` | Spiral |
| 27 | 2x | `Penggunaan tanda koma (,) yang tepat terdapat pada kalimat ...` | `k4/bahasa_indonesia_s1_sts :: k4_bind_s1_sts_010`, `k6/bahasa_indonesia_s1_sas :: k6_bind_s1_sas_015` | Spiral (stem standar) |
| 28 | 2x | `Penulisan huruf kapital yang tepat terdapat pada kalimat ...` | `k3/bahasa_indonesia_s1_sts :: k3_bind_s1_sts_002`, `k4/bahasa_indonesia_s1_sts :: k4_bind_s1_sts_015` | Spiral (stem standar) |
| 29 | 2x | `Setelah selesai berolahraga berat, kita sebaiknya melakukan gerakan ...` | `k3/pjok_s1_sts :: k3_pjok_s1_sts_008`, `k5/pjok_s1_sts :: k5_pjok_s1_sts_018` | Spiral |
| 30 | 2x | `The cat is sleeping ... the table. (di bawah meja)` | `k4/bahasa_inggris_s1_sts :: k4_bing_s1_sts_016`, `k5/bahasa_inggris_s2_sas :: k5_bing_s2_sas_018` | Variasi editorial |

*(Singkatan folder: `k1` = `data/questions/kelas_1`, dst.)*

## 3. Kurikulum Spiral vs. Duplikasi untuk Poles Editorial

- **Kurikulum spiral yang wajar dipertahankan (dengan opsi/tingkat kesulitan berbeda):**
  - Stem standar Bahasa Indonesia yang menguji **opsi kalimat berbeda** di tiap kelas, misalnya *FAKTA* (grup 2), *OPINI* (grup 14), *tanda koma* (grup 27), dan *huruf kapital* (grup 28).
  - Penguatan konsep dasar lintas fase (Fase A → B → C), misalnya gerak lokomotor (grup 8), lambang negara & pengamalan sila (grup 19, 25), bangun datar segitiga (grup 5), alat musik ritmis (grup 3), karya seni 3D (grup 15), wawancara (grup 26), pendinginan olahraga (grup 29), serta kosakata inti Bahasa Jawa (grup 4, 6, 16, 17).
- **Duplikat persis yang layak divariasikan saat poles editorial berikutnya:**
  - Soal hitungan sederhana yang identik (`5 + 4`, `16 ÷ 4` — grup 10, 11) dan kalimat Inggris identik (*the cat is sleeping ... the table* — grup 30).
  - Soal fakta hafalan dengan kalimat persis sama lintas kelas, seperti alat musik tiup (grup 1), jenis garis ombak (grup 7), Hari Lahir Pancasila (grup 9), suasana patuh aturan di rumah (grup 12), lagu kebangsaan (grup 13), lagu *Gundhul-Gundhul Pacul* (grup 18), serta antonim dasar `hemat`/`besar`/`mahal`/`tinggi` (grup 20–23).
  - Satu irisan lintas mapel (`Matahari terbit di sebelah ...` pada `bahasa_indonesia` K1 dan `ipas` K2 — grup 24) yang dapat dibuat lebih kontekstual di salah satu mapel.

## 4. Catatan Opsi Kapitalisasi EYD (Case-Sensitive) pada Bahasa Indonesia

Pada bank soal **Bahasa Indonesia**, terdapat **`20` soal** yang keempat opsinya terlihat sama jika dibandingkan dengan huruf kecil (case-insensitive), tetapi **memang sengaja dibedakan oleh huruf kapital/EYD**. Contohnya:

- `data/questions/kelas_1/bahasa_indonesia_s1_sts.json :: k1_bind_s1_sts_020` (*Penulisan nama orang yang benar adalah ...*)
- `data/questions/kelas_1/bahasa_indonesia_s2_sas.json :: k1_bind_s2_sas_023` (*Penulisan nama kota yang benar adalah ...*)
- `data/questions/kelas_2/bahasa_indonesia_s1_sts.json :: k2_bind_s1_sts_003` (*Penulisan huruf kapital yang tepat untuk nama orang dan awal kalimat adalah ...*)
- `data/questions/kelas_3/bahasa_indonesia_s1_sas.json :: k3_bind_s1_sas_018` (*Penulisan nama geografi yang tepat terdapat pada kalimat ...*)

Implikasi untuk validator dan poles editorial: pemeriksaan duplikasi opsi **harus tetap case-sensitive** agar tidak menimbulkan *false positive* pada soal EYD/huruf kapital.

## 5. Perintah Verifikasi di PC (Setelah Python 3 Terpasang)

```bash
# 1. QA skema, ID unik, cakupan & saldo kunci jawaban (Node.js)
node tools/qa_questions.js

# 2. Audit keseimbangan distribusi kunci jawaban A/B/C/D per paket
node tools/check_question_balance.js --strict

# 3. Audit prompt duplikat (mode peringatan / mode ketat CI)
node tools/check_question_dupes.js --warn-only
# node tools/check_question_dupes.js --strict

# 4. Validasi penuh denah peta + bank soal (Python 3 stdlib)
python3 tools/validate_data.py

# 5. (Opsional, bila tools/report_question_bank.py sudah ditambahkan di PC/CI)
python3 tools/report_question_bank.py
```

Di Windows PowerShell, ganti `python3` dengan `python` atau `py -3` bila alias `python3` tidak tersedia.
