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
EXPANDED_DENAH_PATH = ROOT_DIR / "data" / "map" / "dusun_cimpon_expanded.json"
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
ALLOWED_DIFFICULTIES = frozenset({"easy", "medium", "hard"})
EXPECTED_GRADES = frozenset(range(1, 7))
OVERLAP_TOLERANCE_M = 0.15
LOCKED_STUDS_PER_METER = 4.25
SCALE_TOLERANCE = 1e-3
STALE_STUDS_PER_METER = 3.57
NON_GROUND_BUILD_MODES = frozenset({"interior", "exterior_only", "structure", "open_roof"})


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


def check_box_overlaps(
    boxes_a: list[tuple[str, tuple[float, float, float, float], str]],
    boxes_b: list[tuple[str, tuple[float, float, float, float], str]],
    label_a: str,
    label_b: str,
    *,
    same_list: bool = False,
    kind: str = "non-ground",
    skip_both_interior: bool = False,
) -> list[str]:
    overlaps: list[str] = []
    for i in range(len(boxes_a)):
        id_a, (ax1, az1, ax2, az2), mode_a = boxes_a[i]
        start_j = i + 1 if same_list else 0
        for j in range(start_j, len(boxes_b)):
            id_b, (bx1, bz1, bx2, bz2), mode_b = boxes_b[j]
            if skip_both_interior and mode_a == "interior" and mode_b == "interior":
                continue
            ox = min(ax2, bx2) - max(ax1, bx1)
            oz = min(az2, bz2) - max(az1, bz1)
            if ox > OVERLAP_TOLERANCE_M and oz > OVERLAP_TOLERANCE_M:
                if same_list:
                    overlaps.append(
                        f"{label_a}: {kind} overlap between '{id_a}' and '{id_b}' "
                        f"({ox:.2f}m x {oz:.2f}m > tolerance {OVERLAP_TOLERANCE_M:.2f}m)"
                    )
                else:
                    overlaps.append(
                        f"cross-file overlap between {label_a} '{id_a}' and {label_b} '{id_b}' "
                        f"({ox:.2f}m x {oz:.2f}m > tolerance {OVERLAP_TOLERANCE_M:.2f}m)"
                    )
    return overlaps


def validate_denah(path: Path) -> tuple[list[str], list[str], dict[str, Any]]:
    errors: list[str] = []
    warnings: list[str] = []
    meta: dict[str, Any] = {
        "file": rel(path),
        "zones": 0,
        "interior": 0,
        "estimated": 0,
        "under_construction": 0,
        "non_ground_boxes": [],
        "zone_records": [],
    }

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
        else:
            spm = float(raw_spm)
            if abs(spm - LOCKED_STUDS_PER_METER) > SCALE_TOLERANCE:
                if abs(spm - STALE_STUDS_PER_METER) <= 1e-2:
                    errors.append(
                        f"{rel(path)}: scale.studs_per_meter is stale value {spm} "
                        f"(must be locked {LOCKED_STUDS_PER_METER})"
                    )
                else:
                    errors.append(
                        f"{rel(path)}: scale.studs_per_meter must be {LOCKED_STUDS_PER_METER} "
                        f"(got {spm}, tolerance +/-{SCALE_TOLERANCE})"
                    )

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
    interior_boxes: list[tuple[str, tuple[float, float, float, float], str]] = []
    non_ground_boxes: list[tuple[str, tuple[float, float, float, float], str]] = []
    zone_records: list[tuple[str, str, str, float]] = []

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

        if "polygon_m" in zone and zone["polygon_m"] is not None:
            poly = zone["polygon_m"]
            if (
                not isinstance(poly, list)
                or len(poly) < 3
                or not all(
                    isinstance(pt, list)
                    and len(pt) == 2
                    and is_number(pt[0])
                    and is_number(pt[1])
                    for pt in poly
                )
            ):
                errors.append(
                    f"{ctx}: polygon_m must be a list of >= 3 [x, z] finite number pairs"
                )

        if "rotation_deg" in zone and zone["rotation_deg"] is not None:
            if not is_number(zone["rotation_deg"]):
                errors.append(f"{ctx}: rotation_deg must be a finite number")

        if "status" in zone and zone["status"] is not None:
            status = zone["status"]
            if not is_nonempty_str(status):
                errors.append(f"{ctx}: status must be a non-empty string")
            elif status.strip() == "under_construction":
                meta["under_construction"] += 1

        note = zone.get("note")
        if isinstance(note, str) and "[ESTIMATED]" in note:
            meta["estimated"] += 1

        build_mode = zone.get("build_mode")
        bounds = get_zone_bounds_m(zone, origin_px, ppm)
        if bounds is not None:
            category = zone.get("category") if isinstance(zone.get("category"), str) else ""
            label = zone.get("label") if isinstance(zone.get("label"), str) else ""
            zone_records.append((zid_label, category, label, bounds[1]))

        if build_mode == "interior":
            meta["interior"] += 1
            if bounds is not None:
                interior_boxes.append((zid_label, bounds, "interior"))
            else:
                errors.append(f"{ctx}: cannot determine meter bounds for overlap check")

        if isinstance(build_mode, str) and build_mode in NON_GROUND_BUILD_MODES:
            if bounds is not None:
                non_ground_boxes.append((zid_label, bounds, build_mode))

    errors.extend(
        check_box_overlaps(
            interior_boxes,
            interior_boxes,
            rel(path),
            rel(path),
            same_list=True,
            kind="interior",
        )
    )
    meta["non_ground_boxes"] = non_ground_boxes
    meta["zone_records"] = zone_records

    if has_any_grade:
        missing = sorted(EXPECTED_GRADES - seen_grades)
        if missing:
            errors.append(f"{rel(path)}: missing grade zone(s): {missing}")

    return errors, warnings, meta


def validate_expanded_denah(
    path: Path, base_meta: dict[str, Any] | None
) -> tuple[list[str], list[str], dict[str, Any]]:
    errors, warnings, meta = validate_denah(path)
    exp_boxes: list[tuple[str, tuple[float, float, float, float], str]] = meta[
        "non_ground_boxes"
    ]

    # Check non-ground overlaps within expanded denah (interior-interior already checked above)
    errors.extend(
        check_box_overlaps(
            exp_boxes,
            exp_boxes,
            meta["file"],
            meta["file"],
            same_list=True,
            kind="non-ground",
            skip_both_interior=True,
        )
    )

    # Check cross-file non-ground overlaps between base school denah and expanded denah
    if base_meta is not None:
        base_boxes: list[tuple[str, tuple[float, float, float, float], str]] = base_meta[
            "non_ground_boxes"
        ]
        errors.extend(
            check_box_overlaps(
                base_boxes,
                exp_boxes,
                base_meta["file"],
                meta["file"],
                same_list=False,
            )
        )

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
    path: Path,
    global_ids: dict[str, str],
    min_questions: int = 0,
    check_v4: bool = False,
) -> tuple[list[str], list[str], dict[str, Any]]:
    errors: list[str] = []
    warnings: list[str] = []
    ctx = rel(path)
    meta: dict[str, Any] = {
        "file": ctx,
        "grade": None,
        "subject": None,
        "questions": 0,
        "quick": None,
    }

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
    else:
        meta["grade"] = grade

    subject = data.get("subject")
    if subject not in ALLOWED_SUBJECTS:
        errors.append(
            f"{ctx}: subject '{subject}' not in allowed list {sorted(ALLOWED_SUBJECTS)}"
        )
    else:
        meta["subject"] = subject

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
    if min_questions > 0 and len(questions) < min_questions:
        warnings.append(
            f"{ctx}: has {len(questions)} question(s), fewer than --min-questions ({min_questions})"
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

        difficulty = q.get("difficulty")
        if difficulty is not None:
            if not isinstance(difficulty, str) or difficulty not in ALLOWED_DIFFICULTIES:
                errors.append(
                    f"{qctx}: difficulty '{difficulty}' not in {sorted(ALLOWED_DIFFICULTIES)}"
                )
        elif check_v4:
            warnings.append(f"{qctx}: missing 'difficulty' (--check-v4)")

        if check_v4:
            explanation = q.get("explanation")
            if isinstance(explanation, str):
                exp_len = len(explanation.strip())
                if 0 < exp_len < 30:
                    warnings.append(
                        f"{qctx}: explanation length ({exp_len}) < 30 (--check-v4)"
                    )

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


def print_report(question_metas: list[dict[str, Any]], estimated_zones: int) -> None:
    print("Coverage Report:")
    rows: list[tuple[str, str, str, str]] = []
    all_subjects: set[str] = set()
    total_packets = 0
    total_questions = 0

    for grade in sorted(EXPECTED_GRADES):
        grade_metas = [m for m in question_metas if m.get("grade") == grade]
        packets = len(grade_metas)
        questions = sum(m.get("questions", 0) for m in grade_metas)
        subjects = sorted(
            {m["subject"] for m in grade_metas if isinstance(m.get("subject"), str)}
        )
        all_subjects.update(subjects)
        total_packets += packets
        total_questions += questions
        rows.append(
            (str(grade), str(packets), str(questions), ", ".join(subjects) if subjects else "-")
        )

    rows.append(
        (
            "Total",
            str(total_packets),
            str(total_questions),
            f"{len(all_subjects)}/{len(ALLOWED_SUBJECTS)} subjects",
        )
    )

    g_w = max(len("Grade"), *(len(r[0]) for r in rows))
    p_w = max(len("Packets"), *(len(r[1]) for r in rows))
    q_w = max(len("Questions"), *(len(r[2]) for r in rows))
    s_w = max(len("Subjects"), *(len(r[3]) for r in rows))
    print(f"{'Grade':<{g_w}}  {'Packets':>{p_w}}  {'Questions':>{q_w}}  {'Subjects':<{s_w}}")
    print(f"{'-' * g_w}  {'-' * p_w}  {'-' * q_w}  {'-' * s_w}")
    for i, (g, p, q, s) in enumerate(rows):
        if i == len(rows) - 1:
            print(f"{'-' * g_w}  {'-' * p_w}  {'-' * q_w}  {'-' * s_w}")
        print(f"{g:<{g_w}}  {p:>{p_w}}  {q:>{q_w}}  {s:<{s_w}}")
    print(f"[ESTIMATED] map zones: {estimated_zones}")
    print()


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
    parser.add_argument(
        "--min-questions",
        type=int,
        default=0,
        help="Warn if any question packet has fewer than N questions (default: 0, disabled).",
    )
    parser.add_argument(
        "--report",
        action="store_true",
        help="Print a subject/grade coverage table and [ESTIMATED] map zone count.",
    )
    parser.add_argument(
        "--check-v4",
        action="store_true",
        help="Warn if questions are missing 'difficulty' or have explanations shorter than 30 chars.",
    )
    args = parser.parse_args(argv)

    if args.min_questions < 0:
        parser.error("--min-questions must be >= 0")

    all_errors: list[str] = []
    all_warnings: list[str] = []
    summary_rows: list[tuple[str, str, int, int]] = []
    estimated_zones = 0
    base_denah_meta: dict[str, Any] | None = None

    if DENAH_PATH.is_file():
        errs, warns, meta = validate_denah(DENAH_PATH)
        base_denah_meta = meta
        estimated_zones += meta["estimated"]
        all_errors.extend(errs)
        all_warnings.extend(warns)
        summary_rows.append(
            (
                meta["file"],
                f"{meta['zones']} zones ({meta['interior']} interior, {meta['estimated']} [ESTIMATED], {meta['under_construction']} under_construction)",
                len(errs),
                len(warns),
            )
        )
    else:
        summary_rows.append((rel(DENAH_PATH), "skipped (not found)", 0, 0))

    if EXPANDED_DENAH_PATH.is_file():
        errs, warns, meta = validate_expanded_denah(EXPANDED_DENAH_PATH, base_denah_meta)
        estimated_zones += meta["estimated"]
        all_errors.extend(errs)
        all_warnings.extend(warns)
        summary_rows.append(
            (
                meta["file"],
                f"{meta['zones']} zones ({meta['interior']} interior, {meta['estimated']} [ESTIMATED], {meta['under_construction']} under_construction)",
                len(errs),
                len(warns),
            )
        )

    global_ids: dict[str, str] = {}
    question_metas: list[dict[str, Any]] = []
    q_files = collect_question_files(args.include_example)
    if not q_files:
        summary_rows.append(("data/questions/**/*.json", "0 files found", 0, 0))
    for qpath in q_files:
        errs, warns, meta = validate_question_file(
            qpath, global_ids, min_questions=args.min_questions, check_v4=args.check_v4
        )
        question_metas.append(meta)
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

    if args.report:
        print_report(question_metas, estimated_zones)

    print_summary(summary_rows, all_errors, all_warnings, args.strict)
    if all_errors or (args.strict and all_warnings):
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
