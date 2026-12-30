#!/usr/bin/env bash
set -euo pipefail

# Single-command auto-loop runner for ALL 10 Batch v2 phases on a Linux VPS.
# Runs Phase N (5 parallel subagents + CLI gates + commit/push), waits COOLDOWN_SEC (default 60s),
# then automatically continues to Phase N+1 until docs/vps_cron_state.json reports completed=true.
#
# Usage:
#   AGENT_CMD="gemini -p" bash tools/run_vps_all_phases.sh
#   AGENT_CMD="claude -p" COOLDOWN_SEC=60 bash tools/run_vps_all_phases.sh

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="${REPO_DIR:-$(cd "${SCRIPT_DIR}/.." && pwd)}"
STATE_FILE="${REPO_DIR}/docs/vps_cron_state.json"
COOLDOWN_SEC="${COOLDOWN_SEC:-60}"
MAX_PHASES="${MAX_PHASES:-10}"

if [[ ! -f "${STATE_FILE}" ]]; then
  echo "[$(date -Is)] ERROR: state file not found: ${STATE_FILE}"
  exit 1
fi

echo "[$(date -Is)] Starting automatic Batch v2 loop (cooldown=${COOLDOWN_SEC}s, max_phases=${MAX_PHASES})"

for ((i=1; i<=MAX_PHASES; i++)); do
  COMPLETED=$(jq -r '.completed' "${STATE_FILE}")
  if [[ "${COMPLETED}" == "true" ]]; then
    echo "[$(date -Is)] === ALL BATCH v2 PHASES COMPLETED! Stopping cleanly. ==="
    exit 0
  fi

  CUR_PHASE=$(jq -r '.current_phase' "${STATE_FILE}")
  echo "[$(date -Is)] [Loop ${i}/${MAX_PHASES}] Launching Phase ${CUR_PHASE}..."

  # Stop immediately if any phase fails verification gates or push
  if ! bash "${SCRIPT_DIR}/run_vps_phase.sh"; then
    echo "[$(date -Is)] ERROR: Phase ${CUR_PHASE} failed. Auto-loop halted."
    exit 1
  fi

  COMPLETED=$(jq -r '.completed' "${STATE_FILE}")
  if [[ "${COMPLETED}" == "true" ]]; then
    echo "[$(date -Is)] === FINAL PHASE DONE! All 10 Batch v2 phases completed. ==="
    exit 0
  fi

  echo "[$(date -Is)] Phase ${CUR_PHASE} complete. Waiting ${COOLDOWN_SEC}s cooldown timer before next phase..."
  sleep "${COOLDOWN_SEC}"
done

echo "[$(date -Is)] Reached MAX_PHASES=${MAX_PHASES}. Check ${STATE_FILE} for status."
