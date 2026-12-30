#!/usr/bin/env bash
set -euo pipefail

# VPS Single-Phase Runner for Simulasi Ujian SD — Batch v2 (1 phase per run, 5 parallel subagents)
# Called directly by cron OR in sequence by tools/run_vps_all_phases.sh (with 60s timer between phases).
# Usage:
#   AGENT_CMD="gemini -p" bash tools/run_vps_phase.sh
# Optional env:
#   REPO_DIR=/path/to/simulasi_ujian_sd
#   LOCK_FILE=/tmp/simulasi_ujian_sd_cron.lock

REPO_DIR="${REPO_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
STATE_FILE="${REPO_DIR}/docs/vps_cron_state.json"
PLAN_FILE="${REPO_DIR}/VPS_CRON_10_PHASE_PLAN.md"
COORDS_FILE="${REPO_DIR}/docs/references/rencana_map_cimpon/MAP_V6_COORDS.md"
LOCK_FILE="${LOCK_FILE:-/tmp/simulasi_ujian_sd_cron.lock}"
LOG_DIR="${REPO_DIR}/logs"
AGENT_CMD="${AGENT_CMD:-gemini -p}"

# Author identity for commits so GitHub contributions stay green for Master Arya Ade Wiguna (ade781)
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
  echo "[${ts}] FAILED Phase ${PHASE:-?}: ${msg} (NOT pushed)."
}

if [[ ! -f "${STATE_FILE}" || ! -f "${PLAN_FILE}" ]]; then
  echo "[$(date -Is)] ERROR: missing state or plan file."
  exit 1
fi

COMPLETED=$(jq -r '.completed' "${STATE_FILE}")
if [[ "${COMPLETED}" == "true" ]]; then
  echo "[$(date -Is)] All 10 Batch v2 phases are already completed. Nothing to do."
  exit 0
fi

PHASE=$(jq -r '.current_phase' "${STATE_FILE}")
TITLE=$(jq -r --argjson p "${PHASE}" '.phases[] | select(.phase == $p) | .title' "${STATE_FILE}")
TOTAL_PHASES=$(jq -r '.phases | length' "${STATE_FILE}")
NOW=$(date -Is)

echo "[${NOW}] === Starting Batch v2 Phase ${PHASE}/${TOTAL_PHASES}: ${TITLE} ==="

# Sync latest main if remote exists & verify collaborator push permission
if git remote get-url origin >/dev/null 2>&1; then
  git pull --ff-only origin main
  if ! git push --dry-run origin main >/dev/null 2>&1; then
    record_failure "GitHub collaborator/push check failed for origin main (verify collaborator invite & token)"
    exit 1
  fi
fi

PROMPT="Read VPS_CRON_10_PHASE_PLAN.md, docs/vps_cron_state.json, and docs/references/rencana_map_cimpon/MAP_V6_COORDS.md completely.
IMPORTANT: You are running HEADLESS on a Linux VPS WITHOUT Roblox Studio, GUI, browser, or Roblox_Studio MCP. Do NOT try to run Roblox Studio, Wine, Xvfb, screen_capture, playtest, or upload to Asset Manager; do NOT modify/commit *.rbxl or raw_photos_private/.
Execute ONLY Batch v2 Phase ${PHASE} ('${TITLE}') using 5 parallel subagents (SA-1 through SA-5) with strictly non-overlapping file ownership.
Key locked rules:
- Scale is 4.25 studs/m (never hardcode 3.57).
- Toko Mbak Sati is DEFERRED -> build it strictly as UNDER CONSTRUCTION at X=64.0..82.8, Z=75.8..95.5 m, AND include its backyard (Z=67.4..75.8 m) fenced with corrugated zinc/spandek construction fencing!
- No Enum.Material.Rubber / CorrugatedMetal, no BlurEffect, server-only QuestionsData, all .luau files must use --!strict.
When all 5 subagents finish, terminate them cleanly (kill_all) and stop — the wrapper script will run verification gates, update state, commit/push if green, and wait the 60s timer before the next phase."

set +e
# shellcheck disable=SC2086
${AGENT_CMD} "${PROMPT}"
AGENT_EXIT=$?
set -e

if [[ "${AGENT_EXIT}" -ne 0 ]]; then
  record_failure "Agent command exited with code ${AGENT_EXIT}"
  exit "${AGENT_EXIT}"
fi

# Strict verification gates before committing or pushing
echo "[$(date -Is)] Running verification gates..."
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

# Advance state file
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

git add -A
# Safety guard against private photos or rbxl binaries
if git diff --cached --name-only | grep -E '^(raw_photos_private/|.*\.rbxl$)' >/dev/null; then
  git reset
  record_failure "Safety guard blocked raw_photos_private/ or *.rbxl from staging"
  exit 1
fi

if ! git diff --cached --quiet; then
  git commit -m "vps-v2(phase-${PHASE}): ${TITLE}"
  if git remote get-url origin >/dev/null 2>&1; then
    git push origin main
    HASH=$(git rev-parse --short HEAD)
    TMP_HASH=$(mktemp)
    jq --arg h "${HASH}" '.last_commit = $h' "${STATE_FILE}" > "${TMP_HASH}" && mv "${TMP_HASH}" "${STATE_FILE}"
  fi
fi

echo "[$(date -Is)] === Completed Batch v2 Phase ${PHASE}/${TOTAL_PHASES}: ${TITLE} ==="
