#!/usr/bin/env bash
# post-tool-batch-check.sh — PostToolBatch enforcement hook
# Enforces: GR-NEW-33 (pre-flight declaration must accompany diagnostic tool calls)
# If this batch ran a diagnostic Bash command, "Pre-flight:" must appear in Claude's
# visible text since the user's last message. If not, the turn is stopped.
# The commands have already run by then: this event cannot prevent them.
# The transcript can lag behind, so the check waits up to about 3 seconds for this batch.
# Sub-agents are skipped: transcript_path is always the main session's file.
# Fail-open: exits 0 (allow) on any error, or if this batch never shows up.

HOOK_INPUT="$(cat 2>/dev/null)" python3 << 'PYEOF' 2>/dev/null
import json, os, re, sys, time

DIAGNOSTIC_RE = re.compile(
    r'docker\s+(exec|logs)\b'
    r'|grep.*(-[iElE]+).*(\.log|/logs?/|error|warn|buffer|transcode)'
    r'|journalctl.*docker'
    r'|find.*plex.*\.log'
    r'|(^|[;&|])\s*(id|groups|getent|stat)\b'
    r'|ls -la .*\.sock',
    re.IGNORECASE | re.MULTILINE
)
PREFLIGHT_RE = re.compile(r'Pre-flight\b[^\n]{0,20}:', re.IGNORECASE)


def blocks(entry):
    content = (entry.get('message') or {}).get('content', [])
    if isinstance(content, str):
        return [{'type': 'text', 'text': content}]
    return [c for c in content if isinstance(c, dict)]


def is_user_message(entry):
    if entry.get('type') != 'user' or entry.get('isMeta'):
        return False
    origin = entry.get('origin')
    if isinstance(origin, dict) and origin.get('kind') != 'human':
        return False
    kinds = {c.get('type') for c in blocks(entry)}
    return 'text' in kinds and 'tool_result' not in kinds


def turn_text(path, ids):
    """Claude's text since the user's last message, or None if this batch is not there yet."""
    text, seen = [], False
    with open(path, errors='replace') as f:
        for line in f:
            try:
                entry = json.loads(line)
            except ValueError:
                continue
            if entry.get('isSidechain'):
                continue
            if is_user_message(entry):
                text, seen = [], False
            elif entry.get('type') == 'assistant':
                for c in blocks(entry):
                    if c.get('type') == 'text':
                        text.append(c.get('text', ''))
                    elif c.get('type') == 'tool_use' and c.get('id') in ids:
                        seen = True
    return '\n'.join(text) if seen else None


def main():
    d = json.loads(os.environ['HOOK_INPUT'])
    if d.get('agent_id'):
        return
    calls = d.get('tool_calls') or []
    ids = {c.get('tool_use_id') for c in calls
           if c.get('tool_name') == 'Bash'
           and DIAGNOSTIC_RE.search((c.get('tool_input') or {}).get('command', ''))}
    if not ids:
        return
    deadline = time.time() + 3
    while True:
        text = turn_text(d['transcript_path'], ids)
        if text is not None or time.time() > deadline:
            break
        time.sleep(0.3)
    if text is None or PREFLIGHT_RE.search(text):
        return
    print(json.dumps({
        'decision': 'block',
        'reason': (
            'BLOCKED GR-NEW-33 (pre-flight declaration): a diagnostic command ran without a '
            '"Pre-flight: diagnostic source confirmed — [source]" line in the visible text. '
            'State the methodology source before continuing.'
        )
    }))


try:
    main()
except Exception:
    pass
PYEOF

exit 0
