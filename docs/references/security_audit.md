# Audit Keamanan & Anti-Cheat (SA-2) — Simulasi Ujian SD

**Status**: FINAL (Phase 10)  
**Cakupan (read-only)**:
- [`default.project.json`](file:///c:/Users/Administrator/Documents/ad/simulasi_ujian_sd/default.project.json)
- [`src/shared/Remotes.luau`](file:///c:/Users/Administrator/Documents/ad/simulasi_ujian_sd/src/shared/Remotes.luau)
- [`src/server/Services/ExamService.luau`](file:///c:/Users/Administrator/Documents/ad/simulasi_ujian_sd/src/server/Services/ExamService.luau)
- [`src/server/Services/ReportService.luau`](file:///c:/Users/Administrator/Documents/ad/simulasi_ujian_sd/src/server/Services/ReportService.luau)
- [`src/server/Services/LeaderboardService.luau`](file:///c:/Users/Administrator/Documents/ad/simulasi_ujian_sd/src/server/Services/LeaderboardService.luau)

> Catatan: Audit ini bersifat read-only. Tidak ada file `.luau` yang dimodifikasi.

---

## Ringkasan Eksekutif

| Area Audit | Status | Catatan Singkat |
|---|---|---|
| Isolasi server-only `QuestionsData` | **PASS** | Disimpan di `ServerStorage`, `correct_index` & `explanation` tidak pernah dikirim sebelum submit. |
| Validasi argumen & tipe Remote | **PASS** | Semua input Remote divalidasi tipe, rentang, enum, dan kepemilikan sesi. |
| Rate-limiting / cooldown | **PERLU PERBAIKAN** | Cooldown ada di layer DataStore (`ReportService`, `LeaderboardService`), tetapi belum ada di handler `RemoteFunction`. |
| Error handling `DataStoreService` / `OrderedDataStore` | **PASS** | Semua panggilan terbungkus `pcall` dengan retry/fallback in-memory yang aman. |
| Penegakan batas waktu ujian server-side | **PERLU PERBAIKAN** | `session.endsAt` dihitung tetapi tidak dicek saat `submitExam`. |

---

## 1. Isolasi Server-Only `QuestionsData`

- **Lokasi penyimpanan**: `default.project.json` (L22–L28) memetakan `data/questions` ke `ServerStorage.QuestionsData`, sehingga bank soal tidak pernah direplikasi ke klien. `ExamService.luau` (L12, L438) membaca folder tersebut hanya dari `ServerStorage`.
- **Katalog ujian**: `ExamService.getCatalog` (L515–L544) hanya mengembalikan metadata paket (`packId`, `grade`, `semester`, `subject`, `subjectLabel`, `examType`, `examTypeLabel`, `title`, `questionCount`, `durationMinutes`, `quickQuestionCount`, `quickDurationMinutes`).
- **Saat ujian dimulai (`startExam`)**:
  - `sessionItems` di server menyimpan `correctIndex` dan `explanation` dalam `activeSessions[player.UserId]` (L623–L629).
  - `clientQuestions` yang dikirim ke klien hanya berisi `id`, `question`, `options` (hasil `table.clone` setelah shuffle opsional), `topic`, `difficulty`, `imageUrl`, `imageRef`, `imageAlt` (L632–L643).
- **Saat ujian dikumpulkan (`submitExam`)**:
  - `session.submitted = true` dan `activeSessions[player.UserId] = nil` dieksekusi sebelum memanggil `reportServiceRef.recordExamResult` (L723–L725), mencegah double-submit dan race condition.
  - `correctIndex` dan `explanation` baru dikembalikan dalam `result.review` setelah sesi selesai dinilai di server (L739–L747).

**Kesimpulan**: Aman. Tidak ada kebocoran kunci jawaban maupun pembahasan ke klien sebelum submit.

---

## 2. Validasi Argumen & Tipe Remote

- **`Remotes.luau`**:
  - `ensureAll()` memverifikasi `assert(RunService:IsServer(), ...)` (L78).
  - `waitForAll()` memverifikasi `assert(RunService:IsClient(), ...)` (L93).
  - Objek module dibekukan dengan `table.freeze(Remotes)` (L119).
  - Remote yang diekspos: 5 `RemoteFunction` (`GetExamCatalog`, `StartExam`, `SubmitExam`, `GetReport`, `SavePreferences`) dan 1 `RemoteEvent` (`ExamNotice`, server → client).
- **`GetExamCatalog`** (`ExamService.luau` L846–L851, L517): memeriksa `typeof(gradeFilter) == "number"` dan `isIntegerInRange(gradeFilter, Config.MIN_GRADE, Config.MAX_GRADE)`.
- **`StartExam`** (`ExamService.luau` L546–L582): memeriksa `typeof(req) == "table"`, `grade` (integer 1–6), `semester` (integer 1–2), `subject` (string non-kosong), `examType` (`"sts" | "sas" | "aspd_tka"`), pembatasan `aspd_tka` khusus kelas 6, dan `mode` (`"quick" | "real"`).
- **`SubmitExam`** (`ExamService.luau` L697–L745): memeriksa `sessionId` string non-kosong, kepemilikan sesi (`session.player == player and session.sessionId == sessionId`), status `session.submitted`, `typeof(answers) == "table"` bila tidak `nil`, dan setiap jawaban divalidasi dengan `isIntegerInRange(rawSelected, 1, #item.options)`. Key tambahan di luar `session.items` diabaikan saat penilaian.
- **`GetReport`** (`ReportService.luau` L800–L802): mengabaikan argumen klien dan mengembalikan salinan dalam (`deepCopySaveData`) milik `player` pemanggil.
- **`SavePreferences`** (`ReportService.luau` L698–L712): memeriksa `type(prefs) == "table"`, memvalidasi angka finite, serta melakukan `math.clamp` pada `audioVolume` (`0..1`) dan `textScale` (`0.85..1.35`).
- **`LeaderboardService`** (`LeaderboardService.luau`): tidak terhubung langsung ke Remote klien. Validasi internal mencakup angka finite untuk `userId`/`score`, `grade` (1–6), `limit` (`0..100`), dan pemangkasan `displayName` hingga maksimal 64 karakter.

---

## 3. Proteksi Rate-Limiting / Cooldown

- **`LeaderboardService.luau`**:
  - Cooldown tulis `OrderedDataStore`: `DATASTORE_WRITE_COOLDOWN_SECONDS = 5` per `userId:grade` (`lastWriteAt`, L18, L260–L266).
  - Cache baca `OrderedDataStore`: `DATASTORE_READ_CACHE_TTL_SECONDS = 15` per `grade` (`remoteCache`, L19, L148–L152).
- **`ReportService.luau`**:
  - Throttle simpan DataStore: `SAVE_THROTTLE_SECONDS = 8` per `userId` (`lastSaveAt`, L40, L444–L451), dengan `scheduleDeferredFlush` dan guard konkurensi `saving[userId]` (L438–L441).
  - Retry backoff linear: `MAX_RETRIES = 3`, `RETRY_BASE_DELAY = 0.4` detik (L38–L39, L126–L141).
- **`ExamService.luau` & handler Remote di `ReportService.luau`**:
  - **Belum ada cooldown per-player** pada `GetExamCatalog`, `StartExam`, `SubmitExam`, `GetReport`, maupun `SavePreferences`.

---

## 4. Penanganan Error `DataStoreService` / `OrderedDataStore` & Fallback

- **`ReportService.luau`**:
  - `DataStoreService:GetDataStore` dibungkus `pcall` (L106–L108).
  - `GetAsync` dan `UpdateAsync` melalui `retryAsync` berbasis `pcall` dengan fallback otomatis ke mode in-memory jika API tidak aktif / belum publish / HTTP 403 (`isApiAccessDisabledError`, L84–L94).
  - `onPlayerRemoving` dan `onBindToClose` menunggu save yang sedang berjalan hingga `BIND_TO_CLOSE_TIMEOUT = 15` detik dan memaksa flush data `dirty` (L714–L754).
  - Semua data yang dimuat disanitasi (`sanitizeSaveData`, `sanitizeBestScore`, `sanitizeTopicStats`) dan digabung secara aman saat `UpdateAsync` (`mergeSaveData`, `mergeTopicStats`).
- **`LeaderboardService.luau`**:
  - `GetOrderedDataStore` (L116–L118), `GetSortedAsync` (L154), `GetCurrentPage` (L166), dan `UpdateAsync` (L270) semuanya dibungkus `pcall` dengan fallback in-memory saat API dinonaktifkan/403.
  - `UpdateAsync` mempertahankan skor integer tertinggi (`if oldValue >= integerScore then return nil`, L272–L278).

---

## 5. Temuan Celah Keamanan & Rekomendasi Perbaikan

1. **[Sedang] Batas waktu ujian (`endsAt`) tidak ditegakkan di `ExamService.submitExam`**
   - *Bukti*: `ExamService.luau` menghitung `endsAt = startedAt + durationSeconds` (L650), tetapi `submitExam` (L697–L763) tidak memeriksa `os.time() > session.endsAt`. Klien yang dimodifikasi dapat menunda submit melewati batas waktu ujian.
   - *Rekomendasi*: Tambahkan pengecekan `if os.time() > session.endsAt + GRACE_SECONDS` (mis. grace 10–15 detik untuk latensi jaringan) di `submitExam`. Pilih kebijakan jelas: tolak submit atau tandai `timedOut` tanpa mencatat skor penuh/leaderboard.

2. **[Sedang] Tidak ada rate-limit per-player pada `RemoteFunction`**
   - *Bukti*: `ExamService.luau` (L846–L863) dan `ReportService.luau` (L800–L806) menerima invoke tanpa batas frekuensi. Spam `StartExam` dapat berulang kali mengalokasikan tabel soal, melakukan Fisher-Yates shuffle, memanggil `HttpService:GenerateGUID`, dan mengirim `ExamNotice`.
   - *Rekomendasi*: Tambahkan cooldown per-player ringan di handler Remote (mis. `0.5–1.0s` untuk `StartExam`/`SubmitExam`, `0.25–0.5s` untuk `GetExamCatalog`/`GetReport`/`SavePreferences`) dan bersihkan state cooldown pada `Players.PlayerRemoving`.

3. **[Rendah] Skor baru dapat terlewat dari `OrderedDataStore` akibat cooldown tulis tanpa deferred flush**
   - *Bukti*: `LeaderboardService.luau` (L260–L266) langsung `return` jika selisih waktu dari tulis sebelumnya `< 5` detik, sehingga skor baru hanya tersimpan di `memoryEntries` dan tidak masuk ke `OrderedDataStore` sampai skor yang lebih tinggi dicetak lagi.
   - *Rekomendasi*: Jadwalkan flush tertunda (pola serupa `ReportService.scheduleDeferredFlush`) alih-alih menghentikan penulisan begitu saja.

4. **[Rendah] Entri `lastWriteAt` di `LeaderboardService` tidak dibersihkan saat pemain keluar**
   - *Bukti*: `LeaderboardService.luau` (L28) menyimpan key `userId:grade` tanpa listener `Players.PlayerRemoving`.
   - *Rekomendasi*: Bersihkan entri pemain dari `lastWriteAt` pada `Players.PlayerRemoving` agar memori tidak terus bertumbuh pada server berumur panjang.

---

## Ringkasan Verifikasi

- Tidak ada file `.luau` yang diubah (audit read-only).
- Seluruh temuan merujuk langsung pada baris kode aktual dari file sumber yang diaudit.
- Belum diverifikasi secara runtime di Roblox Studio maupun live server (di luar cakupan audit statis ini).
