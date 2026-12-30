from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC_DIR = ROOT / "src"

FORBIDDEN_PATTERNS = (
    ("Enum.Material.Rubber", re.compile(r"\bEnum\.Material\.Rubber\b")),
    ("Enum.Material.CorrugatedMetal", re.compile(r"\bEnum\.Material\.CorrugatedMetal\b")),
    ("BlurEffect", re.compile(r"\bBlurEffect\b")),
)
WHILE_TRUE_RE = re.compile(r"\bwhile\s+true\b")
COMMENT_OR_STRING_RE = re.compile(r'(--\[(=*)\[|--[^\n]*|"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\')')


def strip_luau_comments(source: str) -> str:
    """Replace Luau line and block comments with spaces, preserving newlines."""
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
            eq = match.group(2)
            close_marker = f"]{eq}]"
            close_idx = source.find(close_marker, end)
            if close_idx == -1:
                comment_text = source[start:]
                out.append("\n" * comment_text.count("\n"))
                pos = length
            else:
                comment_text = source[start : close_idx + len(close_marker)]
                out.append("\n" * comment_text.count("\n"))
                pos = close_idx + len(close_marker)
        elif token.startswith("--"):
            pos = end
        else:
            out.append(token)
            pos = end

    return "".join(out)


def audit_file(path: Path) -> tuple[list[str], list[str]]:
    errors: list[str] = []
    warnings: list[str] = []
    rel = path.relative_to(ROOT).as_posix()

    raw = path.read_text(encoding="utf-8-sig")
    first_line = raw.splitlines()[0].strip() if raw else ""
    if first_line != "--!strict":
        errors.append(f"{rel}:1: missing '--!strict' directive on line 1")

    code = strip_luau_comments(raw)
    for lineno, line in enumerate(code.splitlines(), start=1):
        for label, pattern in FORBIDDEN_PATTERNS:
            if pattern.search(line):
                errors.append(f"{rel}:{lineno}: forbidden usage of {label}")
        if WHILE_TRUE_RE.search(line):
            warnings.append(f"{rel}:{lineno}: 'while true' loop detected (verify yield/exit)")

    return errors, warnings


def main() -> int:
    if not SRC_DIR.is_dir():
        print(f"WARN: source directory not found: {SRC_DIR}")
        print("PASS: 0 file(s) scanned, 0 error(s), 0 warning(s)")
        return 0

    files = sorted(SRC_DIR.rglob("*.luau"))
    all_errors: list[str] = []
    all_warnings: list[str] = []

    for path in files:
        errors, warnings = audit_file(path)
        all_errors.extend(errors)
        all_warnings.extend(warnings)

    for warning in all_warnings:
        print(f"WARN: {warning}")
    for error in all_errors:
        print(f"ERROR: {error}")

    status = "FAIL" if all_errors else "PASS"
    print(f"{status}: {len(files)} file(s) scanned, {len(all_errors)} error(s), {len(all_warnings)} warning(s)")
    return 1 if all_errors else 0


if __name__ == "__main__":
    sys.exit(main())
