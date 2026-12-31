#!/usr/bin/env python3
"""Verify courtyard slot mutual exclusion across Config, ActivityPropsBuilder, and ScoutSportService.

Checks:
- src/shared/Config.luau SCHOOL_SCHEDULE_SLOTS has zero overlapping time intervals
  between courtyard owners (upacara, olahraga, pramuka).
- src/server/MapBuilder/ActivityPropsBuilder.luau defines setActiveOwner and handles
  "olahraga", "pramuka", and stash clearing so OlahragaProps and PramukaProps are
  never simultaneously parented in the courtyard.
- src/server/Services/ScoutSportService.luau subscribes to onSlotChanged and invokes
  setActiveOwner.

Exits 0 if 0 errors, 1 otherwise.
"""

from __future__ import annotations

import re
from pathlib import Path

ROOT_DIR = Path(__file__).resolve().parent.parent
CONFIG_FILE = ROOT_DIR / "src" / "shared" / "Config.luau"
PROPS_BUILDER_FILE = ROOT_DIR / "src" / "server" / "MapBuilder" / "ActivityPropsBuilder.luau"
SCOUT_SPORT_FILE = ROOT_DIR / "src" / "server" / "Services" / "ScoutSportService.luau"

COURTYARD_OWNERS = ("upacara", "olahraga", "pramuka")
EPS = 1e-9

COMMENT_OR_STRING_RE = re.compile(
    r'(--\[(=*)\[|--[^\n]*|"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\')'
)
FIELD_KV_RE = re.compile(
    r'\b([A-Za-z_]\w*)\s*=\s*(?:"((?:\\.|[^"\\])*)"|\'((?:\\.|[^\'\\])*)\'|(-?\d+(?:\.\d+)?)(?![\d.])|(true|false)\b)'
)
SET_ACTIVE_OWNER_DEF_RE = re.compile(
    r"\bfunction\s+(?:[A-Za-z_]\w*[.:])?setActiveOwner\s*\(|\bsetActiveOwner\s*=\s*function\s*\("
)
STASH_CLEAR_RE = re.compile(
    r"\.\s*Parent\s*=\s*nil\b|\b(?:stash\w*|ServerStorage|propsStash|inactive\w*)\b",
    re.IGNORECASE,
)
PARENT_ASSIGN_RE = re.compile(r"\.\s*Parent\s*=")
ON_SLOT_CHANGED_CALL_RE = re.compile(
    r"\bx?pcall\s*\(\s*(?:[A-Za-z_]\w*[.:])?\s*onSlotChanged\s*(?:,|\))"
    r"|[.:]\s*onSlotChanged\s*\("
)
SET_ACTIVE_OWNER_CALL_RE = re.compile(
    r"\bx?pcall\s*\(\s*(?:[A-Za-z_]\w*[.:])?\s*setActiveOwner\s*(?:,|\))"
    r"|(?<!function\s)(?:[A-Za-z_]\w*[.:])?\bsetActiveOwner\s*\("
)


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


def _skip_string(text: str, pos: int) -> int:
    """Advance past a single- or double-quoted string starting at pos."""
    quote = text[pos]
    pos += 1
    length = len(text)
    while pos < length:
        ch = text[pos]
        if ch == "\\":
            pos += 2
            continue
        if ch == quote:
            return pos + 1
        pos += 1
    return length


def extract_table_body(code: str, field_name: str) -> str | None:
    """Extract the inner content of `<field_name> = [table.freeze(]{ ... }`."""
    pattern = re.compile(rf"\b{re.escape(field_name)}\s*=\s*(?:table\.freeze\s*\(\s*)?\{{")
    match = pattern.search(code)
    if not match:
        return None

    open_idx = match.end() - 1
    depth = 0
    pos = open_idx
    length = len(code)

    while pos < length:
        ch = code[pos]
        if ch in ('"', "'"):
            pos = _skip_string(code, pos)
            continue
        if ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0:
                return code[open_idx + 1 : pos]
        pos += 1

    return None


def extract_top_level_entries(table_body: str) -> list[str]:
    """Return inner text of each top-level `{ ... }` entry in a Luau table body."""
    entries: list[str] = []
    depth = 0
    entry_start = -1
    pos = 0
    length = len(table_body)

    while pos < length:
        ch = table_body[pos]
        if ch in ('"', "'"):
            pos = _skip_string(table_body, pos)
            continue
        if ch == "{":
            depth += 1
            if depth == 1:
                entry_start = pos + 1
        elif ch == "}":
            if depth == 1 and entry_start != -1:
                entries.append(table_body[entry_start:pos])
                entry_start = -1
            depth = max(0, depth - 1)
        pos += 1

    return entries


def parse_entry_fields(entry_body: str) -> dict[str, tuple[str, str]]:
    """Parse scalar fields of a schedule slot entry as `{key: (kind, raw_value)}`."""
    fields: dict[str, tuple[str, str]] = {}
    for match in FIELD_KV_RE.finditer(entry_body):
        key = match.group(1)
        if match.group(2) is not None:
            fields[key] = ("str", match.group(2))
        elif match.group(3) is not None:
            fields[key] = ("str", match.group(3))
        elif match.group(4) is not None:
            fields[key] = ("num", match.group(4))
        elif match.group(5) is not None:
            fields[key] = ("bool", match.group(5))
    return fields


def read_stripped(path: Path) -> tuple[str | None, str | None]:
    """Read a Luau file and strip comments, returning `(code, error)`."""
    if not path.is_file():
        return None, f"Missing file: {path.relative_to(ROOT_DIR).as_posix()}"
    try:
        raw = path.read_text(encoding="utf-8-sig", errors="replace")
    except OSError as exc:
        return None, f"Unable to read {path.relative_to(ROOT_DIR).as_posix()}: {exc}"
    return strip_luau_comments(raw), None


def check_config_slots() -> tuple[list[str], int]:
    """Check Config.luau SCHOOL_SCHEDULE_SLOTS for courtyard owner overlaps."""
    code, err = read_stripped(CONFIG_FILE)
    if err is not None or code is None:
        return [err or "Unable to read Config.luau"], 0

    body = extract_table_body(code, "SCHOOL_SCHEDULE_SLOTS")
    if body is None:
        return ["Config.luau: SCHOOL_SCHEDULE_SLOTS table is missing"], 0

    entries = extract_top_level_entries(body)
    if not entries:
        return ["Config.luau: SCHOOL_SCHEDULE_SLOTS has no entries"], 0

    errors: list[str] = []
    owner_slots: list[tuple[str, str, float, float]] = []

    for idx, entry in enumerate(entries, start=1):
        fields = parse_entry_fields(entry)
        slot_id = fields["id"][1] if "id" in fields else f"slot_{idx}"
        start_f = fields.get("startHour")
        end_f = fields.get("endHour")
        owner_f = fields.get("courtyardOwner")

        if not start_f or start_f[0] != "num" or not end_f or end_f[0] != "num":
            errors.append(f"Config.luau: slot '{slot_id}' missing numeric startHour/endHour")
            continue

        start_h = float(start_f[1])
        end_h = float(end_f[1])
        if end_h <= start_h + EPS:
            errors.append(
                f"Config.luau: slot '{slot_id}' has invalid interval ({start_h}..{end_h})"
            )
            continue

        if owner_f and owner_f[0] == "str" and owner_f[1] in COURTYARD_OWNERS:
            owner_slots.append((slot_id, owner_f[1], start_h, end_h))

    present_owners = {owner for _, owner, _, _ in owner_slots}
    for req_owner in COURTYARD_OWNERS:
        if req_owner not in present_owners:
            errors.append(
                f"Config.luau: SCHOOL_SCHEDULE_SLOTS missing courtyardOwner '{req_owner}'"
            )

    for i, (id_a, owner_a, start_a, end_a) in enumerate(owner_slots):
        for id_b, owner_b, start_b, end_b in owner_slots[i + 1 :]:
            if max(start_a, start_b) < min(end_a, end_b) - EPS:
                errors.append(
                    f"Config.luau: courtyard overlap between '{id_a}' ({owner_a}, "
                    f"{start_a}..{end_a}) and '{id_b}' ({owner_b}, {start_b}..{end_b})"
                )

    return errors, len(owner_slots)


def check_activity_props_builder() -> list[str]:
    """Check ActivityPropsBuilder.luau defines setActiveOwner with exclusive stash handling."""
    code, err = read_stripped(PROPS_BUILDER_FILE)
    if err is not None or code is None:
        return [err or "Unable to read ActivityPropsBuilder.luau"]

    errors: list[str] = []
    def_match = SET_ACTIVE_OWNER_DEF_RE.search(code)
    if not def_match:
        errors.append("ActivityPropsBuilder.luau: missing setActiveOwner function definition")

    for owner in ("olahraga", "pramuka"):
        if not re.search(rf"""["']{re.escape(owner)}["']""", code):
            errors.append(f"ActivityPropsBuilder.luau: missing handler for owner '{owner}'")

    for prop_name in ("OlahragaProps", "PramukaProps"):
        if prop_name not in code:
            errors.append(f"ActivityPropsBuilder.luau: missing '{prop_name}' prop group")

    if not PARENT_ASSIGN_RE.search(code):
        errors.append(
            "ActivityPropsBuilder.luau: missing '.Parent =' reparenting for courtyard props"
        )

    if not STASH_CLEAR_RE.search(code):
        errors.append(
            "ActivityPropsBuilder.luau: missing stash/nil clearing so OlahragaProps and "
            "PramukaProps cannot be parented in the courtyard simultaneously"
        )

    has_branch = bool(re.search(r"\bif\b", code)) or bool(
        re.search(r"\band\b.*\bor\b", code)
    )
    if not has_branch:
        errors.append(
            "ActivityPropsBuilder.luau: setActiveOwner lacks conditional owner switching"
        )

    return errors


def check_scout_sport_service() -> list[str]:
    """Check ScoutSportService.luau subscribes to onSlotChanged and invokes setActiveOwner."""
    code, err = read_stripped(SCOUT_SPORT_FILE)
    if err is not None or code is None:
        return [err or "Unable to read ScoutSportService.luau"]

    errors: list[str] = []
    if not ON_SLOT_CHANGED_CALL_RE.search(code):
        errors.append("ScoutSportService.luau: does not subscribe to onSlotChanged")

    has_call = False
    for match in SET_ACTIVE_OWNER_CALL_RE.finditer(code):
        line_start = code.rfind("\n", 0, match.start()) + 1
        prefix = code[line_start : match.start()]
        if re.search(r"\bfunction\b", prefix):
            continue
        has_call = True
        break

    if not has_call:
        errors.append("ScoutSportService.luau: does not invoke setActiveOwner")

    return errors


def _status(errors: list[str]) -> str:
    return "PASS" if not errors else f"FAIL ({len(errors)} error(s))"


def main() -> int:
    config_errors, owner_slot_count = check_config_slots()
    props_errors = check_activity_props_builder()
    service_errors = check_scout_sport_service()

    all_errors = config_errors + props_errors + service_errors

    print("Courtyard Slot Verification Summary")
    print(
        f"  1. Config.luau (SCHOOL_SCHEDULE_SLOTS, {owner_slot_count} courtyard slots): "
        f"{_status(config_errors)}"
    )
    print(
        f"  2. ActivityPropsBuilder.luau (setActiveOwner & stash): "
        f"{_status(props_errors)}"
    )
    print(
        f"  3. ScoutSportService.luau (onSlotChanged -> setActiveOwner): "
        f"{_status(service_errors)}"
    )

    if all_errors:
        print(f"FAIL: {len(all_errors)} error(s) found:")
        for err in all_errors:
            print(f"  - {err}")
        return 1

    print("PASS: All courtyard slot checks passed (0 errors).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
