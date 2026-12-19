use gwolves::{open_device, GWolvesDevice, GWolvesError, HidTransport, Status};
use serde_json::{json, Value};

fn main() {
    std::process::exit(run());
}

fn run() -> i32 {
    let raw_args: Vec<String> = std::env::args().skip(1).collect();
    let json_mode = raw_args.iter().any(|argument| argument == "--json");
    let args: Vec<&str> = raw_args
        .iter()
        .filter(|argument| argument.as_str() != "--json")
        .map(String::as_str)
        .collect();

    let Some(command) = args.first().copied() else {
        print_usage();
        return 2;
    };

    match command {
        "status" if args.len() == 1 => status_command(json_mode),
        "set" if args.len() == 3 => match open_device() {
            Ok(mut device) => set_command(&mut device, args[1], args[2], json_mode),
            Err(error) => report_error(&error, json_mode),
        },
        "button" if args.len() == 3 => match open_device() {
            Ok(mut device) => button_command(&mut device, args[1], args[2], json_mode),
            Err(error) => report_error(&error, json_mode),
        },
        _ => {
            print_usage();
            2
        }
    }
}

fn print_usage() {
    eprintln!("usage: gwolves status [--json]");
    eprintln!("       gwolves set <key> <value> [--json]");
    eprintln!("       gwolves button <button> <action> [--json]");
}

fn status_command(json_mode: bool) -> i32 {
    let mut device = match open_device() {
        Ok(device) => device,
        Err(error) => {
            if json_mode {
                print_json(&json!({ "connected": false, "error": error.to_string() }));
            } else {
                eprintln!("gwolves: {error}");
            }
            return 0;
        }
    };

    match device.status() {
        Ok(status) => {
            print_status(&status, json_mode);
            0
        }
        Err(error) => report_error(&error, json_mode),
    }
}

fn set_command<T: HidTransport>(
    device: &mut GWolvesDevice<T>,
    key_argument: &str,
    value_argument: &str,
    json_mode: bool,
) -> i32 {
    let key = key_argument.trim().to_ascii_lowercase();
    let value_text = value_argument.trim();

    let outcome: Result<Value, GWolvesError> = match key.as_str() {
        "dpi" => parse_integer(value_text, "DPI must be an integer")
            .and_then(|value| device.set_dpi(value))
            .map(|value| json!(value)),
        "polling-rate" | "polling" => parse_integer(value_text, "Polling rate must be an integer")
            .and_then(|value| device.set_polling_rate(value))
            .map(|value| json!(value)),
        "lod" => device.set_lod(value_text).map(|value| json!(value)),
        "motion-sync" => device.set_motion_sync(value_text).map(|value| json!(value)),
        "angle-snapping" => device
            .set_angle_snapping(value_text)
            .map(|value| json!(value)),
        "ripple-control" => device
            .set_ripple_control(value_text)
            .map(|value| json!(value)),
        "performance-mode" => device
            .set_performance_mode(value_text)
            .map(|value| json!(value)),
        "debounce" => parse_integer(value_text, "Debounce must be an integer in ms")
            .and_then(|value| device.set_debounce(value))
            .map(|value| json!(value)),
        "sleep" => {
            let normalized = value_text.to_ascii_lowercase();
            let without_suffix = normalized.strip_suffix('s').unwrap_or(&normalized);
            parse_integer(
                without_suffix,
                "Sleep timeout must be an integer in seconds",
            )
            .and_then(|value| device.set_sleep(value))
            .map(|value| json!(value))
        }
        _ => Err(GWolvesError::Validation(format!(
            "Unknown setting '{key_argument}'"
        ))),
    };

    match outcome {
        Ok(value) => {
            if json_mode {
                print_json(&json!({ "ok": true, "key": key, "value": value }));
            } else {
                println!("{key} = {}", display_value(&value));
            }
            0
        }
        Err(error) => report_error(&error, json_mode),
    }
}

fn button_command<T: HidTransport>(
    device: &mut GWolvesDevice<T>,
    button: &str,
    action: &str,
    json_mode: bool,
) -> i32 {
    match device.set_button(button, action) {
        Ok(value) => {
            if json_mode {
                print_json(&json!({ "ok": true, "button": button, "action": value }));
            } else {
                println!("{button} = {value}");
            }
            0
        }
        Err(error) => report_error(&error, json_mode),
    }
}

fn parse_integer(text: &str, message: &str) -> Result<i64, GWolvesError> {
    text.parse::<i64>()
        .map_err(|_| GWolvesError::Validation(message.to_string()))
}

fn report_error(error: &GWolvesError, json_mode: bool) -> i32 {
    if json_mode {
        print_json(&json!({ "ok": false, "error": error.to_string() }));
    } else {
        eprintln!("gwolves: {error}");
    }
    1
}

fn print_json(value: &Value) {
    println!(
        "{}",
        serde_json::to_string(value).unwrap_or_else(|error| error.to_string())
    );
}

fn display_value(value: &Value) -> String {
    match value {
        Value::Bool(true) => "True".into(),
        Value::Bool(false) => "False".into(),
        Value::String(text) => text.clone(),
        Value::Number(number) => number.to_string(),
        _ => value.to_string(),
    }
}

fn print_status(status: &Status, json_mode: bool) {
    if json_mode {
        println!(
            "{}",
            serde_json::to_string(status).unwrap_or_else(|error| error.to_string())
        );
        return;
    }

    println!("{}", status.name);
    if status.asleep {
        println!("  asleep — move the mouse to wake it");
        return;
    }

    let battery = status
        .battery_percent
        .map(|percent| format!("{percent}%"))
        .unwrap_or_else(|| "—".into());
    let dpi = status
        .dpi
        .map(|value| value.to_string())
        .unwrap_or_else(|| "None".into());
    let polling = status
        .polling_rate_hz
        .map(|rate| format!("{rate} Hz"))
        .unwrap_or_else(|| "—".into());
    let lod = status.lod.clone().unwrap_or_else(|| "None".into());
    let motion_sync = format_bool(status.motion_sync);
    let debounce = status
        .debounce_ms
        .map(|value| format!("{value} ms"))
        .unwrap_or_else(|| "—".into());
    let sleep = status
        .sleep_seconds
        .filter(|seconds| *seconds > 0)
        .map(|seconds| format!("{seconds} s"))
        .unwrap_or_else(|| "—".into());
    let angle_snapping = format_bool(status.angle_snapping);
    let ripple = format_bool(status.ripple_control);
    let performance = format_bool(status.performance_mode);

    println!("  battery: {battery}");
    println!("  dpi: {dpi}");
    println!("  polling: {polling}");
    println!("  lod: {lod}");
    println!("  motion sync: {motion_sync}");
    println!("  debounce: {debounce}");
    println!("  sleep: {sleep}");
    println!("  angle snap: {angle_snapping}");
    println!("  ripple: {ripple}");
    println!("  performance: {performance}");
}

fn format_bool(value: Option<bool>) -> String {
    match value {
        Some(true) => "True".into(),
        Some(false) => "False".into(),
        None => "None".into(),
    }
}
