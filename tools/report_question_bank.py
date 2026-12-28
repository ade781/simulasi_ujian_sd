#!/usr/bin/env python3
"""Stdlib-only catalog report generator for data/questions JSON packets."""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any

ROOT_DIR = Path(__file__).resolve().parent.parent
QUESTIONS_DIR = ROOT_DIR / "data" / "questions"
GRADES = tuple(range(1, 7))
LABELS = ("A", "B", "C", "D")


def is_int(value: Any) -> bool:
    return isinstance(value, int) and not isinstance(value, bool)


def new_bucket() -> dict[str, Any]:
    return {"packets": 0, "questions": 0, "dist": [0, 0, 0, 0], "invalid": 0}


def add_packet(
    bucket: dict[str, Any],
    question_count: int,
    dist: list[int],
    invalid: int,
) -> None:
    bucket["packets"] += 1
    bucket["questions"] += question_count
    for idx in range(4):
        bucket["dist"][idx] += dist[idx]
    bucket["invalid"] += invalid


def scan_question_bank(questions_dir: Path) -> tuple[
    dict[int, dict[str, Any]],
    dict[str, dict[str, Any]],
    dict[str, Any],
    list[str],
]:
    by_grade: dict[int, dict[str, Any]] = {g: new_bucket() for g in GRADES}
    by_subject: dict[str, dict[str, Any]] = {}
    total = new_bucket()
    errors: list[str] = []

    if not questions_dir.exists():
        errors.append(f"Directory not found: {questions_dir}")
        return by_grade, by_subject, total, errors

    files = sorted(
        p for p in questions_dir.rglob("*.json") if p.is_file() and not p.name.startswith("_")
    )

    for path in files:
        try:
            rel = path.resolve().relative_to(ROOT_DIR).as_posix()
        except ValueError:
            rel = path.as_posix()

        try:
            data = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError) as exc:
            errors.append(f"{rel}: {exc}")
            continue

        if not isinstance(data, dict):
            errors.append(f"{rel}: root JSON value must be an object")
            continue

        questions = data.get("questions")
        if not isinstance(questions, list):
            errors.append(f"{rel}: missing or invalid 'questions' array")
            continue

        grade = data.get("grade")
        subject = data.get("subject")
        if not is_int(grade) or grade not in by_grade:
            errors.append(f"{rel}: invalid grade {grade!r}")
            continue
        if not isinstance(subject, str) or not subject.strip():
            errors.append(f"{rel}: invalid subject {subject!r}")
            continue

        dist = [0, 0, 0, 0]
        invalid = 0
        for q in questions:
            idx = q.get("correct_index") if isinstance(q, dict) else None
            if is_int(idx) and 0 <= idx <= 3:
                dist[idx] += 1
            else:
                invalid += 1

        q_count = len(questions)
        subject_key = subject.strip()
        if subject_key not in by_subject:
            by_subject[subject_key] = new_bucket()

        add_packet(by_grade[grade], q_count, dist, invalid)
        add_packet(by_subject[subject_key], q_count, dist, invalid)
        add_packet(total, q_count, dist, invalid)

    return by_grade, by_subject, total, errors


def format_dist(dist: list[int], invalid: int) -> str:
    base = ", ".join(f"{LABELS[i]}={dist[i]}" for i in range(4))
    if invalid > 0:
        return f"{base}, ?={invalid}"
    return base


def render_text_table(title: str, key_header: str, rows: list[tuple[str, dict[str, Any]]]) -> str:
    key_width = max(len(key_header), *(len(k) for k, _ in rows)) if rows else len(key_header)
    lines = [
        title,
        f"{key_header:<{key_width}}  {'Packets':>7}  {'Questions':>9}  correct_index",
        f"{'-' * key_width}  {'-' * 7}  {'-' * 9}  {'-' * 28}",
    ]
    for key, bucket in rows:
        dist_str = format_dist(bucket["dist"], bucket["invalid"])
        lines.append(
            f"{key:<{key_width}}  {bucket['packets']:>7}  {bucket['questions']:>9}  {dist_str}"
        )
    return "\n".join(lines)


def render_markdown_table(
    title: str,
    key_header: str,
    rows: list[tuple[str, dict[str, Any]]],
) -> str:
    lines = [
        f"### {title}",
        "",
        f"| {key_header} | Packets | Questions | A (0) | B (1) | C (2) | D (3) | Invalid |",
        "|---|---:|---:|---:|---:|---:|---:|---:|",
    ]
    for key, bucket in rows:
        d = bucket["dist"]
        lines.append(
            f"| {key} | {bucket['packets']} | {bucket['questions']} "
            f"| {d[0]} | {d[1]} | {d[2]} | {d[3]} | {bucket['invalid']} |"
        )
    return "\n".join(lines)


def render_report(
    by_grade: dict[int, dict[str, Any]],
    by_subject: dict[str, dict[str, Any]],
    total: dict[str, Any],
    *,
    markdown: bool,
) -> str:
    grade_rows = [(f"Kelas {g}", by_grade[g]) for g in GRADES]
    grade_rows.append(("Total", total))

    subject_rows = [(s, by_subject[s]) for s in sorted(by_subject)]
    subject_rows.append(("Total", total))

    if markdown:
        sections = [
            "## Question Bank Catalog Report",
            "",
            render_markdown_table("By Grade", "Grade", grade_rows),
            "",
            render_markdown_table("By Subject", "Subject", subject_rows),
        ]
        return "\n".join(sections)

    sections = [
        "Question Bank Catalog Report",
        "",
        render_text_table("By Grade", "Grade", grade_rows),
        "",
        render_text_table("By Subject", "Subject", subject_rows),
    ]
    return "\n".join(sections)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Aggregate question bank packet counts, question counts, and answer balance."
    )
    parser.add_argument(
        "--markdown",
        action="store_true",
        help="Output summary tables in Markdown format.",
    )
    args = parser.parse_args(argv)

    by_grade, by_subject, total, errors = scan_question_bank(QUESTIONS_DIR)
    print(render_report(by_grade, by_subject, total, markdown=args.markdown))

    if errors:
        print("\nErrors:", file=sys.stderr)
        for err in errors:
            print(f"  - {err}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
