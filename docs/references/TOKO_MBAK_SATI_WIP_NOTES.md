# Catatan Arsip WIP — Toko Mbak Sati (Batch v2 Phase 4)

## 1. Status Saat Ini (Batch v2)

- **Status:** **`UNDER CONSTRUCTION`**
- **Flag konfigurasi:** `Config.TOKO_SATI_UNDER_CONSTRUCTION = true` ([Config.luau](file:///c:/Users/Administrator/Documents/ad/simulasi_ujian_sd/src/shared/Config.luau#L41))
- **Area perimeter pagar seng:** Mencakup **depan + pekarangan belakang**
  - Rentang koordinat: `X = 64.0..82.8 m`, `Z = 67.4..95.5 m` (skala `4.25 studs/m`)
  - Sisi barat berbatasan dengan `SL1` Selokan Barat & Gang Masjid (`X = 60.5..64.0 m`)
  - Sisi selatan berbatasan dengan Jl. Samas Kretek (`Z = 95.5..102.5 m`)

---

## 2. Arsip Ringkasan Denah Final (6 Kios + Rumah + Latar)

Sumber data editable pra-ACC Roblox:
- [toko_mbak_sati_editable.json](file:///c:/Users/Administrator/Documents/ad/simulasi_ujian_sd/docs/references/rencana_map_cimpon/toko_mbak_sati_editable.json)
- [rumah_toko_sati_editable.json](file:///c:/Users/Administrator/Documents/ad/simulasi_ujian_sd/docs/references/rencana_map_cimpon/rumah_toko_sati_editable.json)

### Lebar 6 Kios (Total `18.8 m`)

| Kios | Label | Lebar | Rentang `X` (m) | Rentang `Z` (m) | Catatan |
| --- | --- | :---: | :---: | :---: | --- |
| `K1` | Toko Mbak Sati 1 | `3.6 m` | `64.0..67.6` | `87.8..91.4` | Terhubung dalam ke `K2` & `K3`; dinding barat pink pudar |
| `K2` | Toko Mbak Sati 2 | `3.6 m` | `67.6..71.2` | `87.8..91.4` | Terhubung dalam ke `K1` & `K3`; akses ke `R1` |
| `K3` | Toko Mbak Sati 3 | `2.9 m` | `71.2..74.1` | `87.8..91.4` | Gabung ke `K1–K2` (pasca-renovasi), folding gate marun |
| `K4` | Gudang Toko Mbak Sati | `2.9 m` | `74.1..77.0` | `87.8..91.4` | Folding gate marun terbuka, akses ke `r2_gd` |
| `K5` | **Puri Laundry** | `2.9 m` | `77.0..79.9` | `87.8..91.4` | Rak jemuran & papan kuning `PL-R` di pelataran depan |
| `K6` | Kosongan (ex. **Drh. Septi**) | `2.9 m` | `79.9..82.8` | `87.8..91.4` | Folding gate marun tertutup, bekas praktik dokter hewan |
| **Total** | **K1–K6** | **`18.8 m`** | **`64.0..82.8`** | **`87.8..91.4`** | Kedalaman kios `3.6 m` + teras `T1` (`Z = 91.4..92.8 m`) |

### Zona Pendukung yang Diarsipkan

- **Teh Idaman (`TI1`, `TI-K`, `TI-A`):** Booth seng hijau tua di sudut barat daya pelataran (`X = 64.2..66.4 m, Z = 93.2..94.9 m`), kanopi rangka besi hitam terbuka, dan A-frame *Cup Jumbo 3.000*.
- **Puri Laundry (`PL-R`):** Rak jemuran stainless dan papan berdiri kuning di pelataran depan `K5` (`X = 76.2..79.4 m, Z = 93.3..94.8 m`).
- **Drh. Septi (`K6`):** Fasad tertutup folding gate marun dengan bekas papan praktik *Drh. Septi*.
- **Rumah `R1` & `R2`:**
  - `R1` (`X = 64.4..73.6 m, Z = 75.8..87.8 m`): Rumah utama genteng cokelat (`K. Tidur 1–3`, `R. Keluarga`, `R. Makan`).
  - `R2` (`X = 73.6..82.2 m, Z = 75.8..87.8 m`): Area `KM / WC`, `Dapur`, dan `Gudang Rmh` di belakang `K4–K6`.
- **Latar Belakang `L1` (`X = 64.4..82.0 m, Z = 67.4..75.8 m`):**
  - **Gazebo (`G1`):** `3.6 × 3.6 m` (`X = 67.2..70.8 m, Z = 68.8..72.4 m`), panggung 4 tiang atap limas.
  - **Kandang Ayam (`KA1` + `KA1-UM`):** `5.0 × 3.0 m` (`X = 74.8..79.8 m, Z = 68.0..71.0 m`) + umbaran berpagar bambu (`Z = 71.0..72.7 m`).
  - Elemen lain: jemuran (`JM1`), sumur (`S1`), teras belakang (`TB1`), pohon pisang/mangga/kelapa (`PH1–PH3`).

---

## 3. Cara Mengaktifkan Build Final 6 Kios (Setelah ACC User)

1. Pastikan ACC final user sudah diterima untuk denah 6 kios, `R1/R2`, dan `L1` di kedua file JSON di atas.
2. Ubah flag di [Config.luau](file:///c:/Users/Administrator/Documents/ad/simulasi_ujian_sd/src/shared/Config.luau#L41):
   ```luau
   TOKO_SATI_UNDER_CONSTRUCTION = false,
   ```
3. Pada [ExpansionShops.luau](file:///c:/Users/Administrator/Documents/ad/simulasi_ujian_sd/src/server/MapBuilder/ExpansionShops.luau), pastikan `buildTokoMbakSati` memutus jalur pagar seng *under construction* dan membangun versi final 6 kios (`K1–K6`, total `18.8 m`), **Teh Idaman**, **Puri Laundry**, **Drh. Septi**, **`R1/R2`**, serta **`L1`** (Gazebo `G1` & Kandang Ayam `KA1`) sesuai JSON arsip.
4. Verifikasi visual di Roblox Studio bahwa:
   - Pagar seng perimeter `X = 64.0..82.8 m, Z = 67.4..95.5 m` sudah tidak tampil.
   - Koneksi dalam `K1–K2–K3`, apron parkir `AP1`, teras `T1`, dan akses dari Gang Masjid (`PG1`) serta Jl. Samas Kretek bebas tabrakan/celah.
5. Perbarui status pada dokumen ini dari `UNDER CONSTRUCTION` menjadi aktif/selesai setelah verifikasi lolos.
