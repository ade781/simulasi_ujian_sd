"""Register the user-provided extended Google Maps satellite crop (showing Jl. Samas
Kretek, Masjid Darussalam, and the red circle around Toko Mbak Sati) onto the existing
repository coordinate system from `01_satelit_google_maps.jpg`.

Origin (0, 0) m = center of Gerbang Utama SDN Cimpon = [892, 508] px in 01_satelit_google_maps.jpg
Scale = 7.0 px/m (01_satelit_google_maps.jpg), 4.25 studs/m (scale_config.json)

Usage:
    python tools/register_satelit_extended.py
"""

from __future__ import annotations

import json
from pathlib import Path

import cv2
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
from PIL import Image

REPO_ROOT = Path(__file__).resolve().parent.parent
REF_SAT = REPO_ROOT / "raw_photos_private" / "sdn_cimpon" / "01_satelit_google_maps.jpg"
NEW_SAT = Path(
    r"C:\Users\ad\.gemini\antigravity\brain\fc250e39-ebb1-4524-9cb0-26a85cbcd926"
    r"\.user_uploaded\media_1798545289905_3f1e6f4a.jpg"
)
SCALE_CFG = REPO_ROOT / "data" / "map" / "scale_config.json"
OUT_DIR = REPO_ROOT / "docs" / "references" / "rencana_map_cimpon"
OUT_META = OUT_DIR / "satelit_registration.json"
OUT_VERIFY = OUT_DIR / "verifikasi_registrasi_satelit.png"
OUT_GRID = OUT_DIR / "grid_pengukuran_satelit_baru.png"


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    cfg = json.loads(SCALE_CFG.read_text(encoding="utf-8"))
    ox, oy = float(cfg["origin_px"][0]), float(cfg["origin_px"][1])
    ppm = float(cfg["pixels_per_meter"])
    spm = float(cfg["studs_per_meter"])

    ref_bgr = cv2.imread(str(REF_SAT))
    new_bgr = cv2.imread(str(NEW_SAT))
    if ref_bgr is None or new_bgr is None:
        raise FileNotFoundError("Could not read reference or extended satellite image")

    # Crop reference to satellite content only (exclude left white sidebar & Windows taskbar)
    rx1, ry1, rx2, ry2 = 495, 0, ref_bgr.shape[1], 950
    ref_crop = ref_bgr[ry1:ry2, rx1:rx2]

    # Mask out the red circle drawn by the user so feature matching ignores it
    new_hsv = cv2.cvtColor(new_bgr, cv2.COLOR_BGR2HSV)
    red_mask1 = cv2.inRange(new_hsv, (0, 120, 80), (12, 255, 255))
    red_mask2 = cv2.inRange(new_hsv, (168, 120, 80), (180, 255, 255))
    red_mask = cv2.dilate(red_mask1 | red_mask2, np.ones((7, 7), np.uint8), iterations=1)
    # Also ignore bottom area where Google Maps labels / road extend beyond ref_crop
    valid_mask = np.full(new_bgr.shape[:2], 255, dtype=np.uint8)
    valid_mask[red_mask > 0] = 0
    valid_mask[int(new_bgr.shape[0] * 0.72) :, :] = 0

    ref_gray = cv2.cvtColor(ref_crop, cv2.COLOR_BGR2GRAY)
    new_gray = cv2.cvtColor(new_bgr, cv2.COLOR_BGR2GRAY)

    # SIFT feature matching (scale + translation robust)
    sift = cv2.SIFT_create(nfeatures=4000)
    kp1, des1 = sift.detectAndCompute(new_gray, valid_mask)
    kp2, des2 = sift.detectAndCompute(ref_gray, None)

    bf = cv2.BFMatcher(cv2.NORM_L2)
    matches = bf.knnMatch(des1, des2, k=2)
    good = [m for m, n in matches if m.distance < 0.72 * n.distance]
    print(f"SIFT keypoints: new={len(kp1)}, ref={len(kp2)}, good_matches={len(good)}")

    pts_new = np.float32([kp1[m.queryIdx].pt for m in good])
    pts_ref = np.float32([[kp2[m.trainIdx].pt[0] + rx1, kp2[m.trainIdx].pt[1] + ry1] for m in good])

    # Fit partial 2D affine (scale, rotation, translation — preserves straight N-S alignment)
    M, inliers = cv2.estimateAffinePartial2D(pts_new, pts_ref, method=cv2.RANSAC, ransacReprojThreshold=2.5)
    inlier_mask = inliers.ravel().astype(bool)
    n_in = int(inlier_mask.sum())

    # Compute residuals in ref pixels and meters
    proj = (M[:, :2] @ pts_new[inlier_mask].T).T + M[:, 2]
    err_px = np.linalg.norm(proj - pts_ref[inlier_mask], axis=1)
    scale_x = float(np.hypot(M[0, 0], M[1, 0]))
    rot_deg = float(np.degrees(np.arctan2(M[1, 0], M[0, 0])))
    ppm_new = ppm / scale_x  # pixels of NEW_SAT per meter

    print(f"Inliers: {n_in}/{len(good)}")
    print(f"Scale (ref_px / new_px): {scale_x:.5f}  ->  new_sat px/m = {ppm_new:.5f}")
    print(f"Rotation: {rot_deg:.4f} deg")
    print(f"Residual median={np.median(err_px):.2f} px ({np.median(err_px)/ppm:.3f} m), "
          f"mean={np.mean(err_px):.2f} px ({np.mean(err_px)/ppm:.3f} m), "
          f"max={np.max(err_px):.2f} px ({np.max(err_px)/ppm:.3f} m)")

    # Helper: convert new_sat pixel -> (x_m, z_m)
    def new_px_to_m(u: float, v: float) -> tuple[float, float]:
        rx = float(M[0, 0] * u + M[0, 1] * v + M[0, 2])
        ry = float(M[1, 0] * u + M[1, 1] * v + M[1, 2])
        return ((rx - ox) / ppm, (ry - oy) / ppm)

    h_n, w_n = new_bgr.shape[:2]
    x_tl, z_tl = new_px_to_m(0, 0)
    x_br, z_br = new_px_to_m(w_n, h_n)
    print(f"NEW_SAT extent in meters: X=[{x_tl:.2f}, {x_br:.2f}] m, Z=[{z_tl:.2f}, {z_br:.2f}] m")

    # Find exact bounding box of the red circle drawn by the user
    ys, xs = np.where((red_mask1 | red_mask2) > 0)
    # Filter to bottom-right cluster where the user drew the circle
    sel = (xs > 380) & (ys > 380)
    cx1, cx2 = int(xs[sel].min()), int(xs[sel].max())
    cy1, cy2 = int(ys[sel].min()), int(ys[sel].max())
    rc_x1, rc_z1 = new_px_to_m(cx1, cy1)
    rc_x2, rc_z2 = new_px_to_m(cx2, cy2)
    print(f"Red circle px: x=[{cx1}, {cx2}], y=[{cy1}, {cy2}]")
    print(f"Red circle meters: X=[{rc_x1:.2f}, {rc_x2:.2f}] m (W={rc_x2-rc_x1:.2f} m), "
          f"Z=[{rc_z1:.2f}, {rc_z2:.2f}] m (D={rc_z2-rc_z1:.2f} m)")

    meta = {
        "new_image": str(NEW_SAT),
        "new_size_px": [w_n, h_n],
        "ref_image": str(REF_SAT),
        "ref_origin_px": [ox, oy],
        "ref_pixels_per_meter": ppm,
        "studs_per_meter": spm,
        "affine_new_to_ref": M.tolist(),
        "scale_ref_per_new": scale_x,
        "new_pixels_per_meter": ppm_new,
        "rotation_deg": rot_deg,
        "inliers": n_in,
        "good_matches": len(good),
        "residual_median_m": float(np.median(err_px) / ppm),
        "residual_mean_m": float(np.mean(err_px) / ppm),
        "new_extent_meters": {"x_min": x_tl, "x_max": x_br, "z_min": z_tl, "z_max": z_br},
        "red_circle_px": [cx1, cy1, cx2, cy2],
        "red_circle_meters": {"x_min": rc_x1, "z_min": rc_z1, "x_max": rc_x2, "z_max": rc_z2},
    }
    OUT_META.write_text(json.dumps(meta, indent=2), encoding="utf-8")

    # Verification image: side-by-side blend (ref vs warped new vs 50/50 overlay)
    new_warped = cv2.warpAffine(new_bgr, M, (ref_bgr.shape[1], ref_bgr.shape[0]))
    # Compute shared bounding box covering both crops nicely
    bx1, by1, bx2, by2 = 620, 260, 1450, 950
    ref_box = cv2.cvtColor(ref_bgr[by1:by2, bx1:bx2], cv2.COLOR_BGR2RGB)
    new_box = cv2.cvtColor(new_warped[by1:by2, bx1:bx2], cv2.COLOR_BGR2RGB)
    blend = (0.5 * ref_box.astype(float) + 0.5 * new_box.astype(float)).astype(np.uint8)

    fig, axes = plt.subplots(1, 3, figsize=(21, 7.5), dpi=140, facecolor="#f8fafc")
    fig.suptitle(
        f"VERIFIKASI REGISTRASI CITRA SATELIT BARU vs REFERENSI (Median error = {np.median(err_px)/ppm:.2f} m, {n_in} inliers)",
        fontsize=13, fontweight="bold", color="#0f172a",
    )
    titles = ["A. Referensi (01_satelit_google_maps)", "B. Citra Baru Di-warp (media_1798...)", "C. Blend 50/50 (garis & atap sejajar!)"]
    for ax, im, t in zip(axes, [ref_box, new_box, blend], titles):
        ax.imshow(im, extent=[(bx1 - ox) / ppm, (bx2 - ox) / ppm, (by2 - oy) / ppm, (by1 - oy) / ppm])
        ax.set_title(t, fontsize=10.5, fontweight="bold")
        ax.set_xlabel("X (m)")
        ax.set_ylabel("Z (m)")
        ax.grid(color="white", alpha=0.25, lw=0.6, ls="--")
    plt.tight_layout(rect=[0, 0, 1, 0.94])
    fig.savefig(OUT_VERIFY, dpi=140)
    plt.close(fig)

    # Measurement grid directly on the extended satellite image (every 5 m)
    new_rgb = cv2.cvtColor(new_bgr, cv2.COLOR_BGR2RGB)
    fig2, ax = plt.subplots(figsize=(14, 11.2), dpi=150, facecolor="white")
    ax.imshow(new_rgb, extent=[x_tl, x_br, z_br, z_tl], aspect="equal")
    ax.set_xlim(x_tl, x_br)
    ax.set_ylim(z_br, z_tl)
    # 5m minor grid, 10m major grid
    ax.set_xticks(np.arange(int(np.floor(x_tl / 5) * 5), int(np.ceil(x_br / 5) * 5) + 1, 5))
    ax.set_yticks(np.arange(int(np.floor(z_tl / 5) * 5), int(np.ceil(z_br / 5) * 5) + 1, 5))
    ax.grid(color="#38bdf8", alpha=0.55, lw=0.65, ls="-")
    ax.tick_params(labelsize=8)
    ax.set_xlabel("X (meter dari Gerbang Utama SDN Cimpon)  •  +X = Timur", fontsize=10, fontweight="bold")
    ax.set_ylabel("Z (meter dari Gerbang Utama SDN Cimpon)  •  +Z = Selatan", fontsize=10, fontweight="bold")
    ax.set_title(
        f"GRID PENGUKURAN PRESISI (5 m) — Citra Satelit Diperluas ({ppm_new:.2f} px/m, rotasi {rot_deg:.2f}°)",
        fontsize=12.5, fontweight="bold", pad=10,
    )
    plt.tight_layout()
    fig2.savefig(OUT_GRID, dpi=150)
    plt.close(fig2)

    print(f"Saved: {OUT_META}")
    print(f"Saved: {OUT_VERIFY}")
    print(f"Saved: {OUT_GRID}")


if __name__ == "__main__":
    main()
