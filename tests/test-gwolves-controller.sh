#!/usr/bin/env bash
set -euo pipefail

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/gwolves-dms-controller.XXXXXX")
trap 'rm -rf "$tmp"' EXIT

cp "$repo_root/tests/fixtures/controller-gwolves.py" "$tmp/gwolves"
chmod +x "$tmp/gwolves"
cat > "$tmp/state.json" <<'JSON'
{"connected":true,"awake":true,"asleep":false,"name":"G-Wolves Fenrir Pro","model":"Fenrir Pro","wireless":true,"path":"/dev/hidraw3","mid":9,"firmware":"v1.02","receiverFirmware":"5.2","batteryPercent":65,"charging":false,"voltageMv":3910,"dpi":1600,"dpiStage":0,"dpiStageCount":7,"dpiMin":50,"dpiMax":26000,"dpiStep":50,"pollingRateHz":1000,"supportedPollingRates":[125,250,500,1000,2000,4000,8000],"lod":"Low","lodOptions":["Low","Medium","High"],"motionSync":true,"debounceMs":2,"debounceMax":30,"sleepSeconds":60,"sleepOptions":[30,60,120,300,600],"angleSnapping":false,"rippleControl":false,"performanceMode":true,"buttonMappings":{"Left":"Left Click","Right":"Right Click","Middle":"Middle Click","Back":"Backward","Forward":"Forward"},"buttonOptions":["Left Click","Right Click","Middle Click","Backward","Forward","DPI Loop","DPI+","DPI-","Disable"]}
JSON
printf '{}\n' > "$tmp/control.json"

mkdir -p "$tmp/config" "$tmp/state" "$tmp/cache"
dms_shell=${DMS_SHELL_DIR:?DMS_SHELL_DIR must point to the pinned DMS package}
cp -r "$dms_shell/share/quickshell/dms" "$tmp/shell"
chmod -R u+w "$tmp/shell"
cp -r "$repo_root/dms" "$tmp/shell/dms"
cp "$repo_root/tests/dms/mouse-controller-smoke.qml" "$tmp/shell/shell.qml"

export GWOLVES_TEST_FIXTURE="$tmp/gwolves"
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
assert "GWOLVES_CONTROLLER_SMOKE_PASS" in (root / "qml.log").read_text(), (root / "qml.log").read_text()
state = json.loads((root / "state.json").read_text())
assert state["dpi"] == 800, state
assert state["pollingRateHz"] == 4000, state
assert state["motionSync"] is False, state
assert state["sleepSeconds"] == 120, state
assert state["buttonMappings"]["Back"] == "DPI Loop", state
commands = (root / "commands.log").read_text()
assert "set dpi 800 --json" in commands, commands
assert "set polling-rate 4000 --json" in commands, commands
assert "button Back DPI Loop --json" in commands, commands
print("PASS: real Quickshell mouse controller, status, writes, sleep handling and failure path")
PY
