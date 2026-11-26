#!/usr/bin/env python3
"""Stateful command boundary for the DMS controller smoke test."""
import json
import os
import sys
import time
from pathlib import Path

root = Path(__file__).resolve().parent
state = json.loads((root / "state.json").read_text())
control = json.loads((root / "control.json").read_text())
command, *args = sys.argv[1:]
with (root / "commands.log").open("a") as log:
    print(os.getpid(), command, *args, file=log)

if command == "control":
    key, value = args[0].split("=", 1)
    control[key] = value
    (root / "control.json").write_text(json.dumps(control))
    print("ok")
elif command == "reset":
    state.update({"state": "a2dp", "profile": "a2dp-sink", "codec": "LDAC", "connected": True, "mic": False})
    control.clear()
    (root / "state.json").write_text(json.dumps(state))
    (root / "control.json").write_text(json.dumps(control))
    print("ok")
elif command == "info":
    if control.get("malformed") == "1":
        print("not-json")
    else:
        print(json.dumps(state))
elif command == "status":
    print(state["state"])
elif command in ("call", "music"):
    if control.get("hang") == command:
        time.sleep(30)
    time.sleep(0.25)
    state["state"] = "hfp" if command == "call" else "a2dp"
    state["profile"] = "headset-head-unit" if command == "call" else "a2dp-sink"
    state["codec"] = "mSBC" if command == "call" else "LDAC"
    state["connected"] = True
    state["mic"] = command == "call"
    (root / "state.json").write_text(json.dumps(state))
elif command in ("volume", "mic-volume"):
    time.sleep(0.02)
    channel = "speaker" if command == "volume" else "mic"
    if args[0] in ("mute", "unmute"):
        state[channel + "_muted"] = args[0] == "mute"
    else:
        state[channel + "_volume"] = int(args[0])
    (root / "state.json").write_text(json.dumps(state))
elif command == "test":
    live_file = Path(args[args.index("--live-file") + 1])
    with live_file.open("w") as meter:
        for _ in range(10):
            print("0.5", file=meter, flush=True)
            time.sleep(0.03)
    print(json.dumps({
        "ok": True,
        "verdict": "live",
        "label": "LIVE",
        "peak": 2400,
        "peak_dbfs": -18.0,
        "duration": 5.0,
        "levels": [0.5] * 50,
    }))
else:
    raise SystemExit(f"Unexpected command: {command}")
