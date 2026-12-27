#!/usr/bin/env python3
"""Strict stdlib-only validator for map layout and question bank JSON data."""

from __future__ import annotations

import argparse
import json
import math
import sys
from pathlib import Path
from typing import Any

ROOT_DIR = Path(__file__).resolve().parent.parent
DENAH_PATH = ROOT_DIR / "data" / "map" / "sdn_cimpon_denah.json"
QUESTIONS_DIR = ROOT_DIR / "data" / "questions"
EXAMPLE_QUESTION_PATH = ROOT_DIR / "docs" / "references" / "question_schema_example.json"

ALLOWED_SUBJECTS = frozenset(
    {
        "matematika",
        "bahasa_indonesia",
        "ipas",
        "pendidikan_pancasila",
        "bahasa_inggris",
        "bahasa_jawa",
        "pai",
        "sbdp",
        "pjok",
    }
)
ALLOWED_SEMESTERS = frozenset({1, 2})
ALLOWED_EXAM_TYPES = frozenset({"sts", "sas", "aspd_tka"})
EXPECTED_GRADES = frozenset(range(1, 7))
OVERLAP_TOLERANCE_M = 0.15


def is_int(value: Any) -> bool:
    return isinstance(value, int) and not isinstance(value, bool)


def is_number(value: Any) -> bool:
    return (
        isinstance(value, (int, float))
        and not isinstance(value, bool)
        and math.isfinite(float(value))
    )


def is_nonempty_str(value: Any) -> bool:
    return isinstance(value, str) and bool(value.strip())


def load_json(path: Path) -> tuple[Any | None, str | None]:
    try:
        text = path.read_text(encoding="utf-8")
    except OSError as exc:
        return None, f"cannot read file: {exc}"
    try:
        return json.loads(text), None
    except json.JSONDecodeError as exc:
        return None, f"invalid JSON at line {exc.lineno}, col {exc.colno}: {exc.msg}"


def rel(path: Path) -> str:
    try:
        return path.resolve().relative_to(ROOT_DIR).as_posix()
    except ValueError:
        return path.as_posix()


def get_zone_bounds_m(
    zone: dict[str, Any],
    origin_px: tuple[float, float] | None,
    ppm: float | None,
) -> tuple[float, float, float, float] | None:
    meters = zone.get("meters")
    if isinstance(meters, dict):
        keys = ("x_min", "z_min", "x_max", "z_max")
        if all(is_number(meters.get(k)) for k in keys):
            return (
                float(meters["x_min"]),
                float(meters["z_min"]),
                float(meters["x_max"]),
                float(meters["z_max"]),
            )

    px_rect = zone.get("px_rect")
    if (
        origin_px is not None
        and ppm is not None
        and ppm > 0
        and isinstance(px_rect, list)
        and len(px_rect) == 4
        and all(is_number(v) for v in px_rect)
    ):
        ox, oy = origin_px
        x1, y1, x2, y2 = (float(v) for v in px_rect)
        return (
            (x1 - ox) / ppm,
            (y1 - oy) / ppm,
            (x2 - ox) / ppm,
            (y2 - oy) / ppm,
        )
    return None


def validate_denah(path: Path) -> tuple[list[str], list[str], dict[str, Any]]:
    errors: list[str] = []
    warnings: list[str] = []
    meta: dict[str, Any] = {"file": rel(path), "zones": 0, "interior": 0}

    data, err = load_json(path)
    if err is not None:
        errors.append(f"{rel(path)}: {err}")
        return errors, warnings, meta
    if not isinstance(data, dict):
        errors.append(f"{rel(path)}: root must be a JSON object")
        return errors, warnings, meta

    if not is_int(data.get("schema_version")) or data["schema_version"] != 1:
        errors.append(f"{rel(path)}: schema_version must be integer 1")

    scale = data.get("scale")
    ppm: float | None = None
    if not isinstance(scale, dict):
        errors.append(f"{rel(path)}: missing or invalid 'scale' object")
    else:
        raw_ppm = scale.get("pixels_per_meter")
        raw_spm = scale.get("studs_per_meter")
        if not is_number(raw_ppm) or float(raw_ppm) <= 0:
            errors.append(f"{rel(path)}: scale.pixels_per_meter must be a positive number")
        else:
            ppm = float(raw_ppm)
        if not is_number(raw_spm) or float(raw_spm) <= 0:
            errors.append(f"{rel(path)}: scale.studs_per_meter must be a positive number")

    origin = data.get("origin")
    origin_px: tuple[float, float] | None = None
    if not isinstance(origin, dict):
        errors.append(f"{rel(path)}: missing or invalid 'origin' object")
    else:
        px = origin.get("px")
        if (
            not isinstance(px, list)
            or len(px) != 2
            or not all(is_number(v) for v in px)
        ):
            errors.append(f"{rel(path)}: origin.px must be a list of 2 finite numbers")
        else:
            origin_px = (float(px[0]), float(px[1]))

    zones = data.get("zones")
    if not isinstance(zones, list):
        errors.append(f"{rel(path)}: 'zones' must be a list")
        return errors, warnings, meta

    meta["zones"] = len(zones)
    seen_ids: set[str] = set()
    seen_grades: set[int] = set()
    has_any_grade = False
    interior_boxes: list[tuple[str, tuple[float, float, float, float]]] = []

    for idx, zone in enumerate(zones):
        ctx = f"{rel(path)} zones[{idx}]"
        if not isinstance(zone, dict):
            errors.append(f"{ctx}: zone must be an object")
            continue

        zid = zone.get("id")
        if not is_nonempty_str(zid):
            errors.append(f"{ctx}: id must be a non-empty string")
            zid_label = f"#{idx}"
        else:
            zid_label = zid
            ctx = f"{rel(path)} zone '{zid}'"
            if zid in seen_ids:
                errors.append(f"{ctx}: duplicate zone id '{zid}'")
            seen_ids.add(zid)

        if not is_nonempty_str(zone.get("label")):
            errors.append(f"{ctx}: label must be a non-empty string")

        px_rect = zone.get("px_rect")
        if (
            not isinstance(px_rect, list)
            or len(px_rect) != 4
            or not all(is_number(v) for v in px_rect)
        ):
            errors.append(f"{ctx}: px_rect must be [x1, y1, x2, y2] numbers")
        else:
            x1, y1, x2, y2 = (float(v) for v in px_rect)
            if not (x2 > x1 and y2 > y1):
                errors.append(f"{ctx}: px_rect must satisfy x2 > x1 and y2 > y1")

        meters = zone.get("meters")
        if not isinstance(meters, dict):
            errors.append(f"{ctx}: meters must be an object")
        else:
            width_m = meters.get("width_m")
            depth_m = meters.get("depth_m")
            if not is_number(width_m) or float(width_m) <= 0:
                errors.append(f"{ctx}: meters.width_m must be a positive number")
            if not is_number(depth_m) or float(depth_m) <= 0:
                errors.append(f"{ctx}: meters.depth_m must be a positive number")
            if is_number(meters.get("x_min")) and is_number(meters.get("x_max")):
                if not (float(meters["x_max"]) > float(meters["x_min"])):
                    errors.append(f"{ctx}: meters must satisfy x_max > x_min")
            if is_number(meters.get("z_min")) and is_number(meters.get("z_max")):
                if not (float(meters["z_max"]) > float(meters["z_min"])):
                    errors.append(f"{ctx}: meters must satisfy z_max > z_min")

        if "grade" in zone and zone["grade"] is not None:
            has_any_grade = True
            grade = zone["grade"]
            if not is_int(grade) or grade not in EXPECTED_GRADES:
                errors.append(f"{ctx}: grade must be an integer in 1..6")
            else:
                seen_grades.add(grade)

        if zone.get("build_mode") == "interior":
            meta["interior"] += 1
            bounds = get_zone_bounds_m(zone, origin_px, ppm)
            if bounds is not None:
                interior_boxes.append((zid_label, bounds))
            else:
                errors.append(f"{ctx}: cannot determine meter bounds for overlap check")

    for i in range(len(interior_boxes)):
        id_a, (ax1, az1, ax2, az2) = interior_boxes[i]
        for j in range(i + 1, len(interior_boxes)):
            id_b, (bx1, bz1, bx2, bz2) = interior_boxes[j]
            ox = min(ax2, bx2) - max(ax1, bx1)
            oz = min(az2, bz2) - max(az1, bz1)
            if ox > OVERLAP_TOLERANCE_M and oz > OVERLAP_TOLERANCE_M:
                errors.append(
                    f"{rel(path)}: interior overlap between '{id_a}' and '{id_b}' "
                    f"({ox:.2f}m x {oz:.2f}m > tolerance {OVERLAP_TOLERANCE_M:.2f}m)"
                )

    if has_any_grade:
        missing = sorted(EXPECTED_GRADES - seen_grades)
        if missing:
            errors.append(f"{rel(path)}: missing grade zone(s): {missing}")

    return errors, warnings, meta


def validate_mode_config(
    data: dict[str, Any], field: str, ctx: str, errors: list[str]
) -> int | None:
    cfg = data.get(field)
    if not isinstance(cfg, dict):
        errors.append(f"{ctx}: missing or invalid '{field}' object")
        return None
    q_count = cfg.get("question_count")
    dur = cfg.get("duration_minutes")
    valid_count: int | None = None
    if not is_int(q_count) or q_count <= 0:
        errors.append(f"{ctx}: {field}.question_count must be a positive integer")
    else:
        valid_count = q_count
    if not is_int(dur) or dur <= 0:
        errors.append(f"{ctx}: {field}.duration_minutes must be a positive integer")
    return valid_count


def validate_question_file(
    path: Path, global_ids: dict[str, str]
) -> tuple[list[str], list[str], dict[str, Any]]:
    errors: list[str] = []
    warnings: list[str] = []
    ctx = rel(path)
    meta: dict[str, Any] = {"file": ctx, "questions": 0, "quick": None}

    data, err = load_json(path)
    if err is not None:
        errors.append(f"{ctx}: {err}")
        return errors, warnings, meta
    if not isinstance(data, dict):
        errors.append(f"{ctx}: root must be a JSON object")
        return errors, warnings, meta

    if not is_int(data.get("schema_version")) or data["schema_version"] != 1:
        errors.append(f"{ctx}: schema_version must be integer 1")

    grade = data.get("grade")
    if not is_int(grade) or grade not in EXPECTED_GRADES:
        errors.append(f"{ctx}: grade must be an integer in 1..6")

    subject = data.get("subject")
    if subject not in ALLOWED_SUBJECTS:
        errors.append(
            f"{ctx}: subject '{subject}' not in allowed list {sorted(ALLOWED_SUBJECTS)}"
        )

    semester = data.get("semester")
    if not is_int(semester) or semester not in ALLOWED_SEMESTERS:
        errors.append(f"{ctx}: semester must be 1 or 2")

    exam_type = data.get("exam_type")
    if exam_type not in ALLOWED_EXAM_TYPES:
        errors.append(
            f"{ctx}: exam_type '{exam_type}' not in {sorted(ALLOWED_EXAM_TYPES)}"
        )
    elif exam_type == "aspd_tka" and grade != 6:
        errors.append(f"{ctx}: exam_type 'aspd_tka' is only allowed for grade 6")

    quick_count = validate_mode_config(data, "quick_mode", ctx, errors)
    validate_mode_config(data, "real_mode", ctx, errors)
    meta["quick"] = quick_count

    questions = data.get("questions")
    if not isinstance(questions, list):
        errors.append(f"{ctx}: 'questions' must be a list")
        return errors, warnings, meta

    meta["questions"] = len(questions)
    if quick_count is not None and len(questions) < quick_count:
        warnings.append(
            f"{ctx}: has {len(questions)} question(s), fewer than quick_mode.question_count ({quick_count})"
        )

    for idx, q in enumerate(questions):
        qctx = f"{ctx} questions[{idx}]"
        if not isinstance(q, dict):
            errors.append(f"{qctx}: question must be an object")
            continue

        qid = q.get("id")
        if not is_nonempty_str(qid):
            errors.append(f"{qctx}: id must be a non-empty string")
        else:
            qctx = f"{ctx} question '{qid}'"
            prev = global_ids.get(qid)
            if prev is not None:
                errors.append(f"{qctx}: duplicate question id '{qid}' (already in {prev})")
            else:
                global_ids[qid] = ctx

        for field in ("topic", "prompt", "explanation"):
            if not is_nonempty_str(q.get(field)):
                errors.append(f"{qctx}: {field} must be a non-empty string")

        options = q.get("options")
        if not isinstance(options, list) or len(options) != 4:
            errors.append(f"{qctx}: options must be a list of exactly 4 strings")
        else:
            trimmed: list[str] = []
            for oidx, opt in enumerate(options):
                if not is_nonempty_str(opt):
                    errors.append(f"{qctx}: options[{oidx}] must be a non-empty string")
                else:
                    trimmed.append(opt.strip())
            if len(trimmed) == 4 and len(set(trimmed)) != 4:
                errors.append(f"{qctx}: options must be distinct after trimming")

        correct_index = q.get("correct_index")
        if not is_int(correct_index) or not (0 <= correct_index <= 3):
            errors.append(f"{qctx}: correct_index must be an integer in 0..3")

        if not isinstance(q.get("shuffle_options"), bool):
            errors.append(f"{qctx}: shuffle_options must be a boolean")

    return errors, warnings, meta


def collect_question_files(include_example: bool) -> list[Path]:
    files: list[Path] = []
    if QUESTIONS_DIR.is_dir():
        for path in sorted(QUESTIONS_DIR.rglob("*.json")):
            if path.name.startswith("_"):
                continue
            files.append(path)
    if include_example:
        files.append(EXAMPLE_QUESTION_PATH)
    return files


def print_summary(
    rows: list[tuple[str, str, int, int]],
    errors: list[str],
    warnings: list[str],
    strict: bool,
) -> None:
    if rows:
        name_w = max(len("Target"), *(len(r[0]) for r in rows))
        detail_w = max(len("Detail"), *(len(r[1]) for r in rows))
        print(f"{'Target':<{name_w}}  {'Detail':<{detail_w}}  {'Err':>3}  {'Warn':>4}")
        print(f"{'-' * name_w}  {'-' * detail_w}  {'---':>3}  {'----':>4}")
        for name, detail, n_err, n_warn in rows:
            print(f"{name:<{name_w}}  {detail:<{detail_w}}  {n_err:>3}  {n_warn:>4}")
        print()

    if warnings:
        print("Warnings:")
        for w in warnings:
            print(f"  [WARN] {w}")
        print()

    if errors:
        print("Errors:")
        for e in errors:
            print(f"  [ERR]  {e}")
        print()

    status = "PASS" if (not errors and (not strict or not warnings)) else "FAIL"
    print(
        f"Result: {status} | {len(rows)} target(s) | "
        f"{len(errors)} error(s) | {len(warnings)} warning(s)"
        + (" (strict)" if strict else "")
    )


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Validate SDN Cimpon denah and question bank JSON files."
    )
    parser.add_argument(
        "--strict",
        action="store_true",
        help="Treat warnings as failures.",
    )
    parser.add_argument(
        "--include-example",
        action="store_true",
        help="Also validate docs/references/question_schema_example.json.",
    )
    args = parser.parse_args(argv)

    all_errors: list[str] = []
    all_warnings: list[str] = []
    summary_rows: list[tuple[str, str, int, int]] = []

    if DENAH_PATH.is_file():
        errs, warns, meta = validate_denah(DENAH_PATH)
        all_errors.extend(errs)
        all_warnings.extend(warns)
        summary_rows.append(
            (
                meta["file"],
                f"{meta['zones']} zones ({meta['interior']} interior)",
                len(errs),
                len(warns),
            )
        )
    else:
        summary_rows.append((rel(DENAH_PATH), "skipped (not found)", 0, 0))

    global_ids: dict[str, str] = {}
    q_files = collect_question_files(args.include_example)
    if not q_files:
        summary_rows.append(("data/questions/**/*.json", "0 files found", 0, 0))
    for qpath in q_files:
        errs, warns, meta = validate_question_file(qpath, global_ids)
        all_errors.extend(errs)
        all_warnings.extend(warns)
        quick = meta["quick"] if meta["quick"] is not None else "?"
        summary_rows.append(
            (
                meta["file"],
                f"{meta['questions']} q (quick={quick})",
                len(errs),
                len(warns),
            )
        )

    print_summary(summary_rows, all_errors, all_warnings, args.strict)
    if all_errors or (args.strict and all_warnings):
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
