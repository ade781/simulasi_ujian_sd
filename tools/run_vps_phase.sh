#!/usr/bin/env bash
set -euo pipefail

# VPS Single-Phase Runner for Simulasi Ujian SD — Batch v4 (1 phase per run, 5 parallel subagents)
# Commit policy: commit_mode=every_10_phases (NO git commit/push during Phases 1..9;
# ONE combined commit & push to origin main when Phase 10 passes all gates).
#
# Usage:
#   AGENT_CMD="gemini -p" bash tools/run_vps_phase.sh
# Optional env:
#   REPO_DIR=/path/to/simulasi_ujian_sd
#   LOCK_FILE=/tmp/simulasi_ujian_sd_cron.lock

REPO_DIR="${REPO_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
STATE_FILE="${REPO_DIR}/docs/vps_cron_state.json"
PLAN_FILE="${REPO_DIR}/VPS_CRON_10_PHASE_PLAN.md"
LOCK_FILE="${LOCK_FILE:-/tmp/simulasi_ujian_sd_cron.lock}"
LOG_DIR="${REPO_DIR}/logs"
AGENT_CMD="${AGENT_CMD:-gemini -p}"

# Author identity for commits so GitHub contributions stay green for ade781
export GIT_AUTHOR_NAME="${GIT_AUTHOR_NAME:-ade781}"
export GIT_AUTHOR_EMAIL="${GIT_AUTHOR_EMAIL:-adabtasi.baru@Gmail.com}"
export GIT_COMMITTER_NAME="${GIT_COMMITTER_NAME:-${GIT_AUTHOR_NAME}}"
export GIT_COMMITTER_EMAIL="${GIT_COMMITTER_EMAIL:-${GIT_AUTHOR_EMAIL}}"

export PATH="${HOME}/.rokit/bin:${HOME}/.local/bin:${PATH}"

mkdir -p "${LOG_DIR}"
cd "${REPO_DIR}"

# Prevent overlapping runs
exec 9>"${LOCK_FILE}"
if ! flock -n 9; then
  echo "[$(date -Is)] Skip: previous run is still active."
  exit 0
fi

record_failure() {
  local msg="$1"
  local ts
  ts=$(date -Is)
  local tmp
  tmp=$(mktemp)
  jq --argjson p "${PHASE:-1}" --arg err "${msg}" --arg ts "${ts}" \
    '.last_run_at = $ts | .phases |= map(if .phase == $p then .status = "failed" | .attempts += 1 | .last_error = $err else . end)' \
    "${STATE_FILE}" > "${tmp}" && mv "${tmp}" "${STATE_FILE}"
  echo "[${ts}] FAILED Batch v4 Phase ${PHASE:-?}: ${msg} (NOT committed/pushed)."
}

if [[ ! -f "${STATE_FILE}" || ! -f "${PLAN_FILE}" ]]; then
  echo "[$(date -Is)] ERROR: missing state or plan file."
  exit 1
fi

COMPLETED=$(jq -r '.completed' "${STATE_FILE}")
if [[ "${COMPLETED}" == "true" ]]; then
  echo "[$(date -Is)] All 10 Batch v4 phases are already completed. Nothing to do."
  exit 0
fi

PHASE=$(jq -r '.current_phase' "${STATE_FILE}")
TITLE=$(jq -r --argjson p "${PHASE}" '.phases[] | select(.phase == $p) | .title' "${STATE_FILE}")
TOTAL_PHASES=$(jq -r '.phases | length' "${STATE_FILE}")
COMMIT_MODE=$(jq -r '.commit_mode // "every_10_phases"' "${STATE_FILE}")
NOW=$(date -Is)

echo "[${NOW}] === Starting Batch v4 Phase ${PHASE}/${TOTAL_PHASES}: ${TITLE} (commit_mode=${COMMIT_MODE}) ==="

# Pull latest main ONLY on Phase 1 (when repo starts clean); Phases 2..10 accumulate uncommitted work.
if git remote get-url origin >/dev/null 2>&1; then
  if [[ "${PHASE}" -eq 1 ]]; then
    if git diff --quiet && git diff --cached --quiet; then
      git pull --ff-only origin main
    else
      echo "[$(date -Is)] WARN: working tree dirty before Phase 1; skipping auto-pull."
    fi
    if ! git push --dry-run origin main >/dev/null 2>&1; then
      record_failure "GitHub collaborator/push check failed for origin main (verify collaborator invite & token)"
      exit 1
    fi
  fi
fi

PROMPT="Read VPS_CRON_10_PHASE_PLAN.md, docs/vps_cron_state.json, and docs/references/rencana_map_cimpon/MAP_V6_COORDS.md completely.
IMPORTANT: You are running HEADLESS on a Linux VPS WITHOUT Roblox Studio, GUI, browser, or Roblox_Studio MCP. Do NOT run Roblox Studio, Wine, Xvfb, screen_capture, playtest, or upload to Asset Manager; do NOT modify/commit *.rbxl, *.rbxl.lock, raw_photos_private/, or assets/store_listing/raw_references/.
Execute ONLY Batch v4 Phase ${PHASE} ('${TITLE}') using 5 parallel subagents (SA-1 through SA-5) with strictly non-overlapping file ownership.
Key locked rules:
- Scale is 4.25 studs/m (never hardcode 3.57).
- Heavy in systems/logic/content/interactions, STRICT 60 FPS mobile (no part spam, no BlurEffect, no Enum.Material.Rubber/CorrugatedMetal, no wild while true).
- NO MemoryStoreService, NO MessagingService (use OrderedDataStore + in-memory fallback).
- NO live Robux / MarketplaceService calls (Koin & Bintang Disiplin only + placeholder ID schema in Config.luau).
- Toko Mbak Sati stays UNDER CONSTRUCTION (with backyard zinc fence). Phase 1 fixes the west zinc fence diagonal vs Gang Masjid (clearance >= 0.25m).
- Server-only QuestionsData, all .luau files must start with --!strict, UDim2.fromScale for scale-only UI sizing.
- DO NOT run git commit or git push inside this agent! The wrapper script commits & pushes ONCE after Phase 10 passes all gates.
When all 5 subagents finish, terminate them cleanly (kill_all) and stop — the wrapper script will run all CLI verification gates and update docs/vps_cron_state.json."

set +e
# shellcheck disable=SC2086
${AGENT_CMD} "${PROMPT}"
AGENT_EXIT=$?
set -e

if [[ "${AGENT_EXIT}" -ne 0 ]]; then
  record_failure "Agent command exited with code ${AGENT_EXIT}"
  exit "${AGENT_EXIT}"
fi

# Strict verification gates after EVERY phase
echo "[$(date -Is)] Running verification gates for Phase ${PHASE}..."
if ! stylua --check src; then
  record_failure "stylua --check src failed"
  exit 1
fi
if ! selene src; then
  record_failure "selene src failed"
  exit 1
fi
if ! python3 tools/validate_data.py --strict; then
  record_failure "python3 tools/validate_data.py --strict failed"
  exit 1
fi
if [[ -f "tools/check_batch_v3.js" ]]; then
  if ! node tools/check_batch_v3.js; then
    record_failure "node tools/check_batch_v3.js failed"
    exit 1
  fi
fi
if [[ -f "tools/check_batch_v4.js" ]]; then
  if ! node tools/check_batch_v4.js; then
    record_failure "node tools/check_batch_v4.js failed"
    exit 1
  fi
fi
if [[ -f "tools/check_map_v6_overlaps.py" ]]; then
  if ! python3 tools/check_map_v6_overlaps.py; then
    record_failure "python3 tools/check_map_v6_overlaps.py failed"
    exit 1
  fi
fi
if [[ -f "tools/check_road_continuity.py" ]]; then
  if ! python3 tools/check_road_continuity.py; then
    record_failure "python3 tools/check_road_continuity.py failed"
    exit 1
  fi
fi
if [[ -f "tools/validate_quests.py" ]]; then
  if ! python3 tools/validate_quests.py; then
    record_failure "python3 tools/validate_quests.py failed"
    exit 1
  fi
fi
if [[ -f "tools/validate_dialogs.py" ]]; then
  if ! python3 tools/validate_dialogs.py; then
    record_failure "python3 tools/validate_dialogs.py failed"
    exit 1
  fi
fi
PY_FILES=$(git status --porcelain | awk '{print $2}' | grep -E '^tools/.*\.py$' || true)
if [[ -n "${PY_FILES}" ]]; then
  # shellcheck disable=SC2086
  if ! python3 -m py_compile ${PY_FILES}; then
    record_failure "python3 -m py_compile failed on modified tools/*.py"
    exit 1
  fi
fi
mkdir -p build
if ! rojo build default.project.json -o build/SimulasiUjianSD.rbxl; then
  rm -rf build
  record_failure "rojo build failed"
  exit 1
fi
rm -rf build

# Advance state file locally
DONE_TS=$(date -Is)
NEXT_PHASE=$((PHASE + 1))
TMP_STATE=$(mktemp)
if [[ "${PHASE}" -ge "${TOTAL_PHASES}" ]]; then
  jq --argjson p "${PHASE}" --arg ts "${DONE_TS}" \
    '.last_run_at = $ts | .completed = true | .phases |= map(if .phase == $p then .status = "done" | .attempts += 1 | .last_error = null | .completed_at = $ts else . end)' \
    "${STATE_FILE}" > "${TMP_STATE}" && mv "${TMP_STATE}" "${STATE_FILE}"
else
  jq --argjson p "${PHASE}" --argjson np "${NEXT_PHASE}" --arg ts "${DONE_TS}" \
    '.last_run_at = $ts | .current_phase = $np | .phases |= map(if .phase == $p then .status = "done" | .attempts += 1 | .last_error = null | .completed_at = $ts else . end)' \
    "${STATE_FILE}" > "${TMP_STATE}" && mv "${TMP_STATE}" "${STATE_FILE}"
fi

# Commit & push ONLY at the end of all 10 phases (unless commit_mode overrides)
if [[ "${PHASE}" -ge "${TOTAL_PHASES}" || "${COMMIT_MODE}" == "per_phase" ]]; then
  echo "[$(date -Is)] Final phase reached (${PHASE}/${TOTAL_PHASES}). Staging, committing, and pushing ONCE..."
  git add -A
  # Safety guard against private photos, rbxl binaries, lock files, or local store raw references
  if git diff --cached --name-only | grep -E '^(raw_photos_private/|assets/store_listing/raw_references/|.*\.rbxl$|.*\.rbxl\.lock$)' >/dev/null; then
    git reset
    record_failure "Safety guard blocked private/binary/untracked-reference files from staging"
    exit 1
  fi
  if ! git diff --cached --quiet; then
    if [[ "${COMMIT_MODE}" == "per_phase" ]]; then
      git commit -m "vps-v4(phase-${PHASE}): ${TITLE}"
    else
      git commit -m "vps-v4(batch-complete): 10 fase Batch v4 (Kompetisi, Quest, Progresi & Kurikulum)"
    fi
    if git remote get-url origin >/dev/null 2>&1; then
      git push origin main
      HASH=$(git rev-parse --short HEAD)
      echo "[$(date -Is)] Pushed combined Batch v4 commit: ${HASH}"
    fi
  fi
else
  echo "[$(date -Is)] Phase ${PHASE}/${TOTAL_PHASES} verified locally (skipping commit/push until Phase ${TOTAL_PHASES})."
fi

echo "[$(date -Is)] === Completed Batch v4 Phase ${PHASE}/${TOTAL_PHASES}: ${TITLE} ==="
