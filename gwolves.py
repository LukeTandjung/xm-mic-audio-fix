#!/usr/bin/env python3
"""G-Wolves XVI:0 HID configuration CLI.

Speaks the report-ID-8 protocol used by G-Wolves' shared 0x3854 8K receiver
and Fenrir Pro / HTX Ultra generation mice. Protocol details come from
OpenMouse's `@openmouse/protocol/gwolves` codec and G-Wolves' own web driver.
"""

from __future__ import annotations

import argparse
import glob
import json
import os
import select
import sys
import time
from dataclasses import dataclass
from pathlib import Path
from typing import Any

REPORT_ID = 0x08
PAYLOAD_LENGTH = 16
MAX_CHUNK = 10

COMMAND_HANDSHAKE = 0x01
COMMAND_ONLINE = 0x03
COMMAND_BATTERY = 0x04
COMMAND_WRITE = 0x07
COMMAND_READ = 0x08
COMMAND_FIRMWARE = 0x12
COMMAND_DONGLE_FIRMWARE = 0x1D

ADDRESS = {
    "polling_rate": 0x00,
    "dpi_stage_count": 0x02,
    "active_dpi_stage": 0x04,
    "lod": 0x0A,
    "dpi_stages": 0x0C,
    "debounce": 0xA9,
    "motion_sync": 0xAB,
    "sleep": 0xAD,
    "angle_snapping": 0xAF,
    "ripple_control": 0xB1,
    "performance_mode": 0xB5,
    "key_function": 0x60,
}

VENDOR_ID = 0x33E4
RECEIVER_PID = 0x3854
WIRED_FENRIR_PID = 0x3619

MODEL_BY_MID = {
    2: "HTS Plus",
    4: "Lycan",
    5: "HTX Ultra",
    6: "Lycan",
    7: "HTX Ultra",
    8: "HTS Plus",
    9: "Fenrir Pro",
    10: "HTX Mini",
    11: "HTS Plus Pro",
    12: "WARG",
    13: "HTX Mini Asym",
    17: "Fenrir Asym",
}
MODEL_BY_PID = {
    WIRED_FENRIR_PID: "Fenrir Pro",
}

POLLING_ENCODE = {125: 8, 250: 4, 500: 2, 1000: 1, 2000: 16, 4000: 32, 8000: 64}
POLLING_DECODE = {value: key for key, value in POLLING_ENCODE.items()}
SUPPORTED_POLLING_RATES = [125, 250, 500, 1000, 2000, 4000, 8000]

LOD_RAW_TO_LABEL = {3: "Low", 1: "Medium", 2: "High"}
LOD_LABEL_TO_RAW = {label: raw for raw, label in LOD_RAW_TO_LABEL.items()}

DPI_STEP = 50
DPI_MIN = 50
DPI_MAX = 26000
DEBOUNCE_MAX = 30
SLEEP_MIN_SECONDS = 10
SLEEP_MAX_SECONDS = 600

BUTTON_NAMES = ["Left", "Right", "Middle", "Back", "Forward"]
BUTTON_ACTIONS = {
    "Left Click": (1, 0x0100),
    "Right Click": (1, 0x0200),
    "Middle Click": (1, 0x0400),
    "Backward": (1, 0x0800),
    "Forward": (1, 0x1000),
    "DPI Loop": (2, 0x0100),
    "DPI+": (2, 0x0200),
    "DPI-": (2, 0x0300),
    "Disable": (0, 0x0000),
}
BUTTON_OPTIONS = list(BUTTON_ACTIONS)
LEFT_CLICK = BUTTON_ACTIONS["Left Click"]

HANDSHAKE_TIMEOUT = 0.45
IO_TIMEOUT = 0.45
WAKE_TIMEOUT = 0.25
RETRIES = 2
RETRY_DELAY = 0.05


class GWolvesError(Exception):
    """Device, protocol, or validation failure."""


class GWolvesTimeout(GWolvesError):
    """The device did not answer a report in time."""


def _finalize(payload: bytearray) -> bytes:
    if len(payload) != PAYLOAD_LENGTH:
        raise ValueError("G-Wolves payload must be 16 bytes")
    payload[15] = (0x55 - ((REPORT_ID + sum(payload[:15])) & 0xFF)) & 0xFF
    return bytes(payload)


def _simple_payload(command: int) -> bytes:
    payload = bytearray(PAYLOAD_LENGTH)
    payload[0] = command
    return _finalize(payload)


def _read_payload(address: int, length: int) -> bytes:
    if not 0 <= address <= 0xFFFF:
        raise ValueError("G-Wolves address is out of range")
    if not 1 <= length <= MAX_CHUNK:
        raise ValueError("G-Wolves read length must be 1-10 bytes")
    payload = bytearray(PAYLOAD_LENGTH)
    payload[0] = COMMAND_READ
    payload[2] = (address >> 8) & 0xFF
    payload[3] = address & 0xFF
    payload[4] = length
    return _finalize(payload)


def _write_payload(address: int, data: bytes) -> bytes:
    if not 0 <= address <= 0xFFFF:
        raise ValueError("G-Wolves address is out of range")
    if not 1 <= len(data) <= MAX_CHUNK:
        raise ValueError("G-Wolves write length must be 1-10 bytes")
    payload = bytearray(PAYLOAD_LENGTH)
    payload[0] = COMMAND_WRITE
    payload[2] = (address >> 8) & 0xFF
    payload[3] = address & 0xFF
    payload[4] = len(data)
    payload[5 : 5 + len(data)] = data
    return _finalize(payload)


def _write_scalar_payload(address: int, value: int) -> bytes:
    if not 0 <= value <= 0xFF:
        raise ValueError("G-Wolves scalar must be one byte")
    return _write_payload(address, bytes((value, (0x55 - value) & 0xFF)))


def encode_polling_rate(rate: int) -> int:
    value = POLLING_ENCODE.get(rate)
    if value is None:
        raise GWolvesError("Polling rate must be 125, 250, 500, 1000, 2000, 4000, or 8000 Hz")
    return value


def encode_dpi(dpi: int) -> bytes:
    if not (DPI_MIN <= dpi <= DPI_MAX) or dpi % DPI_STEP != 0:
        raise GWolvesError(f"DPI must be {DPI_MIN}-{DPI_MAX} in {DPI_STEP} DPI steps")
    encoded = dpi // DPI_STEP - 1
    low = encoded & 0xFF
    high = (encoded >> 8) & 0x03
    flags = (high << 2) | (high << 6)
    checksum = (0x55 - low - low - flags) & 0xFF
    return bytes((low, low, flags, checksum))


def decode_dpi(stage: bytes) -> int | None:
    if len(stage) < 4:
        return None
    low, duplicate, flags, checksum = stage[:4]
    if low != duplicate or ((low + duplicate + flags + checksum) & 0xFF) != 0x55:
        return None
    return ((((flags >> 2) & 0x03) << 8) + low + 1) * DPI_STEP


def _unpack_scalar(value: int, parity: int) -> int | None:
    return value if ((value + parity) & 0xFF) == 0x55 else None


def _bool_from_scalar(value: int | None) -> bool | None:
    return None if value is None else value != 0


def _parse_bool(text: str) -> bool:
    normalized = text.strip().lower()
    if normalized in ("1", "true", "on", "yes"):
        return True
    if normalized in ("0", "false", "off", "no"):
        return False
    raise GWolvesError(f"Expected on/off or true/false, got {text!r}")


def _key_function_checksum(data: bytes) -> int:
    return (0x55 - (sum(data) & 0xFF)) & 0xFF


def _encode_key_function(action: str) -> bytes:
    try:
        cls, param = BUTTON_ACTIONS[action]
    except KeyError as exc:
        raise GWolvesError(f"Unknown button action {action!r}") from exc
    data = bytes((cls, (param >> 8) & 0xFF, param & 0xFF))
    return data + bytes((_key_function_checksum(data),))


def _decode_key_function(record: bytes) -> str:
    if len(record) < 4:
        return "Custom"
    cls = record[0]
    param = (record[1] << 8) | record[2]
    if record[3] != _key_function_checksum(record[:3]):
        return "Custom"
    for label, (expected_cls, expected_param) in BUTTON_ACTIONS.items():
        if cls == expected_cls and param == expected_param:
            return label
    return "Custom"


def _extract_payload(data: bytes) -> bytes | None:
    if len(data) == 17 and data[0] == REPORT_ID:
        payload = data[1:]
    elif len(data) == 16:
        payload = data
    else:
        return None
    if len(payload) != PAYLOAD_LENGTH:
        return None
    if ((REPORT_ID + sum(payload)) & 0xFF) != 0x55:
        return None
    return payload


def _candidate_devices() -> list[tuple[str, int]]:
    candidates: list[tuple[int, str, int]] = []
    for uevent_path in sorted(glob.glob("/sys/class/hidraw/hidraw*/device/uevent")):
        try:
            info = Path(uevent_path).read_text()
        except OSError:
            continue
        hid_id = next((line.split("=", 1)[1] for line in info.splitlines() if line.startswith("HID_ID=")), None)
        if not hid_id:
            continue
        parts = hid_id.split(":")
        if len(parts) != 3:
            continue
        try:
            vid = int(parts[1], 16)
            pid = int(parts[2], 16)
        except ValueError:
            continue
        if vid != VENDOR_ID or pid not in (RECEIVER_PID, WIRED_FENRIR_PID):
            continue
        hidraw_dir = Path(uevent_path).parent.parent
        device_path = f"/dev/{hidraw_dir.name}"
        descriptor = b""
        try:
            descriptor = (Path(uevent_path).parent / "report_descriptor").read_bytes()
        except OSError:
            pass
        # Prefer the vendor collection (usage page 0xff02, report ID 8).
        vendor_interface = b"\x06\x02\xff" in descriptor and b"\x85\x08" in descriptor
        candidates.append((0 if vendor_interface else 1, device_path, pid))
    candidates.sort()
    return [(path, pid) for _, path, pid in candidates]


def _drain(fd: int) -> None:
    for _ in range(8):
        ready, _, _ = select.select([fd], [], [], 0)
        if not ready:
            return
        try:
            os.read(fd, 64)
        except (BlockingIOError, OSError):
            return


def _write_frame(fd: int, payload: bytes) -> None:
    frame = bytes((REPORT_ID,)) + payload
    try:
        written = os.write(fd, frame)
    except OSError as exc:
        raise GWolvesError(f"Could not write HID report: {exc}") from exc
    if written != len(frame):
        raise GWolvesError(f"Short HID write ({written}/{len(frame)} bytes)")


def _read_response(fd: int, command: int, deadline: float) -> bytes | None:
    while True:
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            return None
        try:
            ready, _, _ = select.select([fd], [], [], remaining)
        except InterruptedError:
            continue
        if not ready:
            return None
        try:
            data = os.read(fd, 64)
        except BlockingIOError:
            continue
        except OSError as exc:
            raise GWolvesError(f"Could not read HID report: {exc}") from exc
        payload = _extract_payload(data)
        if payload is not None and payload[0] == command:
            return payload


def _transact(fd: int, payload: bytes, timeout: float = IO_TIMEOUT, attempts: int = RETRIES) -> bytes | None:
    command = payload[0]
    for attempt in range(attempts):
        _drain(fd)
        _write_frame(fd, payload)
        response = _read_response(fd, command, time.monotonic() + timeout)
        if response is not None:
            return response
        if attempt + 1 < attempts:
            time.sleep(RETRY_DELAY)
    return None


def _handshake(fd: int, timeout: float = HANDSHAKE_TIMEOUT, attempts: int = RETRIES) -> tuple[int, bool] | None:
    payload = bytearray(PAYLOAD_LENGTH)
    payload[0] = COMMAND_HANDSHAKE
    payload[4] = 8
    payload[5:9] = os.urandom(4)
    response = _transact(fd, _finalize(payload), timeout, attempts)
    if response is None or response[1] != 0:
        return None
    model_id = response[10] or 2
    return model_id, response[11] == 1


class GWolvesDevice:
    def __init__(self, fd: int, path: str, pid: int, wireless: bool, mid: int | None, model: str):
        self.fd = fd
        self.path = path
        self.pid = pid
        self.wireless = wireless
        self.mid = mid
        self.model = model

    @property
    def name(self) -> str:
        return f"G-Wolves {self.model}"

    def close(self) -> None:
        try:
            os.close(self.fd)
        except OSError:
            pass

    def __enter__(self) -> "GWolvesDevice":
        return self

    def __exit__(self, *_: object) -> None:
        self.close()

    def _read(self, address: int, length: int, *, timeout: float = IO_TIMEOUT, attempts: int = RETRIES, required: bool = True) -> bytes | None:
        response = _transact(self.fd, _read_payload(address, length), timeout, attempts)
        if response is None:
            if not required:
                return None
            raise GWolvesTimeout(
                f"Timed out reading 0x{address:04x} from the mouse. "
                "If it is wireless, move the mouse to wake it and retry."
            )
        if response[1] != 0 or response[2] != ((address >> 8) & 0xFF) or response[3] != (address & 0xFF) or response[4] != length:
            raise GWolvesError(f"Invalid read response for 0x{address:04x}")
        return bytes(response[5 : 5 + length])

    def _read_scalar(self, address: int, *, timeout: float = IO_TIMEOUT, attempts: int = RETRIES, required: bool = True) -> int | None:
        pair = self._read(address, 2, timeout=timeout, attempts=attempts, required=required)
        if pair is None:
            return None
        return _unpack_scalar(pair[0], pair[1])

    def _write(self, address: int, data: bytes, *, timeout: float = IO_TIMEOUT, attempts: int = RETRIES) -> None:
        response = _transact(self.fd, _write_payload(address, data), timeout, attempts)
        if response is None:
            raise GWolvesTimeout(
                f"Timed out writing 0x{address:04x} to the mouse. "
                "If it is wireless, move the mouse to wake it and retry."
            )
        if response[1] != 0:
            raise GWolvesError(f"The mouse rejected write 0x{address:04x} (status {response[1]})")

    def _write_scalar(self, address: int, value: int) -> None:
        self._write(address, bytes((value, (0x55 - value) & 0xFF)))
        confirmed = self._read_scalar(address)
        if confirmed != value:
            raise GWolvesError(f"The mouse did not retain value {value} at 0x{address:02x} (read back {confirmed})")

    def battery(self, *, timeout: float = IO_TIMEOUT, attempts: int = RETRIES) -> dict[str, Any] | None:
        response = _transact(self.fd, _simple_payload(COMMAND_BATTERY), timeout, attempts)
        if response is None or response[1] != 0:
            return None
        percent = response[5]
        if percent > 100:
            return None
        return {
            "percent": percent,
            "charging": response[6] == 1,
            "voltageMv": (response[7] << 8) | response[8],
        }

    def firmware(self, *, timeout: float = IO_TIMEOUT, attempts: int = RETRIES) -> str | None:
        response = _transact(self.fd, _simple_payload(COMMAND_FIRMWARE), timeout, attempts)
        if response is None or response[1] != 0:
            return None
        return f"v{response[5]}.{response[6]:02x}"

    def receiver_firmware(self, *, timeout: float = IO_TIMEOUT, attempts: int = RETRIES) -> str | None:
        response = _transact(self.fd, _simple_payload(COMMAND_DONGLE_FIRMWARE), timeout, attempts)
        if response is None or response[1] != 0:
            return None
        return f"{response[5]}.{response[6]:02x}"

    def _read_profile(self) -> bytearray:
        profile = bytearray(0xB7)
        for start, end in ((0x00, 0x2C), (0xA8, 0xB7)):
            address = start
            while address < end:
                length = min(MAX_CHUNK, end - address)
                data = self._read(address, length)
                if data is None:
                    raise GWolvesTimeout(f"Timed out reading profile at 0x{address:04x}")
                profile[address : address + length] = data
                address += length
        return profile

    def _button_table(self) -> bytearray:
        table = bytearray(len(BUTTON_NAMES) * 4)
        offset = 0
        while offset < len(table):
            length = min(MAX_CHUNK, len(table) - offset)
            data = self._read(ADDRESS["key_function"] + offset, length)
            if data is None:
                raise GWolvesTimeout("Timed out reading the button table")
            table[offset : offset + length] = data
            offset += length
        return table

    @staticmethod
    def _decode_profile(profile: bytearray) -> dict[str, Any]:
        def scalar(address: int) -> int | None:
            if address + 1 >= len(profile):
                return None
            return _unpack_scalar(profile[address], profile[address + 1])

        stage_count = scalar(ADDRESS["dpi_stage_count"])
        stage_count = min(max(stage_count if stage_count is not None else 1, 1), 8)
        active_stage = scalar(ADDRESS["active_dpi_stage"])
        active_stage = min(max(active_stage if active_stage is not None else 0, 0), stage_count - 1)
        stage_offset = ADDRESS["dpi_stages"] + active_stage * 4
        dpi = decode_dpi(profile[stage_offset : stage_offset + 4])
        polling_raw = scalar(ADDRESS["polling_rate"])
        polling_rate = POLLING_DECODE.get(polling_raw) if polling_raw is not None else None
        lod_raw = scalar(ADDRESS["lod"])
        sleep_raw = scalar(ADDRESS["sleep"])
        return {
            "dpi": dpi,
            "dpiStage": active_stage,
            "dpiStageCount": stage_count,
            "pollingRateHz": polling_rate,
            "lod": LOD_RAW_TO_LABEL.get(lod_raw) if lod_raw is not None else None,
            "motionSync": _bool_from_scalar(scalar(ADDRESS["motion_sync"])),
            "debounceMs": scalar(ADDRESS["debounce"]),
            "sleepSeconds": sleep_raw * 10 if sleep_raw else None,
            "angleSnapping": _bool_from_scalar(scalar(ADDRESS["angle_snapping"])),
            "rippleControl": _bool_from_scalar(scalar(ADDRESS["ripple_control"])),
            "performanceMode": _bool_from_scalar(scalar(ADDRESS["performance_mode"])),
        }

    @staticmethod
    def _decode_buttons(table: bytearray) -> dict[str, str]:
        mappings = {}
        for index, name in enumerate(BUTTON_NAMES):
            offset = index * 4
            mappings[name] = _decode_key_function(table[offset : offset + 4])
        return mappings

    def status(self) -> dict[str, Any]:
        result: dict[str, Any] = {
            "connected": True,
            "awake": True,
            "asleep": False,
            "name": self.name,
            "model": self.model,
            "wireless": self.wireless,
            "path": self.path,
            "mid": self.mid,
            "firmware": None,
            "receiverFirmware": None,
            "batteryPercent": None,
            "charging": None,
            "voltageMv": None,
            "dpi": None,
            "dpiStage": None,
            "dpiStageCount": None,
            "dpiMax": DPI_MAX,
            "dpiMin": DPI_MIN,
            "dpiStep": DPI_STEP,
            "pollingRateHz": None,
            "supportedPollingRates": SUPPORTED_POLLING_RATES,
            "lod": None,
            "lodOptions": list(LOD_LABEL_TO_RAW),
            "motionSync": None,
            "debounceMs": None,
            "debounceMax": DEBOUNCE_MAX,
            "sleepSeconds": None,
            "sleepOptions": [30, 60, 120, 300, 600],
            "angleSnapping": None,
            "rippleControl": None,
            "performanceMode": None,
            "buttonMappings": None,
            "buttonOptions": BUTTON_OPTIONS,
        }
        # The receiver answers the handshake while the wireless mouse sleeps.
        # Battery is the quickest mouse-side command, so use it as the wake probe.
        battery = self.battery(timeout=WAKE_TIMEOUT, attempts=1)
        if battery is None:
            probe = self._read(ADDRESS["polling_rate"], 2, timeout=WAKE_TIMEOUT, attempts=1, required=False)
            if probe is None:
                result["awake"] = False
                result["asleep"] = True
                result["error"] = "Mouse is asleep or offline; move it to wake it."
                return result
        else:
            result["batteryPercent"] = battery["percent"]
            result["charging"] = battery["charging"]
            result["voltageMv"] = battery["voltageMv"]

        result["firmware"] = self.firmware(timeout=0.35, attempts=RETRIES)
        result["receiverFirmware"] = self.receiver_firmware(timeout=0.35, attempts=RETRIES)
        try:
            profile = self._read_profile()
            result.update(self._decode_profile(profile))
        except GWolvesError as exc:
            result["error"] = str(exc)
            return result
        try:
            result["buttonMappings"] = self._decode_buttons(self._button_table())
        except GWolvesError:
            pass
        return result

    def set_dpi(self, value: int) -> int:
        encoded = encode_dpi(value)
        stage_count = self._read_scalar(ADDRESS["dpi_stage_count"])
        active_stage = self._read_scalar(ADDRESS["active_dpi_stage"])
        stage_count = min(max(stage_count if stage_count is not None else 1, 1), 8)
        active_stage = min(max(active_stage if active_stage is not None else 0, 0), stage_count - 1)
        address = ADDRESS["dpi_stages"] + active_stage * 4
        self._write(address, encoded)
        confirmed = decode_dpi(self._read(address, 4) or b"")
        if confirmed != value:
            raise GWolvesError(f"The mouse kept {confirmed} DPI instead of {value} DPI")
        return value

    def set_polling_rate(self, rate: int) -> int:
        raw = encode_polling_rate(rate)
        self._write_scalar(ADDRESS["polling_rate"], raw)
        confirmed_raw = self._read_scalar(ADDRESS["polling_rate"])
        confirmed = POLLING_DECODE.get(confirmed_raw) if confirmed_raw is not None else None
        if confirmed != rate:
            hint = " The wireless mouse must be awake and active; move it and retry." if self.wireless else ""
            raise GWolvesError(f"The mouse kept {confirmed} Hz instead of {rate} Hz.{hint}")
        return confirmed

    def set_lod(self, label: str) -> str:
        normalized = label.strip().title()
        raw = LOD_LABEL_TO_RAW.get(normalized)
        if raw is None:
            raise GWolvesError(f"Lift-off distance must be one of {', '.join(LOD_LABEL_TO_RAW)}")
        self._write_scalar(ADDRESS["lod"], raw)
        confirmed_raw = self._read_scalar(ADDRESS["lod"])
        confirmed = LOD_RAW_TO_LABEL.get(confirmed_raw) if confirmed_raw is not None else None
        if confirmed != normalized:
            raise GWolvesError(f"The mouse kept {confirmed or 'unknown'} lift-off distance instead of {normalized}")
        return confirmed

    def _set_toggle(self, key: str, address: int, value: str) -> bool:
        enabled = _parse_bool(value)
        self._write_scalar(address, 1 if enabled else 0)
        confirmed = self._read_scalar(address)
        if confirmed is None or (confirmed != 0) != enabled:
            raise GWolvesError(f"The mouse did not retain {key} = {'on' if enabled else 'off'}")
        return enabled

    def set_motion_sync(self, value: str) -> bool:
        return self._set_toggle("motion sync", ADDRESS["motion_sync"], value)

    def set_angle_snapping(self, value: str) -> bool:
        return self._set_toggle("angle snapping", ADDRESS["angle_snapping"], value)

    def set_ripple_control(self, value: str) -> bool:
        return self._set_toggle("ripple control", ADDRESS["ripple_control"], value)

    def set_performance_mode(self, value: str) -> bool:
        return self._set_toggle("performance mode", ADDRESS["performance_mode"], value)

    def set_debounce(self, value: int) -> int:
        if not 0 <= value <= DEBOUNCE_MAX:
            raise GWolvesError(f"Debounce must be 0-{DEBOUNCE_MAX} ms")
        self._write_scalar(ADDRESS["debounce"], value)
        confirmed = self._read_scalar(ADDRESS["debounce"])
        if confirmed != value:
            raise GWolvesError(f"The mouse kept {confirmed} ms debounce instead of {value} ms")
        return value

    def set_sleep(self, seconds: int) -> int:
        if seconds < SLEEP_MIN_SECONDS or seconds > SLEEP_MAX_SECONDS or seconds % 10 != 0:
            raise GWolvesError(f"Sleep timeout must be {SLEEP_MIN_SECONDS}-{SLEEP_MAX_SECONDS} seconds in 10-second steps")
        raw = seconds // 10
        self._write_scalar(ADDRESS["sleep"], raw)
        confirmed = self._read_scalar(ADDRESS["sleep"])
        if confirmed != raw:
            raise GWolvesError(f"The mouse kept {confirmed} instead of {raw} for sleep timeout")
        return confirmed * 10

    def set_button(self, button: str, action: str) -> str:
        if button not in BUTTON_NAMES:
            raise GWolvesError(f"Button must be one of {', '.join(BUTTON_NAMES)}")
        if action not in BUTTON_ACTIONS:
            raise GWolvesError(f"Action must be one of {', '.join(BUTTON_OPTIONS)}")
        table = self._button_table()
        index = BUTTON_NAMES.index(button)
        offset = index * 4
        current = _decode_key_function(table[offset : offset + 4])
        if current == action:
            return action
        payload = _encode_key_function(action)
        updated = bytearray(table)
        updated[offset : offset + 4] = payload
        has_left_click = any(
            _decode_key_function(updated[i * 4 : i * 4 + 4]) == "Left Click"
            for i in range(len(BUTTON_NAMES))
        )
        if not has_left_click:
            raise GWolvesError("Keep at least one button assigned to Left Click")
        self._write(ADDRESS["key_function"] + offset, payload)
        confirmed = _decode_key_function(self._read(ADDRESS["key_function"] + offset, 4) or b"")
        if confirmed != action:
            raise GWolvesError(f"The mouse kept {confirmed} on {button} instead of {action}")
        return confirmed


def open_device() -> GWolvesDevice:
    candidates = _candidate_devices()
    if not candidates:
        raise GWolvesError("No G-Wolves receiver or supported mouse found")
    permission_errors: list[str] = []
    for path, pid in candidates:
        try:
            fd = os.open(path, os.O_RDWR | os.O_NONBLOCK | os.O_CLOEXEC)
        except PermissionError:
            permission_errors.append(path)
            continue
        except OSError as exc:
            raise GWolvesError(f"Could not open {path}: {exc}") from exc
        try:
            if pid == RECEIVER_PID:
                handshake = _handshake(fd)
                if handshake is None:
                    os.close(fd)
                    continue
                mid, _four_k = handshake
                return GWolvesDevice(fd, path, pid, True, mid, MODEL_BY_MID.get(mid, "8K receiver"))
            model = MODEL_BY_PID.get(pid, "mouse")
            return GWolvesDevice(fd, path, pid, False, None, model)
        except Exception:
            try:
                os.close(fd)
            except OSError:
                pass
            raise
    if permission_errors:
        raise GWolvesError(
            "Permission denied opening G-Wolves HID device "
            + ", ".join(permission_errors)
            + ". Add a udev uaccess rule for vendor 33e4."
        )
    raise GWolvesError("G-Wolves receiver did not answer the handshake")


def _print_status(status: dict[str, Any], as_json: bool) -> None:
    if as_json:
        print(json.dumps(status))
        return
    if not status.get("connected"):
        print(f"gwolves: {status.get('error', 'device unavailable')}", file=sys.stderr)
        return
    print(status["name"])
    if status.get("asleep"):
        print("  asleep — move the mouse to wake it")
        return
    fields = (
        ("battery", f"{status['batteryPercent']}%" if status.get("batteryPercent") is not None else "—"),
        ("dpi", status.get("dpi")),
        ("polling", f"{status['pollingRateHz']} Hz" if status.get("pollingRateHz") else "—"),
        ("lod", status.get("lod")),
        ("motion sync", status.get("motionSync")),
        ("debounce", f"{status['debounceMs']} ms" if status.get("debounceMs") is not None else "—"),
        ("sleep", f"{status['sleepSeconds']} s" if status.get("sleepSeconds") else "—"),
        ("angle snap", status.get("angleSnapping")),
        ("ripple", status.get("rippleControl")),
        ("performance", status.get("performanceMode")),
    )
    for label, value in fields:
        print(f"  {label}: {value}")


def main(argv: list[str] | None = None) -> int:
    args_in = list(sys.argv[1:] if argv is None else argv)
    json_mode = "--json" in args_in
    args_in = [arg for arg in args_in if arg != "--json"]
    parser = argparse.ArgumentParser(prog="gwolves")
    subparsers = parser.add_subparsers(dest="command", required=True)
    subparsers.add_parser("status")
    set_parser = subparsers.add_parser("set")
    set_parser.add_argument("key")
    set_parser.add_argument("value")
    button_parser = subparsers.add_parser("button")
    button_parser.add_argument("button")
    button_parser.add_argument("action")
    args = parser.parse_args(args_in)

    try:
        if args.command == "status":
            try:
                device = open_device()
            except GWolvesError as exc:
                status = {"connected": False, "error": str(exc)}
                _print_status(status, json_mode)
                return 0
            try:
                status = device.status()
            finally:
                device.close()
            _print_status(status, json_mode)
            return 0

        with open_device() as device:
            if args.command == "set":
                key = args.key.strip().lower()
                value_text = args.value.strip()
                if key == "dpi":
                    try:
                        value: Any = int(value_text)
                    except ValueError as exc:
                        raise GWolvesError("DPI must be an integer") from exc
                    value = device.set_dpi(value)
                elif key in ("polling-rate", "polling"):
                    try:
                        rate = int(value_text)
                    except ValueError as exc:
                        raise GWolvesError("Polling rate must be an integer") from exc
                    value = device.set_polling_rate(rate)
                elif key == "lod":
                    value = device.set_lod(value_text)
                elif key == "motion-sync":
                    value = device.set_motion_sync(value_text)
                elif key == "angle-snapping":
                    value = device.set_angle_snapping(value_text)
                elif key == "ripple-control":
                    value = device.set_ripple_control(value_text)
                elif key == "performance-mode":
                    value = device.set_performance_mode(value_text)
                elif key == "debounce":
                    try:
                        debounce = int(value_text)
                    except ValueError as exc:
                        raise GWolvesError("Debounce must be an integer in ms") from exc
                    value = device.set_debounce(debounce)
                elif key == "sleep":
                    try:
                        seconds = int(value_text.lower().removesuffix("s"))
                    except ValueError as exc:
                        raise GWolvesError("Sleep timeout must be an integer in seconds") from exc
                    value = device.set_sleep(seconds)
                else:
                    raise GWolvesError(f"Unknown setting {args.key!r}")
                if json_mode:
                    print(json.dumps({"ok": True, "key": key, "value": value}))
                else:
                    print(f"{key} = {value}")
                return 0

            if args.command == "button":
                value = device.set_button(args.button, args.action)
                if json_mode:
                    print(json.dumps({"ok": True, "button": args.button, "action": value}))
                else:
                    print(f"{args.button} = {value}")
                return 0
    except GWolvesError as exc:
        if json_mode:
            print(json.dumps({"ok": False, "error": str(exc)}))
        else:
            print(f"gwolves: {exc}", file=sys.stderr)
        return 1
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
