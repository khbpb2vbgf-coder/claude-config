#!/usr/bin/env python3
"""After a context compaction, hold Claude to the restart order (GAP-049).

SessionStart (compact): arms the gate, only in sessions that have used a technical writer.
PreToolUse:  step 1 allows only contacting the technical writer; step 2 allows only reading a handover.
PostToolUse: moves on a step when that call has succeeded.
Sub-agents are never held. Any error lets the call through.
To release it by hand: rm ~/.claude/hooks/ledger/restart-*.state
"""
import json, os, re, sys

WRITER = re.compile(r'"subagent_type"\s*:\s*"technical-writer"')
STEP1 = ("Restart order (GAP-049): the context was just compacted. Contact the technical writer first, as the only "
         "tool call in this reply: SendMessage to the writer already running, or Agent with subagent_type "
         "technical-writer if it cannot be reached. ToolSearch is allowed if SendMessage needs loading.")
STEP2 = ("Restart order (GAP-049): the technical writer has been contacted. Now use the Read tool on the current "
         "HANDOVER file. Other tools open after that.")

def is_contact(name, args):
    if name == "SendMessage":
        return True
    return name == "Agent" and args.get("subagent_type") == "technical-writer"

def is_handover(name, args):
    return name == "Read" and "HANDOVER" in os.path.basename(str(args.get("file_path", "")))

def main():
    d = json.load(sys.stdin)
    event, sid = d.get("hook_event_name"), re.sub(r"[^A-Za-z0-9-]", "", d.get("session_id", ""))
    if not sid or d.get("agent_id"):
        return
    folder = os.environ.get("RESTART_GATE_DIR") or os.path.expanduser("~/.claude/hooks/ledger")
    state = os.path.join(folder, f"restart-{sid}.state")
    if event == "SessionStart":
        if d.get("source") != "compact":
            return
        with open(d["transcript_path"], errors="replace") as f:
            if not any(WRITER.search(line) for line in f):
                return
        os.makedirs(folder, exist_ok=True)
        with open(state, "w") as f:
            f.write("1")
        print(json.dumps({"hookSpecificOutput": {"hookEventName": event, "additionalContext": STEP1 + " Then: " + STEP2}}))
        return
    if not os.path.exists(state):
        return
    step = open(state).read().strip()
    name, args = d.get("tool_name", ""), d.get("tool_input") or {}
    done = is_contact(name, args) if step == "1" else is_handover(name, args)
    if event == "PreToolUse" and not done and name != "ToolSearch":
        print(json.dumps({"hookSpecificOutput": {"hookEventName": event, "permissionDecision": "deny",
                                                 "permissionDecisionReason": STEP1 if step == "1" else STEP2}}))
    elif event == "PostToolUse" and done:
        if step == "1":
            with open(state, "w") as f:
                f.write("2")
        else:
            os.remove(state)

try:
    main()
except Exception:
    pass
sys.exit(0)
