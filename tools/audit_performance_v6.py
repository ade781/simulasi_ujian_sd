#!/usr/bin/env python3
"""Static performance and hygiene audit for src/server/MapBuilder/*.luau.

Reports part-creation call counts, CastShadow/CanCollide = false counts, checks
for zero code usages of forbidden materials/effects, and checks that no stale
3.57 hardcode remains in MapBuilder modules or src/shared/Config.luau.
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT_DIR = Path(__file__).resolve().parent.parent
MAP_BUILDER_DIR = ROOT_DIR / "src" / "server" / "MapBuilder"
CONFIG_FILE = ROOT_DIR / "src" / "shared" / "Config.luau"

COMMENT_OR_STRING_RE = re.compile(
    r'(--\[(=*)\[|--[^\n]*|"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\')'
)

MAKE_PART_RE = re.compile(r"(?<!\w)makePart\s*\(")
MAKE_PART_DEF_RE = re.compile(r"\bfunction\s+(?:[\w.:]+[.:])?makePart\s*\(")
MAKE_BOX_M_RE = re.compile(r"(?<!\w)makeBoxM\s*\(")
MAKE_BOX_M_DEF_RE = re.compile(r"\bfunction\s+(?:[\w.:]+[.:])?makeBoxM\s*\(")
INST_PART_RE = re.compile(r"""Instance\.new\s*\(\s*["']Part["']\s*\)""")
INST_WEDGE_RE = re.compile(r"""Instance\.new\s*\(\s*["']WedgePart["']\s*\)""")
CAST_SHADOW_FALSE_RE = re.compile(r"\bCastShadow\s*=\s*false\b")
CAN_COLLIDE_FALSE_RE = re.compile(r"\bCanCollide\s*=\s*false\b")

FORBIDDEN_PATTERNS = (
    ("Enum.Material.Rubber", re.compile(r"\bEnum\.Material\.Rubber\b")),
    ("Enum.Material.CorrugatedMetal", re.compile(r"\bEnum\.Material\.CorrugatedMetal\b")),
    ("BlurEffect", re.compile(r"\bBlurEffect\b")),
)
STALE_357_RE = re.compile(r"(?<![\d.])3\.57(?![\d.])")


def strip_luau_comments(source: str) -> str:
    """Strip Luau line and block comments while preserving strings and newlines."""
    out: list[str] = []
    pos = 0
    length = len(source)

    while pos < length:
        match = COMMENT_OR_STRING_RE.search(source, pos)
        if not match:
            out.append(source[pos:])
            break

        start, end = match.span()
        out.append(source[pos:start])
        token = match.group(1)

        if token.startswith("--[") and match.group(2) is not None:
            close_marker = f"]{match.group(2)}]"
            close_idx = source.find(close_marker, end)
            if close_idx == -1:
                out.append("\n" * source[start:].count("\n"))
                pos = length
            else:
                out.append("\n" * source[start : close_idx + len(close_marker)].count("\n"))
                pos = close_idx + len(close_marker)
        elif token.startswith("--"):
            pos = end
        else:
            out.append(token)
            pos = end

    return "".join(out)


def scan_map_file(path: Path) -> tuple[tuple[int, int, int, int, int, int, int], list[str]]:
    raw = path.read_text(encoding="utf-8-sig", errors="replace")
    code = strip_luau_comments(raw)
    rel = path.relative_to(ROOT_DIR).as_posix()

    make_part = max(0, len(MAKE_PART_RE.findall(code)) - len(MAKE_PART_DEF_RE.findall(code)))
    make_box_m = max(0, len(MAKE_BOX_M_RE.findall(code)) - len(MAKE_BOX_M_DEF_RE.findall(code)))
    inst_part = len(INST_PART_RE.findall(code))
    inst_wedge = len(INST_WEDGE_RE.findall(code))
    cast_shadow_false = len(CAST_SHADOW_FALSE_RE.findall(code))
    can_collide_false = len(CAN_COLLIDE_FALSE_RE.findall(code))
    total = make_part + make_box_m + inst_part + inst_wedge

    errors: list[str] = []
    for lineno, line in enumerate(code.splitlines(), start=1):
        for label, pattern in FORBIDDEN_PATTERNS:
            if pattern.search(line):
                errors.append(f"{rel}:{lineno}: forbidden usage of {label}")
        if STALE_357_RE.search(line):
            errors.append(f"{rel}:{lineno}: stale 3.57 hardcode")

    counts = (make_part, make_box_m, inst_part, inst_wedge, total, cast_shadow_false, can_collide_false)
    return counts, errors


def check_config_file(path: Path) -> list[str]:
    if not path.is_file():
        return [f"missing config file: {path.relative_to(ROOT_DIR).as_posix()}"]
    raw = path.read_text(encoding="utf-8-sig", errors="replace")
    code = strip_luau_comments(raw)
    rel = path.relative_to(ROOT_DIR).as_posix()
    return [
        f"{rel}:{lineno}: stale 3.57 hardcode"
        for lineno, line in enumerate(code.splitlines(), start=1)
        if STALE_357_RE.search(line)
    ]


def main() -> int:
    if not MAP_BUILDER_DIR.is_dir():
        print(f"FAIL: directory not found: {MAP_BUILDER_DIR}", file=sys.stderr)
        return 1

    files = sorted(MAP_BUILDER_DIR.glob("*.luau"), key=lambda p: p.name.lower())
    rows: list[tuple[str, tuple[int, int, int, int, int, int, int], int]] = []
    all_errors: list[str] = []

    for path in files:
        counts, errors = scan_map_file(path)
        rows.append((path.name, counts, len(errors)))
        all_errors.extend(errors)

    config_errors = check_config_file(CONFIG_FILE)
    all_errors.extend(config_errors)

    totals = [sum(counts[i] for _, counts, _ in rows) for i in range(7)]
    name_w = max((len(name) for name, _, _ in rows), default=4)
    name_w = max(name_w, len("File"), len("TOTAL"), len("Config.luau"))

    header = (
        f"{'File':<{name_w}}  {'makePart':>8}  {'makeBoxM':>8}  "
        f"{'Part':>4}  {'Wedge':>5}  {'Total':>5}  {'ShadowF':>7}  {'CollideF':>8}  {'Status':>6}"
    )
    sep = "-" * len(header)

    print("Performance v6 audit (src/server/MapBuilder/*.luau + src/shared/Config.luau)")
    print(header)
    print(sep)
    for name, c, err_count in rows:
        status = "FAIL" if err_count else "PASS"
        print(
            f"{name:<{name_w}}  {c[0]:>8}  {c[1]:>8}  "
            f"{c[2]:>4}  {c[3]:>5}  {c[4]:>5}  {c[5]:>7}  {c[6]:>8}  {status:>6}"
        )
    print(sep)
    cfg_status = "FAIL" if config_errors else "PASS"
    print(
        f"{'Config.luau':<{name_w}}  {'-':>8}  {'-':>8}  "
        f"{'-':>4}  {'-':>5}  {'-':>5}  {'-':>7}  {'-':>8}  {cfg_status:>6}"
    )
    overall = "FAIL" if all_errors else "PASS"
    print(
        f"{'TOTAL':<{name_w}}  {totals[0]:>8}  {totals[1]:>8}  "
        f"{totals[2]:>4}  {totals[3]:>5}  {totals[4]:>5}  {totals[5]:>7}  {totals[6]:>8}  {overall:>6}"
    )

    if all_errors:
        print("\nErrors:")
        for err in all_errors:
            print(f"  ERROR: {err}")

    print(f"\n{overall}: {len(files)} MapBuilder file(s) + Config.luau, {len(all_errors)} error(s)")
    return 1 if all_errors else 0


if __name__ == "__main__":
    raise SystemExit(main())
