#!/usr/bin/env python3
"""Static economy, progression, and safety audit for Batch v4 Phase 2."""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT_DIR = Path(__file__).resolve().parent.parent
CONFIG_FILE = ROOT_DIR / "src" / "shared" / "Config.luau"
SERVICES_DIR = ROOT_DIR / "src" / "server" / "Services"

PHASE2_SERVICES = (
    "DataPersistenceService.luau",
    "ProgressionService.luau",
    "CosmeticCatalogService.luau",
)

FORBIDDEN_API_RE = re.compile(r"\b(MemoryStoreService|MessagingService|MarketplaceService)\b")

COMMENT_OR_STRING_RE = re.compile(
    r'(--\[(=*)\[|--[^\n]*|"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\')'
)
FIELD_KV_RE = re.compile(
    r'\b([A-Za-z_]\w*)\s*=\s*(?:"((?:\\.|[^"\\])*)"|\'((?:\\.|[^\'\\])*)\'|(-?\d+(?:\.\d+)?)(?![\d.])|(true|false)\b)'
)
INT_LITERAL_RE = re.compile(r"^\d+$")
SIGNED_INT_RE = re.compile(r"^-?\d+$")

MIN_COSMETIC_COUNT = 15
VALID_COSMETIC_CATEGORIES = frozenset({"bag", "shoes", "hat", "theme", "trail"})
REQUIRED_FREE_STARTER_CATEGORIES = ("bag", "shoes", "theme")
EXPECTED_LOGIN_DAYS = tuple(range(1, 8))
EXPECTED_MAX_LEVEL = 50
MAX_PRICE_STREAK_MULTIPLIER = 10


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
    """Extract inner content of `<field_name> = [table.freeze(]{ ... }`."""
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


def parse_scalar_bool(code: str, name: str) -> bool | None:
    match = re.search(rf"\b{re.escape(name)}\s*=\s*(true|false)\b", code)
    if not match:
        return None
    return match.group(1) == "true"


def parse_non_neg_int(
    fields: dict[str, tuple[str, str]], key: str
) -> tuple[int | None, str | None]:
    """Return `(value, None)` for a non-negative integer field, else `(None, error_detail)`."""
    field = fields.get(key)
    if not field or field[0] != "num":
        return None, f"{key} missing or not a number ({field!r})"
    raw = field[1]
    if SIGNED_INT_RE.match(raw) and int(raw) < 0:
        return None, f"{key} must be >= 0, got {raw}"
    if not INT_LITERAL_RE.match(raw):
        return None, f"{key} must be a non-negative integer, got {raw}"
    return int(raw), None


def audit_safety_flags(code: str) -> list[str]:
    errors: list[str] = []

    cross_server = parse_scalar_bool(code, "CROSS_SERVER_APIS_ENABLED")
    if cross_server is not False:
        errors.append(f"CROSS_SERVER_APIS_ENABLED expected false, got {cross_server!r}")

    live_robux = parse_scalar_bool(code, "LIVE_ROBUX_ENABLED")
    if live_robux is not False:
        errors.append(f"LIVE_ROBUX_ENABLED expected false, got {live_robux!r}")

    for match in FORBIDDEN_API_RE.finditer(code):
        errors.append(f"Config.luau references forbidden API '{match.group(1)}'")

    return errors


def audit_monetization_placeholders(code: str) -> list[str]:
    errors: list[str] = []
    body = extract_table_body(code, "MONETIZATION_PLACEHOLDERS")
    if body is None:
        return ["MONETIZATION_PLACEHOLDERS table is missing"]

    fields = parse_entry_fields(body)
    enabled_f = fields.get("enabled")
    if enabled_f != ("bool", "false"):
        errors.append(f"MONETIZATION_PLACEHOLDERS.enabled expected false, got {enabled_f!r}")

    id_keys = [k for k in fields if k.endswith("Id")]
    if not id_keys:
        errors.append("MONETIZATION_PLACEHOLDERS has no *Id fields")

    for key in sorted(id_keys):
        val, err = parse_non_neg_int(fields, key)
        if err is not None:
            errors.append(f"MONETIZATION_PLACEHOLDERS.{err}")
        elif val != 0:
            errors.append(f"MONETIZATION_PLACEHOLDERS.{key} expected 0, got {val}")

    return errors


def audit_cosmetics(
    code: str,
) -> tuple[list[str], list[tuple[str, int, int, str]]]:
    errors: list[str] = []
    items: list[tuple[str, int, int, str]] = []

    body = extract_table_body(code, "COSMETIC_CATALOG")
    if body is None:
        return ["COSMETIC_CATALOG table is missing"], items

    entries = extract_top_level_entries(body)
    if len(entries) < MIN_COSMETIC_COUNT:
        errors.append(
            f"COSMETIC_CATALOG expected >= {MIN_COSMETIC_COUNT} items, got {len(entries)}"
        )

    seen_ids: set[str] = set()
    free_starters: set[str] = set()

    for idx, entry in enumerate(entries, start=1):
        fields = parse_entry_fields(entry)
        cid_f = fields.get("id")
        cat_f = fields.get("category")

        if not cid_f or cid_f[0] != "str" or not cid_f[1]:
            errors.append(f"COSMETIC_CATALOG[{idx}]: missing or invalid id")
            cid = f"<cosmetic_{idx}>"
        else:
            cid = cid_f[1]
            if cid in seen_ids:
                errors.append(f"COSMETIC_CATALOG: duplicate id '{cid}'")
            seen_ids.add(cid)

        if not cat_f or cat_f[0] != "str" or cat_f[1] not in VALID_COSMETIC_CATEGORIES:
            errors.append(f"COSMETIC_CATALOG[{idx}] ({cid}): invalid category {cat_f!r}")
            cat = "invalid"
        else:
            cat = cat_f[1]

        coin_price, coin_err = parse_non_neg_int(fields, "coinPrice")
        star_price, star_err = parse_non_neg_int(fields, "starPrice")
        if coin_err is not None:
            errors.append(f"COSMETIC_CATALOG[{idx}] ({cid}): {coin_err}")
        if star_err is not None:
            errors.append(f"COSMETIC_CATALOG[{idx}] ({cid}): {star_err}")

        if coin_price is not None and star_price is not None:
            items.append((cid, coin_price, star_price, cat))
            if coin_price == 0 and star_price == 0 and cat in VALID_COSMETIC_CATEGORIES:
                free_starters.add(cat)

    for req_cat in REQUIRED_FREE_STARTER_CATEGORIES:
        if req_cat not in free_starters:
            errors.append(
                f"COSMETIC_CATALOG missing free starter (coinPrice=0, starPrice=0) "
                f"for category '{req_cat}'"
            )

    return errors, items


def audit_login_streak(code: str) -> tuple[list[str], int, int, int]:
    errors: list[str] = []
    body = extract_table_body(code, "LOGIN_STREAK_REWARDS")
    if body is None:
        return ["LOGIN_STREAK_REWARDS table is missing"], 0, 0, 0

    entries = extract_top_level_entries(body)
    by_day: dict[int, tuple[int, int, int]] = {}

    for idx, entry in enumerate(entries, start=1):
        fields = parse_entry_fields(entry)
        day, day_err = parse_non_neg_int(fields, "day")
        coins, coins_err = parse_non_neg_int(fields, "coins")
        stars, stars_err = parse_non_neg_int(fields, "stars")
        xp, xp_err = parse_non_neg_int(fields, "xp")

        for err in (day_err, coins_err, stars_err, xp_err):
            if err is not None:
                errors.append(f"LOGIN_STREAK_REWARDS[{idx}]: {err}")

        if day is None or coins is None or stars is None or xp is None:
            continue

        if day in by_day:
            errors.append(f"LOGIN_STREAK_REWARDS: duplicate day {day}")
        else:
            by_day[day] = (coins, stars, xp)

    missing_days = [d for d in EXPECTED_LOGIN_DAYS if d not in by_day]
    if missing_days:
        errors.append(f"LOGIN_STREAK_REWARDS missing day(s): {missing_days}")

    prev_coins = -1
    prev_xp = -1
    total_coins = 0
    total_stars = 0
    total_xp = 0

    for day in sorted(by_day):
        coins, stars, xp = by_day[day]
        total_coins += coins
        total_stars += stars
        total_xp += xp
        if coins < prev_coins:
            errors.append(
                f"LOGIN_STREAK_REWARDS day {day}: coins ({coins}) decreased from {prev_coins}"
            )
        if xp < prev_xp:
            errors.append(
                f"LOGIN_STREAK_REWARDS day {day}: xp ({xp}) decreased from {prev_xp}"
            )
        prev_coins = coins
        prev_xp = xp

    return errors, total_coins, total_stars, total_xp


def audit_xp_level_config(code: str) -> list[str]:
    errors: list[str] = []
    body = extract_table_body(code, "XP_LEVEL_CONFIG")
    if body is None:
        return ["XP_LEVEL_CONFIG table is missing"]

    fields = parse_entry_fields(body)
    max_level, max_err = parse_non_neg_int(fields, "maxLevel")
    base_xp, base_err = parse_non_neg_int(fields, "baseXp")
    step_xp, step_err = parse_non_neg_int(fields, "stepXp")

    if max_err is not None:
        errors.append(f"XP_LEVEL_CONFIG.{max_err}")
    elif max_level != EXPECTED_MAX_LEVEL:
        errors.append(f"XP_LEVEL_CONFIG.maxLevel expected {EXPECTED_MAX_LEVEL}, got {max_level}")

    if base_err is not None:
        errors.append(f"XP_LEVEL_CONFIG.{base_err}")
    elif base_xp is not None and base_xp <= 0:
        errors.append(f"XP_LEVEL_CONFIG.baseXp expected > 0, got {base_xp}")

    if step_err is not None:
        errors.append(f"XP_LEVEL_CONFIG.{step_err}")
    elif step_xp is not None and step_xp <= 0:
        errors.append(f"XP_LEVEL_CONFIG.stepXp expected > 0, got {step_xp}")

    return errors


def audit_phase2_services() -> tuple[list[str], list[str]]:
    errors: list[str] = []
    warnings: list[str] = []

    for filename in PHASE2_SERVICES:
        path = SERVICES_DIR / filename
        if not path.is_file():
            warnings.append(f"Optional service not found yet: src/server/Services/{filename}")
            continue
        raw = path.read_text(encoding="utf-8-sig", errors="replace")
        code = strip_luau_comments(raw)
        found = sorted(set(FORBIDDEN_API_RE.findall(code)))
        for api_name in found:
            errors.append(f"src/server/Services/{filename} uses forbidden API '{api_name}'")

    return errors, warnings


def main() -> int:
    if not CONFIG_FILE.is_file():
        print(f"ERROR: missing config file: {CONFIG_FILE}", file=sys.stderr)
        return 1

    raw = CONFIG_FILE.read_text(encoding="utf-8-sig", errors="replace")
    code = strip_luau_comments(raw)

    errors: list[str] = []
    warnings: list[str] = []

    errors.extend(audit_safety_flags(code))
    errors.extend(audit_monetization_placeholders(code))
    cosmetic_errors, cosmetics = audit_cosmetics(code)
    errors.extend(cosmetic_errors)
    streak_errors, total_coins, total_stars, total_xp = audit_login_streak(code)
    errors.extend(streak_errors)
    errors.extend(audit_xp_level_config(code))
    service_errors, service_warnings = audit_phase2_services()
    errors.extend(service_errors)
    warnings.extend(service_warnings)

    # Economy balance sanity report
    print("=== Economy v4 Balance Report ===")
    print(f"Cosmetics parsed: {len(cosmetics)}")
    print(
        f"7-day login streak totals: {total_coins} coins, "
        f"{total_stars} stars, {total_xp} xp"
    )

    paid = [item for item in cosmetics if item[1] > 0 or item[2] > 0]
    if paid:
        cheapest = min(paid, key=lambda x: (x[1], x[2], x[0]))
        print(
            f"Cheapest paid cosmetic: {cheapest[0]} ({cheapest[3]}) "
            f"- {cheapest[1]} coins, {cheapest[2]} stars"
        )
    else:
        print("Cheapest paid cosmetic: none")

    if cosmetics:
        priciest = max(cosmetics, key=lambda x: (x[1], x[2], x[0]))
        print(
            f"Most expensive cosmetic: {priciest[0]} ({priciest[3]}) "
            f"- {priciest[1]} coins, {priciest[2]} stars"
        )
    else:
        print("Most expensive cosmetic: none")

    max_coin_price = total_coins * MAX_PRICE_STREAK_MULTIPLIER
    for cid, coin_price, star_price, _cat in cosmetics:
        if coin_price < 0 or star_price < 0:
            errors.append(
                f"COSMETIC_CATALOG ({cid}): negative price "
                f"(coinPrice={coin_price}, starPrice={star_price})"
            )
        elif total_coins > 0 and coin_price > max_coin_price:
            errors.append(
                f"COSMETIC_CATALOG ({cid}): coinPrice={coin_price} exceeds "
                f"{MAX_PRICE_STREAK_MULTIPLIER}x 7-day login coins ({max_coin_price})"
            )

    for warn in warnings:
        print(f"WARN: {warn}")

    if errors:
        print(f"ERROR: audit_economy_v4 found {len(errors)} error(s):")
        for err in errors:
            print(f"  - {err}")
        return 1

    print("PASS: Batch v4 Phase 2 economy audit (0 errors)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
