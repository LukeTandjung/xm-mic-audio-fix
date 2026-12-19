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

print("PASS: G-Wolves protocol codecs and framing")
PY
