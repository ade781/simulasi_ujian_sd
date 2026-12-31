#!/usr/bin/env python3
"""Stdlib-only validator for Batch v4 Phase 6 NPC dialog trees."""

from __future__ import annotations

from collections import deque
import json
from pathlib import Path
import re
import sys
from typing import Any

ROOT_DIR = Path(__file__).resolve().parent.parent
DIALOGS_PATH = ROOT_DIR / "data" / "dialogs" / "dialogs_v4.json"

EXPECTED_SCHEMA_VERSION = 4
MIN_START_NPCS = 10

VALID_ACTIONS = frozenset(
    {
        "none",
        "close",
        "end",
        "give_quest",
        "start_quest",
        "quest_event",
        "quest_talk",
        "record_quest",
        "open_canteen",
        "open_library",
        "open_uniform",
        "open_wardrobe",
        "open_exam",
        "open_duel",
        "open_tournament",
        "open_locker",
        "open_practice",
        "open_quests",
        "open_schedule",
        "trivia_reward",
        "give_reward",
    }
)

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

# Clause boundary used so a conditional cue in an earlier clause does not
# exempt a present-tense claim in a later clause.
CLAUSE_BOUNDARY_RE = re.compile(r"[.!?;,\n]")

# Conditional/future-hypothetical cues introducing the same clause before a match,
# e.g. "Nanti kalau 6 kios Toko Mbak Sati sudah selesai dibangun, ...".
CONDITIONAL_PREFIX_RE = re.compile(
    r"\b("
    r"kalau"
    r"|jika"
    r"|bila"
    r"|apabila"
    r"|andaikan"
    r"|seandainya"
    r"|kelak"
    r"|saat\s+nanti"
    r"|ketika\s+nanti"
    r"|if"
    r"|when"
    r"|once"
    r")\b",
    re.IGNORECASE,
)


def _is_future_conditional(text: str, match_start: int) -> bool:
    """Return True when the matched phrase sits in a future-conditional clause."""
    clause_start = 0
    for boundary in CLAUSE_BOUNDARY_RE.finditer(text, 0, match_start):
        clause_start = boundary.end()
    prefix = text[clause_start:match_start]
    return bool(CONDITIONAL_PREFIX_RE.search(prefix))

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


def _extract_raw_nodes(
    raw_nodes: Any,
    errors: list[str],
) -> list[tuple[str, dict[str, Any]]]:
    entries: list[tuple[str, dict[str, Any]]] = []
    if isinstance(raw_nodes, list):
        for idx, node in enumerate(raw_nodes):
            label = f"nodes[{idx}]"
            if not isinstance(node, dict):
                errors.append(f"{label} must be an object")
                continue
            entries.append((label, node))
    elif isinstance(raw_nodes, dict):
        for key, node in raw_nodes.items():
            label = f"nodes[{key!r}]"
            if not is_nonempty_str(key):
                errors.append(f"{label} key must be a non-empty string")
                continue
            if not isinstance(node, dict):
                errors.append(f"{label} must be an object")
                continue
            node_id = node.get("id")
            if is_nonempty_str(node_id) and node_id.strip() != key.strip():
                errors.append(
                    f"{label}.id '{node_id}' does not match object key '{key}'"
                )
            entries.append((label, node))
    else:
        errors.append("top-level 'nodes' field must be a list or object")
    return entries


def _check_canon(
    label: str,
    npc_id: str,
    speaker: str,
    text: str,
    errors: list[str],
    warnings: list[str],
    check_missing_cue: bool,
) -> None:
    ref_lower = f"{npc_id} {speaker} {text}".lower()
    mentions_sati = "toko_mbak_sati" in ref_lower or "toko mbak sati" in ref_lower
    is_mandor = npc_id.lower() == "mandor_proyek"
    if not (mentions_sati or is_mandor):
        return

    bad_match = None
    for candidate in KIOSK_OPEN_OR_DONE_RE.finditer(text):
        if not _is_future_conditional(text, candidate.start()):
            bad_match = candidate
            break
    if bad_match:
        errors.append(
            f"{label} violates Toko Mbak Sati canon with finished/open phrase "
            f"'{bad_match.group(0)}' (kiosks must stay under construction / "
            f"pembangunan / pagar seng)"
        )
    elif check_missing_cue and mentions_sati and not CONSTRUCTION_CUE_RE.search(text):
        warnings.append(
            f"{label} mentions Toko Mbak Sati without construction context "
            f"(pembangunan / pagar seng)"
        )


def validate_dialogs(path: Path) -> tuple[list[str], list[str], dict[str, int]]:
    errors: list[str] = []
    warnings: list[str] = []
    counts: dict[str, int] = {
        "npcs": 0,
        "nodes": 0,
        "choices": 0,
        "trivia": 0,
        "orphans": 0,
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

    start_nodes = data.get("start_nodes")
    if not isinstance(start_nodes, dict):
        errors.append("top-level 'start_nodes' field must be an object")
        start_nodes = {}

    raw_entries = _extract_raw_nodes(data.get("nodes"), errors)

    nodes_by_id: dict[str, dict[str, Any]] = {}
    edges: dict[str, list[str]] = {}
    seen_trivia_args: dict[str, str] = {}

    # Pass 1: validate node fields, choices, actions, trivia args, and canon.
    for entry_label, node in raw_entries:
        node_id = node.get("id")
        if not is_nonempty_str(node_id):
            errors.append(f"{entry_label}.id must be a non-empty string")
            continue
        nid = node_id.strip()
        label = f"node '{nid}'"

        if nid in nodes_by_id:
            errors.append(f"duplicate node id: '{nid}'")
            continue

        nodes_by_id[nid] = node
        edges[nid] = []
        counts["nodes"] += 1

        npc_id_raw = node.get("npcId")
        speaker_raw = node.get("speaker")
        text_raw = node.get("text")

        npc_id = npc_id_raw.strip() if is_nonempty_str(npc_id_raw) else ""
        speaker = speaker_raw.strip() if is_nonempty_str(speaker_raw) else ""
        text = text_raw.strip() if is_nonempty_str(text_raw) else ""

        if not npc_id:
            errors.append(f"{label}.npcId must be a non-empty string")
        if not speaker:
            errors.append(f"{label}.speaker must be a non-empty string")
        if not text:
            errors.append(f"{label}.text must be a non-empty string")

        java_greeting = node.get("javaGreeting")
        if java_greeting is not None and not isinstance(java_greeting, str):
            errors.append(f"{label}.javaGreeting must be a string when set")

        _check_canon(label, npc_id, speaker, text, errors, warnings, True)

        choices = node.get("choices")
        if not isinstance(choices, list):
            errors.append(f"{label}.choices must be a list")
            continue

        seen_choice_ids: set[str] = set()
        for cidx, choice in enumerate(choices):
            clabel = f"{label}.choices[{cidx}]"
            if not isinstance(choice, dict):
                errors.append(f"{clabel} must be an object")
                continue

            cid_raw = choice.get("id")
            if not is_nonempty_str(cid_raw):
                errors.append(f"{clabel}.id must be a non-empty string")
                cid = ""
            else:
                cid = cid_raw.strip()
                clabel = f"{label}.choice '{cid}'"
                if cid in seen_choice_ids:
                    errors.append(f"duplicate choice id '{cid}' in {label}")
                else:
                    seen_choice_ids.add(cid)

            counts["choices"] += 1

            ctext_raw = choice.get("text")
            ctext = ctext_raw.strip() if is_nonempty_str(ctext_raw) else ""
            if not ctext:
                errors.append(f"{clabel}.text must be a non-empty string")

            _check_canon(clabel, npc_id, speaker, ctext, errors, warnings, False)

            action = choice.get("action")
            action_arg = choice.get("actionArg")
            if action is not None:
                if not isinstance(action, str) or action not in VALID_ACTIONS:
                    errors.append(
                        f"{clabel}.action must be one of {sorted(VALID_ACTIONS)}, "
                        f"got {action!r}"
                    )
            if action_arg is not None and not is_nonempty_str(action_arg):
                errors.append(f"{clabel}.actionArg must be a non-empty string when set")

            if action == "trivia_reward":
                counts["trivia"] += 1
                if not is_nonempty_str(action_arg):
                    errors.append(
                        f"{clabel} with action 'trivia_reward' must have a non-empty "
                        f"actionArg"
                    )
                else:
                    arg_key = action_arg.strip()
                    prev = seen_trivia_args.get(arg_key)
                    if prev is not None:
                        errors.append(
                            f"duplicate trivia_reward actionArg '{arg_key}' in "
                            f"{clabel} (already used in {prev})"
                        )
                    else:
                        seen_trivia_args[arg_key] = clabel

            for opt_key in ("requireQuestId", "requireUniformId"):
                opt_val = choice.get(opt_key)
                if opt_val is not None and not is_nonempty_str(opt_val):
                    errors.append(
                        f"{clabel}.{opt_key} must be a non-empty string when set"
                    )

            req_level = choice.get("requireMinLevel")
            if req_level is not None and (not is_int(req_level) or req_level < 1):
                errors.append(
                    f"{clabel}.requireMinLevel must be an integer >= 1, "
                    f"got {req_level!r}"
                )

    # Pass 2: validate start_nodes mapping and count unique NPCs.
    valid_starts: list[str] = []
    valid_npc_keys: set[str] = set()
    for npc_key, target_id in start_nodes.items():
        if not is_nonempty_str(npc_key):
            errors.append(f"start_nodes key {npc_key!r} must be a non-empty string")
            continue
        npc_clean = npc_key.strip()
        if not is_nonempty_str(target_id):
            errors.append(
                f"start_nodes['{npc_clean}'] must be a non-empty node id string"
            )
            continue
        tid = target_id.strip()
        valid_npc_keys.add(npc_clean)
        target_node = nodes_by_id.get(tid)
        if target_node is None:
            errors.append(
                f"start_nodes['{npc_clean}'] references missing node '{tid}'"
            )
            continue
        target_npc = target_node.get("npcId")
        if not is_nonempty_str(target_npc) or target_npc.strip() != npc_clean:
            errors.append(
                f"start_nodes['{npc_clean}'] points to node '{tid}' whose npcId "
                f"is {target_npc!r}"
            )
        valid_starts.append(tid)

    counts["npcs"] = len(valid_npc_keys)
    if counts["npcs"] < MIN_START_NPCS:
        errors.append(
            f"start_nodes must have >= {MIN_START_NPCS} unique NPCs, "
            f"got {counts['npcs']}"
        )

    # Pass 3: validate nextNodeId links and build adjacency list for BFS.
    for nid, node in nodes_by_id.items():
        choices = node.get("choices")
        if not isinstance(choices, list):
            continue
        for cidx, choice in enumerate(choices):
            if not isinstance(choice, dict):
                continue
            cid = choice.get("id")
            clabel = (
                f"node '{nid}'.choice '{cid.strip()}'"
                if is_nonempty_str(cid)
                else f"node '{nid}'.choices[{cidx}]"
            )
            next_id = choice.get("nextNodeId")
            if next_id is None:
                continue
            if not is_nonempty_str(next_id):
                errors.append(
                    f"{clabel}.nextNodeId must be a non-empty string or null, "
                    f"got {next_id!r}"
                )
                continue
            next_clean = next_id.strip()
            if next_clean not in nodes_by_id:
                errors.append(
                    f"{clabel}.nextNodeId references missing node '{next_clean}'"
                )
                continue
            edges[nid].append(next_clean)

    # Pass 4: BFS reachability check from every start node.
    visited: set[str] = set()
    queue: deque[str] = deque()
    for start_id in valid_starts:
        if start_id not in visited:
            visited.add(start_id)
            queue.append(start_id)

    while queue:
        current = queue.popleft()
        for neighbor in edges.get(current, ()):
            if neighbor not in visited:
                visited.add(neighbor)
                queue.append(neighbor)

    orphans = sorted(nid for nid in nodes_by_id if nid not in visited)
    counts["orphans"] = len(orphans)
    for orphan_id in orphans:
        warnings.append(f"unreachable orphan node '{orphan_id}'")

    return errors, warnings, counts


def main() -> int:
    errors, warnings, counts = validate_dialogs(DIALOGS_PATH)

    print(
        f"Summary: npcs={counts['npcs']} nodes={counts['nodes']} "
        f"choices={counts['choices']} trivia={counts['trivia']} "
        f"orphans={counts['orphans']} | errors={len(errors)} warnings={len(warnings)}"
    )

    for warn in warnings:
        print(f"WARN: {warn}")
    for err in errors:
        print(f"ERROR: {err}")

    if errors:
        print("FAIL: dialog validation failed")
        return 1

    print("PASS: dialog validation succeeded")
    return 0


if __name__ == "__main__":
    sys.exit(main())
