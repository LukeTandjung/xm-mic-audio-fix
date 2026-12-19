use std::collections::BTreeMap;
use std::time::Duration;

use serde::Serialize;

use crate::core::{
    button_options, decode_buttons, decode_dpi, decode_key_function, decode_polling_rate,
    decode_profile, encode_dpi, encode_key_function, encode_polling_rate, finalize_payload,
    lod_options, parse_bool, read_payload, simple_payload, unpack_scalar, write_payload,
    ButtonMappings, GWolvesError, LodLevel, ADDRESS_ACTIVE_DPI_STAGE, ADDRESS_ANGLE_SNAPPING,
    ADDRESS_DEBOUNCE, ADDRESS_DPI_STAGES, ADDRESS_DPI_STAGE_COUNT, ADDRESS_KEY_FUNCTION,
    ADDRESS_LOD, ADDRESS_MOTION_SYNC, ADDRESS_PERFORMANCE_MODE, ADDRESS_POLLING_RATE,
    ADDRESS_RIPPLE_CONTROL, ADDRESS_SLEEP, BUTTON_NAMES, COMMAND_BATTERY, COMMAND_DONGLE_FIRMWARE,
    COMMAND_FIRMWARE, COMMAND_HANDSHAKE, DEBOUNCE_MAX, DPI_MAX, DPI_MIN, DPI_STEP,
    FIRMWARE_TIMEOUT, HANDSHAKE_TIMEOUT, IO_TIMEOUT, MAX_CHUNK, PAYLOAD_LENGTH, POLLING_RATES,
    RETRIES, SLEEP_MAX_SECONDS, SLEEP_MIN_SECONDS, SLEEP_OPTIONS, WAKE_TIMEOUT,
};
use crate::ports::HidTransport;

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct Status {
    pub connected: bool,
    pub awake: bool,
    pub asleep: bool,
    pub name: String,
    pub model: String,
    pub wireless: bool,
    pub path: String,
    pub mid: Option<u8>,
    pub firmware: Option<String>,
    pub receiver_firmware: Option<String>,
    pub battery_percent: Option<u8>,
    pub charging: Option<bool>,
    pub voltage_mv: Option<u16>,
    pub dpi: Option<u32>,
    pub dpi_stage: Option<u8>,
    pub dpi_stage_count: Option<u8>,
    pub dpi_max: u32,
    pub dpi_min: u32,
    pub dpi_step: u32,
    pub polling_rate_hz: Option<u32>,
    pub supported_polling_rates: Vec<u32>,
    pub lod: Option<String>,
    pub lod_options: Vec<String>,
    pub motion_sync: Option<bool>,
    pub debounce_ms: Option<u8>,
    pub debounce_max: u8,
    pub sleep_seconds: Option<u16>,
    pub sleep_options: Vec<u16>,
    pub angle_snapping: Option<bool>,
    pub ripple_control: Option<bool>,
    pub performance_mode: Option<bool>,
    pub button_mappings: Option<BTreeMap<String, String>>,
    pub button_options: Vec<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub error: Option<String>,
}

struct Battery {
    percent: u8,
    charging: bool,
    voltage_mv: u16,
}

pub struct GWolvesDevice<T: HidTransport> {
    transport: T,
    path: String,
    wireless: bool,
    mid: Option<u8>,
    model: String,
}

/// Handshake with the shared receiver and return `(model_id, is_4k)`.
pub(crate) fn handshake<T: HidTransport>(
    transport: &mut T,
    nonce: [u8; 4],
) -> Result<Option<(u8, bool)>, GWolvesError> {
    let mut payload = [0u8; PAYLOAD_LENGTH];
    payload[0] = COMMAND_HANDSHAKE;
    payload[4] = 8;
    payload[5..9].copy_from_slice(&nonce);
    let response = transport
        .transact(finalize_payload(payload), HANDSHAKE_TIMEOUT, RETRIES)
        .map_err(|error| GWolvesError::Transport(error.to_string()))?;
    let Some(response) = response else {
        return Ok(None);
    };
    if response[1] != 0 {
        return Ok(None);
    }
    let model_id = if response[10] == 0 { 2 } else { response[10] };
    Ok(Some((model_id, response[11] == 1)))
}

impl<T: HidTransport> GWolvesDevice<T> {
    pub fn new(transport: T, path: String, wireless: bool, mid: Option<u8>, model: String) -> Self {
        Self {
            transport,
            path,
            wireless,
            mid,
            model,
        }
    }

    pub fn name(&self) -> String {
        format!("G-Wolves {}", self.model)
    }

    fn transact(
        &mut self,
        payload: [u8; PAYLOAD_LENGTH],
        timeout: Duration,
        attempts: u8,
    ) -> Result<Option<[u8; PAYLOAD_LENGTH]>, GWolvesError> {
        self.transport
            .transact(payload, timeout, attempts)
            .map_err(|error| GWolvesError::Transport(error.to_string()))
    }

    fn read_with(
        &mut self,
        address: u16,
        length: usize,
        timeout: Duration,
        attempts: u8,
        required: bool,
    ) -> Result<Option<Vec<u8>>, GWolvesError> {
        let payload = read_payload(address, length)?;
        let response = self.transact(payload, timeout, attempts)?;
        let Some(response) = response else {
            if !required {
                return Ok(None);
            }
            return Err(GWolvesError::Timeout(format!(
                "Timed out reading 0x{address:04x} from the mouse. If it is wireless, move the mouse to wake it and retry."
            )));
        };
        if response[1] != 0
            || response[2] != (address >> 8) as u8
            || response[3] != address as u8
            || response[4] != length as u8
        {
            return Err(GWolvesError::Protocol(format!(
                "Invalid read response for 0x{address:04x}"
            )));
        }
        Ok(Some(response[5..5 + length].to_vec()))
    }

    fn read(&mut self, address: u16, length: usize) -> Result<Option<Vec<u8>>, GWolvesError> {
        self.read_with(address, length, IO_TIMEOUT, RETRIES, true)
    }

    fn read_scalar_with(
        &mut self,
        address: u16,
        timeout: Duration,
        attempts: u8,
        required: bool,
    ) -> Result<Option<u8>, GWolvesError> {
        let pair = self.read_with(address, 2, timeout, attempts, required)?;
        Ok(pair.and_then(|bytes| unpack_scalar(bytes[0], bytes[1])))
    }

    fn read_scalar(&mut self, address: u16) -> Result<Option<u8>, GWolvesError> {
        self.read_scalar_with(address, IO_TIMEOUT, RETRIES, true)
    }

    fn write_with(
        &mut self,
        address: u16,
        data: &[u8],
        timeout: Duration,
        attempts: u8,
    ) -> Result<(), GWolvesError> {
        let payload = write_payload(address, data)?;
        let response = self.transact(payload, timeout, attempts)?;
        let Some(response) = response else {
            return Err(GWolvesError::Timeout(format!(
                "Timed out writing 0x{address:04x} to the mouse. If it is wireless, move the mouse to wake it and retry."
            )));
        };
        if response[1] != 0 {
            return Err(GWolvesError::Device(format!(
                "The mouse rejected write 0x{address:04x} (status {})",
                response[1]
            )));
        }
        Ok(())
    }

    fn write(&mut self, address: u16, data: &[u8]) -> Result<(), GWolvesError> {
        self.write_with(address, data, IO_TIMEOUT, RETRIES)
    }

    fn write_scalar(&mut self, address: u16, value: u8) -> Result<(), GWolvesError> {
        self.write(address, &[value, 0x55u8.wrapping_sub(value)])?;
        let confirmed = self.read_scalar(address)?;
        if confirmed != Some(value) {
            return Err(GWolvesError::Device(format!(
                "The mouse did not retain value {value} at 0x{address:02x} (read back {})",
                format_option(confirmed)
            )));
        }
        Ok(())
    }

    fn battery_with(
        &mut self,
        timeout: Duration,
        attempts: u8,
    ) -> Result<Option<Battery>, GWolvesError> {
        let response = self.transact(simple_payload(COMMAND_BATTERY), timeout, attempts)?;
        let Some(response) = response else {
            return Ok(None);
        };
        if response[1] != 0 {
            return Ok(None);
        }
        let percent = response[5];
        if percent > 100 {
            return Ok(None);
        }
        Ok(Some(Battery {
            percent,
            charging: response[6] == 1,
            voltage_mv: (u16::from(response[7]) << 8) | u16::from(response[8]),
        }))
    }

    fn firmware_with(
        &mut self,
        timeout: Duration,
        attempts: u8,
    ) -> Result<Option<String>, GWolvesError> {
        let response = self.transact(simple_payload(COMMAND_FIRMWARE), timeout, attempts)?;
        let Some(response) = response else {
            return Ok(None);
        };
        if response[1] != 0 {
            return Ok(None);
        }
        Ok(Some(format!("v{}.{:02x}", response[5], response[6])))
    }

    fn receiver_firmware_with(
        &mut self,
        timeout: Duration,
        attempts: u8,
    ) -> Result<Option<String>, GWolvesError> {
        let response = self.transact(simple_payload(COMMAND_DONGLE_FIRMWARE), timeout, attempts)?;
        let Some(response) = response else {
            return Ok(None);
        };
        if response[1] != 0 {
            return Ok(None);
        }
        Ok(Some(format!("{}.{:02x}", response[5], response[6])))
    }

    fn read_profile(&mut self) -> Result<Vec<u8>, GWolvesError> {
        let mut profile = vec![0u8; 0xB7];
        for (start, end) in [(0x00usize, 0x2Cusize), (0xA8, 0xB7)] {
            let mut address = start;
            while address < end {
                let length = MAX_CHUNK.min(end - address);
                let data = self.read(address as u16, length)?;
                let Some(data) = data else {
                    return Err(GWolvesError::Timeout(format!(
                        "Timed out reading profile at 0x{address:04x}"
                    )));
                };
                profile[address..address + length].copy_from_slice(&data);
                address += length;
            }
        }
        Ok(profile)
    }

    fn button_table(&mut self) -> Result<[u8; 20], GWolvesError> {
        let mut table = [0u8; 20];
        let mut offset = 0;
        while offset < table.len() {
            let length = MAX_CHUNK.min(table.len() - offset);
            let address = ADDRESS_KEY_FUNCTION + offset as u16;
            let data = self.read(address, length)?;
            let Some(data) = data else {
                return Err(GWolvesError::Timeout(
                    "Timed out reading the button table".into(),
                ));
            };
            table[offset..offset + length].copy_from_slice(&data);
            offset += length;
        }
        Ok(table)
    }

    pub fn status(&mut self) -> Result<Status, GWolvesError> {
        let mut result = Status {
            connected: true,
            awake: true,
            asleep: false,
            name: self.name(),
            model: self.model.clone(),
            wireless: self.wireless,
            path: self.path.clone(),
            mid: self.mid,
            firmware: None,
            receiver_firmware: None,
            battery_percent: None,
            charging: None,
            voltage_mv: None,
            dpi: None,
            dpi_stage: None,
            dpi_stage_count: None,
            dpi_max: DPI_MAX,
            dpi_min: DPI_MIN,
            dpi_step: DPI_STEP,
            polling_rate_hz: None,
            supported_polling_rates: POLLING_RATES.to_vec(),
            lod: None,
            lod_options: lod_options().into_iter().map(str::to_string).collect(),
            motion_sync: None,
            debounce_ms: None,
            debounce_max: DEBOUNCE_MAX,
            sleep_seconds: None,
            sleep_options: SLEEP_OPTIONS.to_vec(),
            angle_snapping: None,
            ripple_control: None,
            performance_mode: None,
            button_mappings: None,
            button_options: button_options().into_iter().map(str::to_string).collect(),
            error: None,
        };

        // The receiver answers the handshake while the wireless mouse sleeps.
        // Battery is the quickest mouse-side command, so use it as the wake probe.
        let battery = self.battery_with(WAKE_TIMEOUT, 1)?;
        match battery {
            Some(battery) => {
                result.battery_percent = Some(battery.percent);
                result.charging = Some(battery.charging);
                result.voltage_mv = Some(battery.voltage_mv);
            }
            None => {
                let probe = self.read_with(ADDRESS_POLLING_RATE, 2, WAKE_TIMEOUT, 1, false)?;
                if probe.is_none() {
                    result.awake = false;
                    result.asleep = true;
                    result.error = Some("Mouse is asleep or offline; move it to wake it.".into());
                    return Ok(result);
                }
            }
        }

        result.firmware = self.firmware_with(FIRMWARE_TIMEOUT, RETRIES)?;
        result.receiver_firmware = self.receiver_firmware_with(FIRMWARE_TIMEOUT, RETRIES)?;

        match self.read_profile() {
            Ok(profile) => {
                let decoded = decode_profile(&profile);
                result.dpi = decoded.dpi;
                result.dpi_stage = Some(decoded.dpi_stage);
                result.dpi_stage_count = Some(decoded.dpi_stage_count);
                result.polling_rate_hz = decoded.polling_rate_hz;
                result.lod = decoded.lod.map(|lod| lod.label().to_string());
                result.motion_sync = decoded.motion_sync;
                result.debounce_ms = decoded.debounce_ms;
                result.sleep_seconds = decoded.sleep_seconds;
                result.angle_snapping = decoded.angle_snapping;
                result.ripple_control = decoded.ripple_control;
                result.performance_mode = decoded.performance_mode;
            }
            Err(error) => {
                result.error = Some(error.to_string());
                return Ok(result);
            }
        }

        if let Ok(table) = self.button_table() {
            let mappings = decode_buttons(&table);
            result.button_mappings = Some(button_mappings_map(&mappings));
        }

        Ok(result)
    }

    pub fn set_dpi(&mut self, value: i64) -> Result<u32, GWolvesError> {
        let encoded = encode_dpi(value)?;
        let stage_count = self
            .read_scalar(ADDRESS_DPI_STAGE_COUNT)?
            .unwrap_or(1)
            .clamp(1, 8);
        let active_stage = self
            .read_scalar(ADDRESS_ACTIVE_DPI_STAGE)?
            .unwrap_or(0)
            .min(stage_count - 1);
        let address = ADDRESS_DPI_STAGES + u16::from(active_stage) * 4;
        self.write(address, &encoded)?;
        let confirmed = match self.read(address, 4)? {
            Some(bytes) => decode_dpi(&bytes),
            None => None,
        };
        let expected = value as u32;
        if confirmed != Some(expected) {
            return Err(GWolvesError::Device(format!(
                "The mouse kept {} DPI instead of {value} DPI",
                format_option(confirmed)
            )));
        }
        Ok(expected)
    }

    pub fn set_polling_rate(&mut self, rate: i64) -> Result<u32, GWolvesError> {
        let raw = encode_polling_rate(rate)?;
        self.write_scalar(ADDRESS_POLLING_RATE, raw)?;
        let confirmed_raw = self.read_scalar(ADDRESS_POLLING_RATE)?;
        let confirmed = confirmed_raw.and_then(decode_polling_rate);
        let expected = rate as u32;
        if confirmed != Some(expected) {
            let hint = if self.wireless {
                " The wireless mouse must be awake and active; move it and retry."
            } else {
                ""
            };
            return Err(GWolvesError::Device(format!(
                "The mouse kept {} Hz instead of {rate} Hz.{hint}",
                format_option(confirmed)
            )));
        }
        Ok(expected)
    }

    pub fn set_lod(&mut self, label: &str) -> Result<String, GWolvesError> {
        let level = LodLevel::parse(label).ok_or_else(|| {
            GWolvesError::Validation("Lift-off distance must be one of Low, Medium, High".into())
        })?;
        self.write_scalar(ADDRESS_LOD, level.raw())?;
        let confirmed_raw = self.read_scalar(ADDRESS_LOD)?;
        let confirmed = confirmed_raw.and_then(LodLevel::from_raw);
        if confirmed != Some(level) {
            let kept = confirmed.map(LodLevel::label).unwrap_or("unknown");
            return Err(GWolvesError::Device(format!(
                "The mouse kept {kept} lift-off distance instead of {}",
                level.label()
            )));
        }
        Ok(level.label().to_string())
    }

    fn set_toggle(&mut self, key: &str, address: u16, value: &str) -> Result<bool, GWolvesError> {
        let enabled = parse_bool(value)?;
        self.write_scalar(address, u8::from(enabled))?;
        let confirmed = self.read_scalar(address)?;
        if confirmed.map(|scalar| scalar != 0) != Some(enabled) {
            return Err(GWolvesError::Device(format!(
                "The mouse did not retain {key} = {}",
                if enabled { "on" } else { "off" }
            )));
        }
        Ok(enabled)
    }

    pub fn set_motion_sync(&mut self, value: &str) -> Result<bool, GWolvesError> {
        self.set_toggle("motion sync", ADDRESS_MOTION_SYNC, value)
    }

    pub fn set_angle_snapping(&mut self, value: &str) -> Result<bool, GWolvesError> {
        self.set_toggle("angle snapping", ADDRESS_ANGLE_SNAPPING, value)
    }

    pub fn set_ripple_control(&mut self, value: &str) -> Result<bool, GWolvesError> {
        self.set_toggle("ripple control", ADDRESS_RIPPLE_CONTROL, value)
    }

    pub fn set_performance_mode(&mut self, value: &str) -> Result<bool, GWolvesError> {
        self.set_toggle("performance mode", ADDRESS_PERFORMANCE_MODE, value)
    }

    pub fn set_debounce(&mut self, value: i64) -> Result<u8, GWolvesError> {
        if !(0..=i64::from(DEBOUNCE_MAX)).contains(&value) {
            return Err(GWolvesError::Validation(format!(
                "Debounce must be 0-{DEBOUNCE_MAX} ms"
            )));
        }
        let value = value as u8;
        self.write_scalar(ADDRESS_DEBOUNCE, value)?;
        let confirmed = self.read_scalar(ADDRESS_DEBOUNCE)?;
        if confirmed != Some(value) {
            return Err(GWolvesError::Device(format!(
                "The mouse kept {} ms debounce instead of {value} ms",
                format_option(confirmed)
            )));
        }
        Ok(value)
    }

    pub fn set_sleep(&mut self, seconds: i64) -> Result<u16, GWolvesError> {
        if !(i64::from(SLEEP_MIN_SECONDS)..=i64::from(SLEEP_MAX_SECONDS)).contains(&seconds)
            || seconds % 10 != 0
        {
            return Err(GWolvesError::Validation(format!(
                "Sleep timeout must be {SLEEP_MIN_SECONDS}-{SLEEP_MAX_SECONDS} seconds in 10-second steps"
            )));
        }
        let raw = (seconds / 10) as u8;
        self.write_scalar(ADDRESS_SLEEP, raw)?;
        let confirmed = self.read_scalar(ADDRESS_SLEEP)?;
        if confirmed != Some(raw) {
            return Err(GWolvesError::Device(format!(
                "The mouse kept {} instead of {raw} for sleep timeout",
                format_option(confirmed)
            )));
        }
        Ok(u16::from(raw) * 10)
    }

    pub fn set_button(&mut self, button: &str, action: &str) -> Result<String, GWolvesError> {
        let index = BUTTON_NAMES
            .iter()
            .position(|name| *name == button)
            .ok_or_else(|| {
                GWolvesError::Validation(format!(
                    "Button must be one of {}",
                    BUTTON_NAMES.join(", ")
                ))
            })?;
        if crate::core::ButtonAction::from_label(action).is_none() {
            return Err(GWolvesError::Validation(format!(
                "Action must be one of {}",
                button_options().join(", ")
            )));
        }
        let mut table = self.button_table()?;
        let offset = index * 4;
        let current = decode_key_function(&table[offset..offset + 4]);
        if current == action {
            return Ok(action.to_string());
        }
        let payload = encode_key_function(action)?;
        table[offset..offset + 4].copy_from_slice(&payload);
        let has_left_click = (0..BUTTON_NAMES.len()).any(|button_index| {
            let start = button_index * 4;
            decode_key_function(&table[start..start + 4]) == "Left Click"
        });
        if !has_left_click {
            return Err(GWolvesError::Validation(
                "Keep at least one button assigned to Left Click".into(),
            ));
        }
        self.write(ADDRESS_KEY_FUNCTION + offset as u16, &payload)?;
        let confirmed = match self.read(ADDRESS_KEY_FUNCTION + offset as u16, 4)? {
            Some(bytes) => decode_key_function(&bytes),
            None => decode_key_function(&[]),
        };
        if confirmed != action {
            return Err(GWolvesError::Device(format!(
                "The mouse kept {confirmed} on {button} instead of {action}"
            )));
        }
        Ok(confirmed)
    }
}

fn format_option<T: ToString>(value: Option<T>) -> String {
    value
        .map(|inner| inner.to_string())
        .unwrap_or_else(|| "None".into())
}

fn button_mappings_map(mappings: &ButtonMappings) -> BTreeMap<String, String> {
    mappings
        .entries()
        .into_iter()
        .map(|(name, action)| (name.to_string(), action.to_string()))
        .collect()
}
