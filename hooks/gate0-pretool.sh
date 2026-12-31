#!/usr/bin/env bash
# gate0-pretool.sh — Phase 0.0 enforcement gate for homelab-troubleshoot (GR-TS forensic fix)
# Denies every tool call for this agent_type until the ledger shows "OK", written only by
# gate0-posttool.sh on positive evidence. Fails CLOSED for this agent_type (unlike the
# general pre-tool-use-gate.sh, which fails open) — a missing/unreadable ledger is a deny.
INPUT="$(cat 2>/dev/null)" || exit 0

GATE0_INPUT="$INPUT" python3 <<'PYEOF'
import json, sys, os

try:
    d = json.loads(os.environ.get("GATE0_INPUT", ""))
except Exception:
    # Can't parse at all: no agent_type is known, so this gate has nothing to act on.
    sys.exit(0)

REQUIRED_TOOL = "mcp__claude-artifacts__read_artifact"
EXEMPT_TOOLS = {REQUIRED_TOOL, "SubagentHandback"}

agent_type = d.get("agent_type", "")
agent_id = d.get("agent_id", "")
tool_name = d.get("tool_name", "")

if agent_type != "homelab-troubleshoot":
    sys.exit(0)

if tool_name in EXEMPT_TOOLS:
    sys.exit(0)

ledger_path = os.path.expanduser(f"~/.claude/hooks/ledger/{agent_id}.state")

ok = False
try:
    with open(ledger_path) as f:
        ok = "OK" in f.read().splitlines()
except Exception:
    ok = False  # fail closed: unreadable/missing ledger = not compliant yet

if not ok:
    print(json.dumps({
        "hookSpecificOutput": {
            "hookEventName": "PreToolUse",
            "permissionDecision": "deny",
            "permissionDecisionReason": (
                "BLOCKED Phase 0.0: homelab-troubleshoot must call "
                "read_artifact(slug=c2a42d1c-f417-4890-b1bc-cc742117a83e) "
                "and receive a successful result before any other tool call "
                "this sub-agent-session (GR-TS forensic fix, hook-enforced, "
                "not self-reported)."
            )
        }
    }))
PYEOF

exit 0
