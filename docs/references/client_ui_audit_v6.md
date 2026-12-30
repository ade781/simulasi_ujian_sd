# Audit UI Klien v6 (Phase 10)

Ruang lingkup: audit *read-only* terhadap `src/client/BookReaderUI.luau`, `src/client/PosterViewerUI.luau`, dan `src/client/MinimapUI.luau`.

## 1. Status Berkas
- `src/client/BookReaderUI.luau` — ada (5.560 baris)
- `src/client/PosterViewerUI.luau` — ada (1.365 baris)
- `src/client/MinimapUI.luau` — ada (422 baris)

## 2. Ringkasan Audit

| Aspek | Status | Catatan |
| --- | --- | --- |
| Zero `BlurEffect` | **Lulus** | Tidak ada `BlurEffect` atau akses `Lighting` di ketiga modul. `BookReaderUI` & `PosterViewerUI` memakai backdrop semi-transparan eksplisit (`-- Translucent backdrop without BlurEffect`). |
| Ukuran Target Sentuh (`>= 44px`) | **Lulus** | Ketiga modul mendefinisikan `MIN_TOUCH_SIZE = 44`. Semua tombol interaktif memenuhi tinggi `>= 44px` dan lebar `>= 72px`. |
| Keamanan `Heartbeat` / Render Loop | **Lulus** | `BookReaderUI` & `PosterViewerUI` tidak memakai `Heartbeat`/`RenderStepped`/`Stepped`. `MinimapUI` memakai `RunService.Heartbeat` ter-throttle `1/6` detik (~6 Hz) dengan *early return* saat panel tertutup/tersembunyi. |
| Siklus Hidup & Cleanup Listener | **Lulus (catatan minor)** | `MinimapUI` memutus `heartbeatConn` dan me-reset referensi pada `gui.Destroying`. `BookReaderUI` & `PosterViewerUI` membersihkan `connections` pada `init()` ulang, tetapi belum memasang `gui.Destroying:Connect(cleanupConnections)`. |

## 3. Detail Per Modul

### `src/client/BookReaderUI.luau`
- **Lifecycle/Cleanup:** Koneksi `AbsoluteSize` (`scroll`, `gui`) dan `UserInputService.InputBegan` disimpan di `connections` dan diputus oleh `cleanupConnections()` saat `init()` dipanggil ulang. Koneksi `Activated` berada di dalam pohon `ScreenGui` sehingga ikut terhapus saat `existing:Destroy()`. Belum ada `gui.Destroying:Connect(cleanupConnections)`. `close()` belum memakai guard `wasOpen` sebelum memanggil `onCloseCallback`.
- **BlurEffect:** Tidak ada (baris 4446 memakai backdrop semi-transparan).
- **Touch Target:** `closeBtn` (`72–88x44`), `shelfGuestbookButton` (`72–104x44`), tab kategori (`>=44px` tinggi), `backBtn` (`112x44`), `pUpBtn`/`bmBtn` (`44px` tinggi), `prevButton`/`nextButton` (`88–124x44`), `gbBackBtn` (`132x44`), `signBtn` (`44px` tinggi).
- **Heartbeat:** Tidak ada.

### `src/client/PosterViewerUI.luau`
- **Lifecycle/Cleanup:** Koneksi `AbsoluteSize` (`scroll`, `gui`) dan `UserInputService.InputBegan` disimpan di `connections` dan dibersihkan via `cleanupConnections()` di `init()`. `close()` sudah aman dengan guard `wasOpen`. Belum ada `gui.Destroying:Connect(cleanupConnections)`.
- **BlurEffect:** Tidak ada (baris 929 memakai backdrop semi-transparan).
- **Touch Target:** `headerCloseBtn` (`72/84x44`), `zoomToggleBtn` (`120/150x44`), `backToBoardBtn` (`188x44`), kartu mading (`paperBtn` dengan `CellHeight` `168–176px`).
- **Heartbeat:** Tidak ada.

### `src/client/MinimapUI.luau`
- **Lifecycle/Cleanup:** Paling lengkap. `gui.Destroying` memutus `heartbeatConn` dan mengosongkan `screenGui`, `panelFrame`, `toggleBtn`, `playerDot`. `btn.Activated` berada di dalam `gui`.
- **BlurEffect:** Tidak ada.
- **Touch Target:** `MinimapToggle` berukuran `74x44`.
- **Heartbeat:** Satu koneksi `RunService.Heartbeat` di-throttle ke `UPDATE_INTERVAL_SEC = 1 / 6` (~6 Hz). `updatePlayerDot()` langsung keluar bila `not isExpanded or not isHudVisible`.

## 4. Item Polish Kecil untuk Studio Playtest
1. Pasang `gui.Destroying:Connect(cleanupConnections)` di `BookReaderUI.init()` dan `PosterViewerUI.init()` untuk mencegah listener `UserInputService.InputBegan` menggantung jika `ScreenGui` dihapus eksternal.
2. Tambahkan guard `wasOpen` di `BookReaderUI.close()` (menyamakan pola `PosterViewerUI.close()`).
3. Cek posisi `MinimapPanel` (`256x270px`, anchor `y=62`) di layar mobile pendek (`< 480px`) agar tidak bertumpuk dengan tombol *jump*/kontrol sentuh kanan bawah saat peta dibuka.
4. Uji label ringkas pada layar sempit (`< 360px`): `Tamu`, `‹ Sblm`, `Lanjut ›`, dan `Perbesar`/`Sesuaikan` untuk memastikan tidak terpotong.
