use gwolves::{
    button_options, decode_buttons, decode_dpi, decode_key_function, decode_polling_rate,
    decode_profile, encode_dpi, encode_key_function, encode_polling_rate, extract_payload,
    finalize_payload, lod_options, parse_bool, read_payload, simple_payload, unpack_scalar,
    write_payload, write_scalar_payload, ButtonMappings, LodLevel, Profile,
    ADDRESS_ACTIVE_DPI_STAGE, ADDRESS_ANGLE_SNAPPING, ADDRESS_DEBOUNCE, ADDRESS_DPI_STAGES,
    ADDRESS_DPI_STAGE_COUNT, ADDRESS_LOD, ADDRESS_MOTION_SYNC, ADDRESS_PERFORMANCE_MODE,
    ADDRESS_POLLING_RATE, ADDRESS_RIPPLE_CONTROL, ADDRESS_SLEEP, COMMAND_BATTERY, DPI_MAX, DPI_MIN,
    DPI_STEP, POLLING_RATES, REPORT_ID, SLEEP_OPTIONS,
};

fn hex(bytes: &[u8]) -> String {
    bytes.iter().map(|byte| format!("{byte:02x}")).collect()
}

fn put_scalar(profile: &mut [u8], address: u16, value: u8) {
    let index = usize::from(address);
    profile[index] = value;
    profile[index + 1] = 0x55u8.wrapping_sub(value);
}

#[test]
fn protocol_payloads_and_framing() {
    let read_zero = read_payload(0, 2).expect("read payload");
    assert_eq!(hex(&read_zero), "08000000020000000000000000000043");
    let framed: Vec<u8> = std::iter::once(REPORT_ID)
        .chain(read_zero.iter().copied())
        .collect();
    assert_eq!(extract_payload(&framed), Some(read_zero));
    let sum: u16 =
        u16::from(REPORT_ID) + read_zero.iter().map(|byte| u16::from(*byte)).sum::<u16>();
    assert_eq!(sum & 0xFF, 0x55);

    let write_scalar = write_scalar_payload(0xA9, 2);
    assert_eq!(hex(&write_scalar), "070000a9020253000000000000000046");

    assert!(read_payload(0, 0).is_err());
    assert!(read_payload(0, 11).is_err());
    assert!(write_payload(0, &[]).is_err());
    assert!(write_payload(0, &[0u8; 11]).is_err());

    let payload = finalize_payload(simple_payload(COMMAND_BATTERY));
    let framed: Vec<u8> = std::iter::once(REPORT_ID)
        .chain(payload.iter().copied())
        .collect();
    assert_eq!(extract_payload(&framed), Some(payload));
    assert_eq!(extract_payload(&payload), Some(payload));
    let mut bad = framed;
    bad[5 + 1] ^= 1;
    assert_eq!(extract_payload(&bad), None);
}

#[test]
fn dpi_and_polling_codecs() {
    for dpi in [50, 400, 1600, 26_000] {
        let encoded = encode_dpi(dpi).expect("valid DPI");
        assert_eq!(decode_dpi(&encoded), Some(dpi as u32));
    }
    for invalid in [0, 25, 26_100, 26_050] {
        assert!(
            encode_dpi(invalid).is_err(),
            "accepted invalid DPI {invalid}"
        );
    }
    assert_eq!(DPI_MIN, 50);
    assert_eq!(DPI_MAX, 26_000);
    assert_eq!(DPI_STEP, 50);

    for (rate, raw) in [
        (125, 8),
        (250, 4),
        (500, 2),
        (1000, 1),
        (2000, 16),
        (4000, 32),
        (8000, 64),
    ] {
        assert_eq!(encode_polling_rate(rate), Ok(raw));
        assert_eq!(decode_polling_rate(raw), Some(rate as u32));
    }
    assert_eq!(POLLING_RATES, [125, 250, 500, 1000, 2000, 4000, 8000]);
    assert!(encode_polling_rate(100).is_err());
}

#[test]
fn scalar_lod_and_boolean_mapping() {
    assert_eq!(unpack_scalar(2, 0x53), Some(2));
    assert_eq!(unpack_scalar(2, 0), None);
    assert_eq!(
        lod_options()
            .into_iter()
            .map(|label| LodLevel::parse(label).unwrap().raw())
            .collect::<Vec<_>>(),
        vec![3, 1, 2]
    );
    assert_eq!(LodLevel::from_raw(3), Some(LodLevel::Low));
    assert_eq!(LodLevel::from_raw(0), None);
    assert_eq!(parse_bool("ON"), Ok(true));
    assert_eq!(parse_bool("no"), Ok(false));
    assert!(parse_bool("maybe").is_err());
    assert_eq!(SLEEP_OPTIONS, [30, 60, 120, 300, 600]);
}

#[test]
fn button_record_codec() {
    let record = encode_key_function("DPI Loop").expect("known action");
    assert_eq!(record, [2, 1, 0, 0x52]);
    assert_eq!(decode_key_function(&record), "DPI Loop");
    assert_eq!(decode_key_function(&[1, 1, 0, 0x53]), "Left Click");
    assert_eq!(decode_key_function(&[1, 1, 0, 0]), "Custom");
    assert_eq!(decode_key_function(&[]), "Custom");
    assert!(encode_key_function("Unknown").is_err());
    assert_eq!(button_options()[0], "Left Click");
    assert_eq!(button_options().len(), 9);

    let mut table = vec![0u8; 20];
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
        table[index * 4..index * 4 + 4].copy_from_slice(&record);
    }
    assert_eq!(
        decode_buttons(&table),
        ButtonMappings {
            left: "Left Click".into(),
            right: "Right Click".into(),
            middle: "Middle Click".into(),
            back: "Backward".into(),
            forward: "Forward".into(),
        }
    );
}

#[test]
fn profile_decoding_matches_openmouse_layout() {
    let mut serialized = vec![0u8; 0xB7];
    put_scalar(&mut serialized, ADDRESS_DPI_STAGE_COUNT, 3);
    put_scalar(&mut serialized, ADDRESS_ACTIVE_DPI_STAGE, 1);
    let stage_offset = usize::from(ADDRESS_DPI_STAGES) + 4;
    serialized[stage_offset..stage_offset + 4]
        .copy_from_slice(&encode_dpi(1600).expect("valid DPI"));
    put_scalar(&mut serialized, ADDRESS_POLLING_RATE, 32);
    put_scalar(&mut serialized, ADDRESS_LOD, 3);
    put_scalar(&mut serialized, ADDRESS_MOTION_SYNC, 1);
    put_scalar(&mut serialized, ADDRESS_DEBOUNCE, 2);
    put_scalar(&mut serialized, ADDRESS_SLEEP, 6);
    put_scalar(&mut serialized, ADDRESS_ANGLE_SNAPPING, 0);
    put_scalar(&mut serialized, ADDRESS_RIPPLE_CONTROL, 1);
    put_scalar(&mut serialized, ADDRESS_PERFORMANCE_MODE, 1);

    assert_eq!(
        decode_profile(&serialized),
        Profile {
            dpi: Some(1600),
            dpi_stage: 1,
            dpi_stage_count: 3,
            polling_rate_hz: Some(4000),
            lod: Some(LodLevel::Low),
            motion_sync: Some(true),
            debounce_ms: Some(2),
            sleep_seconds: Some(60),
            angle_snapping: Some(false),
            ripple_control: Some(true),
            performance_mode: Some(true),
        }
    );
}
