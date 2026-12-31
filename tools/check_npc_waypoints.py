#!/usr/bin/env python3
"""Verify NPC waypoint graph integrity in src/server/Services/NpcWaypointGraph.luau.

Checks:
- Required waypoint node IDs exist (gerbang, lapangan_tengah, kantin,
  mushola_depan, perpus_depan, teras_tengah).
- Every edge references valid node IDs (0 dangling edges).
- Graph is a single connected component (BFS from gerbang reaches 100% of nodes).

Exits 0 if 0 errors, 1 otherwise.
"""

from __future__ import annotations

import re
import sys
from collections import deque
from pathlib import Path
from typing import Any, Tuple

ROOT_DIR = Path(__file__).resolve().parent.parent
GRAPH_FILE = ROOT_DIR / "src" / "server" / "Services" / "NpcWaypointGraph.luau"

START_NODE = "gerbang"
EXPECTED_NODES: tuple[str, ...] = (
    "gerbang",
    "lapangan_tengah",
    "kantin",
    "mushola_depan",
    "perpus_depan",
    "teras_tengah",
)

NODE_TABLE_NAMES = frozenset(
    {"NODES", "NODES_METERS", "WAYPOINTS", "WAYPOINT_NODES", "NODE_MAP"}
)
EDGE_TABLE_NAMES = frozenset({"EDGES", "ADJACENCY", "LINKS", "NEIGHBORS", "CONNECTIONS"})
GRAPH_TABLE_NAMES = frozenset({"GRAPH", "WAYPOINT_GRAPH"})
INLINE_EDGE_KEYS = ("neighbors", "edges", "connections", "adjacent", "links")

TOKEN_RE = re.compile(
    r"""
    (?P<bcomment>--\[(?P<eq>=*)\[.*?\](?P=eq)\])
    | (?P<lcomment>--[^\n]*)
    | (?P<dq>"(?:\\.|[^"\\])*")
    | (?P<sq>'(?:\\.|[^'\\])*')
    | (?P<ident>[A-Za-z_][A-Za-z0-9_]*)
    | (?P<number>\d+(?:\.\d+)?(?:[eE][+-]?\d+)?)
    | (?P<punct>[{}\[\]=,;():.])
    | (?P<ws>\s+)
    | (?P<other>.)
    """,
    re.VERBOSE | re.DOTALL,
)

Token = Tuple[str, str]


def tokenize(source: str) -> list[Token]:
    tokens: list[Token] = []
    for match in TOKEN_RE.finditer(source):
        kind = match.lastgroup
        if kind in ("bcomment", "lcomment", "ws", None):
            continue
        text = match.group(0)
        if kind in ("dq", "sq"):
            tokens.append(("str", text[1:-1]))
        else:
            tokens.append((kind, text))
    return tokens


def skip_value(tokens: list[Token], pos: int) -> int:
    depth = 0
    n = len(tokens)
    while pos < n:
        _, text = tokens[pos]
        if depth == 0 and text in (",", ";", "}"):
            break
        if text in ("(", "[", "{"):
            depth += 1
        elif text in (")", "]", "}"):
            if depth == 0:
                break
            depth -= 1
        pos += 1
    return pos


def parse_vector3(tokens: list[Token], pos: int) -> tuple[tuple[float, float, float] | None, int]:
    """Parse a Luau Vector3.new(x, y, z) call starting at 'Vector3'."""
    n = len(tokens)
    if not (
        pos + 4 < n
        and tokens[pos] == ("ident", "Vector3")
        and tokens[pos + 1][1] == "."
        and tokens[pos + 2] == ("ident", "new")
        and tokens[pos + 3][1] == "("
    ):
        return None, skip_value(tokens, pos)

    cursor = pos + 4
    coords: list[float] = []
    while cursor < n and tokens[cursor][1] != ")":
        sign = 1.0
        if tokens[cursor][1] == "-":
            sign = -1.0
            cursor += 1
        elif tokens[cursor][1] == "+":
            cursor += 1
        if cursor < n and tokens[cursor][0] == "number":
            coords.append(sign * float(tokens[cursor][1]))
            cursor += 1
        else:
            return None, skip_value(tokens, pos)
        if cursor < n and tokens[cursor][1] == ",":
            cursor += 1
        elif cursor < n and tokens[cursor][1] != ")":
            return None, skip_value(tokens, pos)

    if cursor < n and tokens[cursor][1] == ")":
        cursor += 1
    if len(coords) == 3:
        return (coords[0], coords[1], coords[2]), cursor
    return None, cursor


def parse_value(tokens: list[Token], pos: int) -> tuple[Any, int]:
    n = len(tokens)
    if pos >= n:
        return None, pos
    kind, text = tokens[pos]
    if kind == "str":
        return text, pos + 1
    if text == "{":
        return parse_table(tokens, pos)
    if (
        pos + 4 < n
        and tokens[pos] == ("ident", "table")
        and tokens[pos + 1][1] == "."
        and tokens[pos + 2] == ("ident", "freeze")
        and tokens[pos + 3][1] == "("
        and tokens[pos + 4][1] == "{"
    ):
        val, next_pos = parse_table(tokens, pos + 4)
        if next_pos < n and tokens[next_pos][1] == ")":
            next_pos += 1
        return val, next_pos
    if (
        pos + 3 < n
        and tokens[pos] == ("ident", "Vector3")
        and tokens[pos + 1][1] == "."
        and tokens[pos + 2] == ("ident", "new")
        and tokens[pos + 3][1] == "("
    ):
        return parse_vector3(tokens, pos)
    return None, skip_value(tokens, pos)


def parse_table(tokens: list[Token], pos: int) -> tuple[Any, int]:
    """Parse a Luau table literal starting at '{' into a dict or list."""
    n = len(tokens)
    pos += 1  # consume '{'
    mapping: dict[str, Any] = {}
    items: list[Any] = []

    while pos < n:
        if tokens[pos][1] == "}":
            pos += 1
            break
        start_pos = pos

        # Bracketed key: ["key"] = value
        if (
            pos + 3 < n
            and tokens[pos][1] == "["
            and tokens[pos + 1][0] == "str"
            and tokens[pos + 2][1] == "]"
            and tokens[pos + 3][1] == "="
        ):
            key = tokens[pos + 1][1]
            val, pos = parse_value(tokens, pos + 4)
            mapping[key] = val
        # Identifier key: key = value
        elif (
            pos + 1 < n
            and tokens[pos][0] == "ident"
            and tokens[pos + 1][1] == "="
        ):
            key = tokens[pos][1]
            val, pos = parse_value(tokens, pos + 2)
            mapping[key] = val
        # Non-string bracketed key: [expr] = value
        elif tokens[pos][1] == "[":
            pos = skip_value(tokens, pos)
        # Positional element
        else:
            val, pos = parse_value(tokens, pos)
            items.append(val)

        if pos < n and tokens[pos][1] in (",", ";"):
            pos += 1
        if pos == start_pos:
            pos += 1

    if mapping and not items:
        return mapping, pos
    return items if items else mapping, pos


def extract_named_tables(tokens: list[Token]) -> dict[str, Any]:
    """Extract top-level table assignments (local NAME = {...} or M.NAME = {...})."""
    tables: dict[str, Any] = {}
    n = len(tokens)
    i = 0
    while i < n:
        name: str | None = None
        after_name = i

        if tokens[i] == ("ident", "local") and i + 1 < n and tokens[i + 1][0] == "ident":
            name = tokens[i + 1][1]
            after_name = i + 2
        elif (
            i + 2 < n
            and tokens[i][0] == "ident"
            and tokens[i + 1][1] == "."
            and tokens[i + 2][0] == "ident"
        ):
            name = tokens[i + 2][1]
            after_name = i + 3

        if name is not None and name.upper() in (
            NODE_TABLE_NAMES | EDGE_TABLE_NAMES | GRAPH_TABLE_NAMES
        ):
            j = after_name
            # Skip optional Luau type annotation (: Type) before '='.
            if j < n and tokens[j][1] == ":":
                j += 1
                depth = 0
                while j < n:
                    tok = tokens[j][1]
                    if depth == 0 and tok == "=":
                        break
                    if tok in ("(", "[", "{"):
                        depth += 1
                    elif tok in (")", "]", "}"):
                        depth = max(0, depth - 1)
                    j += 1
            if j < n and tokens[j][1] == "=":
                val, next_i = parse_value(tokens, j + 1)
                if isinstance(val, (dict, list)):
                    tables[name.upper()] = val
                    i = next_i
                    continue
        i += 1
    return tables


def collect_nodes_and_inline_edges(
    raw_nodes: Any,
    nodes: set[str],
    edges: list[tuple[str, str]],
) -> None:
    if isinstance(raw_nodes, dict):
        for node_id, data in raw_nodes.items():
            nodes.add(node_id)
            if isinstance(data, dict):
                for key in INLINE_EDGE_KEYS:
                    nbrs = data.get(key)
                    if isinstance(nbrs, list):
                        for nbr in nbrs:
                            if isinstance(nbr, str):
                                edges.append((node_id, nbr))
    elif isinstance(raw_nodes, list):
        for entry in raw_nodes:
            if not isinstance(entry, dict):
                continue
            node_id = entry.get("id") or entry.get("name")
            if not isinstance(node_id, str):
                continue
            nodes.add(node_id)
            for key in INLINE_EDGE_KEYS:
                nbrs = entry.get(key)
                if isinstance(nbrs, list):
                    for nbr in nbrs:
                        if isinstance(nbr, str):
                            edges.append((node_id, nbr))


def collect_edges(raw_edges: Any, edges: list[tuple[str, str]]) -> None:
    if isinstance(raw_edges, dict):
        for src, dsts in raw_edges.items():
            if isinstance(dsts, list):
                for dst in dsts:
                    if isinstance(dst, str):
                        edges.append((src, dst))
            elif isinstance(dsts, str):
                edges.append((src, dsts))
    elif isinstance(raw_edges, list):
        for entry in raw_edges:
            if isinstance(entry, list) and len(entry) >= 2:
                u, v = entry[0], entry[1]
                if isinstance(u, str) and isinstance(v, str):
                    edges.append((u, v))
            elif isinstance(entry, dict):
                u = entry.get("from") or entry.get("a") or entry.get("src")
                v = entry.get("to") or entry.get("b") or entry.get("dst")
                if isinstance(u, str) and isinstance(v, str):
                    edges.append((u, v))


def parse_waypoint_graph(source: str) -> tuple[set[str], list[tuple[str, str]]]:
    tokens = tokenize(source)
    tables = extract_named_tables(tokens)

    nodes: set[str] = set()
    edges: list[tuple[str, str]] = []

    for key in GRAPH_TABLE_NAMES:
        graph_tbl = tables.get(key)
        if isinstance(graph_tbl, dict):
            for k, v in graph_tbl.items():
                if k.upper() in NODE_TABLE_NAMES:
                    collect_nodes_and_inline_edges(v, nodes, edges)
                elif k.upper() in EDGE_TABLE_NAMES:
                    collect_edges(v, edges)

    for key in NODE_TABLE_NAMES:
        if key in tables:
            collect_nodes_and_inline_edges(tables[key], nodes, edges)

    for key in EDGE_TABLE_NAMES:
        if key in tables:
            collect_edges(tables[key], edges)

    return nodes, edges


def bfs_reachable(
    start: str,
    nodes: set[str],
    edges: list[tuple[str, str]],
) -> set[str]:
    adj: dict[str, set[str]] = {node: set() for node in nodes}
    for u, v in edges:
        if u in adj and v in adj:
            adj[u].add(v)
            adj[v].add(u)

    visited: set[str] = {start}
    queue: deque[str] = deque([start])
    while queue:
        cur = queue.popleft()
        for nxt in adj[cur]:
            if nxt not in visited:
                visited.add(nxt)
                queue.append(nxt)
    return visited


def main() -> int:
    if not GRAPH_FILE.is_file():
        print(f"FAIL: file not found: {GRAPH_FILE}", file=sys.stderr)
        return 1

    try:
        source = GRAPH_FILE.read_text(encoding="utf-8")
    except OSError as exc:
        print(f"FAIL: unable to read {GRAPH_FILE}: {exc}", file=sys.stderr)
        return 1

    nodes, edges = parse_waypoint_graph(source)
    errors: list[str] = []

    if not nodes:
        errors.append("No waypoint nodes parsed from NpcWaypointGraph.luau")

    # 1. Expected waypoint node IDs
    missing_expected = [nid for nid in EXPECTED_NODES if nid not in nodes]
    if missing_expected:
        errors.append(f"Missing expected node IDs: {', '.join(missing_expected)}")

    # 2. Dangling edge check
    dangling: list[str] = []
    for u, v in edges:
        if u not in nodes or v not in nodes:
            bad = [x for x in (u, v) if x not in nodes]
            dangling.append(f"({u} -> {v}) unknown: {', '.join(bad)}")
    if dangling:
        errors.append(f"{len(dangling)} dangling edge(s): " + "; ".join(dangling))

    # 3. Connectedness check (BFS from gerbang)
    unreachable: list[str] = []
    if START_NODE not in nodes:
        errors.append(f"Cannot run BFS: start node '{START_NODE}' is missing")
    else:
        visited = bfs_reachable(START_NODE, nodes, edges)
        unreachable = sorted(nodes - visited)
        if unreachable:
            errors.append(
                f"Graph is not 1 connected component: {len(unreachable)}/{len(nodes)} "
                f"unreachable from '{START_NODE}': {', '.join(unreachable)}"
            )

    print(f"NPC Waypoint Graph Check ({GRAPH_FILE.relative_to(ROOT_DIR)})")
    print(f"  Nodes parsed : {len(nodes)}")
    print(f"  Edges parsed : {len(edges)}")
    print(
        f"  Expected IDs : {len(EXPECTED_NODES) - len(missing_expected)}/{len(EXPECTED_NODES)} present"
    )
    print(f"  Dangling     : {len(dangling)}")
    if START_NODE in nodes:
        print(
            f"  Reachable    : {len(nodes) - len(unreachable)}/{len(nodes)} from '{START_NODE}'"
        )

    if errors:
        print("FAIL:")
        for err in errors:
            print(f"  - {err}")
        return 1

    print("PASS: All waypoint checks passed (0 errors).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
