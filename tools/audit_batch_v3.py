#!/usr/bin/env python3
"""Static audit for Batch v3 of Simulasi Ujian SD.

Checks:
1. All 15 required Batch v3 Luau modules exist at their expected paths.
2. Every .luau file under src/ starts with `--!strict`.
3. Zero code usages of Enum.Material.Rubber, Enum.Material.CorrugatedMetal, or BlurEffect.
4. Zero `while true` loops in code across src/**/*.luau.
5. src/shared/Config.luau locks STUDS_PER_METER = 4.25, DAY_CYCLE_SECONDS = 360,
   and TOKO_SATI_UNDER_CONSTRUCTION = true.
6. DynamicNpcScheduleService.luau uses BulkMoveTo.
7. ActivityPropsBuilder.luau implements setActiveOwner stash swapping via ServerStorage.
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT_DIR = Path(__file__).resolve().parent.parent
SRC_DIR = ROOT_DIR / "src"
CONFIG_FILE = SRC_DIR / "shared" / "Config.luau"
DYNAMIC_NPC_FILE = SRC_DIR / "server" / "Services" / "DynamicNpcScheduleService.luau"
ACTIVITY_PROPS_FILE = SRC_DIR / "server" / "MapBuilder" / "ActivityPropsBuilder.luau"

REQUIRED_BATCH_V3_FILES: tuple[str, ...] = (
    "src/server/Services/SchoolScheduleService.luau",
    "src/server/Services/EconomyService.luau",
    "src/server/Services/UniformService.luau",
    "src/server/Services/NpcWaypointGraph.luau",
    "src/server/Services/DynamicNpcScheduleService.luau",
    "src/server/MapBuilder/CeremonyBuilder.luau",
    "src/server/Services/CeremonyService.luau",
    "src/server/MapBuilder/CanteenBuilder.luau",
    "src/server/Services/CanteenService.luau",
    "src/server/Services/WorshipService.luau",
    "src/server/MapBuilder/ActivityPropsBuilder.luau",
    "src/server/Services/ScoutSportService.luau",
    "src/client/SchoolScheduleUI.luau",
    "src/client/WardrobeCanteenUI.luau",
    "src/client/ActivityMiniUI.luau",
)

COMMENT_OR_STRING_RE = re.compile(
    r'(--\[(=*)\[|--[^\n]*|"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\')'
)

FORBIDDEN_PATTERNS: tuple[tuple[str, re.Pattern[str]], ...] = (
    ("Enum.Material.Rubber", re.compile(r"\bEnum\.Material\.Rubber\b")),
    ("Enum.Material.CorrugatedMetal", re.compile(r"\bEnum\.Material\.CorrugatedMetal\b")),
    ("BlurEffect", re.compile(r"\bBlurEffect\b")),
)
WHILE_TRUE_RE = re.compile(r"\bwhile\s+true\b")

CONFIG_LOCKS: tuple[tuple[str, re.Pattern[str]], ...] = (
    ("STUDS_PER_METER = 4.25", re.compile(r"\bSTUDS_PER_METER\s*=\s*4\.25(?![\d.])")),
    ("DAY_CYCLE_SECONDS = 360", re.compile(r"\bDAY_CYCLE_SECONDS\s*=\s*360(?![\d.])")),
    (
        "TOKO_SATI_UNDER_CONSTRUCTION = true",
        re.compile(r"\bTOKO_SATI_UNDER_CONSTRUCTION\s*=\s*true\b"),
    ),
)

BULK_MOVE_RE = re.compile(r":BulkMoveTo\s*\(")
SET_ACTIVE_OWNER_DEF_RE = re.compile(
    r"\bfunction\s+ActivityPropsBuilder\.setActiveOwner\s*\("
)
SERVER_STORAGE_RE = re.compile(r"\bServerStorage\b")
STASH_PARENT_RE = re.compile(r"\.Parent\s*=\s*stash\b")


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
                out.append(
                    "\n" * source[start : close_idx + len(close_marker)].count("\n")
                )
                pos = close_idx + len(close_marker)
        elif token.startswith("--"):
            pos = end
        else:
            out.append(token)
            pos = end

    return "".join(out)


def read_luau(path: Path) -> str:
    return path.read_text(encoding="utf-8-sig", errors="replace")


def check_required_files() -> tuple[str, list[str]]:
    missing: list[str] = []
    for rel in REQUIRED_BATCH_V3_FILES:
        if not (ROOT_DIR / rel).is_file():
            missing.append(f"missing required file: {rel}")
    found = len(REQUIRED_BATCH_V3_FILES) - len(missing)
    detail = f"{found}/{len(REQUIRED_BATCH_V3_FILES)} files present"
    return detail, missing


def check_src_luau_hygiene(
    luau_files: list[Path],
) -> tuple[
    tuple[str, list[str]],
    tuple[str, list[str]],
    tuple[str, list[str]],
]:
    strict_errors: list[str] = []
    forbidden_errors: list[str] = []
    while_true_errors: list[str] = []

    for path in luau_files:
        rel = path.relative_to(ROOT_DIR).as_posix()
        raw = read_luau(path)
        lines = raw.splitlines()
        if not lines or lines[0].strip() != "--!strict":
            strict_errors.append(f"{rel}:1: missing leading --!strict")

        code = strip_luau_comments(raw)
        for lineno, line in enumerate(code.splitlines(), start=1):
            for label, pattern in FORBIDDEN_PATTERNS:
                if pattern.search(line):
                    forbidden_errors.append(f"{rel}:{lineno}: forbidden usage of {label}")
            if WHILE_TRUE_RE.search(line):
                while_true_errors.append(f"{rel}:{lineno}: forbidden `while true` loop")

    total = len(luau_files)
    strict_detail = f"{total - len(strict_errors)}/{total} files start with --!strict"
    forbidden_detail = f"{len(forbidden_errors)} violations across {total} files"
    while_detail = f"{len(while_true_errors)} violations across {total} files"
    return (
        (strict_detail, strict_errors),
        (forbidden_detail, forbidden_errors),
        (while_detail, while_true_errors),
    )


def check_config_locks() -> tuple[str, list[str]]:
    if not CONFIG_FILE.is_file():
        return "Config.luau missing", ["missing src/shared/Config.luau"]

    code = strip_luau_comments(read_luau(CONFIG_FILE))
    errors: list[str] = []
    for label, pattern in CONFIG_LOCKS:
        if not pattern.search(code):
            errors.append(f"src/shared/Config.luau: missing or mismatched `{label}`")

    passed = len(CONFIG_LOCKS) - len(errors)
    return f"{passed}/{len(CONFIG_LOCKS)} constants locked", errors


def check_dynamic_npc_bulk_move() -> tuple[str, list[str]]:
    if not DYNAMIC_NPC_FILE.is_file():
        return "file missing", [
            "missing src/server/Services/DynamicNpcScheduleService.luau"
        ]

    code = strip_luau_comments(read_luau(DYNAMIC_NPC_FILE))
    count = len(BULK_MOVE_RE.findall(code))
    if count == 0:
        return "0 BulkMoveTo calls", [
            "src/server/Services/DynamicNpcScheduleService.luau: missing BulkMoveTo usage"
        ]
    return f"{count} BulkMoveTo call(s)", []


def check_activity_props_stash_swap() -> tuple[str, list[str]]:
    if not ACTIVITY_PROPS_FILE.is_file():
        return "file missing", [
            "missing src/server/MapBuilder/ActivityPropsBuilder.luau"
        ]

    code = strip_luau_comments(read_luau(ACTIVITY_PROPS_FILE))
    errors: list[str] = []
    if not SET_ACTIVE_OWNER_DEF_RE.search(code):
        errors.append(
            "src/server/MapBuilder/ActivityPropsBuilder.luau: missing ActivityPropsBuilder.setActiveOwner"
        )
    if not SERVER_STORAGE_RE.search(code):
        errors.append(
            "src/server/MapBuilder/ActivityPropsBuilder.luau: missing ServerStorage reference"
        )
    if not STASH_PARENT_RE.search(code):
        errors.append(
            "src/server/MapBuilder/ActivityPropsBuilder.luau: missing `.Parent = stash` swap"
        )

    if errors:
        return f"{3 - len(errors)}/3 stash-swap markers found", errors
    return "setActiveOwner + ServerStorage stash swap verified", []


def print_table(rows: list[tuple[str, str, str]]) -> None:
    check_w = max(len("Check"), *(len(r[0]) for r in rows))
    status_w = max(len("Status"), *(len(r[1]) for r in rows))
    detail_w = max(len("Details"), *(len(r[2]) for r in rows))

    sep = f"+-{'-' * check_w}-+-{'-' * status_w}-+-{'-' * detail_w}-+"
    print(sep)
    print(f"| {'Check':<{check_w}} | {'Status':<{status_w}} | {'Details':<{detail_w}} |")
    print(sep)
    for check_name, status, detail in rows:
        print(
            f"| {check_name:<{check_w}} | {status:<{status_w}} | {detail:<{detail_w}} |"
        )
    print(sep)


def main() -> int:
    if not SRC_DIR.is_dir():
        print(f"FAIL: directory not found: {SRC_DIR}", file=sys.stderr)
        return 1

    luau_files = sorted(
        SRC_DIR.rglob("*.luau"), key=lambda p: p.relative_to(ROOT_DIR).as_posix().lower()
    )

    req_detail, req_errors = check_required_files()
    (
        (strict_detail, strict_errors),
        (forbidden_detail, forbidden_errors),
        (while_detail, while_errors),
    ) = check_src_luau_hygiene(luau_files)
    cfg_detail, cfg_errors = check_config_locks()
    bulk_detail, bulk_errors = check_dynamic_npc_bulk_move()
    stash_detail, stash_errors = check_activity_props_stash_swap()

    checks: list[tuple[str, str, list[str]]] = [
        ("Required Batch v3 files", req_detail, req_errors),
        ("All src/**/*.luau --!strict", strict_detail, strict_errors),
        ("Forbidden materials/BlurEffect", forbidden_detail, forbidden_errors),
        ("Zero `while true` loops", while_detail, while_errors),
        ("Config.luau locked constants", cfg_detail, cfg_errors),
        ("DynamicNpcScheduleService BulkMoveTo", bulk_detail, bulk_errors),
        ("ActivityPropsBuilder stash swap", stash_detail, stash_errors),
    ]

    rows = [
        (name, "PASS" if not errs else "FAIL", detail) for name, detail, errs in checks
    ]
    all_errors = [err for _, _, errs in checks for err in errs]

    print("Batch v3 Audit Summary")
    print_table(rows)

    if all_errors:
        print(f"\nFAIL ({len(all_errors)} error(s)):")
        for err in all_errors:
            print(f"  - {err}")
        return 1

    print(f"\nPASS (0 errors across {len(luau_files)} .luau files)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
