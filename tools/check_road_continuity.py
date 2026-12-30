#!/usr/bin/env python3
"""Verify road continuity across SDN Cimpon and Dusun Cimpon map JSON files.

Checks:
- jalan_depan -> jalan_depan_selatan (J1 seam at Z=36.0, gap <= 0.1 m)
- jalan_depan_selatan (J1) -> jl_samas_kretek (J2 at Z=95.5, gap <= 0.1 m)
- gang_masjid (G1 south polygon edge) -> jl_samas_kretek (J2 at Z=95.5, gap <= 0.1 m)
- gang_masjid (G1 north polygon edge) -> masjid_darussalam (Z=55.0, distance <= 2.0 m)

Exits 0 if all junctions PASS, 1 otherwise.
"""

from __future__ import annotations

import json
import math
import sys
from pathlib import Path
from typing import Any

ROOT_DIR = Path(__file__).resolve().parent.parent
MAP_FILES = (
    ROOT_DIR / "data" / "map" / "sdn_cimpon_denah.json",
    ROOT_DIR / "data" / "map" / "dusun_cimpon_expanded.json",
)

ROAD_GAP_TOL_M = 0.1
MASJID_DIST_TOL_M = 2.0
EDGE_Z_TOL_M = 0.1


def load_zones() -> tuple[dict[str, dict[str, Any]], list[str]]:
    zones: dict[str, dict[str, Any]] = {}
    errors: list[str] = []
    for path in MAP_FILES:
        try:
            raw = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError) as exc:
            errors.append(f"{path.name}: failed to read JSON: {exc}")
            continue
        raw_zones = raw.get("zones")
        if not isinstance(raw_zones, list):
            errors.append(f"{path.name}: missing or invalid 'zones' list")
            continue
        for item in raw_zones:
            if isinstance(item, dict) and isinstance(item.get("id"), str):
                zones[item["id"]] = item
    return zones, errors


def get_rect(zone: dict[str, Any]) -> tuple[float, float, float, float]:
    m = zone["meters"]
    return float(m["x_min"]), float(m["z_min"]), float(m["x_max"]), float(m["z_max"])


def get_polygon(zone: dict[str, Any]) -> list[tuple[float, float]]:
    pts = zone.get("polygon_m")
    if not isinstance(pts, list) or len(pts) < 3:
        x_min, z_min, x_max, z_max = get_rect(zone)
        return [(x_min, z_max), (x_max, z_max), (x_max, z_min), (x_min, z_min)]
    return [(float(p[0]), float(p[1])) for p in pts]


def rect_axis_gaps(
    a: tuple[float, float, float, float],
    b: tuple[float, float, float, float],
) -> tuple[float, float, float]:
    """Return (x_gap, z_gap, euclidean_gap) between two AABBs."""
    ax1, az1, ax2, az2 = a
    bx1, bz1, bx2, bz2 = b
    x_gap = max(0.0, max(ax1, bx1) - min(ax2, bx2))
    z_gap = max(0.0, max(az1, bz1) - min(az2, bz2))
    return x_gap, z_gap, math.hypot(x_gap, z_gap)


def rect_x_overlap(
    a: tuple[float, float, float, float],
    b: tuple[float, float, float, float],
) -> float:
    return min(a[2], b[2]) - max(a[0], b[0])


def point_to_rect_dist(
    px: float,
    pz: float,
    rect: tuple[float, float, float, float],
) -> float:
    x1, z1, x2, z2 = rect
    dx = max(x1 - px, 0.0, px - x2)
    dz = max(z1 - pz, 0.0, pz - z2)
    return math.hypot(dx, dz)


def polygon_edge_at_z(
    poly: list[tuple[float, float]],
    target_z: float,
    tol: float = EDGE_Z_TOL_M,
) -> list[tuple[float, float]]:
    return [p for p in poly if abs(p[1] - target_z) <= tol]


def edge_to_rect_dist(
    pts: list[tuple[float, float]],
    rect: tuple[float, float, float, float],
) -> float:
    """Minimum distance from a horizontal polyline/edge point set to an AABB."""
    if not pts:
        return math.inf
    if len(pts) == 1:
        return point_to_rect_dist(pts[0][0], pts[0][1], rect)
    xs = [p[0] for p in pts]
    zs = [p[1] for p in pts]
    x_min, x_max = min(xs), max(xs)
    z_min, z_max = min(zs), max(zs)
    _, _, dist = rect_axis_gaps((x_min, z_min, x_max, z_max), rect)
    return dist


def check_junctions(zones: dict[str, dict[str, Any]]) -> list[tuple[str, bool, str]]:
    required = (
        "jalan_depan",
        "jalan_depan_selatan",
        "jl_samas_kretek",
        "gang_masjid",
        "masjid_darussalam",
    )
    missing = [zid for zid in required if zid not in zones]
    if missing:
        return [("load_required_zones", False, f"missing zone(s): {', '.join(missing)}")]

    j_north = get_rect(zones["jalan_depan"])
    j1 = get_rect(zones["jalan_depan_selatan"])
    j2 = get_rect(zones["jl_samas_kretek"])
    g1_poly = get_polygon(zones["gang_masjid"])
    masjid = get_rect(zones["masjid_darussalam"])

    results: list[tuple[str, bool, str]] = []

    # 1. J1 continuity across denah and expanded maps at Z = 36.0
    x_gap, z_gap, euc = rect_axis_gaps(j_north, j1)
    x_ov = rect_x_overlap(j_north, j1)
    seam_gap = abs(j_north[3] - j1[1])
    ok = seam_gap <= ROAD_GAP_TOL_M and euc <= ROAD_GAP_TOL_M and x_ov > 0.0
    results.append((
        "jalan_depan <-> jalan_depan_selatan (J1 @ Z=36.0)",
        ok,
        f"z_seam_gap={seam_gap:.3f}m (limit <= {ROAD_GAP_TOL_M}m), "
        f"x_gap={x_gap:.3f}m, z_gap={z_gap:.3f}m, x_overlap={x_ov:.3f}m",
    ))

    # 2. J1 -> J2 at Z = 95.5
    x_gap, z_gap, euc = rect_axis_gaps(j1, j2)
    x_ov = rect_x_overlap(j1, j2)
    j1_j2_seam = abs(j1[3] - j2[1])
    ok = j1_j2_seam <= ROAD_GAP_TOL_M and euc <= ROAD_GAP_TOL_M and x_ov > 0.0
    results.append((
        "jalan_depan_selatan (J1) <-> jl_samas_kretek (J2 @ Z=95.5)",
        ok,
        f"z_seam_gap={j1_j2_seam:.3f}m (limit <= {ROAD_GAP_TOL_M}m), "
        f"x_gap={x_gap:.3f}m, z_gap={z_gap:.3f}m, x_overlap={x_ov:.3f}m",
    ))

    # 3. G1 south polygon edge -> J2 at Z = 95.5
    g1_south = polygon_edge_at_z(g1_poly, 95.5)
    g1_south_dist = edge_to_rect_dist(g1_south, j2)
    g1_south_ok = len(g1_south) >= 2 and g1_south_dist <= ROAD_GAP_TOL_M
    results.append((
        "gang_masjid (G1 south) <-> jl_samas_kretek (J2 @ Z=95.5)",
        g1_south_ok,
        f"edge_pts={g1_south}, dist={g1_south_dist:.3f}m (limit <= {ROAD_GAP_TOL_M}m)",
    ))

    # 4. G1 north polygon edge -> masjid_darussalam at Z = 55.0
    g1_north = polygon_edge_at_z(g1_poly, 55.0)
    g1_north_dist = edge_to_rect_dist(g1_north, masjid)
    g1_north_ok = len(g1_north) >= 2 and g1_north_dist <= MASJID_DIST_TOL_M
    results.append((
        "gang_masjid (G1 north) <-> masjid_darussalam (Z=55.0)",
        g1_north_ok,
        f"edge_pts={g1_north}, dist={g1_north_dist:.3f}m (limit <= {MASJID_DIST_TOL_M}m)",
    ))

    return results


def main() -> int:
    zones, load_errors = load_zones()
    for err in load_errors:
        print(f"[FAIL] load: {err}")
    if load_errors:
        return 1

    results = check_junctions(zones)
    failed = 0
    for name, ok, detail in results:
        status = "PASS" if ok else "FAIL"
        if not ok:
            failed += 1
        print(f"[{status}] {name}: {detail}")

    print(f"Summary: {len(results) - failed}/{len(results)} junction(s) PASSED.")
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
