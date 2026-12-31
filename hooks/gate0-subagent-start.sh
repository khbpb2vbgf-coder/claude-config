#!/usr/bin/env bash
# gate0-subagent-start.sh — Phase 0.0 ledger init for homelab-troubleshoot (GR-TS forensic fix)
# Writes a ledger file for this agent_id, from the harness's own SubagentStart event data —
# never from anything the sub-agent itself reports. Always allows; never blocks.
INPUT="$(cat 2>/dev/null)" || exit 0

AGENT_TYPE=$(echo "$INPUT" | python3 -c 'import json,sys
try:
    d=json.load(sys.stdin)
    print(d.get("agent_type",""))
except Exception:
    print("")' 2>/dev/null) || AGENT_TYPE=""

AGENT_ID=$(echo "$INPUT" | python3 -c 'import json,sys
try:
    d=json.load(sys.stdin)
    print(d.get("agent_id",""))
except Exception:
    print("")' 2>/dev/null) || AGENT_ID=""

if [ "$AGENT_TYPE" = "homelab-troubleshoot" ] && [ -n "$AGENT_ID" ]; then
    LEDGER="$HOME/.claude/hooks/ledger/${AGENT_ID}.state"
    [ -f "$LEDGER" ] || : > "$LEDGER" 2>/dev/null
fi

exit 0
