#!/usr/bin/env bash
set -euo pipefail

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/xm-dms-controller.XXXXXX")
trap 'rm -rf "$tmp"' EXIT

cp "$repo_root/tests/fixtures/controller-xm.py" "$tmp/xm"
chmod +x "$tmp/xm"
cat > "$tmp/state.json" <<'JSON'
{"state":"a2dp","profile":"a2dp-sink","codec":"LDAC","device":"Controller Fixture","mac":"88:C9:E8:7E:8C:4A","mic":false,"connected":true,"wp_config":true,"battery":91,"speaker_volume":54,"speaker_muted":false,"mic_volume":70,"mic_muted":false}
JSON
printf '{}\n' > "$tmp/control.json"

mkdir -p "$tmp/config" "$tmp/state" "$tmp/cache"
dms_shell=${DMS_SHELL_DIR:?DMS_SHELL_DIR must point to the pinned DMS package}
cp -r "$dms_shell/share/quickshell/dms" "$tmp/shell"
chmod -R u+w "$tmp/shell"
cp -r "$repo_root/dms" "$tmp/shell/dms"
cp "$repo_root/tests/dms/controller-smoke.qml" "$tmp/shell/shell.qml"

export XM_TEST_FIXTURE="$tmp/xm"
export XDG_CONFIG_HOME="$tmp/config"
export XDG_STATE_HOME="$tmp/state"
export XDG_CACHE_HOME="$tmp/cache"
export QT_QPA_PLATFORM=wayland
export QT_QUICK_BACKEND=software

quickshell -p "$tmp/shell/shell.qml" > "$tmp/qml.log" 2>&1 || {
    cat "$tmp/qml.log"
    cat "$tmp/commands.log" || true
    exit 1
}
cat "$tmp/qml.log"

python3 - "$tmp" <<'PY'
import json
import pathlib
import sys

root = pathlib.Path(sys.argv[1])
commands = (root / "commands.log").read_text().splitlines()
profiles = [line for line in commands if line.endswith(" call")]
assert 3 <= len(profiles) <= 4, f"unexpected Call sequence: {profiles}"
reset_index = commands.index(next(line for line in commands if line.endswith(" reset")))
assert not any(" test " in line for line in commands[reset_index + 1:]), commands[reset_index:]
state = json.loads((root / "state.json").read_text())
assert state["speaker_volume"] == 35, state
assert state["mic_muted"] is True, state
assert "DMS_CONTROLLER_SMOKE_PASS" in (root / "qml.log").read_text()
print("PASS: real Quickshell controller, single-flight, timeout, volume and live mic test")
PY
