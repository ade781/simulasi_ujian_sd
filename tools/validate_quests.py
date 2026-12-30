#!/usr/bin/env python3
"""Stdlib-only validator for Batch v4 Phase 5 quest definitions."""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path
from typing import Any

ROOT_DIR = Path(__file__).resolve().parent.parent
QUESTS_PATH = ROOT_DIR / "data" / "quests" / "quests_v4.json"

EXPECTED_SCHEMA_VERSION = 4
MIN_TOTAL_QUESTS = 30
MIN_KIND_COUNTS: dict[str, int] = {
    "daily": 12,
    "weekly": 6,
    "story": 12,
}

VALID_KINDS = frozenset({"daily", "weekly", "story"})
VALID_EVENT_TYPES = frozenset(
    {
        "exam_done",
        "book_read",
        "canteen_buy",
        "worship",
        "scout",
        "sport",
        "duel_win",
        "tournament_join",
        "npc_talk",
        "landmark_visit",
        "upacara",
        "adaptive_done",
    }
)
REQUIRED_REWARD_KEYS = ("coins", "stars", "xp")

# Matches claims that Toko Mbak Sati kiosks are already finished or open.
# Fixed-width lookbehinds avoid flagging negated forms like "belum selesai".
KIOSK_OPEN_OR_DONE_RE = re.compile(
    r"(?<!belum )(?<!tidak )(?<!masih belum )"
    r"\b("
    r"sudah selesai"
    r"|telah selesai"
    r"|selesai dibangun"
    r"|sudah jadi"
    r"|telah jadi"
    r"|sudah buka"
    r"|telah buka"
    r"|resmi buka"
    r"|kios buka"
    r"|sudah beroperasi"
    r"|telah beroperasi"
    r"|sudah rampung"
    r"|telah rampung"
    r"|rampung"
    r"|siap digunakan"
    r"|sudah siap"
    r"|finished"
    r"|now open"
    r"|already open"
    r")\b",
    re.IGNORECASE,
)

CONSTRUCTION_CUE_RE = re.compile(
    r"\b("
    r"pembangunan"
    r"|pagar seng"
    r"|belum selesai"
    r"|konstruksi"
    r"|sedang dibangun"
    r"|proyek"
    r"|material"
    r"|renovas"
    r"|under construction"
    r")\b",
    re.IGNORECASE,
)


def is_int(value: Any) -> bool:
    return isinstance(value, int) and not isinstance(value, bool)


def is_nonempty_str(value: Any) -> bool:
    return isinstance(value, str) and bool(value.strip())


def detect_cycles(graph: dict[str, list[str]]) -> list[str]:
    """Detect prerequisite cycles using iterative 3-color DFS (0=white, 1=gray, 2=black)."""
    color: dict[str, int] = {}
    stack_path: list[str] = []
    reported: set[tuple[str, ...]] = set()
    cycle_errors: list[str] = []

    for start_id in graph:
        if color.get(start_id, 0) != 0:
            continue
        color[start_id] = 1
        stack_path.append(start_id)
        frames: list[tuple[str, int]] = [(start_id, 0)]
        while frames:
            node, idx = frames[-1]
            deps = graph[node]
            if idx < len(deps):
                frames[-1] = (node, idx + 1)
                dep = deps[idx]
                if dep not in graph:
                    continue
                dep_color = color.get(dep, 0)
                if dep_color == 1:
                    cycle_start = stack_path.index(dep)
                    cycle = tuple(stack_path[cycle_start:] + [dep])
                    if cycle not in reported:
                        reported.add(cycle)
                        cycle_errors.append(
                            f"prerequisite cycle detected: {' -> '.join(cycle)}"
                        )
                elif dep_color == 0:
                    color[dep] = 1
                    stack_path.append(dep)
                    frames.append((dep, 0))
            else:
                frames.pop()
                stack_path.pop()
                color[node] = 2

    return cycle_errors


def validate_quests(path: Path) -> tuple[list[str], list[str], dict[str, int]]:
    errors: list[str] = []
    warnings: list[str] = []
    counts: dict[str, int] = {
        "total": 0,
        "daily": 0,
        "weekly": 0,
        "story": 0,
    }

    try:
        raw_text = path.read_text(encoding="utf-8")
    except OSError as exc:
        return [f"cannot read {path}: {exc}"], warnings, counts

    try:
        data = json.loads(raw_text)
    except json.JSONDecodeError as exc:
        return (
            [f"invalid JSON in {path} at line {exc.lineno}, col {exc.colno}: {exc.msg}"],
            warnings,
            counts,
        )

    if not isinstance(data, dict):
        return ["root JSON value must be an object"], warnings, counts

    schema_version = data.get("schema_version")
    if not is_int(schema_version) or schema_version != EXPECTED_SCHEMA_VERSION:
        errors.append(
            f"schema_version must be {EXPECTED_SCHEMA_VERSION}, got {schema_version!r}"
        )

    quests = data.get("quests")
    if not isinstance(quests, list):
        errors.append("top-level 'quests' field must be a list")
        return errors, warnings, counts

    seen_ids: set[str] = set()
    prereq_map: dict[str, list[str]] = {}
    graph: dict[str, list[str]] = {}

    for idx, quest in enumerate(quests):
        label = f"quests[{idx}]"
        if not isinstance(quest, dict):
            errors.append(f"{label} must be an object")
            continue

        qid = quest.get("id")
        is_unique = False
        if not is_nonempty_str(qid):
            errors.append(f"{label}.id must be a non-empty string")
            qid_str = ""
        else:
            qid_str = qid.strip()
            label = f"quest '{qid_str}'"
            if qid_str in seen_ids:
                errors.append(f"duplicate quest id: '{qid_str}'")
            else:
                seen_ids.add(qid_str)
                counts["total"] += 1
                is_unique = True

        for field_name in ("title", "description"):
            if not is_nonempty_str(quest.get(field_name)):
                errors.append(f"{label}.{field_name} must be a non-empty string")

        kind = quest.get("kind")
        if not isinstance(kind, str) or kind not in VALID_KINDS:
            errors.append(
                f"{label}.kind must be one of {sorted(VALID_KINDS)}, got {kind!r}"
            )
        elif is_unique:
            counts[kind] += 1

        event_type = quest.get("eventType")
        if not isinstance(event_type, str) or event_type not in VALID_EVENT_TYPES:
            errors.append(
                f"{label}.eventType must be one of {sorted(VALID_EVENT_TYPES)}, "
                f"got {event_type!r}"
            )

        target = quest.get("target")
        if not is_int(target) or target < 1:
            errors.append(f"{label}.target must be an integer >= 1, got {target!r}")

        reward = quest.get("reward")
        if not isinstance(reward, dict):
            errors.append(f"{label}.reward must be an object")
        else:
            for rkey in REQUIRED_REWARD_KEYS:
                rval = reward.get(rkey)
                if not is_int(rval) or rval < 0:
                    errors.append(
                        f"{label}.reward.{rkey} must be an integer >= 0, got {rval!r}"
                    )
            for opt_key in ("badgeId", "titleId"):
                opt_val = reward.get(opt_key)
                if opt_val is not None and not is_nonempty_str(opt_val):
                    errors.append(
                        f"{label}.reward.{opt_key} must be a non-empty string when set"
                    )

        if kind == "story":
            chapter = quest.get("chapter")
            if not is_int(chapter) or not (1 <= chapter <= 5):
                errors.append(
                    f"{label}.chapter must be an integer in 1..5 for story quests, "
                    f"got {chapter!r}"
                )

        prereqs = quest.get("prerequisiteIds")
        parsed_prereqs: list[str] = []
        if prereqs is not None:
            if not isinstance(prereqs, list):
                errors.append(f"{label}.prerequisiteIds must be a list of strings")
            else:
                for pidx, dep in enumerate(prereqs):
                    if not is_nonempty_str(dep):
                        errors.append(
                            f"{label}.prerequisiteIds[{pidx}] must be a non-empty string"
                        )
                    else:
                        parsed_prereqs.append(dep.strip())
        if is_unique:
            prereq_map[qid_str] = parsed_prereqs
            graph[qid_str] = []

        # Canon check: Toko Mbak Sati kiosks must stay under construction.
        target_filter = quest.get("targetFilter")
        ref_blob = " ".join(
            part
            for part in (
                qid_str,
                quest.get("title") if isinstance(quest.get("title"), str) else "",
                quest.get("description")
                if isinstance(quest.get("description"), str)
                else "",
                target_filter if isinstance(target_filter, str) else "",
            )
            if part
        )
        ref_lower = ref_blob.lower()
        if "toko_mbak_sati" in ref_lower or "toko mbak sati" in ref_lower:
            text_blob = " ".join(
                part
                for part in (
                    quest.get("title") if isinstance(quest.get("title"), str) else "",
                    quest.get("description")
                    if isinstance(quest.get("description"), str)
                    else "",
                )
                if part
            )
            bad_match = KIOSK_OPEN_OR_DONE_RE.search(text_blob)
            if bad_match:
                errors.append(
                    f"{label} references toko_mbak_sati with finished/open phrase "
                    f"'{bad_match.group(0)}' (must stay under construction / pembangunan "
                    f"/ pagar seng)"
                )
            elif not CONSTRUCTION_CUE_RE.search(text_blob):
                warnings.append(
                    f"{label} references toko_mbak_sati without mentioning ongoing "
                    f"construction (pembangunan / pagar seng)"
                )

    # Validate prerequisite existence, self-dependency, and build DAG edges.
    for qid_str, deps in prereq_map.items():
        for dep in deps:
            if dep == qid_str:
                errors.append(f"quest '{qid_str}' cannot depend on itself")
            elif dep not in seen_ids:
                errors.append(
                    f"quest '{qid_str}' references unknown prerequisite '{dep}'"
                )
            else:
                graph[qid_str].append(dep)

    errors.extend(detect_cycles(graph))

    # Count checks.
    if counts["total"] < MIN_TOTAL_QUESTS:
        errors.append(
            f"total unique quests must be >= {MIN_TOTAL_QUESTS}, got {counts['total']}"
        )
    for kind_name, min_count in MIN_KIND_COUNTS.items():
        if counts[kind_name] < min_count:
            errors.append(
                f"{kind_name} quest count must be >= {min_count}, got {counts[kind_name]}"
            )

    return errors, warnings, counts


def main() -> int:
    errors, warnings, counts = validate_quests(QUESTS_PATH)

    print(
        f"Summary: total={counts['total']} "
        f"(daily={counts['daily']}, weekly={counts['weekly']}, story={counts['story']}) "
        f"| errors={len(errors)} warnings={len(warnings)}"
    )

    for warn in warnings:
        print(f"WARN: {warn}")
    for err in errors:
        print(f"ERROR: {err}")

    if errors:
        print("FAIL: quest validation failed")
        return 1

    print("PASS: quest validation succeeded")
    return 0


if __name__ == "__main__":
    sys.exit(main())
