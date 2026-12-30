#!/usr/bin/env python3
"""Stdlib-only difficulty classifier and explanation quality auditor for data/questions."""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path
from typing import Any

ROOT_DIR = Path(__file__).resolve().parent.parent
QUESTIONS_DIR = ROOT_DIR / "data" / "questions"
GRADES = tuple(range(1, 7))
VALID_DIFFICULTIES = ("easy", "medium", "hard")
VALID_DIFFICULTY_SET = frozenset(VALID_DIFFICULTIES)
MIN_EXPLANATION_LEN = 30
SAMPLE_LIMIT = 15

T_MEDIUM = 1.20
T_HARD = 2.65

HOTS_PATTERN = re.compile(
    r"\b("
    r"mengapa|bagaimana|kesimpulan|perbandingan|pecahan|persen|volume|"
    r"luas|kecuali|berdasarkan|nilai|diagram|tabel|hitunglah"
    r")\b",
    re.IGNORECASE,
)
WORD_PATTERN = re.compile(r"\S+")
DIGIT_PATTERN = re.compile(r"\d")
NUM_TOKEN_PATTERN = re.compile(r"\d+(?:[.,]\d+)?")
WS_PATTERN = re.compile(r"\s+")


def is_int(value: Any) -> bool:
    return isinstance(value, int) and not isinstance(value, bool)


def char_bigrams(text: str) -> frozenset[str]:
    normalized = WS_PATTERN.sub(" ", text.lower().strip())
    if len(normalized) < 2:
        return frozenset({normalized}) if normalized else frozenset()
    return frozenset(normalized[i : i + 2] for i in range(len(normalized) - 1))


def option_similarity(options: Any) -> float:
    if not isinstance(options, list) or len(options) < 2:
        return 0.0
    sets = [char_bigrams(str(opt or "")) for opt in options]
    total = 0.0
    pairs = 0
    for i in range(len(sets)):
        for j in range(i + 1, len(sets)):
            denom = len(sets[i]) + len(sets[j])
            if denom > 0:
                total += (2.0 * len(sets[i] & sets[j])) / denom
            pairs += 1
    return total / pairs if pairs > 0 else 0.0


def score_question(question: dict[str, Any], grade: int, exam_type: str) -> float:
    prompt = str(question.get("prompt") or "").strip()
    plen = len(prompt)
    words = len(WORD_PATTERN.findall(prompt))
    raw_options = question.get("options")
    options = raw_options if isinstance(raw_options, list) else []

    hots_hits = len({m.group(1).lower() for m in HOTS_PATTERN.finditer(prompt)})
    digits = len(DIGIT_PATTERN.findall(prompt))
    num_density = (digits / plen) if plen > 0 else 0.0
    num_tokens = len(NUM_TOKEN_PATTERN.findall(prompt))
    opt_sim = option_similarity(options)
    opt_avg_len = (
        sum(len(str(opt or "").strip()) for opt in options) / len(options)
        if options
        else 0.0
    )

    score = (grade - 1) * 0.22
    if exam_type == "aspd_tka":
        score += 0.65
    elif exam_type == "sas":
        score += 0.15

    if plen >= 180:
        score += 1.60
    elif plen >= 120:
        score += 1.05
    elif plen >= 80:
        score += 0.55
    elif plen < 45:
        score -= 0.45
    if words >= 25:
        score += 0.40

    score += min(3, hots_hits) * 0.95

    if num_density >= 0.08:
        score += 0.65
    elif num_density >= 0.04:
        score += 0.35
    if num_tokens >= 4:
        score += 0.70
    elif num_tokens >= 2:
        score += 0.30

    if opt_sim >= 0.55:
        score += 0.70
    elif opt_sim >= 0.35:
        score += 0.35
    if opt_avg_len >= 35:
        score += 0.35

    return round(score, 4)


def classify_packet(
    questions: list[dict[str, Any]],
    grade: int,
    exam_type: str,
) -> list[str]:
    scored: list[tuple[int, str, float]] = []
    labels: list[str] = []

    for idx, question in enumerate(questions):
        qid = str(question.get("id") or "")
        s = score_question(question, grade, exam_type)
        scored.append((idx, qid, s))
        if s >= T_HARD:
            labels.append("hard")
        elif s >= T_MEDIUM:
            labels.append("medium")
        else:
            labels.append("easy")

    if len(scored) >= 2 and len(set(labels)) == 1:
        order = sorted(scored, key=lambda item: (item[2], item[1], item[0]))
        only = labels[0]
        if only == "easy":
            k = max(1, len(scored) // 3)
            for idx, _, _ in order[-k:]:
                labels[idx] = "medium"
            if len(scored) >= 6:
                labels[order[-1][0]] = "hard"
        elif only == "hard":
            k = max(1, len(scored) // 3)
            for idx, _, _ in order[:k]:
                labels[idx] = "medium"
            if len(scored) >= 6:
                labels[order[0][0]] = "easy"
        else:
            k = max(1, len(scored) // 4)
            for idx, _, _ in order[-k:]:
                labels[idx] = "hard"
            if exam_type != "aspd_tka" or len(scored) >= 6:
                k_easy = 1 if exam_type == "aspd_tka" else k
                for idx, _, _ in order[:k_easy]:
                    labels[idx] = "easy"

    return labels


def new_counts() -> dict[str, int]:
    return {"easy": 0, "medium": 0, "hard": 0}


def format_pct(count: int, total: int) -> str:
    pct = (100.0 * count / total) if total > 0 else 0.0
    return f"{count} ({pct:.1f}%)"


def render_summary(
    by_grade: dict[int, dict[str, int]],
    total_counts: dict[str, int],
    *,
    packets: int,
    total_questions: int,
    updated_files: int,
    updated_questions: int,
    missing_diff_ids: list[str],
    short_exp_ids: list[str],
    mode_label: str,
) -> str:
    lines = [
        f"Question Difficulty & Explanation Summary ({mode_label})",
        f"Packets: {packets} | Questions: {total_questions} | "
        f"Updated: {updated_questions} question(s) in {updated_files} file(s)",
        "",
        f"{'Grade':<8}  {'Total':>5}  {'Easy':>12}  {'Medium':>12}  {'Hard':>12}",
        f"{'-' * 8}  {'-' * 5}  {'-' * 12}  {'-' * 12}  {'-' * 12}",
    ]

    for grade in GRADES:
        bucket = by_grade[grade]
        g_total = sum(bucket.values())
        lines.append(
            f"Kelas {grade:<2}  {g_total:>5}  "
            f"{format_pct(bucket['easy'], g_total):>12}  "
            f"{format_pct(bucket['medium'], g_total):>12}  "
            f"{format_pct(bucket['hard'], g_total):>12}"
        )

    all_total = sum(total_counts.values())
    lines.append(f"{'-' * 8}  {'-' * 5}  {'-' * 12}  {'-' * 12}  {'-' * 12}")
    lines.append(
        f"{'Total':<8}  {all_total:>5}  "
        f"{format_pct(total_counts['easy'], all_total):>12}  "
        f"{format_pct(total_counts['medium'], all_total):>12}  "
        f"{format_pct(total_counts['hard'], all_total):>12}"
    )
    lines.append("")
    lines.append(f"Missing/invalid difficulty (on disk): {len(missing_diff_ids)}")
    if missing_diff_ids:
        sample = ", ".join(missing_diff_ids[:SAMPLE_LIMIT])
        lines.append(f"  Sample IDs: {sample}")

    lines.append(
        f"Short/missing explanation (< {MIN_EXPLANATION_LEN} chars): {len(short_exp_ids)}"
    )
    if short_exp_ids:
        sample = ", ".join(short_exp_ids[:SAMPLE_LIMIT])
        lines.append(f"  Sample IDs: {sample}")

    return "\n".join(lines)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description=(
            "Classify question difficulty deterministically and flag short/missing "
            "explanations across data/questions/**/*.json."
        )
    )
    mode_group = parser.add_mutually_exclusive_group()
    mode_group.add_argument(
        "--dry-run",
        action="store_true",
        help="Preview difficulty distribution and issues without modifying files (default).",
    )
    mode_group.add_argument(
        "--apply",
        action="store_true",
        help="Write missing/invalid difficulty fields (or all with --overwrite).",
    )
    parser.add_argument(
        "--overwrite",
        action="store_true",
        help="With --apply, recompute and overwrite existing valid difficulty fields.",
    )
    parser.add_argument(
        "--strict",
        action="store_true",
        help=(
            f"Exit 1 if any question is missing valid difficulty or has "
            f"explanation shorter than {MIN_EXPLANATION_LEN} characters."
        ),
    )
    args = parser.parse_args(argv)

    apply_changes = bool(args.apply)
    if args.overwrite and not apply_changes:
        print(
            "Note: --overwrite has no effect without --apply (previewing computed labels).",
            file=sys.stderr,
        )

    if not QUESTIONS_DIR.is_dir():
        print(f"Error: directory not found: {QUESTIONS_DIR}", file=sys.stderr)
        return 1

    files = sorted(
        p for p in QUESTIONS_DIR.rglob("*.json") if p.is_file() and not p.name.startswith("_")
    )

    by_grade: dict[int, dict[str, int]] = {g: new_counts() for g in GRADES}
    total_counts = new_counts()
    missing_diff_ids: list[str] = []
    short_exp_ids: list[str] = []
    errors: list[str] = []
    packets = 0
    total_questions = 0
    updated_files = 0
    updated_questions = 0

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

        grade = data.get("grade")
        exam_type = str(data.get("exam_type") or "")
        questions = data.get("questions")
        if not is_int(grade) or grade not in by_grade:
            errors.append(f"{rel}: invalid grade {grade!r}")
            continue
        if not isinstance(questions, list):
            errors.append(f"{rel}: missing or invalid 'questions' list")
            continue

        valid_questions = [q for q in questions if isinstance(q, dict)]
        if len(valid_questions) != len(questions):
            errors.append(f"{rel}: 'questions' contains non-object item(s)")
            continue

        packets += 1
        computed = classify_packet(valid_questions, grade, exam_type)
        file_changed = 0

        for question, predicted in zip(valid_questions, computed):
            total_questions += 1
            qid = str(question.get("id") or f"{rel}#{total_questions}")

            current = question.get("difficulty")
            has_valid = isinstance(current, str) and current in VALID_DIFFICULTY_SET

            if apply_changes and (args.overwrite or not has_valid):
                if current != predicted:
                    question["difficulty"] = predicted
                    file_changed += 1
                final_diff = predicted
            elif has_valid and not args.overwrite:
                final_diff = current
            else:
                final_diff = predicted

            by_grade[grade][final_diff] += 1
            total_counts[final_diff] += 1

            disk_diff = question.get("difficulty")
            if not isinstance(disk_diff, str) or disk_diff not in VALID_DIFFICULTY_SET:
                missing_diff_ids.append(qid)

            explanation = question.get("explanation")
            exp_text = explanation.strip() if isinstance(explanation, str) else ""
            if len(exp_text) < MIN_EXPLANATION_LEN:
                short_exp_ids.append(qid)

        if apply_changes and file_changed > 0:
            payload = json.dumps(data, indent=2, ensure_ascii=False) + "\n"
            try:
                with path.open("w", encoding="utf-8", newline="\n") as fh:
                    fh.write(payload)
            except OSError as exc:
                errors.append(f"{rel}: failed to write file: {exc}")
                continue
            updated_files += 1
            updated_questions += file_changed

    mode_label = "apply --overwrite" if (apply_changes and args.overwrite) else (
        "apply" if apply_changes else "dry-run"
    )
    print(
        render_summary(
            by_grade,
            total_counts,
            packets=packets,
            total_questions=total_questions,
            updated_files=updated_files,
            updated_questions=updated_questions,
            missing_diff_ids=missing_diff_ids,
            short_exp_ids=short_exp_ids,
            mode_label=mode_label,
        )
    )

    if errors:
        print("\nErrors:", file=sys.stderr)
        for err in errors:
            print(f"  - {err}", file=sys.stderr)
        return 1

    if args.strict and (missing_diff_ids or short_exp_ids):
        return 1

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
