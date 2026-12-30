#!/usr/bin/env python3
"""Check 2D AABB and diagonal polygon overlaps across SDN Cimpon / Dusun Cimpon maps.

Distinguishes:
- Building vs building AABB overlaps -> ERROR (exit code 1)
- Diagonal corridor polygon overlaps/cuts (e.g. gang_masjid vs toko_mbak_sati,
  toko_mbak_sati_latar_proyek, masjid_darussalam, and ExpansionShops.luau fence):
  - cut/overlap > 0.0 m -> ERROR (exit code 1)
  - 0.0 m <= clearance < 0.25 m -> INFO (exit code 0 if no ERRORs)
- Building vs ground/road AABB overlaps -> INFO (exit code 0 if no ERRORs)
Exact boundary touches (ox <= EPS or oz <= EPS) are allowed, e.g.
sawah_kecil_nana abutting toko_mbak_sati_latar_proyek.
"""

from __future__ import annotations

import json
import math
import re
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Tuple

ROOT_DIR = Path(__file__).resolve().parent.parent
MAP_FILES = (
    ROOT_DIR / "data" / "map" / "sdn_cimpon_denah.json",
    ROOT_DIR / "data" / "map" / "dusun_cimpon_expanded.json",
)
EXPANSION_SHOPS_LUAU = ROOT_DIR / "src" / "server" / "MapBuilder" / "ExpansionShops.luau"
GROUND_CATEGORIES = frozenset({"jalan", "halaman", "sawah"})
CLEARANCE_INFO_M = 0.25
EPS = 1e-6

Point2D = Tuple[float, float]


@dataclass(frozen=True)
class ZoneBox:
    source: str
    zone_id: str
    category: str
    build_mode: str
    x_min: float
    z_min: float
    x_max: float
    z_max: float
    polygon_m: tuple[Point2D, ...] | None = None

    @property
    def is_ground(self) -> bool:
        return self.build_mode == "ground" or self.category in GROUND_CATEGORIES

    @property
    def center_x(self) -> float:
        return (self.x_min + self.x_max) / 2.0


@dataclass(frozen=True)
class FenceSegment:
    name: str
    x_min: float
    z_min: float
    x_max: float
    z_max: float
    center_x: float
    slope_fn: tuple[float, float, float, float, float] | None = None  # (z_s, z_n, e_s, e_n, offset)

    def west_face_at(self, z: float, half_ext: float = 0.0) -> float:
        if self.slope_fn is None:
            return self.x_min
        z_s, z_n, e_s, e_n, offset = self.slope_fn
        t = (z_s - z) / (z_s - z_n)
        cx = max(self.center_x, e_s + (e_n - e_s) * t + offset)
        return cx - half_ext


def _is_finite_number(value: Any) -> bool:
    return (
        isinstance(value, (int, float))
        and not isinstance(value, bool)
        and math.isfinite(float(value))
    )


def _parse_polygon(
    raw_poly: Any,
    source_name: str,
    zone_id: str,
    meters_bounds: tuple[float, float, float, float],
) -> tuple[tuple[Point2D, ...] | None, list[str]]:
    if raw_poly is None:
        return None, []
    if not isinstance(raw_poly, list) or len(raw_poly) < 3:
        return None, [f"{source_name}: zone '{zone_id}' has invalid 'polygon_m' (need >= 3 points)"]

    pts: list[Point2D] = []
    for idx, pt in enumerate(raw_poly):
        if (
            not isinstance(pt, list)
            or len(pt) != 2
            or not _is_finite_number(pt[0])
            or not _is_finite_number(pt[1])
        ):
            return None, [
                f"{source_name}: zone '{zone_id}' polygon_m[{idx}] must be [x, z] numbers"
            ]
        pts.append((float(pt[0]), float(pt[1])))

    px_min = min(p[0] for p in pts)
    px_max = max(p[0] for p in pts)
    pz_min = min(p[1] for p in pts)
    pz_max = max(p[1] for p in pts)
    mx_min, mz_min, mx_max, mz_max = meters_bounds
    errors: list[str] = []
    if (
        abs(px_min - mx_min) > 1e-2
        or abs(px_max - mx_max) > 1e-2
        or abs(pz_min - mz_min) > 1e-2
        or abs(pz_max - mz_max) > 1e-2
    ):
        errors.append(
            f"{source_name}: zone '{zone_id}' polygon_m bbox "
            f"([{px_min:.3f}, {px_max:.3f}] x [{pz_min:.3f}, {pz_max:.3f}]) "
            f"differs from meters "
            f"([{mx_min:.3f}, {mx_max:.3f}] x [{mz_min:.3f}, {mz_max:.3f}])"
        )

    return tuple(pts), errors


def load_zones(path: Path) -> tuple[list[ZoneBox], list[str]]:
    errors: list[str] = []
    try:
        raw = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        return [], [f"{path.name}: failed to read JSON: {exc}"]

    raw_zones = raw.get("zones")
    if not isinstance(raw_zones, list):
        return [], [f"{path.name}: missing or invalid 'zones' list"]

    zones: list[ZoneBox] = []
    for idx, item in enumerate(raw_zones):
        if not isinstance(item, dict):
            errors.append(f"{path.name}: zones[{idx}] is not an object")
            continue

        zone_id = item.get("id")
        meters = item.get("meters")
        if not isinstance(zone_id, str) or not zone_id.strip():
            errors.append(f"{path.name}: zones[{idx}] missing valid 'id'")
            continue
        if not isinstance(meters, dict):
            errors.append(f"{path.name}: zone '{zone_id}' missing 'meters' object")
            continue

        bounds = tuple(meters.get(k) for k in ("x_min", "z_min", "x_max", "z_max"))
        if not all(_is_finite_number(v) for v in bounds):
            errors.append(f"{path.name}: zone '{zone_id}' has invalid meter bounds")
            continue

        x_min, z_min, x_max, z_max = (float(v) for v in bounds)
        if x_min >= x_max or z_min >= z_max:
            errors.append(
                f"{path.name}: zone '{zone_id}' has non-positive extent "
                f"([{x_min}, {x_max}] x [{z_min}, {z_max}])"
            )
            continue

        poly, poly_errs = _parse_polygon(
            item.get("polygon_m"),
            path.name,
            zone_id,
            (x_min, z_min, x_max, z_max),
        )
        errors.extend(poly_errs)

        zones.append(
            ZoneBox(
                source=path.stem,
                zone_id=zone_id,
                category=str(item.get("category") or ""),
                build_mode=str(item.get("build_mode") or ""),
                x_min=x_min,
                z_min=z_min,
                x_max=x_max,
                z_max=z_max,
                polygon_m=poly,
            )
        )

    return zones, errors


def _extract_luau_number(text: str, name: str) -> float | None:
    match = re.search(rf"^\s*local\s+{re.escape(name)}\s*=\s*(-?\d+(?:\.\d+)?)\b", text, re.M)
    if not match:
        return None
    return float(match.group(1))


def load_expansion_west_fence(path: Path) -> tuple[list[FenceSegment], list[str]]:
    """Parse west fence geometry from ExpansionShops.luau for Gang Masjid clearance checks."""
    if not path.exists():
        return [], [f"{path.name}: file not found for west fence check"]
    try:
        text = path.read_text(encoding="utf-8")
    except OSError as exc:
        return [], [f"{path.name}: failed to read Luau file: {exc}"]

    required = ("LOT_X1", "LOT_Z1", "LOT_Z2", "FENCE_THICK", "SIDE_GAP_Z1", "SIDE_GAP_Z2", "postR")
    vals: dict[str, float] = {}
    missing: list[str] = []
    for name in required:
        v = _extract_luau_number(text, name)
        if v is None or not math.isfinite(v):
            missing.append(name)
        else:
            vals[name] = v

    if missing:
        return [], [f"{path.name}: missing numeric local constant(s): {', '.join(missing)}"]

    lot_x1 = vals["LOT_X1"]
    lot_z1 = vals["LOT_Z1"]
    lot_z2 = vals["LOT_Z2"]
    side_gap_z1 = vals["SIDE_GAP_Z1"]
    side_gap_z2 = vals["SIDE_GAP_Z2"]
    half_ext = max(vals["FENCE_THICK"] / 2.0, vals["postR"])
    slope_names = (
        "GANG_Z_SOUTH",
        "GANG_Z_NORTH",
        "GANG_EAST_SOUTH",
        "GANG_EAST_NORTH",
        "GANG_FENCE_OFFSET",
    )
    slope_vals = [_extract_luau_number(text, n) for n in slope_names]
    slope_fn: tuple[float, float, float, float, float] | None = None
    if all(v is not None and math.isfinite(v) for v in slope_vals):
        slope_fn = (
            float(slope_vals[0]),  # type: ignore[arg-type]
            float(slope_vals[1]),  # type: ignore[arg-type]
            float(slope_vals[2]),  # type: ignore[arg-type]
            float(slope_vals[3]),  # type: ignore[arg-type]
            float(slope_vals[4]),  # type: ignore[arg-type]
        )

    def make_seg(name: str, z1: float, z2: float) -> FenceSegment:
        return FenceSegment(
            name=name,
            x_min=lot_x1 - half_ext,
            z_min=z1,
            x_max=lot_x1 + half_ext,
            z_max=z2,
            center_x=lot_x1,
            slope_fn=slope_fn,
        )

    segments = [
        make_seg("ExpansionShops.luau:ProjectZincFence.WestNorth", lot_z1, side_gap_z1),
        make_seg("ExpansionShops.luau:ProjectZincFence.WestSouth", side_gap_z2, lot_z2),
    ]
    return segments, []


def _polygon_x_span_at_z(poly: tuple[Point2D, ...], z: float) -> tuple[float, float] | None:
    """Return (x_min, x_max) of polygon boundary intersections at horizontal slice z."""
    xs: list[float] = []
    n = len(poly)
    for i in range(n):
        x1, z1 = poly[i]
        x2, z2 = poly[(i + 1) % n]
        dz = z2 - z1
        if abs(dz) <= EPS:
            if abs(z1 - z) <= EPS:
                xs.append(x1)
                xs.append(x2)
            continue
        z_lo, z_hi = (z1, z2) if z1 <= z2 else (z2, z1)
        if z_lo - EPS <= z <= z_hi + EPS:
            t = max(0.0, min(1.0, (z - z1) / dz))
            xs.append(x1 + (x2 - x1) * t)
    if not xs:
        return None
    return min(xs), max(xs)


def polygon_edge_clearance(
    poly: tuple[Point2D, ...],
    box_x_min: float,
    box_z_min: float,
    box_x_max: float,
    box_z_max: float,
    side: str,
) -> tuple[float, float, float] | None:
    """Compute minimum horizontal clearance between a polygon edge and an axis-aligned box.

    Args:
        side: "east" compares polygon's eastern edge against box_x_min;
              "west" compares polygon's western edge against box_x_max.

    Returns:
        (min_clearance_m, worst_z_m, edge_x_at_worst_z) where negative clearance
        means overlap/cut depth, or None if Z intervals do not overlap.
    """
    pz_min = min(p[1] for p in poly)
    pz_max = max(p[1] for p in poly)
    z_lo = max(pz_min, box_z_min)
    z_hi = min(pz_max, box_z_max)
    if z_hi - z_lo <= EPS:
        return None

    crit_z = sorted({z_lo, z_hi, *(p[1] for p in poly if z_lo < p[1] < z_hi)})
    best: tuple[float, float, float] | None = None
    for z in crit_z:
        span = _polygon_x_span_at_z(poly, z)
        if span is None:
            continue
        poly_x_min, poly_x_max = span
        if side == "east":
            clearance = box_x_min - poly_x_max
            edge_x = poly_x_max
        else:
            clearance = poly_x_min - box_x_max
            edge_x = poly_x_min
        if best is None or clearance < best[0]:
            best = (clearance, z, edge_x)
    return best


def check_diagonal_polygons(
    zones: list[ZoneBox],
    fence_segments: list[FenceSegment],
) -> tuple[list[str], list[str]]:
    """Verify diagonal polygon_m clearances against buildings and ExpansionShops west fence."""
    errors: list[str] = []
    infos: list[str] = []

    poly_zones = [z for z in zones if z.polygon_m is not None]
    for pz in poly_zones:
        poly = pz.polygon_m
        assert poly is not None
        for other in zones:
            if other is pz or other.is_ground:
                continue
            side = "east" if other.center_x >= pz.center_x else "west"
            if other.polygon_m is not None:
                z_lo = max(min(p[1] for p in poly), other.z_min)
                z_hi = min(max(p[1] for p in poly), other.z_max)
                if z_hi - z_lo <= EPS:
                    continue
                crit_z = sorted(
                    {
                        z_lo,
                        z_hi,
                        *(p[1] for p in poly if z_lo < p[1] < z_hi),
                        *(p[1] for p in other.polygon_m if z_lo < p[1] < z_hi),
                    }
                )
                best: tuple[float, float, float, float] | None = None
                for z in crit_z:
                    s_a = _polygon_x_span_at_z(poly, z)
                    s_b = _polygon_x_span_at_z(other.polygon_m, z)
                    if s_a is None or s_b is None:
                        continue
                    if side == "east":
                        clr, ex, bx = s_b[0] - s_a[1], s_a[1], s_b[0]
                    else:
                        clr, ex, bx = s_a[0] - s_b[1], s_a[0], s_b[1]
                    if best is None or clr < best[0]:
                        best = (clr, z, ex, bx)
                if best is None:
                    continue
                clearance, worst_z, edge_x, bound_x = best
            else:
                res = polygon_edge_clearance(
                    poly,
                    other.x_min,
                    other.z_min,
                    other.x_max,
                    other.z_max,
                    side,
                )
                if res is None:
                    continue
                clearance, worst_z, edge_x = res
                bound_x = other.x_min if side == "east" else other.x_max
            detail = (
                f"{_fmt_zone(pz)} ({side} edge x={edge_x:.3f}m at z={worst_z:.3f}m) "
                f"vs {_fmt_zone(other)} (x={bound_x:.3f}m) | "
                f"clearance={clearance:.3f}m"
            )
            if clearance < -EPS:
                errors.append(f"{detail} (cut={-clearance:.3f}m)")
            elif clearance < CLEARANCE_INFO_M:
                infos.append(f"{detail} (< {CLEARANCE_INFO_M:.2f}m)")

        if pz.zone_id == "gang_masjid":
            for seg in fence_segments:
                half_ext = seg.center_x - seg.x_min
                z_lo = max(min(p[1] for p in poly), seg.z_min)
                z_hi = min(max(p[1] for p in poly), seg.z_max)
                if z_hi - z_lo <= EPS:
                    continue
                crit_z = sorted({z_lo, z_hi, *(p[1] for p in poly if z_lo < p[1] < z_hi)})
                best_seg: tuple[float, float, float, float] | None = None
                for z in crit_z:
                    span = _polygon_x_span_at_z(poly, z)
                    if span is None:
                        continue
                    edge_x = span[1]
                    west_x = seg.west_face_at(z, half_ext)
                    clr = west_x - edge_x
                    if best_seg is None or clr < best_seg[0]:
                        best_seg = (clr, z, edge_x, west_x)
                if best_seg is None:
                    continue
                clearance, worst_z, edge_x, west_x = best_seg
                center_clearance = clearance + half_ext
                detail = (
                    f"{_fmt_zone(pz)} (east edge x={edge_x:.3f}m at z={worst_z:.3f}m) "
                    f"vs {seg.name} (west face x={west_x:.3f}m) | "
                    f"clearance={clearance:.3f}m (center={center_clearance:.3f}m)"
                )
                if clearance < -EPS:
                    errors.append(f"{detail} (cut={-clearance:.3f}m)")
                elif clearance < CLEARANCE_INFO_M:
                    infos.append(f"{detail} (< {CLEARANCE_INFO_M:.2f}m)")

    return errors, infos


def overlap_dims(a: ZoneBox, b: ZoneBox) -> tuple[float, float]:
    ox = min(a.x_max, b.x_max) - max(a.x_min, b.x_min)
    oz = min(a.z_max, b.z_max) - max(a.z_min, b.z_min)
    return ox, oz


def _fmt_zone(z: ZoneBox) -> str:
    return f"{z.source}:{z.zone_id} ({z.build_mode or '-'}/{z.category or '-'})"


def main() -> int:
    all_zones: list[ZoneBox] = []
    load_errors: list[str] = []

    for path in MAP_FILES:
        zones, errs = load_zones(path)
        all_zones.extend(zones)
        load_errors.extend(errs)
        print(f"Loaded {len(zones)} zones from {path.relative_to(ROOT_DIR)}")

    fence_segments, fence_errs = load_expansion_west_fence(EXPANSION_SHOPS_LUAU)
    load_errors.extend(fence_errs)
    if fence_segments:
        print(
            f"Loaded {len(fence_segments)} west fence segment(s) from "
            f"{EXPANSION_SHOPS_LUAU.relative_to(ROOT_DIR)}"
        )

    for err in load_errors:
        print(f"[ERROR] {err}")

    building_overlaps: list[str] = []
    ground_overlaps: list[str] = []

    for i in range(len(all_zones)):
        a = all_zones[i]
        for j in range(i + 1, len(all_zones)):
            b = all_zones[j]
            if a.is_ground and b.is_ground:
                continue

            ox, oz = overlap_dims(a, b)
            # Boundary touch (ox == 0 or oz == 0) is allowed.
            if ox <= EPS or oz <= EPS:
                continue

            line = f"{_fmt_zone(a)} <-> {_fmt_zone(b)} | ox={ox:.3f}m oz={oz:.3f}m"
            if not a.is_ground and not b.is_ground:
                building_overlaps.append(line)
            else:
                ground_overlaps.append(line)

    poly_errors, poly_infos = check_diagonal_polygons(all_zones, fence_segments)

    for line in building_overlaps:
        print(f"[ERROR] building-vs-building: {line}")

    for line in poly_errors:
        print(f"[ERROR] diagonal-polygon: {line}")

    for line in poly_infos:
        print(f"[INFO] diagonal-polygon clearance: {line}")

    for line in ground_overlaps:
        print(f"[INFO] building-vs-ground: {line}")

    total_errors = len(load_errors) + len(building_overlaps) + len(poly_errors)
    print(
        f"Summary: {len(building_overlaps)} building-vs-building ERROR(s), "
        f"{len(poly_errors)} diagonal-polygon ERROR(s), "
        f"{len(poly_infos)} diagonal-polygon INFO(s), "
        f"{len(ground_overlaps)} building-vs-ground INFO(s), "
        f"{len(load_errors)} load ERROR(s)."
    )
    return 1 if total_errors > 0 else 0


if __name__ == "__main__":
    sys.exit(main())
