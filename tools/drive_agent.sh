#!/usr/bin/env bash
# Drive one authoring workspace's agent headless: `claude -p` in the workspace, resuming the same session until the
# agent writes DONE into ./STATE, the wall-clock limit passes, or MAX_TURNS. Works for any workspace scripts/write.py
# builds (python scripts/write.py --task NAME --out WORKSPACE --build-only).
#
#   bash tools/drive_agent.sh WORKSPACE [CONTROL_DIR]
#   env: HOURS=12 MAX_TURNS=60 MODEL=claude-opus-5-5 CLAUDE_BIN=claude
#
# CONTROL_DIR (default: WORKSPACE.control next to the workspace) holds driver.log, the session id and every turn's
# stream-json transcript. Write a message into CONTROL_DIR/NOTE and it is passed to the agent on its next turn.
# Stop the agent with: echo DONE > WORKSPACE/STATE
set -uo pipefail
WS=$(cd "$1" && pwd); CTRL=${2:-$WS.control}
HOURS=${HOURS:-12}; MAX_TURNS=${MAX_TURNS:-60}; MODEL=${MODEL:-claude-opus-5-5}
mkdir -p "$CTRL"; CTRL=$(cd "$CTRL" && pwd); cd "$WS"
export CLAUDE_CODE_DISABLE_AUTO_MEMORY=1
log() { echo "$(date +%F_%T) $*" | tee -a "$CTRL/driver.log"; }
[[ -s $CTRL/SESSION_ID ]] || python3 -c "import uuid;print(uuid.uuid4())" > "$CTRL/SESSION_ID"
SID=$(cat "$CTRL/SESSION_ID")
[[ -s $CTRL/START ]] || date +%s > "$CTRL/START"
DEADLINE=$(( $(cat "$CTRL/START") + HOURS * 3600 ))
LEDGER=$(python3 -c "import json;print(json.load(open('task.json'))['evaluation']['budget_ledger'])")
turns() { ls "$CTRL"/turn_*.jsonl 2>/dev/null | wc -l; }
ledger() { python3 - "$LEDGER" <<'PY'
import json, sys
try:
    L = json.load(open(sys.argv[1]))
except (OSError, ValueError):
    print("spent=0 final=0"); sys.exit()
print(f"spent={L.get('spent', 0)}/{L.get('development_episode_budget')} "
      f"final={sum(r.get('split') == 'final' for r in L.get('runs', []))}")
PY
}

turn() {   # message
  local n left flag
  n=$(( $(turns) + 1 )); left=$(( DEADLINE - $(date +%s) ))
  (( left > 60 )) || return 1
  flag=(--resume "$SID"); (( n == 1 )) && flag=(--session-id "$SID")
  log "turn $n start ($(ledger), $(( left / 60 )) min left)"
  timeout "$left" "${CLAUDE_BIN:-claude}" -p "$1" "${flag[@]}" --model "$MODEL" --permission-mode bypassPermissions \
    --settings '{"autoMemoryEnabled": false}' --output-format stream-json --verbose \
    > "$CTRL/turn_$(printf %04d "$n").jsonl" 2> "$CTRL/turn_$(printf %04d "$n").err"
  log "turn $n end (exit $?) STATE=$(head -c 20 STATE 2>/dev/null) $(ledger)"
  wait_limit "$CTRL/turn_$(printf %04d "$n").jsonl"
}

wait_limit() {   # turn file: on an account usage limit, sleep until it resets instead of burning turns
  local until
  grep -q '"api_error":"usage_limit_reached"' "$1" 2>/dev/null || return 0
  until=$(grep -o '"resetsAt":[0-9]*' "$1" | tail -1 | cut -d: -f2)
  [[ -n $until ]] || until=$(( $(date +%s) + 1800 ))
  log "usage limit reached; sleeping until $(date -u -d @"$until" +%T) UTC"
  local s=$(( until - $(date +%s) + 60 )); (( s > 0 )) && sleep "$s"
}

DONE_RULE="When you have completely finished (./rollout_final.sh run once and your report written to REPORT.md in this folder), write the single word DONE into the file STATE in this folder. Until then never write STATE."
if (( $(turns) == 0 )); then
  turn "Read prompt.md in this folder and follow it. $DONE_RULE"
fi
while (( $(turns) < MAX_TURNS )); do
  [[ $(head -c 4 STATE 2>/dev/null) == DONE ]] && { log "agent DONE"; break; }
  if (( $(date +%s) >= DEADLINE - 60 )); then
    log "wall-clock limit ($HOURS h) reached"; break
  fi
  msg="Continue from where you left off. Time left: $(( (DEADLINE - $(date +%s)) / 60 )) min; ledger: $(ledger). $DONE_RULE"
  if [[ -s $CTRL/NOTE ]]; then msg="Message from the person who set up this run: $(cat "$CTRL/NOTE")
$msg"; rm -f "$CTRL/NOTE"; fi
  turn "$msg" || break
done
if [[ $(head -c 4 STATE 2>/dev/null) != DONE ]]; then
  # out of time or turns: one short last turn to write the report from what was measured
  DEADLINE=$(( $(date +%s) + 1800 ))
  turn "Time is up. Do not start new development rollouts. If ./rollout_final.sh has not been run, run it once on your best tested graph if it fits in 20 minutes; then write your report (as prompt.md asks) to REPORT.md and write DONE into STATE."
fi
log "driver exit after $(turns) turns"
