#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
bash -n maccheck-cli.sh
/bin/bash maccheck-cli.sh --help >/dev/null
python3 scripts/test-cli.py
if [[ "$(uname -s)" == Darwin && "${GITHUB_ACTIONS:-}" == true ]]; then
    dir=$(mktemp -d "$RUNNER_TEMP/maccheck-cli.XXXXXXXX")
    /bin/bash ./maccheck-cli.sh "$dir" > "$dir/terminal.txt"
    /usr/bin/unzip -tq "$dir"/MacCheck-CLI-*.zip
    /usr/bin/unzip -p "$dir"/MacCheck-CLI-*.zip maccheck-report/report.json > "$dir/report.json"
    python3 - "$dir/report.json" <<'PY'
import json, sys
with open(sys.argv[1]) as source:
    obj = json.load(source)
fields = {f["title"]: f for f in obj["findings"]}
for name in ("Installed memory", "macOS", "macOS build", "Physical CPU cores", "CPU architecture"):
    assert fields[name]["status"] == "Observed", name
assert obj["manualChecksVerified"] is False
print("Live shell report checked, %d fields, %d observed on runner." % (
    len(fields), sum(f["status"] == "Observed" for f in fields.values())))
PY
fi
