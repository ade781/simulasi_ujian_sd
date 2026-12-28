# Audit Performa & Fisika — Simulasi Ujian SD (Phase 10 Final)

> **Status audit:** Inspeksi statis *read-only* pada `src/server/MapBuilder/*.luau`, `src/shared/Config.luau`, `default.project.json`, dan `data/map/*.json`. Tidak ada file `.luau` yang dimodifikasi. Seluruh angka jumlah *part* adalah **estimasi dari kode sumber** dan wajib diverifikasi ulang di Roblox Studio (Windows).

## 1. Ringkasan Eksekutif

- **Skala dunia:** gabungan peta inti + ekspansi mencakup sekitar `X: -38.86..94.0 m` dan `Z: -48.0..92.0 m` (`~133 × 140 m` atau **`~475 × 500 studs`** pada `Config.STUDS_PER_METER = 3.57`).
- **Estimasi total part:** **`~4.070 – 6.115` BasePart** (Core Map `~3.600 – 5.550`, Expansion `~470 – 565`). Ekspansi Dusun Cimpon relatif ringan (~10% dari total), sehingga beban utama ada di **Core Map** (`NeighborhoodBuilder`, `SchoolBuilder`, `InteriorBuilder`).
- **Temuan utama:**
  1. **Shadow hygiene buruk di Core Map:** hanya `ExpansionBuilder.luau` (15) dan `ExpansionVillage.luau` (4) yang menyetel `CastShadow = false`. **9 file MapBuilder lainnya memiliki 0 `CastShadow = false`**.
  2. **`CanQuery` & `CanTouch` default `true` di seluruh MapBuilder:** `MapUtils.makePart` dan `MapUtils.makeBoxM` tidak menyetel `CastShadow`, `CanQuery`, maupun `CanTouch` (berbeda dengan `NpcService`/`AmbientNpcService`/`EnvironmentMotionService` yang sudah menyetel ketiganya ke `false`).
  3. **`Workspace.StreamingEnabled = true` disetel di runtime (`NeighborhoodBuilder.luau:5258`) dalam `pcall`:** properti ini *non-scriptable* saat runtime/live server sehingga gagal diam-diam. Wajib diaktifkan di **Studio Properties** (atau place file).
  4. **Belum ada `ModelStreamingMode` sama sekali** di `src/`.

---

## 2. Hygiene `CanCollide`, `CastShadow`, `CanQuery`, `CanTouch`

### Tabel Temuan per File (`src/server/MapBuilder/`)

| File | Baris | `makePart` / `makeBoxM` | Loop (`for`/`while`) | `CastShadow = false` | `CanQuery = false` | `CanTouch = false` | Arg `true` / `false` (`canCollide`) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `SchoolBuilder.luau` | 4.970 | 40 / 118 | 42 / 7 | **0** | **0** | **0** | 85 / 154 |
| `NeighborhoodBuilder.luau` | 5.278 | 39 / 115 | 70 / 3 | **0** | **0** | **0** | 106 / 104 |
| `ExteriorBuilder.luau` | 2.852 | 12 / 82 | 23 / 0 | **0** | **0** | **0** | 54 / 56 |
| `InteriorBuilder.luau` | 2.668 | 32 / 69 | 42 / 1 | **0** | **0** | **0** | 53 / 69 |
| `PropBuilder.luau` | 1.817 | 74 / 14 | 20 / 0 | **0** | **0** | **0** | 45 / 65 |
| `MapUtils.luau` | 501 | 20 / 1 | 3 / 0 | **0** | **0** | **0** | helper |
| `ExpansionBuilder.luau` | 445 | 1 / 19 | 2 / 1 | **15** | **0** | **0** | 15 / 5 |
| `ExpansionVillage.luau` | 490 | 12 / 10 | 8 / 0 | **4** | **0** | **0** | 9 / 13 |
| `ExpansionShops.luau` | 485 | 3 / 34 | 3 / 0 | **0** | **0** | **0** | 31 / 18 |
| `ExpansionLandmarks.luau` | 885 | 2 / 31 | 4 / 0 | **0** | **0** | **0** | 25 / 21 |
| `init.luau` | 69 | 0 / 0 | 0 / 0 | — | — | — | — |

### Detail per Kategori Objek

- **Dekorasi & Trim Kecil (`CanCollide` umumnya sudah `false`, tapi `CastShadow`/`CanQuery`/`CanTouch` masih `true`):**
  - `MapUtils.makeWindow` (`MapUtils.luau`): 8 *part* per jendela (kaca, bingkai, *mullion*, *boven bar*) seluruhnya `CanCollide = false`, tetapi tetap `CastShadow = true`, `CanQuery = true`, `CanTouch = true`.
  - `SchoolBuilder.luau:328-380`: `TileCourseW_*/E_*` (12 strip genteng/atap), `RidgeCapCollar_*` tiap 3,2 m, dan `FasciaEast` memakai `CanCollide = false`, namun tetap masuk *shadow map pass*.
  - `ExpansionShops.luau:408`: rib kanopi metal (`for i = -3, 3`) memiliki `CanCollide = false` tetapi `CastShadow = true`.
  - `NeighborhoodBuilder.luau:3285`: baluster pagar (`BalShaft_*` + `BalBulb_*`, 5 × 2 = 10 part/bay) sudah `CanCollide = false`, tetapi masih *cast shadow* dan *queryable*.

- **Atap (Roofs):**
  - `MapUtils.makeGableRoof` (`MapUtils.luau`): `SlopeWest`/`SlopeEast`/`SlopeNorth`/`SlopeSouth` memakai `CanCollide = true` dan `CastShadow = true`. Pada rumah warga ekspansi, `ExpansionVillage.luau:125-129` sudah menonaktifkan `CanCollide = false` untuk atap — pola bagus yang belum dipakai di `SchoolBuilder`, `ExpansionShops`, dan `ExpansionLandmarks`.
  - `MapUtils.makeTajugTier`: sudah `CanCollide = false`, tetapi belum `CastShadow = false`.
  - *Catatan:* pertahankan `CastShadow = true` hanya pada bidang atap utama yang benar-benar memberi bayangan siluet bangunan di tanah; nonaktifkan untuk *tile course*, *ridge collar*, dan *trim* kecil.

- **Vegetasi (Foliage):**
  - `ExpansionVillage.luau:294-375`: **sudah baik** — *frond* kelapa, daun pisang, kanopi mangga, dan patch sawah memakai `CanCollide = false` & `CastShadow = false`.
  - `NeighborhoodBuilder.luau:973-1109`: beban terbesar vegetasi ada di sini. `makeBananaCluster` membuat 5 daun × 2 part = 10 part/batang; `makeOrnamentalPalm` membuat ~28 part/palem (16 *frond*, 10 *trunk/ring*, 1 *crownshaft*, 1 *planter*). Mayoritas `CanCollide = false`, **tetapi seluruhnya `CastShadow = true`, `CanQuery = true`, `CanTouch = true`**.

- **Pagar (Fences):**
  - `ExteriorBuilder.luau:1582-1587`: setiap daun gerbang memiliki `barCount = 11` jeruji × 2 part (`Bar_` + `Tip_`) = **22 part/daun gerbang** dengan `leafPart(..., true)` (`CanCollide = true`, `CastShadow = true`). Ujung tombak kecil dan jeruji tipis sebaiknya `CanCollide = false` (cukup 1 *invisible collision box* per daun gerbang) dan `CastShadow = false`.
  - `ExpansionVillage.luau`: pagar halaman depan (`FrontFenceL`, `FrontFenceR`) hanya 2 box sederhana per rumah (efisien).

- **Pencahayaan (Sudah baik):**
  - `InteriorBuilder.luau:105-110`: `PointLight` sudah menyetel `light.Shadows = false` — pertahankan agar tidak membebani GPU mobile.
  - `NeighborhoodBuilder.luau:5206-5255`: memakai `Lighting.GlobalShadows = true`, `ShadowSoftness = 0.25`, `Atmosphere`, `ColorCorrectionEffect`, dan `BloomEffect`.

---

## 3. Estimasi Jumlah Part (Core Map vs Expansion)

### Core Map (`SDNCimponMap` — 25 zona di `data/map/sdn_cimpon_denah.json`)

| Modul | Dasar Estimasi Kode | Estimasi Part |
| --- | --- | ---: |
| `NeighborhoodBuilder.luau` | 164 call-site, 70 `for` + 3 `while` (vegetasi, pagar baluster, genteng, grout, jalan) | ~1.200 – 1.800 |
| `SchoolBuilder.luau` | 159 call-site, 42 `for` + 7 `while`, 6 tangga, 1 ramp, 8 sign (atap & batten genteng) | ~900 – 1.400 |
| `InteriorBuilder.luau` | 102 call-site, 42 `for` + 1 `while`, 12 sign (perabot 6 kelas, kipas, lampu) | ~700 – 1.100 |
| `ExteriorBuilder.luau` | 99 call-site, 23 `for`, 2 ramp, 2 sign (gerbang berjeruji, pagar utara/selatan, halaman) | ~450 – 700 |
| `PropBuilder.luau` | 88 call-site, 20 `for`, 4 sign (properti lapangan, parkir, pot, papan) | ~350 – 550 |
| **Subtotal Core Map** | | **~3.600 – 5.550** |

### Expansion (`DusunCimponExpansion` — 28 zona di `data/map/dusun_cimpon_expanded.json`)

| Modul | Dasar Estimasi Kode | Estimasi Part |
| --- | --- | ---: |
| `ExpansionBuilder.luau` | Jalan selatan, pertigaan timur, 3 gang, parit, tiang listrik + kabel | ~55 – 75 |
| `ExpansionShops.luau` | `TokoMbakSati` (~45–55) + `WarungPojokCimpon` (~40–50, rib kanopi `for i = -3, 3`) | ~90 – 110 |
| `ExpansionLandmarks.luau` | 33 call-site, 4 sign, 2 gable roof, 3 window, 4 `for` (`NanaPancing`, `PosRonda`, dsb.) | ~100 – 140 |
| `ExpansionVillage.luau` | **18 `rumah_warga` × ~10 part** (~180) + `sawah_timur_selatan` (~45–55) | ~225 – 240 |
| **Subtotal Expansion** | | **~470 – 565** |

### Total Keseluruhan
- **Grand Total (estimasi):** **`~4.070 – 6.115` BasePart** (Core ~88–91%, Expansion ~9–12%).
- Jumlah ini masih sangat layak untuk **60 FPS mobile**, **asalkan** `CastShadow`, `CanQuery`/`CanTouch`, dan `StreamingEnabled` dibereskan.

---

## 4. Kesiapan `StreamingEnabled` & Panduan `ModelStreamingMode` (Target 60 FPS Mobile)

### Kondisi Saat Ini
1. **`NeighborhoodBuilder.luau:5257-5259`** memanggil `Workspace.StreamingEnabled = true` di dalam `pcall(...)`. Di Roblox, properti ini tidak dapat diubah dari script saat runtime, sehingga **tidak berpengaruh** di server produksi.
2. `Config.luau:37-38` sudah mendefinisikan:
   - `STREAMING_MIN_RADIUS_M = 48` (**~171 studs**)
   - `STREAMING_TARGET_RADIUS_M = 110` (**~393 studs**)
   Namun kedua konstanta ini **belum dirujuk di file mana pun**.
3. Belum ada `Model.ModelStreamingMode` yang ditetapkan di `MapBuilder` (semua `Model` memakai default `Enum.ModelStreamingMode.Default`).

### Rekomendasi Konfigurasi di Roblox Studio (`Workspace` Properties)
- `StreamingEnabled`: **`true`** (wajib diaktifkan manual di Studio).
- `StreamingMinRadius`: **`160` – `192` studs** (sejalan dengan `48 m ≈ 171 studs`).
- `StreamingTargetRadius`: **`384` – `448` studs** (sejalan dengan `110 m ≈ 393 studs`; mencakup hampir seluruh sekolah dari tengah halaman tanpa memuat seluruh desa sekaligus).
- `StreamingIntegrityMode`: **`MinimumRadiusPause`** (atau `PauseOutsideLoadedArea` untuk mencegah pemain jatuh ke area yang belum dimuat pada perangkat low-end).
- `StreamOutBehavior`: **`Opportunistic`** (menghemat RAM di perangkat mobile 2–3 GB).

### Panduan `ModelStreamingMode` per Kelompok Model
- **JANGAN** menyetel `Persistent` pada folder/model besar (`SDNCimponMap`, `Neighborhood`, `SchoolBuildings`) karena akan membatalkan manfaat streaming.
- **`Atomic`:** gunakan hanya untuk model **kecil yang tidak boleh muncul terpotong**:
  - `TokoMbakSati`, `WarungPojokCimpon`, `NanaPancing`, `PosRonda`
  - Tiap rumah di `RumahWargaTimur` (~10 part/rumah)
  - Model properti interaktif kecil (mis. rak, meja ujian, bangku, gerbang)
- **`Persistent`:** hanya jika ada objek *spawn* atau titik acuan wajib selalu ada di klien (mis. *SpawnLocation* / platform lantai spawn saja; idealnya **0** bangunan besar).
- **`Default`:** gunakan untuk struktur luas seperti jalan, sawah, pagar panjang, dan bangunan sekolah besar yang sudah disusun per zona agar klien dapat memuat bagian terdekat secara bertahap.

---

## 5. Ranking Optimasi Konkret (Untuk Diterapkan & Diverifikasi di Roblox Studio Windows)

| Prioritas | Optimasi | Target File / Lokasi | Perkiraan Dampak | Risiko |
| --- | --- | --- | --- | --- |
| **P0** | Aktifkan `Workspace.StreamingEnabled = true` di **Studio Properties** (hapus `pcall` runtime di `NeighborhoodBuilder.luau:5258` agar tidak menyesatkan) + setel `StreamingMinRadius = 172`, `StreamingTargetRadius = 392`, `StreamOutBehavior = Opportunistic`. | Roblox Studio `Workspace` & `NeighborhoodBuilder.luau:5258` | Tinggi (RAM & *draw time* awal di mobile) | Rendah — pastikan lantai spawn & *SpawnLocation* selalu termuat |
| **P0** | Perbarui `MapUtils.makePart` & `MapUtils.makeBoxM` agar otomatis menyetel `CanTouch = false`, `CanQuery = false`, dan `CastShadow = false` **saat `canCollide == false`** (atau tambahkan opsi eksplisit *shadow/query*). Ini otomatis membersihkan ribuan part dekoratif (jendela, daun, batten genteng, baluster, rib kanopi) dalam **satu perubahan terpusat**. | `src/server/MapBuilder/MapUtils.luau` | Sangat tinggi (GPU *shadow map* + physics broadphase/touch overhead) | Rendah — cek hanya *part* non-kolisi yang butuh raycast/Touch (mis. `ProximityPrompt` tetap jalan di `BasePart` dengan `CanQuery = false` karena berbasis jarak) |
| **P1** | Nonaktifkan `CanCollide = false` dan `CastShadow = false` pada `Slope*` atap yang tidak dapat diakses pemain (`SchoolBuilder`, `ExpansionShops`, `ExpansionLandmarks`) dan ganti *collision* jeruji gerbang (`ExteriorBuilder.luau:1582-1587`, 22 part/daun) dengan 1 *hitbox* tak terlihat per daun gerbang. | `MapUtils.makeGableRoof`, `ExteriorBuilder.luau:1582` | Sedang (mengurangi *collision mesh* & *shadow caster*) | Rendah |
| **P1** | Terapkan `CastShadow = false` pada seluruh vegetasi `NeighborhoodBuilder.luau` (terutama `makeBananaCluster` L973 dan `makeOrnamentalPalm` L1081 yang ~28 part/palem). Opsional: turunkan `frondCount` palem dari 8 menjadi 5–6 jika FPS drop di mobile low-end. | `NeighborhoodBuilder.luau:973-1109` | Tinggi pada GPU mobile saat melihat ke halaman/tetangga | Rendah (visual daun tetap sama, bayangan jauh lebih bersih) |
| **P2** | Setel `ModelStreamingMode = Enum.ModelStreamingMode.Atomic` pada model rumah ekspansi, toko, dan landmark (`ExpansionVillage`, `ExpansionShops`, `ExpansionLandmarks`). | Modul `Expansion*.luau` | Sedang (mencegah rumah/warung muncul setengah saat *stream-in*) | Sangat rendah |
| **P3** | Audit efek pasca-proses `BloomEffect` & `Atmosphere` di perangkat mobile *low-end*; jika perlu, turunkan `Bloom.Size` atau matikan *bloom* hanya untuk kualitas grafis rendah. | `NeighborhoodBuilder.luau:5226-5255` | Rendah–Sedang (fill-rate GPU mobile) | Rendah |

### Checklist Verifikasi di Roblox Studio (Windows)
1. **Hitung part aktual:** jalankan di Command Bar saat *Play* / setelah `MapBuilder.buildAll()`:
   ```lua
   local root = workspace:WaitForChild("SDNCimponMap")
   local total, shadow, collide, query = 0, 0, 0, 0
   for _, d in root:GetDescendants() do
       if d:IsA("BasePart") then
           total += 1
           if d.CastShadow then shadow += 1 end
           if d.CanCollide then collide += 1 end
           if d.CanQuery then query += 1 end
       end
   end
   print(("Parts=%d CastShadow=%d CanCollide=%d CanQuery=%d"):format(total, shadow, collide, query))
   ```
   Bandingkan sebelum dan sesudah penerapan P0/P1.
2. **Uji `StreamingEnabled`:** buka **Test → Device** (profil mobile, mis. Samsung/iPhone layar kecil), aktifkan **View → Stats → Streaming** dan **Network**, lalu berjalan dari Gerbang Utama → Kelas 1–6 → Pertigaan Cimpon Timur → Sawah Timur Selatan. Pastikan tidak ada *gap*/lantai hilang atau *rubber-banding*.
3. **Uji 60 FPS & Shadow Budget:** buka **MicroProfiler** (`Ctrl+F6` di Studio Play) dan **Stats → Render / Physics**. Targetkan total *frame time* ≤ `16.6 ms` di Device Emulator dan pantau `Scene/Shadows` serta `Physics/Broadphase`.
4. **Pastikan `ProximityPrompt` & klik pintu/ujian tidak terganggu:** uji masuk ruang kelas dan buka UI ujian setelah `CanQuery = false` diterapkan pada *part* non-kolisi.
