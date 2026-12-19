#!/usr/bin/env bash
set -euo pipefail

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)

python3 -m py_compile "$repo_root/gwolves.py"

python3 - "$repo_root" <<'PY'
import importlib.util
import pathlib
import sys

root = pathlib.Path(sys.argv[1])
spec = importlib.util.spec_from_file_location("gwolves", root / "gwolves.py")
gwolves = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gwolves)

# Protocol checksums and read/write payload layouts.
read_zero = gwolves._read_payload(0, 2)
assert read_zero.hex() == "08000000020000000000000000000043", read_zero.hex()
assert gwolves._extract_payload(bytes([8]) + read_zero) == read_zero
assert ((8 + sum(read_zero)) & 0xFF) == 0x55
write_scalar = gwolves._write_scalar_payload(0xA9, 2)
assert write_scalar.hex() == "070000a9020253000000000000000046", write_scalar.hex()

# DPI and polling codecs.
for dpi in (50, 400, 1600, 26000):
    encoded = gwolves.encode_dpi(dpi)
    assert gwolves.decode_dpi(encoded) == dpi, (dpi, encoded.hex())
for bad in (0, 25, 26100, 26050):
    try:
        gwolves.encode_dpi(bad)
    except gwolves.GWolvesError:
        pass
    else:
        raise AssertionError(f"accepted invalid DPI {bad}")
for rate, raw in gwolves.POLLING_ENCODE.items():
    assert gwolves.POLLING_DECODE[raw] == rate

# Scalar parity and LOD mapping.
assert gwolves._unpack_scalar(2, 0x53) == 2
assert gwolves._unpack_scalar(2, 0) is None
assert gwolves.LOD_LABEL_TO_RAW == {"Low": 3, "Medium": 1, "High": 2}

# Button record codec.
record = gwolves._encode_key_function("DPI Loop")
assert record == bytes((2, 1, 0, 0x52)), record
assert gwolves._decode_key_function(record) == "DPI Loop"
assert gwolves._decode_key_function(bytes((1, 1, 0, 0x53))) == "Left Click"
assert gwolves._decode_key_function(bytes((1, 1, 0, 0))) == "Custom"

# Response framing: 17-byte numbered reports and 16-byte payloads both parse; bad checksum rejects.
payload = bytearray(gwolves._simple_payload(0x04))
payload[5] = 65
gwolves._finalize(payload)
assert gwolves._extract_payload(bytes([8]) + payload) == bytes(payload)
assert gwolves._extract_payload(bytes(payload)) == bytes(payload)
bad = bytearray(payload)
bad[5] ^= 1
assert gwolves._extract_payload(bytes([8]) + bad) is None

# Profile decode using the OpenMouse EEPROM layout.
profile = bytearray(0xB7)
def put_scalar(address, value):
    profile[address] = value
    profile[address + 1] = (0x55 - value) & 0xFF
put_scalar(gwolves.ADDRESS["dpi_stage_count"], 3)
put_scalar(gwolves.ADDRESS["active_dpi_stage"], 1)
stage_offset = gwolves.ADDRESS["dpi_stages"] + 4
profile[stage_offset:stage_offset + 4] = gwolves.encode_dpi(1600)
put_scalar(gwolves.ADDRESS["polling_rate"], gwolves.POLLING_ENCODE[4000])
put_scalar(gwolves.ADDRESS["lod"], 3)
put_scalar(gwolves.ADDRESS["motion_sync"], 1)
put_scalar(gwolves.ADDRESS["debounce"], 2)
put_scalar(gwolves.ADDRESS["sleep"], 6)
put_scalar(gwolves.ADDRESS["angle_snapping"], 0)
put_scalar(gwolves.ADDRESS["ripple_control"], 1)
put_scalar(gwolves.ADDRESS["performance_mode"], 1)
decoded = gwolves.GWolvesDevice._decode_profile(profile)
assert decoded == {
    "dpi": 1600,
    "dpiStage": 1,
    "dpiStageCount": 3,
    "pollingRateHz": 4000,
    "lod": "Low",
    "motionSync": True,
    "debounceMs": 2,
    "sleepSeconds": 60,
    "angleSnapping": False,
    "rippleControl": True,
    "performanceMode": True,
}, decoded

# Button table decode.
table = bytearray(20)
for index, action in enumerate(("Left Click", "Right Click", "Middle Click", "Backward", "Forward")):
    table[index * 4:index * 4 + 4] = gwolves._encode_key_function(action)
assert gwolves.GWolvesDevice._decode_buttons(table) == {
    "Left": "Left Click",
    "Right": "Right Click",
    "Middle": "Middle Click",
    "Back": "Backward",
    "Forward": "Forward",
}

# Awake and asleep status assembly without touching hardware.
class FakeDevice(gwolves.GWolvesDevice):
    def __init__(self, awake=True):
        super().__init__(-1, "/dev/fake", gwolves.RECEIVER_PID, True, 9, "Fenrir Pro")
        self.awake = awake

    def battery(self, **kwargs):
        return {"percent": 65, "charging": False, "voltageMv": 3910} if self.awake else None

    def firmware(self, **kwargs):
        return "v1.02"

    def receiver_firmware(self, **kwargs):
        return "5.2"

    def _read_profile(self):
        return profile

    def _button_table(self):
        return table

    def _read(self, address, length, *, timeout=gwolves.IO_TIMEOUT, attempts=gwolves.RETRIES, required=True):
        return None if not self.awake else bytes(length)

awake = FakeDevice(True).status()
assert awake["awake"] is True and awake["asleep"] is False
assert awake["name"] == "G-Wolves Fenrir Pro"
assert awake["batteryPercent"] == 65 and awake["dpi"] == 1600
assert awake["buttonMappings"]["Back"] == "Backward"
sleeping = FakeDevice(False).status()
assert sleeping["connected"] is True and sleeping["asleep"] is True and sleeping["awake"] is False
assert sleeping["dpi"] is None and "asleep" in sleeping["error"]

print("PASS: G-Wolves protocol codecs, parsing and status")
PY
