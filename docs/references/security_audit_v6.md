# Audit Keamanan v6 — Batch v2 Phase 10 (Final)

Tanggal: 2026-12-30  
Cakupan (read-only):
- `src/server/Services/LeaderboardService.luau`
- `src/server/Services/VehicleService.luau`
- `src/server/Services/DailyChallengeService.luau`
- `src/server/Services/ExamService.luau`

Status umum: **Siap untuk uji rilis publik** dengan beberapa rekomendasi minor di bagian akhir.

---

## 1. Rate-Limit Guards

| Layanan | Status | Detail |
| --- | --- | --- |
| `ExamService.luau` | ✅ Baik | `checkCooldown(player)` (`EXAM_REMOTE_COOLDOWN_SECONDS = 0.4`) aktif pada `startExam` dan `submitExam` menggunakan `os.clock()` per `UserId`. |
| `LeaderboardService.luau` | ✅ Baik | Cooldown tulis `DATASTORE_WRITE_COOLDOWN_SECONDS = 5` per `userId:grade` (`lastWriteAt`) dan cache baca `DATASTORE_READ_CACHE_TTL_SECONDS = 15` (`remoteCache[grade]`) untuk menahan lonjakan kuota DataStore. Tidak mengekspos remote langsung ke klien. |
| `DailyChallengeService.luau` | ⚠️ Internal | Tidak memiliki rate-limit internal pada `getState`/`recordCompletion`; bergantung pada pemanggil server. `loadedUsers[userId]` mencegah `GetAsync` berulang dalam satu sesi. |
| `VehicleService.luau` | ✅ Baik | Tidak mengekspos RemoteEvent/RemoteFunction ke klien. `MountPrompt.Enabled` dimatikan saat kursi terisi, kepemilikan fisika dikunci ke server (`SetNetworkOwner(nil)`), dan loop `Heartbeat` otomatis diputus saat tidak ada kendaraan aktif. |

Catatan kecil: `ExamService` belum memasang `checkCooldown(player)` pada `GetExamCatalog.OnServerInvoke` (risiko rendah karena hanya membaca katalog di memori).

---

## 2. Cleanup `PlayerRemoving`

| Layanan | Status | Detail |
| --- | --- | --- |
| `ExamService.luau` | ✅ Baik | Terdaftar sekali (`playerRemovingConnected`); membersihkan `activeSessions[player.UserId]` dan `lastCallAt[player.UserId]`. |
| `DailyChallengeService.luau` | ✅ Baik | Terdaftar sekali (`removingConn`); membersihkan `records[userId]` dan `loadedUsers[userId]`. |
| `VehicleService.luau` | ⚠️ Sebagian | Membersihkan `state.occupant = nil`, **tetapi** koneksi `Players.PlayerRemoving` diletakkan setelah `if not root then ... return end` sehingga terlewat jika `SDNCimponMap` belum ada saat `init()`. |
| `LeaderboardService.luau` | ⚠️ Minor | Tidak ada listener `PlayerRemoving`. `memoryEntries` memang dipertahankan untuk fallback in-memory, tetapi kunci `lastWriteAt["userId:grade"]` dapat menumpuk perlahan di server berumur panjang. |

---

## 3. Fallback `pcall` untuk `DataStoreService`

| Layanan | Status | Detail |
| --- | --- | --- |
| `LeaderboardService.luau` | ✅ Baik | `GetOrderedDataStore`, `GetSortedAsync`, `GetCurrentPage`, dan `UpdateAsync` seluruhnya dibungkus `pcall`. Error akses API/Studio/unpublished/403 mengaktifkan `useMemoryFallback` dengan satu `warn`. Error baca transien jatuh kembali ke `remoteCache` atau `{}`. Skor dibulatkan ke integer sesuai syarat `OrderedDataStore`. |
| `DailyChallengeService.luau` | ✅ Baik | `GetDataStore`, `GetAsync`, dan `SetAsync` seluruhnya dibungkus `pcall` dengan deteksi error API dan fallback in-memory (`warn` sekali). Data hasil load disanitasi via `sanitizeRecord` (validasi format tanggal `YYYY-MM-DD`, `streak >= 0`, skor finite 0–100). |
| `ExamService.luau` | ✅ Baik (n/a) | Tidak memanggil `DataStoreService` langsung; `require(mod)` dan `reportServiceRef.recordExamResult` dibungkus `pcall`. |
| `VehicleService.luau` | ✅ Baik (n/a) | Tidak memakai DataStore; `chassisInst:SetNetworkOwner(nil)` dibungkus `pcall`. |

---

## 4. Isolasi `correct_index` di Server

- `ExamService.luau`: ✅ **Aman**.
  - Bank soal dimuat dari `ServerStorage.QuestionsData` (tidak direplikasi ke klien).
  - `correct_index` (0-based di paket) divalidasi lalu dikonversi ke 1-based di server.
  - Saat `startExam`, pengacakan opsi (`shuffleOptions`) dan pemetaan ulang `correctIndex` hanya disimpan di `sessionItems` server.
  - Payload `clientQuestions` hanya mengirim `id`, `question`, `options`, `topic`, `difficulty`, `imageUrl`, `imageRef`, dan `imageAlt` — tanpa `correct_index` maupun `explanation`.
  - Penilaian berjalan sepenuhnya di server pada `submitExam` dengan validasi indeks integer `1..#options`.
  - Anti double-submit: `session.submitted = true` dan `activeSessions[player.UserId] = nil` dijalankan **sebelum** memanggil `recordExamResult` yang berpotensi yield.
  - `correctIndex` dan `explanation` baru dikembalikan di `review` setelah ujian dikumpulkan.
- `LeaderboardService.luau`, `DailyChallengeService.luau`, dan `VehicleService.luau` tidak menyentuh atau mengirim `correct_index`.

---

## 5. Rekomendasi Minor Sebelum Live Public Launch

1. **`VehicleService.luau` — Pindahkan listener `PlayerRemoving` sebelum early `return`**: pastikan cleanup tetap terdaftar meskipun `SDNCimponMap` baru tersedia secara asinkron.
2. **`LeaderboardService.luau` — Bersihkan `lastWriteAt` saat `PlayerRemoving`**: hapus entri `userId:grade` milik pemain yang keluar agar tabel tidak terus tumbuh di server yang berjalan lama. Pertimbangkan juga perilaku saat `submitScore` terkena cooldown 5 detik (skor baru masuk memori tetapi tidak diantrekan ulang ke DataStore).
3. **`ExamService.luau` — Hardening ringan**:
   - Tambahkan `checkCooldown(player)` pada `GetExamCatalog.OnServerInvoke`.
   - Pertimbangkan validasi batas waktu `endsAt` (dengan toleransi latensi beberapa detik) di `submitExam` jika ingin menutup celah pengerjaan melewati durasi resmi.
4. **`DailyChallengeService.luau` — Konsistensi lintas server**: gunakan `UpdateAsync` (atau lewati `SetAsync` bila tidak ada perubahan bermakna) pada `persistRecord` untuk mencegah overwrite bila pemain berpindah server dengan cepat.
5. **Verifikasi rilis**: pastikan place sudah dipublikasikan dan layanan DataStore aktif di environment live agar `LeaderboardService` dan `DailyChallengeService` tidak berjalan pada mode memory fallback.
