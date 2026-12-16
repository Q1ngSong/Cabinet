"""Compare SwiftLint snapshots without treating measured values as issue identities."""

from collections import Counter
import json
from pathlib import Path
import sys


def identity(entry):
    violation = entry["violation"]
    path = violation["location"]["file"]
    rule = violation["ruleIdentifier"]
    if rule == "file_length":
        return path, rule  # The reported line is the end of the file.
    if rule in {"type_body_length", "function_body_length", "cyclomatic_complexity"}:
        return path, rule, entry["text"].strip()
    return path, rule, entry["text"], violation["reason"]


def new_findings(previous, current):
    remaining = Counter(map(identity, previous))
    for entry in current:
        key = identity(entry)
        if remaining[key]:
            remaining[key] -= 1
        else:
            yield entry["violation"]


if __name__ == "__main__":
    previous, current = (json.loads(Path(path).read_text()) for path in sys.argv[1:])
    findings = list(new_findings(previous, current))
    for issue in findings:
        location = issue["location"]
        path = location["file"].split("/project/", 1)[-1]
        print(f"{path}:{location['line']}:{location.get('character') or 1}: error: "
              f"{issue['ruleName']} Violation: {issue['reason']} ({issue['ruleIdentifier']})")
    sys.exit(2 if findings else 0)
