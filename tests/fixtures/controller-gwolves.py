#!/usr/bin/env python3
"""Stateful command boundary for the DMS mouse controller smoke test."""
import json
import os
import sys
import time
from pathlib import Path

root = Path(__file__).resolve().parent
state = json.loads((root / "state.json").read_text())
control_path = root / "control.json"
control = json.loads(control_path.read_text()) if control_path.exists() else {}
command, *args = sys.argv[1:]
with (root / "commands.log").open("a") as log:
    print(os.getpid(), command, *args, file=log)

if command == "control":
    key, value = args[0].split("=", 1)
    control[key] = value
    control_path.write_text(json.dumps(control))
    print("ok")
elif command == "status":
    time.sleep(float(control.get("status_delay", "0")))
    payload = dict(state)
    if control.get("asleep") == "1":
        payload.update({"awake": False, "asleep": True, "dpi": None, "pollingRateHz": None, "lod": None,
                        "motionSync": None, "debounceMs": None, "sleepSeconds": None, "angleSnapping": None,
                        "rippleControl": None, "performanceMode": None, "buttonMappings": None,
                        "batteryPercent": None, "error": "Mouse is asleep or offline; move it to wake it."})
    print(json.dumps(payload))
elif command == "set":
    key, value = args[:2]
    if control.get("hang") == key:
        time.sleep(30)
    if control.get("fail") == key:
        print(json.dumps({"ok": False, "error": "simulated failure for " + key}))
        raise SystemExit(1)
    if key == "dpi":
        state["dpi"] = int(value)
        out = int(value)
    elif key == "polling-rate":
        state["pollingRateHz"] = int(value)
        out = int(value)
    elif key == "lod":
        state["lod"] = value
        out = value
    elif key == "debounce":
        state["debounceMs"] = int(value)
        out = int(value)
    elif key == "sleep":
        state["sleepSeconds"] = int(value)
        out = int(value)
    elif key == "motion-sync":
        state["motionSync"] = value == "on"
        out = state["motionSync"]
    elif key == "angle-snapping":
        state["angleSnapping"] = value == "on"
        out = state["angleSnapping"]
    elif key == "ripple-control":
        state["rippleControl"] = value == "on"
        out = state["rippleControl"]
    elif key == "performance-mode":
        state["performanceMode"] = value == "on"
        out = state["performanceMode"]
    else:
        raise SystemExit("Unexpected setting: " + key)
    (root / "state.json").write_text(json.dumps(state))
    print(json.dumps({"ok": True, "key": key, "value": out}))
elif command == "button":
    button, action = args[:2]
    if control.get("hang") == "button":
        time.sleep(30)
    if control.get("fail") == "button":
        print(json.dumps({"ok": False, "error": "simulated button failure"}))
        raise SystemExit(1)
    state.setdefault("buttonMappings", {})[button] = action
    (root / "state.json").write_text(json.dumps(state))
    print(json.dumps({"ok": True, "button": button, "action": action}))
else:
    raise SystemExit("Unexpected command: " + command)
