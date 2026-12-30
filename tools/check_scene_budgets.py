#!/usr/bin/env python3
"""Static scene-budget heuristic for src/server/MapBuilder/*.luau.

Counts part-creation call sites (makePart, makeBoxM, Instance.new("Part"),
Instance.new("WedgePart")) and CastShadow/CanCollide = false assignments per
file, ignoring comments and function definitions. Prints a concise table and
exits 0.
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT_DIR = Path(__file__).resolve().parent.parent
MAP_BUILDER_DIR = ROOT_DIR / "src" / "server" / "MapBuilder"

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


def strip_comments(source: str) -> str:
    without_blocks = BLOCK_COMMENT_RE.sub("", source)
    return LINE_COMMENT_RE.sub("", without_blocks)


def scan_file(path: Path) -> tuple[int, int, int, int, int, int, int]:
    cleaned = strip_comments(path.read_text(encoding="utf-8", errors="replace"))
    make_part = max(0, len(MAKE_PART_RE.findall(cleaned)) - len(MAKE_PART_DEF_RE.findall(cleaned)))
    make_box_m = max(0, len(MAKE_BOX_M_RE.findall(cleaned)) - len(MAKE_BOX_M_DEF_RE.findall(cleaned)))
    inst_part = len(INST_PART_RE.findall(cleaned))
    inst_wedge = len(INST_WEDGE_RE.findall(cleaned))
    cast_shadow_false = len(CAST_SHADOW_FALSE_RE.findall(cleaned))
    can_collide_false = len(CAN_COLLIDE_FALSE_RE.findall(cleaned))
    total = make_part + make_box_m + inst_part + inst_wedge
    return make_part, make_box_m, inst_part, inst_wedge, total, cast_shadow_false, can_collide_false


def main() -> int:
    if not MAP_BUILDER_DIR.is_dir():
        print(f"error: directory not found: {MAP_BUILDER_DIR}", file=sys.stderr)
        return 1

    files = sorted(MAP_BUILDER_DIR.glob("*.luau"), key=lambda p: p.name.lower())
    rows: list[tuple[str, tuple[int, int, int, int, int, int, int]]] = [
        (path.name, scan_file(path)) for path in files
    ]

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
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
