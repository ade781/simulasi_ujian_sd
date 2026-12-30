#!/usr/bin/env python3
"""Static 60 FPS mobile performance, budget, and cleanup audit for Batch v4."""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT_DIR = Path(__file__).resolve().parent.parent
SRC_DIR = ROOT_DIR / "src"
CONFIG_FILE = SRC_DIR / "shared" / "Config.luau"
MAP_BUILDER_DIR = SRC_DIR / "server" / "MapBuilder"
SERVICES_DIR = SRC_DIR / "server" / "Services"
CLIENT_INIT_FILE = SRC_DIR / "client" / "init.client.luau"

COMMENT_OR_STRING_RE = re.compile(
    r'(--\[(=*)\[|--[^\n]*|"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\')'
)

FORBIDDEN_PATTERNS: tuple[tuple[str, re.Pattern[str]], ...] = (
    ("BlurEffect", re.compile(r"\bBlurEffect\b")),
    ("Enum.Material.Rubber", re.compile(r"\bEnum\.Material\.Rubber\b")),
    ("Enum.Material.CorrugatedMetal", re.compile(r"\bEnum\.Material\.CorrugatedMetal\b")),
    ("while true loop", re.compile(r"\bwhile(?:\s+|\s*\(\s*)true\b")),
)
STALE_357_RE = re.compile(r"(?<![\d.])3\.57(?![\d.])")
STUDS_PER_METER_RE = re.compile(r"\bSTUDS_PER_METER\s*=\s*(-?\d+(?:\.\d+)?)(?![\d.])")

MAKE_PART_RE = re.compile(r"(?<!\w)makePart\s*\(")
MAKE_PART_DEF_RE = re.compile(r"\bfunction\s+(?:[\w.:]+[.:])?makePart\s*\(")
MAKE_BOX_M_RE = re.compile(r"(?<!\w)makeBoxM\s*\(")
MAKE_BOX_M_DEF_RE = re.compile(r"\bfunction\s+(?:[\w.:]+[.:])?makeBoxM\s*\(")
INST_PART_RE = re.compile(
    r"""Instance\.new\s*\(\s*["'](?:Part|WedgePart|CornerWedgePart|MeshPart|TrussPart|Seat|VehicleSeat|SpawnLocation)["']\s*\)"""
)
INST_HIGHLIGHT_RE = re.compile(r"""Instance\.new\s*\(\s*["']Highlight["']\s*\)""")
INST_TRAIL_RE = re.compile(r"""Instance\.new\s*\(\s*["']Trail["']\s*\)""")
INST_PARTICLE_RE = re.compile(r"""Instance\.new\s*\(\s*["']ParticleEmitter["']\s*\)""")

MAX_PARTS_CONST_RE = re.compile(r"\bMAX_PARTS_PER_CHARACTER\s*=\s*(\d+)\b")
MASSLESS_TRUE_RE = re.compile(r"\bMassless\s*=\s*true\b")
CAN_COLLIDE_FALSE_RE = re.compile(r"\bCanCollide\s*=\s*false\b")
CAST_SHADOW_FALSE_RE = re.compile(r"\bCastShadow\s*=\s*false\b")
TRAIL_LIFETIME_RE = re.compile(r"\.Lifetime\s*=")
TRAIL_MAX_LENGTH_RE = re.compile(r"\.MaxLength\s*=")
TRAIL_LIFETIME_CONST_RE = re.compile(r"\bTRAIL_LIFETIME\s*=\s*(\d+(?:\.\d+)?)\b")
TRAIL_MAX_LENGTH_CONST_RE = re.compile(r"\bTRAIL_MAX_LENGTH\s*=\s*(\d+(?:\.\d+)?)\b")
TRAIL_LIFETIME_NUM_RE = re.compile(r"\.Lifetime\s*=\s*(\d+(?:\.\d+)?)\b")
TRAIL_MAX_LENGTH_NUM_RE = re.compile(r"\.MaxLength\s*=\s*(\d+(?:\.\d+)?)\b")
PARTICLE_CAP_RE = re.compile(r"\.(?:Rate|Lifetime)\s*=")

MAX_POOLED_HIGHLIGHTS_RE = re.compile(r"\bMAX_POOLED_HIGHLIGHTS\s*=\s*(\d+)\b")
HIGHLIGHT_POOL_LOOP_RE = re.compile(r"\bfor\s+\w+\s*=\s*1\s*,\s*MAX_POOLED_HIGHLIGHTS\b")
PLAYER_REMOVING_HOOK_RE = re.compile(r"\bPlayers\.PlayerRemoving\s*:\s*Connect\b")

EXPECTED_STUDS_PER_METER = 4.25
TOURNAMENT_BOARD_MAX_CALLS = 14
LOCKER_ROOM_MAX_CALLS = 28
ACCESSORY_MAX_PARTS = 6
ACCESSORY_MAX_TRAIL_LIFETIME = 1.0
ACCESSORY_MAX_TRAIL_LENGTH = 12.0
CLIENT_MAX_POOLED_HIGHLIGHTS = 2

STATEFUL_V4_SERVICES: tuple[str, ...] = (
    "DataPersistenceService",
    "DuelService",
    "DuelMatchmakingService",
    "TournamentService",
    "SocialInviteService",
    "QuestService",
    "StoryArcService",
    "DialogService",
    "TextChatCommandService",
    "LockerService",
    "AccessoryVisualService",
    "AdaptivePracticeService",
)


class Reporter:
    """Collects structured [PASS] / [WARN] / [FAIL] audit lines."""

    def __init__(self) -> None:
        self.passes = 0
        self.warns = 0
        self.fails = 0

    def ok(self, label: str, detail: str) -> None:
        self.passes += 1
        print(f"[PASS] {label}: {detail}")

    def warn(self, label: str, detail: str) -> None:
        self.warns += 1
        print(f"[WARN] {label}: {detail}")

    def fail(self, label: str, detail: str) -> None:
        self.fails += 1
        print(f"[FAIL] {label}: {detail}")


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


def read_stripped(path: Path) -> str:
    raw = path.read_text(encoding="utf-8-sig", errors="replace")
    return strip_luau_comments(raw)


def count_part_call_sites(code: str) -> int:
    make_part = max(0, len(MAKE_PART_RE.findall(code)) - len(MAKE_PART_DEF_RE.findall(code)))
    make_box_m = max(0, len(MAKE_BOX_M_RE.findall(code)) - len(MAKE_BOX_M_DEF_RE.findall(code)))
    inst_part = len(INST_PART_RE.findall(code))
    return make_part + make_box_m + inst_part


def audit_global_mobile_rules(rep: Reporter) -> None:
    if not SRC_DIR.is_dir():
        rep.fail("src directory", f"missing directory: {SRC_DIR.relative_to(ROOT_DIR).as_posix()}")
        return

    files = sorted(SRC_DIR.rglob("*.luau"), key=lambda p: p.as_posix().lower())
    forbidden_hits: list[str] = []
    stale_hits: list[str] = []

    for path in files:
        rel = path.relative_to(ROOT_DIR).as_posix()
        code = read_stripped(path)
        for lineno, line in enumerate(code.splitlines(), start=1):
            for label, pattern in FORBIDDEN_PATTERNS:
                if pattern.search(line):
                    forbidden_hits.append(f"{rel}:{lineno}: {label}")
            if STALE_357_RE.search(line):
                stale_hits.append(f"{rel}:{lineno}: stale 3.57")

    if forbidden_hits:
        rep.fail(
            "Forbidden patterns",
            f"{len(forbidden_hits)} hit(s): " + "; ".join(forbidden_hits),
        )
    else:
        rep.ok(
            "Forbidden patterns",
            f"0 hits across {len(files)} Luau file(s) "
            "(BlurEffect, Rubber, CorrugatedMetal, while true)",
        )

    if stale_hits:
        rep.fail("Scale 3.57", f"{len(stale_hits)} hit(s): " + "; ".join(stale_hits))
    else:
        rep.ok("Scale 3.57", f"0 stale 3.57 hardcode(s) across {len(files)} Luau file(s)")

    if not CONFIG_FILE.is_file():
        rep.fail("Config.STUDS_PER_METER", "missing src/shared/Config.luau")
        return

    cfg_code = read_stripped(CONFIG_FILE)
    match = STUDS_PER_METER_RE.search(cfg_code)
    if not match:
        rep.fail("Config.STUDS_PER_METER", "STUDS_PER_METER assignment not found")
        return

    value = float(match.group(1))
    if value == EXPECTED_STUDS_PER_METER:
        rep.ok("Config.STUDS_PER_METER", f"{value} == {EXPECTED_STUDS_PER_METER}")
    else:
        rep.fail("Config.STUDS_PER_METER", f"expected {EXPECTED_STUDS_PER_METER}, got {value}")


def audit_builder_budget(rep: Reporter, filename: str, max_calls: int) -> None:
    path = MAP_BUILDER_DIR / filename
    label = f"Budget {filename}"
    if not path.is_file():
        rep.fail(label, f"missing {path.relative_to(ROOT_DIR).as_posix()}")
        return

    calls = count_part_call_sites(read_stripped(path))
    if calls <= max_calls:
        rep.ok(label, f"{calls} <= {max_calls} part-creation call site(s)")
    else:
        rep.fail(label, f"{calls} > {max_calls} part-creation call site(s)")


def _resolve_numeric_cap(
    code: str, const_re: re.Pattern[str], literal_re: re.Pattern[str]
) -> float | None:
    const_match = const_re.search(code)
    if const_match:
        return float(const_match.group(1))
    lit_match = literal_re.search(code)
    if lit_match:
        return float(lit_match.group(1))
    return None


def audit_accessory_service(rep: Reporter) -> None:
    path = SERVICES_DIR / "AccessoryVisualService.luau"
    label = "Budget AccessoryVisualService"
    if not path.is_file():
        rep.fail(label, f"missing {path.relative_to(ROOT_DIR).as_posix()}")
        return

    code = read_stripped(path)

    cap_match = MAX_PARTS_CONST_RE.search(code)
    if not cap_match:
        rep.fail(f"{label} part cap", "MAX_PARTS_PER_CHARACTER constant not found")
    else:
        cap_val = int(cap_match.group(1))
        refs = len(re.findall(r"\bMAX_PARTS_PER_CHARACTER\b", code))
        if cap_val <= ACCESSORY_MAX_PARTS and refs >= 2:
            rep.ok(
                f"{label} part cap",
                f"MAX_PARTS_PER_CHARACTER={cap_val} <= {ACCESSORY_MAX_PARTS} ({refs} refs)",
            )
        elif cap_val > ACCESSORY_MAX_PARTS:
            rep.fail(
                f"{label} part cap",
                f"MAX_PARTS_PER_CHARACTER={cap_val} > {ACCESSORY_MAX_PARTS}",
            )
        else:
            rep.fail(
                f"{label} part cap",
                "MAX_PARTS_PER_CHARACTER defined but not enforced",
            )

    missing_props: list[str] = []
    if not MASSLESS_TRUE_RE.search(code):
        missing_props.append("Massless = true")
    if not CAN_COLLIDE_FALSE_RE.search(code):
        missing_props.append("CanCollide = false")
    if not CAST_SHADOW_FALSE_RE.search(code):
        missing_props.append("CastShadow = false")

    if missing_props:
        rep.fail(f"{label} physics", "missing " + ", ".join(missing_props))
    else:
        rep.ok(
            f"{label} physics",
            "Massless=true, CanCollide=false, CastShadow=false present",
        )

    trail_calls = len(INST_TRAIL_RE.findall(code))
    particle_calls = len(INST_PARTICLE_RE.findall(code))
    effect_errors: list[str] = []

    if trail_calls > 1:
        effect_errors.append(f"{trail_calls} Trail call sites (> 1)")
    elif trail_calls == 1:
        if not TRAIL_LIFETIME_RE.search(code) or not TRAIL_MAX_LENGTH_RE.search(code):
            effect_errors.append("Trail missing Lifetime or MaxLength cap")
        else:
            lifetime = _resolve_numeric_cap(code, TRAIL_LIFETIME_CONST_RE, TRAIL_LIFETIME_NUM_RE)
            max_len = _resolve_numeric_cap(code, TRAIL_MAX_LENGTH_CONST_RE, TRAIL_MAX_LENGTH_NUM_RE)
            if lifetime is None or not (0.0 < lifetime <= ACCESSORY_MAX_TRAIL_LIFETIME):
                effect_errors.append(
                    f"Trail Lifetime cap invalid ({lifetime!r}, expected 0 < v <= {ACCESSORY_MAX_TRAIL_LIFETIME})"
                )
            if max_len is None or not (0.0 < max_len <= ACCESSORY_MAX_TRAIL_LENGTH):
                effect_errors.append(
                    f"Trail MaxLength cap invalid ({max_len!r}, expected 0 < v <= {ACCESSORY_MAX_TRAIL_LENGTH})"
                )

    if particle_calls > 1:
        effect_errors.append(f"{particle_calls} ParticleEmitter call sites (> 1)")
    elif particle_calls == 1 and not PARTICLE_CAP_RE.search(code):
        effect_errors.append("ParticleEmitter missing Rate/Lifetime cap")

    if effect_errors:
        rep.fail(f"{label} effects", "; ".join(effect_errors))
    else:
        rep.ok(
            f"{label} effects",
            f"Trail={trail_calls} (capped), ParticleEmitter={particle_calls}",
        )


def audit_highlight_budgets(rep: Reporter) -> None:
    srv_path = SERVICES_DIR / "InteractiveHighlightService.luau"
    srv_label = "Budget InteractiveHighlightService"
    if not srv_path.is_file():
        rep.fail(srv_label, f"missing {srv_path.relative_to(ROOT_DIR).as_posix()}")
    else:
        srv_code = read_stripped(srv_path)
        srv_hits = len(INST_HIGHLIGHT_RE.findall(srv_code))
        if srv_hits == 0:
            rep.ok(srv_label, "0 server Highlight instances created")
        else:
            rep.fail(srv_label, f"found {srv_hits} Instance.new('Highlight') call(s) on server")

    cli_label = "Budget client Highlight pool"
    if not CLIENT_INIT_FILE.is_file():
        rep.fail(cli_label, f"missing {CLIENT_INIT_FILE.relative_to(ROOT_DIR).as_posix()}")
        return

    cli_code = read_stripped(CLIENT_INIT_FILE)
    pool_match = MAX_POOLED_HIGHLIGHTS_RE.search(cli_code)
    hl_calls = len(INST_HIGHLIGHT_RE.findall(cli_code))
    uses_pool_loop = HIGHLIGHT_POOL_LOOP_RE.search(cli_code) is not None

    if not pool_match:
        rep.fail(cli_label, "MAX_POOLED_HIGHLIGHTS constant not found")
        return

    pool_val = int(pool_match.group(1))
    if pool_val > CLIENT_MAX_POOLED_HIGHLIGHTS:
        rep.fail(
            cli_label,
            f"MAX_POOLED_HIGHLIGHTS={pool_val} > {CLIENT_MAX_POOLED_HIGHLIGHTS}",
        )
    elif uses_pool_loop and hl_calls > 1:
        rep.fail(
            cli_label,
            f"MAX_POOLED_HIGHLIGHTS={pool_val} with {hl_calls} Highlight call sites (> 1)",
        )
    elif not uses_pool_loop and hl_calls > CLIENT_MAX_POOLED_HIGHLIGHTS:
        rep.fail(
            cli_label,
            f"{hl_calls} Highlight call sites (> {CLIENT_MAX_POOLED_HIGHLIGHTS})",
        )
    else:
        rep.ok(
            cli_label,
            f"MAX_POOLED_HIGHLIGHTS={pool_val} <= {CLIENT_MAX_POOLED_HIGHLIGHTS}, "
            f"{hl_calls} Highlight call site(s)",
        )


def audit_player_removing_hooks(rep: Reporter) -> None:
    missing_files: list[str] = []
    missing_hooks: list[str] = []

    for svc_name in STATEFUL_V4_SERVICES:
        path = SERVICES_DIR / f"{svc_name}.luau"
        if not path.is_file():
            missing_files.append(svc_name)
            continue
        code = read_stripped(path)
        if not PLAYER_REMOVING_HOOK_RE.search(code):
            missing_hooks.append(svc_name)

    if missing_files:
        rep.fail(
            "PlayerRemoving files",
            f"missing {len(missing_files)} service(s): " + ", ".join(missing_files),
        )
    if missing_hooks:
        rep.fail(
            "PlayerRemoving hooks",
            f"missing hook in {len(missing_hooks)} service(s): " + ", ".join(missing_hooks),
        )
    if not missing_files and not missing_hooks:
        rep.ok(
            "PlayerRemoving hooks",
            f"all {len(STATEFUL_V4_SERVICES)}/{len(STATEFUL_V4_SERVICES)} "
            "stateful Batch v4 services hook Players.PlayerRemoving",
        )


def main() -> int:
    rep = Reporter()
    print("=== Performance v4 Audit (Batch v4 Phase 10) ===")

    audit_global_mobile_rules(rep)
    audit_builder_budget(rep, "TournamentBoardBuilder.luau", TOURNAMENT_BOARD_MAX_CALLS)
    audit_builder_budget(rep, "LockerRoomBuilder.luau", LOCKER_ROOM_MAX_CALLS)
    audit_accessory_service(rep)
    audit_highlight_budgets(rep)
    audit_player_removing_hooks(rep)

    print(f"Summary: {rep.passes} passed, {rep.warns} warning(s), {rep.fails} failed")
    return 1 if rep.fails > 0 else 0


if __name__ == "__main__":
    raise SystemExit(main())
