#!/usr/bin/env python3
"""Static scene-budget heuristic for src/server/MapBuilder/*.luau.

Counts part-creation call sites (makePart, makeBoxM, Instance.new("Part"),
Instance.new("WedgePart")) and CastShadow/CanCollide = false assignments per
file, ignoring comments and function definitions. Prints a concise table,
validates Batch v4 builder budgets and forbidden materials/effects, and exits
0 unless a v4 budget is exceeded or a forbidden token is found.
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT_DIR = Path(__file__).resolve().parent.parent
MAP_BUILDER_DIR = ROOT_DIR / "src" / "server" / "MapBuilder"
NPC_LIFE_SERVICE_PATH = ROOT_DIR / "src" / "server" / "Services" / "NpcLifeService.luau"
CONFIG_PATH = ROOT_DIR / "src" / "shared" / "Config.luau"

BLOCK_COMMENT_RE = re.compile(r"--\[(=*)\[.*?\]\1\]", re.DOTALL)
LINE_COMMENT_RE = re.compile(r"--[^\n]*")

MAKE_PART_RE = re.compile(r"(?<!\w)makePart\s*\(")
MAKE_PART_DEF_RE = re.compile(r"\bfunction\s+(?:[\w.:]+[.:])?makePart\s*\(")
MAKE_BOX_M_RE = re.compile(r"(?<!\w)makeBoxM\s*\(")
MAKE_BOX_M_DEF_RE = re.compile(r"\bfunction\s+(?:[\w.:]+[.:])?makeBoxM\s*\(")
INST_PART_RE = re.compile(r"""Instance\.new\s*\(\s*["']Part["']\s*\)""")
INST_WEDGE_RE = re.compile(r"""Instance\.new\s*\(\s*["']WedgePart["']\s*\)""")
CAST_SHADOW_FALSE_RE = re.compile(r"\bCastShadow\s*=\s*false\b")
CAN_COLLIDE_FALSE_RE = re.compile(r"\bCanCollide\s*=\s*false\b")

LOCKER_CENTER_X_RE = re.compile(r"\blocal\s+BANK_CENTER_X_M\s*=\s*(-?\d+(?:\.\d+)?)")
LOCKER_CENTER_Z_RE = re.compile(r"\blocal\s+BANK_CENTER_Z_M\s*=\s*(-?\d+(?:\.\d+)?)")
KOPERASI_DEFAULT_CENTER_RE = re.compile(
    r"\blocal\s+DEFAULT_CENTER_M\s*=\s*Vector3\.new\(\s*(-?\d+(?:\.\d+)?)\s*,\s*-?\d+(?:\.\d+)?\s*,\s*(-?\d+(?:\.\d+)?)\s*\)"
)
CONFIG_KOPERASI_RE = re.compile(
    r"\bkoperasi_booth\s*=\s*(?:table\.freeze\s*\(\s*)?\{[^}]*\bx\s*=\s*(-?\d+(?:\.\d+)?)[^}]*\bz\s*=\s*(-?\d+(?:\.\d+)?)"
)
NPC_RENDER_INTERVAL_RE = re.compile(
    r"\blocal\s+((?:\w*(?:RENDER|ANIM|POSE)\w*(?:TICK|INTERVAL|STEP|DT)\w*)|DEFAULT_SIM_TICK_SEC)\s*=\s*(\d+(?:\.\d+)?)"
)
NPC_MIN_DWELL_RE = re.compile(
    r"\b(?:(?:DEFAULT_|NPC_LOD_)?min_?dwell(?:_sec|_seconds)?|minDwellSec|dwellElapsed)\b",
    re.IGNORECASE,
)

LOCKER_FORBIDDEN_BOX = (-10.0, -2.0, -15.0, 6.5)  # x_min, x_max, z_min, z_max
KOPERASI_MONUMENT_POS = (-9.5, 8.2)
KOPERASI_COLLISION_MARGIN = 1.5
NPC_MAX_RENDER_LOOP_SEC = 0.1

V4_BUILDER_BUDGETS: dict[str, int] = {
    "TournamentBoardBuilder.luau": 14,
    "LockerRoomBuilder.luau": 28,
}
V4_TOTAL_BUDGET = 42

FORBIDDEN_PATTERNS: tuple[tuple[str, re.Pattern[str]], ...] = (
    ("BlurEffect", re.compile(r"\bBlurEffect\b")),
    ("Enum.Material.Rubber", re.compile(r"\bEnum\.Material\.Rubber\b")),
    ("Enum.Material.CorrugatedMetal", re.compile(r"\bEnum\.Material\.CorrugatedMetal\b")),
)


def strip_comments(source: str) -> str:
    without_blocks = BLOCK_COMMENT_RE.sub("", source)
    return LINE_COMMENT_RE.sub("", without_blocks)


def scan_file(path: Path) -> tuple[tuple[int, int, int, int, int, int, int], list[str]]:
    cleaned = strip_comments(path.read_text(encoding="utf-8", errors="replace"))
    make_part = max(0, len(MAKE_PART_RE.findall(cleaned)) - len(MAKE_PART_DEF_RE.findall(cleaned)))
    make_box_m = max(0, len(MAKE_BOX_M_RE.findall(cleaned)) - len(MAKE_BOX_M_DEF_RE.findall(cleaned)))
    inst_part = len(INST_PART_RE.findall(cleaned))
    inst_wedge = len(INST_WEDGE_RE.findall(cleaned))
    cast_shadow_false = len(CAST_SHADOW_FALSE_RE.findall(cleaned))
    can_collide_false = len(CAN_COLLIDE_FALSE_RE.findall(cleaned))
    total = make_part + make_box_m + inst_part + inst_wedge
    forbidden = [label for label, pattern in FORBIDDEN_PATTERNS if pattern.search(cleaned)]
    return (
        make_part,
        make_box_m,
        inst_part,
        inst_wedge,
        total,
        cast_shadow_false,
        can_collide_false,
    ), forbidden


def check_locker_room_placement() -> bool:
    locker_path = MAP_BUILDER_DIR / "LockerRoomBuilder.luau"
    if not locker_path.is_file():
        print("[WARN] LockerRoomBuilder.luau: not found for courtyard overlap check")
        return True

    cleaned = strip_comments(locker_path.read_text(encoding="utf-8", errors="replace"))
    mx = LOCKER_CENTER_X_RE.search(cleaned)
    mz = LOCKER_CENTER_Z_RE.search(cleaned)
    if not mx or not mz:
        print("[FAIL] LockerRoomBuilder.luau: could not parse BANK_CENTER_X_M / BANK_CENTER_Z_M")
        return False

    x = float(mx.group(1))
    z = float(mz.group(1))
    x_min, x_max, z_min, z_max = LOCKER_FORBIDDEN_BOX
    if x_min <= x <= x_max and z_min <= z <= z_max:
        print(
            f"[FAIL] LockerRoomBuilder.luau: ({x:.2f}, {z:.2f}) is still inside center ceremony "
            f"courtyard box X in [{x_min}..{x_max}], Z in [{z_min}..{z_max}]"
        )
        return False

    print(
        f"[PASS] LockerRoomBuilder.luau: ({x:.2f}, {z:.2f}) is outside center ceremony "
        f"courtyard box X in [{x_min}..{x_max}], Z in [{z_min}..{z_max}]"
    )
    return True


def check_koperasi_booth_placement() -> bool:
    koperasi_path = MAP_BUILDER_DIR / "KoperasiBoothBuilder.luau"
    if not koperasi_path.is_file():
        print("[WARN] KoperasiBoothBuilder.luau: not found for monument collision check")
        return True

    ok = True
    mon_x, mon_z = KOPERASI_MONUMENT_POS
    margin = KOPERASI_COLLISION_MARGIN

    cleaned = strip_comments(koperasi_path.read_text(encoding="utf-8", errors="replace"))
    m_def = KOPERASI_DEFAULT_CENTER_RE.search(cleaned)
    if m_def:
        dx, dz = float(m_def.group(1)), float(m_def.group(2))
        if abs(dx - mon_x) <= margin and abs(dz - mon_z) <= margin:
            print(
                f"[FAIL] KoperasiBoothBuilder.luau DEFAULT_CENTER_M ({dx:.2f}, {dz:.2f}) "
                f"collides with CreatorMonument_Perpustakaan zone ({mon_x}, {mon_z} +/- {margin})"
            )
            ok = False
        else:
            print(
                f"[PASS] KoperasiBoothBuilder.luau DEFAULT_CENTER_M ({dx:.2f}, {dz:.2f}) "
                f"clears CreatorMonument_Perpustakaan zone ({mon_x}, {mon_z} +/- {margin})"
            )
    else:
        print("[FAIL] KoperasiBoothBuilder.luau: could not parse DEFAULT_CENTER_M")
        ok = False

    if CONFIG_PATH.is_file():
        cfg_cleaned = strip_comments(CONFIG_PATH.read_text(encoding="utf-8", errors="replace"))
        m_cfg = CONFIG_KOPERASI_RE.search(cfg_cleaned)
        if m_cfg:
            cx, cz = float(m_cfg.group(1)), float(m_cfg.group(2))
            if abs(cx - mon_x) <= margin and abs(cz - mon_z) <= margin:
                print(
                    f"[FAIL] Config.luau V6_LANDMARKS.koperasi_booth ({cx:.2f}, {cz:.2f}) "
                    f"collides with CreatorMonument_Perpustakaan zone ({mon_x}, {mon_z} +/- {margin})"
                )
                ok = False
            else:
                print(
                    f"[PASS] Config.luau V6_LANDMARKS.koperasi_booth ({cx:.2f}, {cz:.2f}) "
                    f"clears CreatorMonument_Perpustakaan zone ({mon_x}, {mon_z} +/- {margin})"
                )
    return ok


def check_npc_life_service() -> bool:
    if not NPC_LIFE_SERVICE_PATH.is_file():
        print(f"[WARN] {NPC_LIFE_SERVICE_PATH.name}: not found for loop/dwell check")
        return True

    cleaned = strip_comments(NPC_LIFE_SERVICE_PATH.read_text(encoding="utf-8", errors="replace"))
    ok = True

    matches = [(name, float(val)) for name, val in NPC_RENDER_INTERVAL_RE.findall(cleaned)]
    fast_matches = [(name, val) for name, val in matches if 0.0 < val <= NPC_MAX_RENDER_LOOP_SEC]
    if fast_matches:
        summary = ", ".join(f"{name}={val:g}s" for name, val in fast_matches)
        print(
            f"[PASS] NpcLifeService.luau render loop <= {NPC_MAX_RENDER_LOOP_SEC:g}s: {summary}"
        )
    else:
        found_str = (
            ", ".join(f"{name}={val:g}s" for name, val in matches) if matches else "none found"
        )
        print(
            f"[FAIL] NpcLifeService.luau render loop <= {NPC_MAX_RENDER_LOOP_SEC:g}s not found "
            f"(candidates: {found_str})"
        )
        ok = False

    dwell_hits = sorted(set(m.group(0) for m in NPC_MIN_DWELL_RE.finditer(cleaned)))
    if dwell_hits:
        print(f"[PASS] NpcLifeService.luau minDwell anti-thrashing found: {', '.join(dwell_hits)}")
    else:
        print("[FAIL] NpcLifeService.luau missing minDwell anti-thrashing guard")
        ok = False

    return ok


def main() -> int:
    if not MAP_BUILDER_DIR.is_dir():
        print(f"error: directory not found: {MAP_BUILDER_DIR}", file=sys.stderr)
        return 1

    files = sorted(MAP_BUILDER_DIR.glob("*.luau"), key=lambda p: p.name.lower())
    rows: list[tuple[str, tuple[int, int, int, int, int, int, int]]] = []
    forbidden_hits: list[tuple[str, list[str]]] = []
    for path in files:
        counts, forbidden = scan_file(path)
        rows.append((path.name, counts))
        if forbidden:
            forbidden_hits.append((path.name, forbidden))

    totals = [sum(counts[i] for _, counts in rows) for i in range(7)]
    name_w = max((len(name) for name, _ in rows), default=4)
    name_w = max(name_w, len("File"), len("TOTAL"))

    header = (
        f"{'File':<{name_w}}  {'makePart':>8}  {'makeBoxM':>8}  "
        f"{'Part':>4}  {'Wedge':>5}  {'Total':>5}  {'ShadowF':>7}  {'CollideF':>8}"
    )
    sep = "-" * len(header)

    print("Scene budget heuristic (src/server/MapBuilder/*.luau)")
    print(header)
    print(sep)
    for name, c in rows:
        print(
            f"{name:<{name_w}}  {c[0]:>8}  {c[1]:>8}  "
            f"{c[2]:>4}  {c[3]:>5}  {c[4]:>5}  {c[5]:>7}  {c[6]:>8}"
        )
    print(sep)
    print(
        f"{'TOTAL':<{name_w}}  {totals[0]:>8}  {totals[1]:>8}  "
        f"{totals[2]:>4}  {totals[3]:>5}  {totals[4]:>5}  {totals[5]:>7}  {totals[6]:>8}"
    )

    print("\nBatch v4 builder budget checks")
    totals_by_name = {name: c[4] for name, c in rows}
    failed = False
    v4_total = 0
    for builder_name, budget in V4_BUILDER_BUDGETS.items():
        if builder_name not in totals_by_name:
            print(f"[WARN] {builder_name}: not found (budget <= {budget})")
            continue
        count = totals_by_name[builder_name]
        v4_total += count
        if count > budget:
            print(f"[FAIL] {builder_name}: {count}/{budget} part-creation call sites (exceeded)")
            failed = True
        else:
            print(f"[PASS] {builder_name}: {count}/{budget} part-creation call sites")

    if v4_total > V4_TOTAL_BUDGET:
        print(
            f"[FAIL] Batch v4 total overhead: {v4_total}/{V4_TOTAL_BUDGET} "
            "part-creation call sites (exceeded)"
        )
        failed = True
    else:
        print(f"[PASS] Batch v4 total overhead: {v4_total}/{V4_TOTAL_BUDGET} part-creation call sites")

    if forbidden_hits:
        failed = True
        for name, labels in forbidden_hits:
            print(f"[FAIL] Forbidden token in {name}: {', '.join(labels)}")
    else:
        print("[PASS] Forbidden materials/effects: none found in MapBuilder/*.luau")

    print("\nPlacement & NPC smoothness checks")
    if not check_locker_room_placement():
        failed = True
    if not check_koperasi_booth_placement():
        failed = True
    if not check_npc_life_service():
        failed = True

    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
