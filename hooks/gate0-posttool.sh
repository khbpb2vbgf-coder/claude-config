#!/usr/bin/env bash
# gate0-posttool.sh — Phase 0.0 ledger mark-OK for homelab-troubleshoot (GR-TS forensic fix)
# Marks the ledger OK only on positive evidence from the actual tool_response
# (a "slug" field matching the required artifact), never from the agent's own claim.
INPUT="$(cat 2>/dev/null)" || exit 0

GATE0_INPUT="$INPUT" python3 <<'PYEOF' 2>/dev/null
import json, sys, os

try:
    d = json.loads(os.environ.get("GATE0_INPUT", ""))
except Exception:
    sys.exit(0)

REQUIRED_SLUG = "c2a42d1c-f417-4890-b1bc-cc742117a83e"
REQUIRED_TOOL = "mcp__claude-artifacts__read_artifact"

agent_type = d.get("agent_type", "")
agent_id = d.get("agent_id", "")
tool_name = d.get("tool_name", "")
tool_input = d.get("tool_input", {}) or {}
tool_response = d.get("tool_response", {})

if agent_type != "homelab-troubleshoot" or not agent_id:
    sys.exit(0)
if tool_name != REQUIRED_TOOL:
    sys.exit(0)
if tool_input.get("slug") != REQUIRED_SLUG:
    sys.exit(0)

# Positive evidence check: tool_response must actually contain a "slug" field.
# tool_response can be a dict or a list of content blocks; handle both shapes.
found_slug = False
if isinstance(tool_response, dict):
    found_slug = "slug" in tool_response
elif isinstance(tool_response, list):
    for block in tool_response:
        if isinstance(block, dict):
            text = block.get("text", "")
            if isinstance(text, str) and '"slug"' in text:
                found_slug = True
                break

if not found_slug:
    sys.exit(0)

ledger_dir = os.path.expanduser("~/.claude/hooks/ledger")
os.makedirs(ledger_dir, exist_ok=True)
ledger_path = os.path.join(ledger_dir, f"{agent_id}.state")
with open(ledger_path, "a") as f:
    f.write("OK\n")
PYEOF

exit 0
