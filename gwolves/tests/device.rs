use std::time::Duration;

use gwolves::{
    encode_dpi, encode_key_function, GWolvesDevice, HidTransport, TransportError,
    ADDRESS_ACTIVE_DPI_STAGE, ADDRESS_ANGLE_SNAPPING, ADDRESS_DEBOUNCE, ADDRESS_DPI_STAGES,
    ADDRESS_DPI_STAGE_COUNT, ADDRESS_KEY_FUNCTION, ADDRESS_LOD, ADDRESS_MOTION_SYNC,
    ADDRESS_PERFORMANCE_MODE, ADDRESS_POLLING_RATE, ADDRESS_RIPPLE_CONTROL, ADDRESS_SLEEP,
    COMMAND_BATTERY, COMMAND_DONGLE_FIRMWARE, COMMAND_FIRMWARE, COMMAND_READ, COMMAND_WRITE,
};

struct FakeTransport {
    awake: bool,
    profile: Vec<u8>,
    buttons: [u8; 20],
}

impl FakeTransport {
    fn new(awake: bool) -> Self {
        let mut profile = vec![0u8; 0xB7];
        put_scalar(&mut profile, ADDRESS_DPI_STAGE_COUNT, 3);
        put_scalar(&mut profile, ADDRESS_ACTIVE_DPI_STAGE, 1);
        let stage_offset = usize::from(ADDRESS_DPI_STAGES) + 4;
        profile[stage_offset..stage_offset + 4]
            .copy_from_slice(&encode_dpi(1600).expect("valid DPI"));
        put_scalar(&mut profile, ADDRESS_POLLING_RATE, 1);
        put_scalar(&mut profile, ADDRESS_LOD, 3);
        put_scalar(&mut profile, ADDRESS_MOTION_SYNC, 1);
        put_scalar(&mut profile, ADDRESS_DEBOUNCE, 2);
        put_scalar(&mut profile, ADDRESS_SLEEP, 6);
        put_scalar(&mut profile, ADDRESS_ANGLE_SNAPPING, 0);
        put_scalar(&mut profile, ADDRESS_RIPPLE_CONTROL, 1);
        put_scalar(&mut profile, ADDRESS_PERFORMANCE_MODE, 1);

        let mut buttons = [0u8; 20];
        for (index, action) in [
            "Left Click",
            "Right Click",
            "Middle Click",
            "Backward",
            "Forward",
        ]
        .into_iter()
        .enumerate()
        {
            let record = encode_key_function(action).expect("known action");
            buttons[index * 4..index * 4 + 4].copy_from_slice(&record);
        }

        Self {
            awake,
            profile,
            buttons,
        }
    }

    fn read_memory(&self, address: usize, length: usize) -> &[u8] {
        let button_start = usize::from(ADDRESS_KEY_FUNCTION);
        if (button_start..button_start + self.buttons.len()).contains(&address) {
            let offset = address - button_start;
            &self.buttons[offset..offset + length]
        } else {
            &self.profile[address..address + length]
        }
    }

    fn write_memory(&mut self, address: usize, data: &[u8]) {
        let button_start = usize::from(ADDRESS_KEY_FUNCTION);
        if (button_start..button_start + self.buttons.len()).contains(&address) {
            let offset = address - button_start;
            self.buttons[offset..offset + data.len()].copy_from_slice(data);
        } else {
            self.profile[address..address + data.len()].copy_from_slice(data);
        }
    }
}

impl HidTransport for FakeTransport {
    fn transact(
        &mut self,
        payload: [u8; 16],
        _timeout: Duration,
        _attempts: u8,
    ) -> Result<Option<[u8; 16]>, TransportError> {
        let mut response = [0u8; 16];
        response[0] = payload[0];
        match payload[0] {
            COMMAND_BATTERY => {
                if !self.awake {
                    return Ok(None);
                }
                response[1] = 0;
                response[5] = 65;
                response[6] = 0;
                response[7] = 0x0F;
                response[8] = 0x46;
            }
            COMMAND_FIRMWARE => {
                if !self.awake {
                    return Ok(None);
                }
                response[1] = 0;
                response[5] = 1;
                response[6] = 0x02;
            }
            COMMAND_DONGLE_FIRMWARE => {
                if !self.awake {
                    return Ok(None);
                }
                response[1] = 0;
                response[5] = 5;
                response[6] = 0x02;
            }
            COMMAND_READ => {
                if !self.awake {
                    return Ok(None);
                }
                let address = (usize::from(payload[2]) << 8) | usize::from(payload[3]);
                let length = usize::from(payload[4]);
                response[1] = 0;
                response[2] = payload[2];
                response[3] = payload[3];
                response[4] = payload[4];
                response[5..5 + length].copy_from_slice(self.read_memory(address, length));
            }
            COMMAND_WRITE => {
                if !self.awake {
                    return Ok(None);
                }
                let address = (usize::from(payload[2]) << 8) | usize::from(payload[3]);
                let length = usize::from(payload[4]);
                self.write_memory(address, &payload[5..5 + length]);
                response[1] = 0;
            }
            _ => return Ok(None),
        }
        Ok(Some(response))
    }
}

fn put_scalar(profile: &mut [u8], address: u16, value: u8) {
    let index = usize::from(address);
    profile[index] = value;
    profile[index + 1] = 0x55u8.wrapping_sub(value);
}

fn device(transport: FakeTransport) -> GWolvesDevice<FakeTransport> {
    GWolvesDevice::new(
        transport,
        "/dev/fake".into(),
        true,
        Some(9),
        "Fenrir Pro".into(),
    )
}

#[test]
fn status_reports_awake_device() {
    let mut device = device(FakeTransport::new(true));
    let status = device.status().expect("status");

    assert!(status.connected);
    assert!(status.awake);
    assert!(!status.asleep);
    assert_eq!(status.name, "G-Wolves Fenrir Pro");
    assert_eq!(status.model, "Fenrir Pro");
    assert_eq!(status.mid, Some(9));
    assert_eq!(status.battery_percent, Some(65));
    assert_eq!(status.charging, Some(false));
    assert_eq!(status.voltage_mv, Some(3910));
    assert_eq!(status.firmware.as_deref(), Some("v1.02"));
    assert_eq!(status.receiver_firmware.as_deref(), Some("5.02"));
    assert_eq!(status.dpi, Some(1600));
    assert_eq!(status.dpi_stage, Some(1));
    assert_eq!(status.dpi_stage_count, Some(3));
    assert_eq!(status.polling_rate_hz, Some(1000));
    assert_eq!(status.lod.as_deref(), Some("Low"));
    assert_eq!(status.motion_sync, Some(true));
    assert_eq!(status.debounce_ms, Some(2));
    assert_eq!(status.sleep_seconds, Some(60));
    assert_eq!(status.angle_snapping, Some(false));
    assert_eq!(status.ripple_control, Some(true));
    assert_eq!(status.performance_mode, Some(true));
    let mappings = status.button_mappings.expect("mappings");
    assert_eq!(mappings.get("Back").map(String::as_str), Some("Backward"));
    assert_eq!(status.button_options[0], "Left Click");
    assert_eq!(status.lod_options, ["Low", "Medium", "High"]);
}

#[test]
fn status_reports_asleep_device() {
    let mut device = device(FakeTransport::new(false));
    let status = device.status().expect("status");

    assert!(status.connected);
    assert!(!status.awake);
    assert!(status.asleep);
    assert_eq!(status.dpi, None);
    assert_eq!(status.button_mappings, None);
    assert!(status
        .error
        .as_deref()
        .is_some_and(|message| message.contains("asleep")));
}

#[test]
fn setters_write_and_verify_round_trip() {
    let mut device = device(FakeTransport::new(true));

    assert_eq!(device.set_dpi(800).expect("dpi"), 800);
    assert_eq!(device.set_polling_rate(4000).expect("polling"), 4000);
    assert_eq!(device.set_lod("low").expect("lod"), "Low");
    assert!(!device.set_motion_sync("off").expect("motion sync"));
    assert!(!device.set_angle_snapping("0").expect("angle snapping"));
    assert!(device.set_ripple_control("yes").expect("ripple"));
    assert!(device.set_performance_mode("on").expect("performance"));
    assert_eq!(device.set_debounce(3).expect("debounce"), 3);
    assert_eq!(device.set_sleep(120).expect("sleep"), 120);
    assert_eq!(
        device.set_button("Back", "DPI Loop").expect("button"),
        "DPI Loop"
    );

    let status = device.status().expect("status");
    assert_eq!(status.dpi, Some(800));
    assert_eq!(status.polling_rate_hz, Some(4000));
    assert_eq!(status.lod.as_deref(), Some("Low"));
    assert_eq!(status.motion_sync, Some(false));
    assert_eq!(status.angle_snapping, Some(false));
    assert_eq!(status.ripple_control, Some(true));
    assert_eq!(status.performance_mode, Some(true));
    assert_eq!(status.debounce_ms, Some(3));
    assert_eq!(status.sleep_seconds, Some(120));
    let mappings = status.button_mappings.expect("mappings");
    assert_eq!(mappings.get("Back").map(String::as_str), Some("DPI Loop"));
}

#[test]
fn invalid_inputs_and_left_click_guard_reject_writes() {
    let mut device = device(FakeTransport::new(true));

    assert!(device.set_dpi(25).is_err());
    assert!(device.set_sleep(15).is_err());
    assert!(device.set_debounce(31).is_err());
    assert!(device.set_lod("somewhere").is_err());
    assert!(device.set_button("Side", "Backward").is_err());
    assert!(device.set_button("Back", "Macro").is_err());
    assert!(device.set_button("Left", "Disable").is_err());
    assert_eq!(
        device.set_button("Back", "Backward").expect("no-op"),
        "Backward"
    );
}
