mod adapters;
mod app;
mod core;
mod ports;

pub use adapters::{open_device, HidRawTransport};
pub use app::{GWolvesDevice, Status};
pub use core::{
    button_options, decode_buttons, decode_dpi, decode_key_function, decode_polling_rate,
    decode_profile, encode_dpi, encode_key_function, encode_polling_rate, extract_payload,
    finalize_payload, key_function_checksum, lod_options, parse_bool, read_payload, simple_payload,
    unpack_scalar, write_payload, write_scalar_payload, ButtonAction, ButtonMappings, GWolvesError,
    LodLevel, Profile, ADDRESS_ACTIVE_DPI_STAGE, ADDRESS_ANGLE_SNAPPING, ADDRESS_DEBOUNCE,
    ADDRESS_DPI_STAGES, ADDRESS_DPI_STAGE_COUNT, ADDRESS_KEY_FUNCTION, ADDRESS_LOD,
    ADDRESS_MOTION_SYNC, ADDRESS_PERFORMANCE_MODE, ADDRESS_POLLING_RATE, ADDRESS_RIPPLE_CONTROL,
    ADDRESS_SLEEP, BUTTON_NAMES, COMMAND_BATTERY, COMMAND_DONGLE_FIRMWARE, COMMAND_FIRMWARE,
    COMMAND_HANDSHAKE, COMMAND_READ, COMMAND_WRITE, DEBOUNCE_MAX, DPI_MAX, DPI_MIN, DPI_STEP,
    IO_TIMEOUT, MAX_CHUNK, PAYLOAD_LENGTH, POLLING_RATES, RECEIVER_PID, REPORT_ID, RETRIES,
    SLEEP_OPTIONS, WAKE_TIMEOUT, WIRED_FENRIR_PID,
};
pub use ports::{HidTransport, TransportError};
