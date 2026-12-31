#!/usr/bin/env python3
"""Static security and integrity audit for Batch v4 server services."""

from __future__ import annotations

import re
from pathlib import Path

ROOT_DIR = Path(__file__).resolve().parent.parent
INIT_SERVER_FILE = ROOT_DIR / "src" / "server" / "init.server.luau"
CONFIG_FILE = ROOT_DIR / "src" / "shared" / "Config.luau"
SERVICES_DIR = ROOT_DIR / "src" / "server" / "Services"

BATCH_V4_SERVICES = (
    "DataPersistenceService",
    "ProgressionService",
    "CosmeticCatalogService",
    "DuelService",
    "DuelQuestionProvider",
    "DuelMatchmakingService",
    "TournamentService",
    "WeeklyLeaderboardService",
    "SocialInviteService",
    "QuestService",
    "StoryArcService",
    "DialogService",
    "TextChatCommandService",
    "InteractiveHighlightService",
    "LockerService",
    "AccessoryVisualService",
    "AdaptivePracticeService",
)

FORBIDDEN_API_RE = re.compile(
    r"\b(MemoryStoreService|MessagingService|MarketplaceService|loadstring|getfenv|setfenv)\b"
)
COMMENT_OR_STRING_RE = re.compile(
    r'(--\[(=*)\[|--[^\n]*|"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\')'
)
REMOTE_HANDLER_RE = re.compile(
    r"\bremotes\.([A-Za-z_]\w*)\.(OnServerInvoke\s*=\s*function|OnServerEvent\s*:\s*Connect\s*\(\s*function)\s*\(([^)]*)\)",
    re.DOTALL,
)
RATE_LIMIT_CALL_RE = re.compile(r"\b(?:allowBatchV3Invoke|allowBatchV4Invoke)\s*\(")
STRING_LITERAL_PATTERN = r"""(?:"(?:\\.|[^"\\])+"|'(?:\\.|[^'\\])+')"""
CORRECT_INDEX_KEY_RE = re.compile(r"\bcorrect_index\s*=")
ANY_CORRECT_INDEX_RE = re.compile(r"\b(correct_index|correctIndex)\b")
QUESTIONS_CONST_RE = re.compile(
    r'\blocal\s+([A-Za-z_]\w*)\s*=\s*["\']QuestionsData["\']'
)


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


def extract_brace_block(code: str, open_idx: int) -> str | None:
    """Return inner content of the `{ ... }` block starting at open_idx."""
    if open_idx < 0 or open_idx >= len(code) or code[open_idx] != "{":
        return None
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


def extract_top_level_function(code: str, name: str) -> str | None:
    """Extract a top-level Luau function body up to the next top-level function or return."""
    start_re = re.compile(rf"^(?:local\s+)?function\s+{re.escape(name)}\b", re.MULTILINE)
    match = start_re.search(code)
    if not match:
        return None
    boundary_re = re.compile(r"^(?:(?:local\s+)?function\s+|return\s+)", re.MULTILINE)
    next_match = boundary_re.search(code, match.end())
    end_idx = next_match.start() if next_match else len(code)
    return code[match.start() : end_idx]


def parse_param_names(raw_params: str) -> list[str]:
    names: list[str] = []
    for part in raw_params.split(","):
        token = part.strip()
        if not token:
            continue
        ident = token.split(":", 1)[0].strip()
        if re.match(r"^[A-Za-z_]\w*$", ident):
            names.append(ident)
    return names


def check_forbidden_apis(
    files: dict[str, str],
) -> tuple[list[str], list[str], list[str]]:
    passes: list[str] = []
    warns: list[str] = []
    fails: list[str] = []

    for label, code in files.items():
        found = sorted(set(FORBIDDEN_API_RE.findall(code)))
        if found:
            fails.append(f"{label} uses forbidden API(s): {', '.join(found)}")

    if not fails:
        passes.append(
            f"Forbidden API scan clean across {len(files)} file(s) "
            "(MemoryStoreService, MessagingService, MarketplaceService, loadstring, getfenv, setfenv)"
        )
    return passes, warns, fails


def has_enum_whitelist_check(body: str, arg: str) -> bool:
    """Return True when arg is strictly validated against a literal whitelist."""
    escaped = re.escape(arg)
    pattern = re.compile(
        rf"\bif\s+(?:{escaped}\s*~=\s*nil\s+and\s+\(?\s*)?"
        rf"{escaped}\s*~=\s*{STRING_LITERAL_PATTERN}"
        rf"(?:\s+and\s+{escaped}\s*~=\s*{STRING_LITERAL_PATTERN})+"
        rf"\s*\)?\s+then\s+return\b",
        re.DOTALL,
    )
    return bool(pattern.search(body))


def check_init_remotes(code: str) -> tuple[list[str], list[str], list[str]]:
    passes: list[str] = []
    warns: list[str] = []
    fails: list[str] = []

    def_match = re.search(r"\blocal\s+function\s+allowBatchV4Invoke\b", code)
    if not def_match:
        fails.append("init.server.luau missing allowBatchV4Invoke rate-limiter helper")
        return passes, warns, fails

    has_v3_def = bool(re.search(r"\blocal\s+function\s+allowBatchV3Invoke\b", code))

    end_match = re.search(r"\bPlayers\.PlayerRemoving\s*:\s*Connect\b", code[def_match.end() :])
    section_end = def_match.end() + end_match.start() if end_match else len(code)
    section = code[def_match.end() : section_end]

    matches = list(REMOTE_HANDLER_RE.finditer(section))
    if not matches:
        fails.append("No Batch v4 OnServerInvoke/OnServerEvent handlers found in init.server.luau")
        return passes, warns, fails

    checked_args = 0
    for idx, match in enumerate(matches):
        remote_name = match.group(1)
        params = parse_param_names(match.group(3))
        body_start = match.end()
        body_end = matches[idx + 1].start() if idx + 1 < len(matches) else len(section)
        body = section[body_start:body_end]

        rl_match = RATE_LIMIT_CALL_RE.search(body)
        if not rl_match:
            fails.append(
                f"init.server.luau handler '{remote_name}' does not call allowBatchV3Invoke or allowBatchV4Invoke"
            )
        elif rl_match.group(0).startswith("allowBatchV3Invoke") and not has_v3_def:
            fails.append(
                f"init.server.luau handler '{remote_name}' calls allowBatchV3Invoke but helper is missing"
            )

        extra_args = params[1:]
        if extra_args:
            checked_args += len(extra_args)
            pair_validated: set[str] = set()
            for pair_m in re.finditer(
                r"\bvalidateOptionalGradeSubject\s*\(\s*([A-Za-z_]\w*)\s*,\s*([A-Za-z_]\w*)\s*\)",
                body,
            ):
                pair_validated.add(pair_m.group(1))
                pair_validated.add(pair_m.group(2))

            for arg in extra_args:
                if arg in pair_validated:
                    continue
                arg_re = re.compile(
                    rf"\b(?:type|typeof|isFiniteNumber)\s*\(\s*{re.escape(arg)}\s*\)"
                )
                if not arg_re.search(body) and not has_enum_whitelist_check(body, arg):
                    fails.append(
                        f"init.server.luau handler '{remote_name}' missing type check for arg '{arg}'"
                    )

    if not fails:
        passes.append(
            f"All {len(matches)} remote handler(s) call allowBatchV3Invoke/allowBatchV4Invoke "
            f"and validate {checked_args} argument(s)"
        )
    return passes, warns, fails


def _check_questions_source(label: str, code: str, fails: list[str]) -> None:
    ident_terms = ['["\']QuestionsData["\']']
    for const_m in QUESTIONS_CONST_RE.finditer(code):
        ident_terms.append(rf"\b{re.escape(const_m.group(1))}\b")
    ref_pattern = "(?:" + "|".join(ident_terms) + ")"

    server_load_re = re.compile(
        rf"\bServerStorage\s*:\s*(?:FindFirstChild|WaitForChild)\s*\(\s*{ref_pattern}\s*\)"
    )
    rep_load_re = re.compile(
        rf"\bReplicatedStorage\s*:\s*(?:FindFirstChild|WaitForChild)\s*\(\s*{ref_pattern}\s*\)"
    )

    if not server_load_re.search(code):
        fails.append(f"{label} does not load QuestionsData from ServerStorage")
    if rep_load_re.search(code):
        fails.append(f"{label} must NOT load QuestionsData from ReplicatedStorage")


def check_questions_integrity(services: dict[str, str]) -> tuple[list[str], list[str], list[str]]:
    passes: list[str] = []
    warns: list[str] = []
    fails: list[str] = []

    duel_code = services.get("DuelQuestionProvider")
    if duel_code is None:
        fails.append("Missing src/server/Services/DuelQuestionProvider.luau")
    else:
        _check_questions_source("DuelQuestionProvider.luau", duel_code, fails)
        if CORRECT_INDEX_KEY_RE.search(duel_code):
            fails.append("DuelQuestionProvider.luau assigns 'correct_index' key in a table")

        payload_m = re.search(r"\blocal\s+clientPayload\b[^{]*\{", duel_code)
        if not payload_m:
            fails.append("DuelQuestionProvider.luau missing clientPayload table construction")
        else:
            payload_body = extract_brace_block(duel_code, payload_m.end() - 1) or ""
            if ANY_CORRECT_INDEX_RE.search(payload_body):
                fails.append("DuelQuestionProvider.luau leaks correct_index/correctIndex in clientPayload")

        to_client_fn = extract_top_level_function(duel_code, "DuelQuestionProvider.toClientQuestion")
        if to_client_fn is None:
            fails.append("DuelQuestionProvider.luau missing toClientQuestion helper")
        elif ANY_CORRECT_INDEX_RE.search(to_client_fn):
            fails.append("DuelQuestionProvider.luau leaks correct_index/correctIndex in toClientQuestion")

    adaptive_code = services.get("AdaptivePracticeService")
    if adaptive_code is None:
        fails.append("Missing src/server/Services/AdaptivePracticeService.luau")
    else:
        _check_questions_source("AdaptivePracticeService.luau", adaptive_code, fails)
        if CORRECT_INDEX_KEY_RE.search(adaptive_code):
            fails.append("AdaptivePracticeService.luau assigns 'correct_index' key in a table")

        type_m = re.search(r"\bexport\s+type\s+ClientAdaptiveQuestion\s*=\s*\{", adaptive_code)
        if not type_m:
            warns.append("AdaptivePracticeService.luau missing ClientAdaptiveQuestion type")
        else:
            type_body = extract_brace_block(adaptive_code, type_m.end() - 1) or ""
            if ANY_CORRECT_INDEX_RE.search(type_body):
                fails.append(
                    "AdaptivePracticeService.luau leaks correct_index/correctIndex in ClientAdaptiveQuestion"
                )

        client_q_m = re.search(r"\bclientQuestions\s*\[[^\]]+\]\s*=\s*\{", adaptive_code)
        if not client_q_m:
            fails.append("AdaptivePracticeService.luau missing clientQuestions[i] payload construction")
        else:
            client_q_body = extract_brace_block(adaptive_code, client_q_m.end() - 1) or ""
            if ANY_CORRECT_INDEX_RE.search(client_q_body):
                fails.append(
                    "AdaptivePracticeService.luau leaks correct_index/correctIndex in clientQuestions payload"
                )

    if not fails:
        passes.append(
            "QuestionsData integrity verified (ServerStorage-only, no correct_index leak in client payloads)"
        )
    return passes, warns, fails


def check_anti_double_claim(services: dict[str, str]) -> tuple[list[str], list[str], list[str]]:
    passes: list[str] = []
    warns: list[str] = []
    fails: list[str] = []

    # 1. QuestService: marks claimed = true before awarding rewards
    quest_code = services.get("QuestService")
    if quest_code is None:
        fails.append("Missing src/server/Services/QuestService.luau")
    else:
        claim_fn = extract_top_level_function(quest_code, "QuestService.claimReward")
        if claim_fn is None:
            fails.append("QuestService.luau missing QuestService.claimReward")
        else:
            claimed_set = re.search(r"\bentry\.claimed\s*=\s*true\b", claim_fn)
            claimed_guard = re.search(r"\bentry\.claimed\s*==\s*true\b", claim_fn)
            reward_call = re.search(r"\b(?:grantQuestRewards|awardActivity)\s*\(", claim_fn)
            if not claimed_guard:
                fails.append("QuestService.claimReward missing entry.claimed == true guard")
            if not claimed_set:
                fails.append("QuestService.claimReward does not mark entry.claimed = true")
            elif reward_call is None:
                fails.append("QuestService.claimReward missing grantQuestRewards/awardActivity call")
            elif claimed_set.start() >= reward_call.start():
                fails.append("QuestService.claimReward must set entry.claimed = true before awarding rewards")
            elif "grantQuestRewards" in reward_call.group(0):
                grant_fn = extract_top_level_function(quest_code, "grantQuestRewards")
                if grant_fn is None or not re.search(r"\bawardActivity\b", grant_fn):
                    fails.append("QuestService.grantQuestRewards missing economy.awardActivity call")

    # 2. ProgressionService: checks lastLoginDay == todayKey before rewards
    prog_code = services.get("ProgressionService")
    if prog_code is None:
        fails.append("Missing src/server/Services/ProgressionService.luau")
    else:
        login_fn = extract_top_level_function(prog_code, "ProgressionService.claimDailyLogin")
        if login_fn is None:
            fails.append("ProgressionService.luau missing ProgressionService.claimDailyLogin")
        else:
            day_check = re.search(r"\bprofile\.lastLoginDay\s*==\s*todayKey\b", login_fn)
            day_set = re.search(r"\bprofile\.lastLoginDay\s*=\s*todayKey\b", login_fn)
            award_call = re.search(r"\bawardActivity\b", login_fn)
            if not day_check:
                fails.append("ProgressionService.claimDailyLogin missing lastLoginDay == todayKey check")
            if not day_set:
                fails.append("ProgressionService.claimDailyLogin does not set lastLoginDay = todayKey")
            if not award_call:
                fails.append("ProgressionService.claimDailyLogin missing awardActivity call")
            elif day_check and day_set:
                if day_check.start() >= award_call.start() or day_set.start() >= award_call.start():
                    fails.append(
                        "ProgressionService.claimDailyLogin must check and set lastLoginDay before awardActivity"
                    )

    # 3. DialogService: persists claimed trivia keys before granting reward
    dialog_code = services.get("DialogService")
    if dialog_code is None:
        fails.append("Missing src/server/Services/DialogService.luau")
    else:
        claim_helper = extract_top_level_function(dialog_code, "tryClaimTriviaKey")
        choose_fn = extract_top_level_function(dialog_code, "DialogService.chooseOption")
        if claim_helper is None:
            fails.append("DialogService.luau missing tryClaimTriviaKey helper")
        else:
            has_dp_update = re.search(r"\bdp\.update\b", claim_helper)
            has_check = re.search(r"\bclaimedTrivia\s*\[\s*triviaKey\s*\]\s*==\s*true\b", claim_helper)
            has_set = re.search(r"\bclaimedTrivia\s*\[\s*triviaKey\s*\]\s*=\s*true\b", claim_helper)
            if not (has_dp_update and has_check and has_set):
                fails.append(
                    "DialogService.tryClaimTriviaKey must check, set, and persist claimedTrivia via dp.update"
                )
        if choose_fn is None:
            fails.append("DialogService.luau missing DialogService.chooseOption")
        else:
            try_call = re.search(r"\btryClaimTriviaKey\s*\(", choose_fn)
            grant_call = re.search(r"\bgrantTriviaReward\s*\(", choose_fn)
            if not (try_call and grant_call and try_call.start() < grant_call.start()):
                fails.append(
                    "DialogService.chooseOption must call tryClaimTriviaKey before grantTriviaReward"
                )

    if not fails:
        passes.append(
            "Anti-double-claim guards verified (QuestService, ProgressionService, DialogService)"
        )
    return passes, warns, fails


def check_config_flags(config_code: str) -> tuple[list[str], list[str], list[str]]:
    passes: list[str] = []
    warns: list[str] = []
    fails: list[str] = []

    for flag in ("LIVE_ROBUX_ENABLED", "CROSS_SERVER_APIS_ENABLED"):
        match = re.search(rf"\b{flag}\s*=\s*(true|false)\b", config_code)
        if not match:
            fails.append(f"Config.luau missing {flag}")
        elif match.group(1) != "false":
            fails.append(f"Config.luau {flag} expected false, got {match.group(1)}")

    if not fails:
        passes.append(
            "Config.luau flags confirmed (LIVE_ROBUX_ENABLED = false, CROSS_SERVER_APIS_ENABLED = false)"
        )
    return passes, warns, fails


def main() -> int:
    passes: list[str] = []
    warns: list[str] = []
    fails: list[str] = []

    if not INIT_SERVER_FILE.is_file():
        fails.append(f"Missing required file: {INIT_SERVER_FILE.relative_to(ROOT_DIR)}")
        init_code = ""
    else:
        init_code = strip_luau_comments(
            INIT_SERVER_FILE.read_text(encoding="utf-8-sig", errors="replace")
        )

    if not CONFIG_FILE.is_file():
        fails.append(f"Missing required file: {CONFIG_FILE.relative_to(ROOT_DIR)}")
        config_code = ""
    else:
        config_code = strip_luau_comments(
            CONFIG_FILE.read_text(encoding="utf-8-sig", errors="replace")
        )

    services: dict[str, str] = {}
    scanned_files: dict[str, str] = {}
    if init_code:
        scanned_files["src/server/init.server.luau"] = init_code

    for svc_name in BATCH_V4_SERVICES:
        path = SERVICES_DIR / f"{svc_name}.luau"
        if not path.is_file():
            fails.append(f"Missing Batch v4 service: src/server/Services/{svc_name}.luau")
            continue
        code = strip_luau_comments(path.read_text(encoding="utf-8-sig", errors="replace"))
        services[svc_name] = code
        scanned_files[f"src/server/Services/{svc_name}.luau"] = code

    for p, w, f in (
        check_forbidden_apis(scanned_files),
        check_init_remotes(init_code) if init_code else ([], [], []),
        check_questions_integrity(services),
        check_anti_double_claim(services),
        check_config_flags(config_code) if config_code else ([], [], []),
    ):
        passes.extend(p)
        warns.extend(w)
        fails.extend(f)

    print("=== Batch v4 Security Audit ===")
    for msg in passes:
        print(f"[PASS] {msg}")
    for msg in warns:
        print(f"[WARN] {msg}")
    for msg in fails:
        print(f"[FAIL] {msg}")

    print(f"Summary: {len(passes)} passed, {len(warns)} warned, {len(fails)} failed")
    return 1 if fails else 0


if __name__ == "__main__":
    raise SystemExit(main())
