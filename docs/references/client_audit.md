# Audit Klien: Memori, INP, & Responsivitas (SA-3 — Fase 10 Final)

Lingkup audit (read-only): `src/client/ExamUI.luau`, `src/client/ReportUI.luau`, `src/client/AudioController.luau`, `src/client/init.client.luau`, dan referensi `src/shared/AssetIds.luau`.

## Ringkasan Eksekutif

| Aspek | Status | Temuan Utama |
| :--- | :--- | :--- |
| Cleanup Koneksi Event | **Baik (2 catatan minor)** | `inputBeganConn` punya guard `gui.Destroying`; `ReportUI` belum mengikat `cleanupConnections` ke `gui.Destroying`; `cameraViewportConn`/`currentCameraConn` di `ExamUI` tidak dilepas saat `Destroying`. |
| Beban UI / `BlurEffect` | **Lulus** | Nol `BlurEffect`, `ViewportFrame`, atau `RenderStepped`. Hanya 2 tween ringan + 1 loop `Heartbeat` kipas. |
| Ukuran Target Sentuh (`>= 44px`) | **Perlu Perbaikan Minor** | Mayoritas tombol `>= 44px`, tetapi `Nav_*` (`44×42px`), `ConfirmYes` (`120×40px`), dan `ConfirmCancel` (`72×40px`) sedikit di bawah 44px. |
| Fallback Gambar & Audio (`AssetIds = ""`) | **Lulus (catatan mismatch key)** | Seluruh aset kosong ditangani aman tanpa error/broken image. Ditemukan ketidakcocokan nama key antara `AudioController.luau` dan `AssetIds.luau`. |
| Responsif Mobile & Shortcut PC | **Baik** | Layout adaptif 1–3 kolom + `UIScale` di layar kecil; shortcut PC (`1–4`/`A–D`, `←`/`→`, `R`) aman dengan guard fokus `TextBox`. |

---

## 1. Pembersihan Koneksi Event & Risiko Memori

### `src/client/ExamUI.luau`
- **Guard `Destroying` baik:** `guiDestroyingConn` (`L2767–L2773`) memutus `inputBeganConn` (`UserInputService.InputBegan`) saat `ScreenGui` dihancurkan, dan memutus koneksi lama sebelum rebind di `ensureGui()` (`L2758–L2765`).
- **Koneksi kamera:** `cameraViewportConn` (`L366–L370`) dan `currentCameraConn` (`L2751–L2756`) selalu diputus sebelum rebind, **tetapi** belum ikut diputus di dalam handler `gui.Destroying`.
- **Loop timer & notifikasi:** Menggunakan generation counter (`timerGeneration`, `toastGeneration`, `proctorGeneration`) sehingga coroutine `task.spawn`/`task.delay` lama berhenti otomatis tanpa akumulasi.
- **Tombol dinamis:** `btn.Activated` pada opsi soal (`L875`) dan strip navigasi (`L952`) otomatis dibersihkan engine saat parent `GuiObject` di-`Destroy()`.

### `src/client/ReportUI.luau`
- **Daftar koneksi terpusat:** `connections: { RBXScriptConnection }` (`L143`) menampung `UserInputService.InputChanged` (`L1728`), `UserInputService.InputEnded` (`L1742`), `stickersScroll.AbsoluteSize` (`L1538`), dan `optionsGrid.AbsoluteSize` (`L1838`).
- `cleanupConnections()` (`L2117–L2122`) dipanggil di `ReportUI.init()` (`L2135`).
- **Gap minor:** Belum ada `gui.Destroying:Connect(cleanupConnections)`. Jika `ReportUI` `ScreenGui` dihapus di luar `init()`, listener `InputChanged`/`InputEnded` global tetap hidup sampai `init()` dipanggil ulang. (Risiko rendah karena `ResetOnSpawn = false` dan hanya satu instance.)

### `src/client/AudioController.luau`
- Tidak mendaftarkan koneksi event (`RBXScriptConnection`). Cache `ambientSounds` dan `sfxSounds` mengecek `cached.Parent ~= nil` sebelum membuat ulang instance `Sound`.

### `src/client/init.client.luau`
- `remotes.ExamNotice.OnClientEvent` (`L269`) dan `ProximityPromptService.PromptTriggered` (`L278`) adalah listener singleton sepanjang sesi klien (normal).
- `player.CharacterAdded` (`L352`) memanggil `watchCharacter` yang mengikat `hum.Seated` (`L342`); koneksi `Humanoid` otomatis dibersihkan saat karakter respawn.
- `RunService.Heartbeat` (`L369`) hanya satu loop ringan untuk memutar `CeilingFanBlade` (dengan guard `if blade.Parent then`). Tidak ada disconnect jika `SDNCimponMap` dihapus dinamis.
- Tween toast `InfoToastPill` membatalkan tween lama via `activeFadeTween:Cancel()` (`L151–L154`) sebelum membuat yang baru.

---

## 2. Verifikasi Nol `BlurEffect` & Beban INP UI

- **Nol `BlurEffect`:** Pencarian di keempat file klien tidak menemukan `BlurEffect`, `DepthOfFieldEffect`, `ColorCorrectionEffect`, `ViewportFrame`, maupun `RenderStepped`.
- **Backdrop ringan:** `ExamUI.luau` (`L2714–L2723`) dan `ReportUI.luau` (`L1930–L1940`) memakai backdrop solid semi-transparan (`BackgroundTransparency = 0.45` / `0.42`).
- **Animasi minimal:** `TweenService` hanya dipakai pada `sessionProgressBarFill` (`0.2s`, `ExamUI.luau:L646`) dan fade `InfoToastPill` (`0.35s`, `init.client.luau:L163`).
- **Catatan INP minor (tidak kritis):**
  - `ReportUI.open()` (`L2195–L2199`) memanggil `renderReportTab()`, `renderStatsTab()`, dan `renderStickersTab()` sekaligus, lalu `setActiveTab(targetTab)` merender ulang tab aktif sekali lagi.
  - `ExamUI.renderCurrentQuestion()` (`L786–L883`) menghancurkan dan membangun ulang seluruh tombol opsi setiap kali pemain memilih jawaban, padahal yang berubah hanya highlight pilihan.

---

## 3. Audit Ukuran Target Sentuh (`>= 44px`)

### Lolos (`>= 44px`)
- **`ExamUI.luau`:** `ReportButton` (`72×44`), `CloseButton` picker/result (`72×44`), `Semester_*` (`h=48`), `ExamType_*` (`h=48/54`), `Subject_*` (`h=60`), `Mode_*` (`h=66`), `StartExamButton` (`h=48`), `Option_*` (`MinSize.Y=50`), `PrevButton`/`FlagButton`/`NextButton`/`SubmitButton` (`h=48`), `RetryButton`/`PickOtherButton`/`CloseFooterButton` (`h=48`), `DismissProctor` (`56×44`).
- **`ReportUI.luau`:** Menggunakan konstanta `MIN_TOUCH_SIZE = 44` (`L28`) pada `RaporButton` (`98×44`), `SettingsButton` (`44×44`), `Grade_*` pills (`76×44`/`68×44`), `VolumeMinus`/`VolumePlus` (`44×44`), `VolumeTrack` (`h=44`), `Scale_*` (`h=46`), `SaveSettingsButton` (`h=48`), `CloseButton` (`64×44`), dan `Tab_*` (`h=46`). *(Elemen `Knob` `24×24` hanya visual; area sentuh sebenarnya adalah `VolumeTrack` `h=44`.)*

### Sedikit di Bawah `44px`
| File & Baris | Komponen | Ukuran Saat Ini | Selisih |
| :--- | :--- | :--- | :--- |
| `src/client/ExamUI.luau:L937` | `Nav_*` (nomor soal) | `44 × 42 px` | Tinggi `-2px` |
| `src/client/ExamUI.luau:L1976` | `ConfirmYes` | `120 × 40 px` | Tinggi `-4px` |
| `src/client/ExamUI.luau:L1992` | `ConfirmCancel` | `72 × 40 px` | Tinggi `-4px` |

---

## 4. Fallback Gambar & Audio (`AssetIds = ""`)

Seluruh entri di `src/shared/AssetIds.luau` (9 Audio, 31 Images, 6 Models) saat ini bernilai `""`.

- **Gambar (`ExamUI.luau:L741–L779`):** Memvalidasi prefix `"rbxassetid://"` dan panjang `> 13` untuk `imageRef` dan `imageUrl`. Jika kosong/belum diunggah, `sessionImageFrame.Visible = false`, `Image = ""`, dan fallback teks `"[Ilustrasi: <imageAlt>]"` ditampilkan bila `imageAlt` tersedia. Aman dari kotak gambar rusak.
- **Audio (`AudioController.luau:L60–L69, L94–L97`):** `getValidAssetId()` melakukan trim dan mencocokkan pola `^rbxassetid://%d+$`. Jika tidak valid/kosong, `getOrCreateSound()` mengembalikan `nil` tanpa membuat instance `Sound` dan tanpa memanggil `:Play()`.
- **Temuan Mismatch Key `AssetIds.Audio` (perlu disamakan sebelum rilis aset):**
  - `AudioController.luau` mereferensikan `bird_morning`, `ceiling_fan`, `distant_motor`, `paper_flip`, dan `exam_submit`.
  - `AssetIds.luau` mendefinisikan `morning_birds`, `classroom_fan`, `motorcycle_pass`, dan `pencil_tick` (tanpa `paper_flip` / `exam_submit`).
  - Key yang sudah cocok persis: `bell_start`, `bell_end`, `ui_click`, `submit_success`, `morning_birds`, `village_ambience`.

---

## 5. Responsivitas Mobile vs Shortcut Keyboard PC

- **Mobile / layar kecil:**
  - `ExamUI.luau:L321–L363` menerapkan `UIScale` (`0.80–1.0` saat `vp.Y < 420`, `0.85–1.0` saat `vp.X < 360`), `UISizeConstraint` (`280×220` s.d. `940×720`), dan grid adaptif: Mapel (3/2/1 kolom), Jenis Ujian (3/2 kolom), Mode Durasi (2/1 kolom).
  - `ReportUI.luau` memakai `UISizeConstraint` (`300×380` s.d. `820×620`), `GradeFilterScroll` horizontal, grid stiker adaptif (3/2/1 kolom), dan grid ukuran teks (4/2 kolom).
  - **Catatan minor:** `InfoToastPill` (`init.client.luau:L103`) memakai lebar tetap `440px` (`UDim2.new(0, 440, 0, 0)`); pada ponsel portrait sempit (`< 440px`), lebar berbasis scale (`0.9`) akan lebih aman.
- **Shortcut keyboard PC (`ExamUI.luau:L2775–L2829`):**
  - Hanya aktif saat `currentView == "session"` dan dilindungi oleh `if gameProcessed or UserInputService:GetFocusedTextBox() ~= nil then return end`.
  - Mapping: `1–4` / `A–D` (pilih jawaban), `Left` / `Right` (navigasi soal), `R` (tandai ragu-ragu).
  - Seluruh alur tetap 100% bisa dioperasikan via klik/sentuh. Belum ada shortcut `Esc` untuk menutup modal picker/hasil.

---

## Rekomendasi Tindak Lanjut (Opsional, Fase Berikutnya)
1. Naikkan tinggi `Nav_*` ke `44px` serta `ConfirmYes`/`ConfirmCancel` ke `44px` di `ExamUI.luau`.
2. Selaraskan nama key `AssetIds.Audio` dengan `AudioController.luau` sebelum mengunggah ID audio Roblox.
3. Tambahkan `gui.Destroying` cleanup di `ReportUI.luau` dan putus `cameraViewportConn`/`currentCameraConn` di handler `gui.Destroying` `ExamUI.luau`.
4. Ubah lebar `InfoToastPill` di `init.client.luau` dari fixed `440px` ke scale responsif (`UDim2.new(0.9, 0, 0, 0)` dengan `MaxSize = 520`).
5. Hindari double-render tab aktif pada `ReportUI.open()`.
