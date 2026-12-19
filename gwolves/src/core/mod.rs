//! Pure G-Wolves XVI:0 protocol codecs, constants, and profile/button decoding.
//!
//! Protocol details come from OpenMouse's `@openmouse/protocol/gwolves` codec
//! and G-Wolves' own web driver.

use std::fmt;
use std::time::Duration;

pub const REPORT_ID: u8 = 0x08;
pub const PAYLOAD_LENGTH: usize = 16;
pub const MAX_CHUNK: usize = 10;

pub const COMMAND_HANDSHAKE: u8 = 0x01;
pub const COMMAND_BATTERY: u8 = 0x04;
pub const COMMAND_WRITE: u8 = 0x07;
pub const COMMAND_READ: u8 = 0x08;
pub const COMMAND_FIRMWARE: u8 = 0x12;
pub const COMMAND_DONGLE_FIRMWARE: u8 = 0x1D;

pub const ADDRESS_POLLING_RATE: u16 = 0x00;
pub const ADDRESS_DPI_STAGE_COUNT: u16 = 0x02;
pub const ADDRESS_ACTIVE_DPI_STAGE: u16 = 0x04;
pub const ADDRESS_LOD: u16 = 0x0A;
pub const ADDRESS_DPI_STAGES: u16 = 0x0C;
pub const ADDRESS_DEBOUNCE: u16 = 0xA9;
pub const ADDRESS_MOTION_SYNC: u16 = 0xAB;
pub const ADDRESS_SLEEP: u16 = 0xAD;
pub const ADDRESS_ANGLE_SNAPPING: u16 = 0xAF;
pub const ADDRESS_RIPPLE_CONTROL: u16 = 0xB1;
pub const ADDRESS_PERFORMANCE_MODE: u16 = 0xB5;
pub const ADDRESS_KEY_FUNCTION: u16 = 0x60;

pub const VENDOR_ID: u16 = 0x33E4;
pub const RECEIVER_PID: u16 = 0x3854;
pub const WIRED_FENRIR_PID: u16 = 0x3619;

pub const POLLING_RATES: [u32; 7] = [125, 250, 500, 1000, 2000, 4000, 8000];
pub const DPI_STEP: u32 = 50;
pub const DPI_MIN: u32 = 50;
pub const DPI_MAX: u32 = 26_000;
pub const DEBOUNCE_MAX: u8 = 30;
pub const SLEEP_MIN_SECONDS: u16 = 10;
pub const SLEEP_MAX_SECONDS: u16 = 600;
pub const SLEEP_OPTIONS: [u16; 5] = [30, 60, 120, 300, 600];

pub const BUTTON_NAMES: [&str; 5] = ["Left", "Right", "Middle", "Back", "Forward"];

pub const HANDSHAKE_TIMEOUT: Duration = Duration::from_millis(450);
pub const IO_TIMEOUT: Duration = Duration::from_millis(450);
pub const WAKE_TIMEOUT: Duration = Duration::from_millis(250);
pub const FIRMWARE_TIMEOUT: Duration = Duration::from_millis(350);
pub const RETRIES: u8 = 2;
pub const RETRY_DELAY: Duration = Duration::from_millis(50);

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum GWolvesError {
    Validation(String),
    Timeout(String),
    Protocol(String),
    Device(String),
    Transport(String),
}

impl fmt::Display for GWolvesError {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Validation(message)
            | Self::Timeout(message)
            | Self::Protocol(message)
            | Self::Device(message)
            | Self::Transport(message) => formatter.write_str(message),
        }
    }
}

impl std::error::Error for GWolvesError {}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum LodLevel {
    Low,
    Medium,
    High,
}

impl LodLevel {
    pub const ALL: [Self; 3] = [Self::Low, Self::Medium, Self::High];

    pub fn label(self) -> &'static str {
        match self {
            Self::Low => "Low",
            Self::Medium => "Medium",
            Self::High => "High",
        }
    }

    pub fn raw(self) -> u8 {
        match self {
            Self::Low => 3,
            Self::Medium => 1,
            Self::High => 2,
        }
    }

    pub fn from_raw(raw: u8) -> Option<Self> {
        match raw {
            3 => Some(Self::Low),
            1 => Some(Self::Medium),
            2 => Some(Self::High),
            _ => None,
        }
    }

    pub fn parse(text: &str) -> Option<Self> {
        match text.trim().to_ascii_lowercase().as_str() {
            "low" => Some(Self::Low),
            "medium" => Some(Self::Medium),
            "high" => Some(Self::High),
            _ => None,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ButtonAction {
    LeftClick,
    RightClick,
    MiddleClick,
    Backward,
    Forward,
    DpiLoop,
    DpiPlus,
    DpiMinus,
    Disable,
}

impl ButtonAction {
    pub const ALL: [Self; 9] = [
        Self::LeftClick,
        Self::RightClick,
        Self::MiddleClick,
        Self::Backward,
        Self::Forward,
        Self::DpiLoop,
        Self::DpiPlus,
        Self::DpiMinus,
        Self::Disable,
    ];

    pub fn label(self) -> &'static str {
        match self {
            Self::LeftClick => "Left Click",
            Self::RightClick => "Right Click",
            Self::MiddleClick => "Middle Click",
            Self::Backward => "Backward",
            Self::Forward => "Forward",
            Self::DpiLoop => "DPI Loop",
            Self::DpiPlus => "DPI+",
            Self::DpiMinus => "DPI-",
            Self::Disable => "Disable",
        }
    }

    pub fn from_label(label: &str) -> Option<Self> {
        Self::ALL.into_iter().find(|action| action.label() == label)
    }

    fn code(self) -> (u8, u16) {
        match self {
            Self::LeftClick => (1, 0x0100),
            Self::RightClick => (1, 0x0200),
            Self::MiddleClick => (1, 0x0400),
            Self::Backward => (1, 0x0800),
            Self::Forward => (1, 0x1000),
            Self::DpiLoop => (2, 0x0100),
            Self::DpiPlus => (2, 0x0200),
            Self::DpiMinus => (2, 0x0300),
            Self::Disable => (0, 0x0000),
        }
    }

    fn from_code(class: u8, param: u16) -> Option<Self> {
        Self::ALL
            .into_iter()
            .find(|action| action.code() == (class, param))
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ButtonMappings {
    pub left: String,
    pub right: String,
    pub middle: String,
    pub back: String,
    pub forward: String,
}

impl ButtonMappings {
    pub fn entries(&self) -> [(&'static str, &str); 5] {
        [
            ("Left", &self.left),
            ("Right", &self.right),
            ("Middle", &self.middle),
            ("Back", &self.back),
            ("Forward", &self.forward),
        ]
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Profile {
    pub dpi: Option<u32>,
    pub dpi_stage: u8,
    pub dpi_stage_count: u8,
    pub polling_rate_hz: Option<u32>,
    pub lod: Option<LodLevel>,
    pub motion_sync: Option<bool>,
    pub debounce_ms: Option<u8>,
    pub sleep_seconds: Option<u16>,
    pub angle_snapping: Option<bool>,
    pub ripple_control: Option<bool>,
    pub performance_mode: Option<bool>,
}

pub fn model_by_mid(model_id: u8) -> Option<&'static str> {
    match model_id {
        2 | 8 => Some("HTS Plus"),
        4 | 6 => Some("Lycan"),
        5 | 7 => Some("HTX Ultra"),
        9 => Some("Fenrir Pro"),
        10 => Some("HTX Mini"),
        11 => Some("HTS Plus Pro"),
        12 => Some("WARG"),
        13 => Some("HTX Mini Asym"),
        17 => Some("Fenrir Asym"),
        _ => None,
    }
}

pub fn model_by_pid(pid: u16) -> Option<&'static str> {
    (pid == WIRED_FENRIR_PID).then_some("Fenrir Pro")
}

pub fn button_options() -> Vec<&'static str> {
    ButtonAction::ALL
        .into_iter()
        .map(ButtonAction::label)
        .collect()
}

pub fn lod_options() -> Vec<&'static str> {
    LodLevel::ALL.into_iter().map(LodLevel::label).collect()
}

pub fn finalize_payload(mut payload: [u8; PAYLOAD_LENGTH]) -> [u8; PAYLOAD_LENGTH] {
    let sum = payload[..15]
        .iter()
        .fold(0u16, |total, byte| total + u16::from(*byte));
    let checksum = (0x55u16.wrapping_sub((u16::from(REPORT_ID) + sum) & 0xFF)) & 0xFF;
    payload[15] = checksum as u8;
    payload
}

pub fn simple_payload(command: u8) -> [u8; PAYLOAD_LENGTH] {
    let mut payload = [0u8; PAYLOAD_LENGTH];
    payload[0] = command;
    finalize_payload(payload)
}

pub fn read_payload(address: u16, length: usize) -> Result<[u8; PAYLOAD_LENGTH], GWolvesError> {
    if !(1..=MAX_CHUNK).contains(&length) {
        return Err(GWolvesError::Validation(
            "G-Wolves read length must be 1-10 bytes".into(),
        ));
    }
    let mut payload = [0u8; PAYLOAD_LENGTH];
    payload[0] = COMMAND_READ;
    payload[2] = (address >> 8) as u8;
    payload[3] = address as u8;
    payload[4] = length as u8;
    Ok(finalize_payload(payload))
}

pub fn write_payload(address: u16, data: &[u8]) -> Result<[u8; PAYLOAD_LENGTH], GWolvesError> {
    if !(1..=MAX_CHUNK).contains(&data.len()) {
        return Err(GWolvesError::Validation(
            "G-Wolves write length must be 1-10 bytes".into(),
        ));
    }
    let mut payload = [0u8; PAYLOAD_LENGTH];
    payload[0] = COMMAND_WRITE;
    payload[2] = (address >> 8) as u8;
    payload[3] = address as u8;
    payload[4] = data.len() as u8;
    payload[5..5 + data.len()].copy_from_slice(data);
    Ok(finalize_payload(payload))
}

pub fn write_scalar_payload(address: u16, value: u8) -> [u8; PAYLOAD_LENGTH] {
    let mut payload = [0u8; PAYLOAD_LENGTH];
    payload[0] = COMMAND_WRITE;
    payload[2] = (address >> 8) as u8;
    payload[3] = address as u8;
    payload[4] = 2;
    payload[5] = value;
    payload[6] = 0x55u8.wrapping_sub(value);
    finalize_payload(payload)
}

pub fn encode_polling_rate(rate: i64) -> Result<u8, GWolvesError> {
    match rate {
        125 => Ok(8),
        250 => Ok(4),
        500 => Ok(2),
        1000 => Ok(1),
        2000 => Ok(16),
        4000 => Ok(32),
        8000 => Ok(64),
        _ => Err(GWolvesError::Validation(
            "Polling rate must be 125, 250, 500, 1000, 2000, 4000, or 8000 Hz".into(),
        )),
    }
}

pub fn decode_polling_rate(raw: u8) -> Option<u32> {
    match raw {
        8 => Some(125),
        4 => Some(250),
        2 => Some(500),
        1 => Some(1000),
        16 => Some(2000),
        32 => Some(4000),
        64 => Some(8000),
        _ => None,
    }
}

pub fn encode_dpi(dpi: i64) -> Result<[u8; 4], GWolvesError> {
    if !(i64::from(DPI_MIN)..=i64::from(DPI_MAX)).contains(&dpi) || dpi % i64::from(DPI_STEP) != 0 {
        return Err(GWolvesError::Validation(format!(
            "DPI must be {DPI_MIN}-{DPI_MAX} in {DPI_STEP} DPI steps"
        )));
    }
    let encoded = (dpi / i64::from(DPI_STEP) - 1) as u32;
    let low = (encoded & 0xFF) as u8;
    let high = ((encoded >> 8) & 0x03) as u8;
    let flags = (high << 2) | (high << 6);
    let checksum = 0x55u8
        .wrapping_sub(low)
        .wrapping_sub(low)
        .wrapping_sub(flags);
    Ok([low, low, flags, checksum])
}

pub fn decode_dpi(stage: &[u8]) -> Option<u32> {
    let [low, duplicate, flags, checksum] = stage.get(..4)? else {
        return None;
    };
    if low != duplicate {
        return None;
    }
    let sum = u16::from(*low) + u16::from(*duplicate) + u16::from(*flags) + u16::from(*checksum);
    if (sum & 0xFF) != 0x55 {
        return None;
    }
    let high = (u32::from(*flags) >> 2) & 0x03;
    Some(((high << 8) + u32::from(*low) + 1) * DPI_STEP)
}

pub fn unpack_scalar(value: u8, parity: u8) -> Option<u8> {
    ((u16::from(value) + u16::from(parity)) & 0xFF == 0x55).then_some(value)
}

pub fn bool_from_scalar(value: Option<u8>) -> Option<bool> {
    value.map(|scalar| scalar != 0)
}

pub fn parse_bool(text: &str) -> Result<bool, GWolvesError> {
    match text.trim().to_ascii_lowercase().as_str() {
        "1" | "true" | "on" | "yes" => Ok(true),
        "0" | "false" | "off" | "no" => Ok(false),
        _ => Err(GWolvesError::Validation(format!(
            "Expected on/off or true/false, got '{text}'"
        ))),
    }
}

pub fn key_function_checksum(data: &[u8]) -> u8 {
    let sum = data
        .iter()
        .fold(0u16, |total, byte| total + u16::from(*byte))
        & 0xFF;
    ((0x55u16.wrapping_sub(sum)) & 0xFF) as u8
}

pub fn encode_key_function(action_label: &str) -> Result<[u8; 4], GWolvesError> {
    let action = ButtonAction::from_label(action_label).ok_or_else(|| {
        GWolvesError::Validation(format!("Unknown button action '{action_label}'"))
    })?;
    let (class, param) = action.code();
    let data = [class, (param >> 8) as u8, param as u8];
    Ok([data[0], data[1], data[2], key_function_checksum(&data)])
}

pub fn decode_key_function(record: &[u8]) -> String {
    let Some(bytes) = record.get(..4) else {
        return "Custom".into();
    };
    let class = bytes[0];
    let param = (u16::from(bytes[1]) << 8) | u16::from(bytes[2]);
    if bytes[3] != key_function_checksum(&bytes[..3]) {
        return "Custom".into();
    }
    ButtonAction::from_code(class, param)
        .map(|action| action.label().to_string())
        .unwrap_or_else(|| "Custom".into())
}

pub fn extract_payload(data: &[u8]) -> Option<[u8; PAYLOAD_LENGTH]> {
    let payload_slice = if data.len() == 17 && data[0] == REPORT_ID {
        &data[1..]
    } else if data.len() == 16 {
        data
    } else {
        return None;
    };
    if payload_slice.len() != PAYLOAD_LENGTH {
        return None;
    }
    let sum = payload_slice
        .iter()
        .fold(0u16, |total, byte| total + u16::from(*byte));
    if ((u16::from(REPORT_ID) + sum) & 0xFF) != 0x55 {
        return None;
    }
    let mut payload = [0u8; PAYLOAD_LENGTH];
    payload.copy_from_slice(payload_slice);
    Some(payload)
}

pub fn decode_profile(profile: &[u8]) -> Profile {
    let scalar = |address: u16| -> Option<u8> {
        let index = usize::from(address);
        if index + 1 >= profile.len() {
            return None;
        }
        unpack_scalar(profile[index], profile[index + 1])
    };

    let stage_count = scalar(ADDRESS_DPI_STAGE_COUNT).unwrap_or(1).clamp(1, 8);
    let active_stage = scalar(ADDRESS_ACTIVE_DPI_STAGE)
        .unwrap_or(0)
        .min(stage_count - 1);
    let stage_offset = usize::from(ADDRESS_DPI_STAGES) + usize::from(active_stage) * 4;
    let dpi = profile
        .get(stage_offset..stage_offset + 4)
        .and_then(decode_dpi);
    let polling_rate_hz = scalar(ADDRESS_POLLING_RATE).and_then(decode_polling_rate);
    let lod = scalar(ADDRESS_LOD).and_then(LodLevel::from_raw);
    let sleep_raw = scalar(ADDRESS_SLEEP);

    Profile {
        dpi,
        dpi_stage: active_stage,
        dpi_stage_count: stage_count,
        polling_rate_hz,
        lod,
        motion_sync: bool_from_scalar(scalar(ADDRESS_MOTION_SYNC)),
        debounce_ms: scalar(ADDRESS_DEBOUNCE),
        sleep_seconds: sleep_raw
            .filter(|value| *value != 0)
            .map(|value| u16::from(value) * 10),
        angle_snapping: bool_from_scalar(scalar(ADDRESS_ANGLE_SNAPPING)),
        ripple_control: bool_from_scalar(scalar(ADDRESS_RIPPLE_CONTROL)),
        performance_mode: bool_from_scalar(scalar(ADDRESS_PERFORMANCE_MODE)),
    }
}

pub fn decode_buttons(table: &[u8]) -> ButtonMappings {
    let decode_at = |index: usize| {
        let offset = index * 4;
        decode_key_function(table.get(offset..offset + 4).unwrap_or(&[]))
    };
    ButtonMappings {
        left: decode_at(0),
        right: decode_at(1),
        middle: decode_at(2),
        back: decode_at(3),
        forward: decode_at(4),
    }
}
