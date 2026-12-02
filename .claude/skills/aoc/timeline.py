#!/usr/bin/env python3
"""Print a timestamped timeline of the current Claude Code session.

Reads the most recently modified session log under ~/.claude/projects/,
which is the session that is running this script. Used to measure solve
times: from the user message that started a part to the reply with the answer.
"""
import glob, json, os, sys

logs = glob.glob(os.path.expanduser("~/.claude/projects/*/*.jsonl"))
if not logs:
    sys.exit("no session logs found")
path = sys.argv[1] if len(sys.argv) > 1 else max(logs, key=os.path.getmtime)
print("log:", path)

for line in open(path):
    try:
        d = json.loads(line)
    except ValueError:
        continue
    if d.get("type") not in ("user", "assistant"):
        continue
    c = d.get("message", {}).get("content")
    if isinstance(c, str):
        text = c
    elif isinstance(c, list):
        parts = []
        for x in c:
            if x.get("type") == "text":
                parts.append(x["text"])
            elif x.get("type") == "tool_use":
                parts.append("[tool " + x["name"] + "]")
            elif x.get("type") == "tool_result":
                parts.append("[result]")
        text = " ".join(parts)
    else:
        text = ""
    if not text.strip():
        continue
    if "<command-name>/aoc</command-name>" in text:
        text = "/aoc " + text.split("<command-args>")[-1].split("</command-args>")[0]
    print(d.get("timestamp"), d["type"].ljust(9), " ".join(text.split())[:90])
