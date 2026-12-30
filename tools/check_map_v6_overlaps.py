#!/usr/bin/env python3
"""Check 2D AABB overlaps across SDN Cimpon and Dusun Cimpon map JSON files.

Distinguishes:
- Building vs building overlaps -> ERROR (exit code 1)
- Building vs ground/road overlaps -> INFO (exit code 0 if no ERRORs)
Exact boundary touches (ox <= EPS or oz <= EPS) are allowed, e.g.
sawah_kecil_nana abutting toko_mbak_sati_latar_proyek.
"""

from __future__ import annotations

import json
import math
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Any

ROOT_DIR = Path(__file__).resolve().parent.parent
MAP_FILES = (
    ROOT_DIR / "data" / "map" / "sdn_cimpon_denah.json",
    ROOT_DIR / "data" / "map" / "dusun_cimpon_expanded.json",
)
GROUND_CATEGORIES = frozenset({"jalan", "halaman", "sawah"})
EPS = 1e-6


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

    @property
    def is_ground(self) -> bool:
        return self.build_mode == "ground" or self.category in GROUND_CATEGORIES


def _is_finite_number(value: Any) -> bool:
    return (
        isinstance(value, (int, float))
        and not isinstance(value, bool)
        and math.isfinite(float(value))
    )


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
            )
        )

    return zones, errors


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

    for line in building_overlaps:
        print(f"[ERROR] building-vs-building: {line}")

    for line in ground_overlaps:
        print(f"[INFO] building-vs-ground: {line}")

    total_errors = len(load_errors) + len(building_overlaps)
    print(
        f"Summary: {len(building_overlaps)} building-vs-building ERROR(s), "
        f"{len(ground_overlaps)} building-vs-ground INFO(s), "
        f"{len(load_errors)} load ERROR(s)."
    )
    return 1 if total_errors > 0 else 0


if __name__ == "__main__":
    sys.exit(main())
