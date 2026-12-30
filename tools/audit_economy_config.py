#!/usr/bin/env python3
"""Static audit for economy, schedule, and scale settings in src/shared/Config.luau."""

from __future__ import annotations

import math
import re
import sys
from pathlib import Path

ROOT_DIR = Path(__file__).resolve().parent.parent
CONFIG_FILE = ROOT_DIR / "src" / "shared" / "Config.luau"

COMMENT_OR_STRING_RE = re.compile(
    r'(--\[(=*)\[|--[^\n]*|"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\')'
)
FIELD_KV_RE = re.compile(
    r'\b([A-Za-z_]\w*)\s*=\s*(?:"((?:\\.|[^"\\])*)"|\'((?:\\.|[^\'\\])*)\'|(-?\d+(?:\.\d+)?)(?![\d.])|(true|false)\b)'
)
INT_LITERAL_RE = re.compile(r"^\d+$")

EXPECTED_DAY_CYCLE_SECONDS = 360
EXPECTED_STUDS_PER_METER = 4.25
EXPECTED_SCHEDULE_COUNT = 6
EXPECTED_DAY_START = 7.0
EXPECTED_DAY_END = 13.5
REQUIRED_COURTYARD_OWNERS = ("upacara", "olahraga", "pramuka")
VALID_COURTYARD_OWNERS = frozenset({"none", *REQUIRED_COURTYARD_OWNERS})
EXPECTED_CANTEEN_COUNT = 6
EXPECTED_UNIFORM_COUNT = 4
EPS = 1e-9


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


def strip_nested_tables(entry_body: str) -> str:
    """Remove nested `{ ... }` blocks so only top-level fields of an entry remain."""
    out: list[str] = []
    depth = 0
    pos = 0
    length = len(entry_body)

    while pos < length:
        ch = entry_body[pos]
        if ch in ('"', "'"):
            end = _skip_string(entry_body, pos)
            if depth == 0:
                out.append(entry_body[pos:end])
            pos = end
            continue
        if ch == "{":
            depth += 1
        elif ch == "}":
            depth = max(0, depth - 1)
        elif depth == 0:
            out.append(ch)
        pos += 1

    return "".join(out)


def parse_entry_fields(entry_body: str) -> dict[str, tuple[str, str]]:
    """Parse top-level scalar fields of an entry as `{key: (kind, raw_value)}`."""
    flat = strip_nested_tables(entry_body)
    fields: dict[str, tuple[str, str]] = {}
    for match in FIELD_KV_RE.finditer(flat):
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


def parse_scalar_number(code: str, name: str) -> tuple[float, str] | None:
    match = re.search(rf"\b{re.escape(name)}\s*=\s*(-?\d+(?:\.\d+)?)\b", code)
    if not match:
        return None
    raw = match.group(1)
    return float(raw), raw


def parse_scalar_bool(code: str, name: str) -> bool | None:
    match = re.search(rf"\b{re.escape(name)}\s*=\s*(true|false)\b", code)
    if not match:
        return None
    return match.group(1) == "true"


def audit_scalars(code: str) -> list[str]:
    errors: list[str] = []

    day_cycle = parse_scalar_number(code, "DAY_CYCLE_SECONDS")
    if day_cycle is None:
        errors.append("DAY_CYCLE_SECONDS is missing")
    elif not math.isclose(day_cycle[0], EXPECTED_DAY_CYCLE_SECONDS, abs_tol=EPS):
        errors.append(
            f"DAY_CYCLE_SECONDS expected {EXPECTED_DAY_CYCLE_SECONDS}, got {day_cycle[1]}"
        )

    toko_uc = parse_scalar_bool(code, "TOKO_SATI_UNDER_CONSTRUCTION")
    if toko_uc is not True:
        errors.append(
            f"TOKO_SATI_UNDER_CONSTRUCTION expected true, got {toko_uc!r}"
        )

    studs = parse_scalar_number(code, "STUDS_PER_METER")
    if studs is None:
        errors.append("STUDS_PER_METER is missing")
    elif not math.isclose(studs[0], EXPECTED_STUDS_PER_METER, abs_tol=EPS):
        errors.append(
            f"STUDS_PER_METER expected {EXPECTED_STUDS_PER_METER}, got {studs[1]}"
        )

    return errors


def audit_schedule(code: str) -> list[str]:
    errors: list[str] = []
    body = extract_table_body(code, "SCHOOL_SCHEDULE_SLOTS")
    if body is None:
        return ["SCHOOL_SCHEDULE_SLOTS table is missing"]

    entries = extract_top_level_entries(body)
    if len(entries) != EXPECTED_SCHEDULE_COUNT:
        errors.append(
            f"SCHOOL_SCHEDULE_SLOTS expected {EXPECTED_SCHEDULE_COUNT} slots, got {len(entries)}"
        )

    slots: list[tuple[str, float, float, str]] = []
    seen_ids: set[str] = set()

    for idx, entry in enumerate(entries, start=1):
        fields = parse_entry_fields(entry)
        slot_id_f = fields.get("id")
        start_f = fields.get("startHour")
        end_f = fields.get("endHour")
        owner_f = fields.get("courtyardOwner")

        if not slot_id_f or slot_id_f[0] != "str" or not slot_id_f[1]:
            errors.append(f"SCHOOL_SCHEDULE_SLOTS[{idx}]: missing or invalid id")
            slot_id = f"<slot_{idx}>"
        else:
            slot_id = slot_id_f[1]
            if slot_id in seen_ids:
                errors.append(f"SCHOOL_SCHEDULE_SLOTS: duplicate slot id '{slot_id}'")
            seen_ids.add(slot_id)

        if not start_f or start_f[0] != "num" or not end_f or end_f[0] != "num":
            errors.append(f"SCHOOL_SCHEDULE_SLOTS[{idx}] ({slot_id}): missing startHour/endHour")
            continue

        start_h = float(start_f[1])
        end_h = float(end_f[1])
        if end_h <= start_h + EPS:
            errors.append(
                f"SCHOOL_SCHEDULE_SLOTS[{idx}] ({slot_id}): endHour ({end_h}) <= startHour ({start_h})"
            )

        if not owner_f or owner_f[0] != "str" or owner_f[1] not in VALID_COURTYARD_OWNERS:
            errors.append(
                f"SCHOOL_SCHEDULE_SLOTS[{idx}] ({slot_id}): invalid courtyardOwner {owner_f!r}"
            )
            owner = "invalid"
        else:
            owner = owner_f[1]

        slots.append((slot_id, start_h, end_h, owner))

    if not slots:
        return errors

    # Verify contiguous non-overlapping coverage of 7.0..13.5 in chronological order.
    ordered = sorted(slots, key=lambda s: (s[1], s[2]))
    if not math.isclose(ordered[0][1], EXPECTED_DAY_START, abs_tol=EPS):
        errors.append(
            f"SCHOOL_SCHEDULE_SLOTS starts at {ordered[0][1]}, expected {EXPECTED_DAY_START}"
        )
    if not math.isclose(ordered[-1][2], EXPECTED_DAY_END, abs_tol=EPS):
        errors.append(
            f"SCHOOL_SCHEDULE_SLOTS ends at {ordered[-1][2]}, expected {EXPECTED_DAY_END}"
        )

    for prev, curr in zip(ordered, ordered[1:]):
        if curr[1] < prev[2] - EPS:
            errors.append(
                f"SCHOOL_SCHEDULE_SLOTS overlap between '{prev[0]}' ({prev[1]}..{prev[2]}) "
                f"and '{curr[0]}' ({curr[1]}..{curr[2]})"
            )
        elif curr[1] > prev[2] + EPS:
            errors.append(
                f"SCHOOL_SCHEDULE_SLOTS gap between '{prev[0]}' (ends {prev[2]}) "
                f"and '{curr[0]}' (starts {curr[1]})"
            )

    # Verify courtyard owners (upacara, olahraga, pramuka) are present and mutually exclusive.
    active_courtyard = [s for s in slots if s[3] in REQUIRED_COURTYARD_OWNERS]
    present_owners = {s[3] for s in active_courtyard}
    for req_owner in REQUIRED_COURTYARD_OWNERS:
        if req_owner not in present_owners:
            errors.append(f"SCHOOL_SCHEDULE_SLOTS missing courtyardOwner '{req_owner}'")

    for i, a in enumerate(active_courtyard):
        for b in active_courtyard[i + 1 :]:
            if max(a[1], b[1]) < min(a[2], b[2]) - EPS:
                errors.append(
                    f"SCHOOL_SCHEDULE_SLOTS courtyard owner overlap: "
                    f"'{a[3]}' ({a[1]}..{a[2]}) vs '{b[3]}' ({b[1]}..{b[2]})"
                )

    return errors


def audit_canteen(code: str) -> list[str]:
    errors: list[str] = []
    body = extract_table_body(code, "CANTEEN_MENU")
    if body is None:
        return ["CANTEEN_MENU table is missing"]

    entries = extract_top_level_entries(body)
    if len(entries) != EXPECTED_CANTEEN_COUNT:
        errors.append(
            f"CANTEEN_MENU expected {EXPECTED_CANTEEN_COUNT} items, got {len(entries)}"
        )

    seen_ids: set[str] = set()
    for idx, entry in enumerate(entries, start=1):
        fields = parse_entry_fields(entry)
        item_id_f = fields.get("id")
        price_f = fields.get("price")

        if not item_id_f or item_id_f[0] != "str" or not item_id_f[1]:
            errors.append(f"CANTEEN_MENU[{idx}]: missing or invalid id")
            item_id = f"<item_{idx}>"
        else:
            item_id = item_id_f[1]
            if item_id in seen_ids:
                errors.append(f"CANTEEN_MENU: duplicate item id '{item_id}'")
            seen_ids.add(item_id)

        if not price_f or price_f[0] != "num" or not INT_LITERAL_RE.match(price_f[1]):
            errors.append(f"CANTEEN_MENU[{idx}] ({item_id}): price must be a positive integer, got {price_f!r}")
        elif int(price_f[1]) <= 0:
            errors.append(f"CANTEEN_MENU[{idx}] ({item_id}): price must be > 0, got {price_f[1]}")

    return errors


def audit_uniforms(code: str) -> list[str]:
    errors: list[str] = []
    body = extract_table_body(code, "UNIFORMS")
    if body is None:
        return ["UNIFORMS table is missing"]

    entries = extract_top_level_entries(body)
    if len(entries) != EXPECTED_UNIFORM_COUNT:
        errors.append(
            f"UNIFORMS expected {EXPECTED_UNIFORM_COUNT} uniforms, got {len(entries)}"
        )

    seen_ids: dict[str, int] = {}
    for idx, entry in enumerate(entries, start=1):
        fields = parse_entry_fields(entry)
        uid_f = fields.get("id")
        price_f = fields.get("price")

        if not uid_f or uid_f[0] != "str" or not uid_f[1]:
            errors.append(f"UNIFORMS[{idx}]: missing or invalid id")
            uid = f"<uniform_{idx}>"
        else:
            uid = uid_f[1]
            if uid in seen_ids:
                errors.append(f"UNIFORMS: duplicate uniform id '{uid}'")

        if not price_f or price_f[0] != "num" or not INT_LITERAL_RE.match(price_f[1]):
            errors.append(f"UNIFORMS[{idx}] ({uid}): price must be a non-negative integer, got {price_f!r}")
            price_val = -1
        else:
            price_val = int(price_f[1])
            if price_val < 0:
                errors.append(f"UNIFORMS[{idx}] ({uid}): price must be >= 0, got {price_val}")

        if uid not in seen_ids:
            seen_ids[uid] = price_val

    if "merah_putih" not in seen_ids:
        errors.append("UNIFORMS missing required free uniform 'merah_putih'")
    elif seen_ids["merah_putih"] != 0:
        errors.append(
            f"UNIFORMS 'merah_putih' must be free (price = 0), got {seen_ids['merah_putih']}"
        )

    return errors


def main() -> int:
    if not CONFIG_FILE.is_file():
        print(f"FAIL: missing config file: {CONFIG_FILE}", file=sys.stderr)
        return 1

    raw = CONFIG_FILE.read_text(encoding="utf-8-sig", errors="replace")
    code = strip_luau_comments(raw)

    errors: list[str] = []
    errors.extend(audit_scalars(code))
    errors.extend(audit_schedule(code))
    errors.extend(audit_canteen(code))
    errors.extend(audit_uniforms(code))

    rel = CONFIG_FILE.relative_to(ROOT_DIR).as_posix()
    if errors:
        print(f"FAIL: {rel} economy/config audit found {len(errors)} error(s):")
        for err in errors:
            print(f"  - {err}")
        return 1

    print(f"PASS: {rel} economy/config audit (0 errors)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
