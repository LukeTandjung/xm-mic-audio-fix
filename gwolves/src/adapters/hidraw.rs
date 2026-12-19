use std::fs::{self, File, OpenOptions};
use std::io::{self, Read, Write};
use std::os::fd::AsRawFd;
use std::os::unix::fs::OpenOptionsExt;
use std::path::PathBuf;
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

use crate::app::{handshake, GWolvesDevice};
use crate::core::{
    extract_payload, model_by_mid, model_by_pid, RECEIVER_PID, REPORT_ID, RETRY_DELAY, VENDOR_ID,
    WIRED_FENRIR_PID,
};
use crate::ports::{HidTransport, TransportError};

struct Candidate {
    priority: u8,
    path: String,
    pid: u16,
}

pub struct HidRawTransport {
    file: File,
}

impl HidRawTransport {
    pub fn open(path: &str) -> Result<Self, io::Error> {
        let file = OpenOptions::new()
            .read(true)
            .write(true)
            .custom_flags(libc::O_NONBLOCK | libc::O_CLOEXEC)
            .open(path)?;
        Ok(Self { file })
    }

    fn wait_readable(&self, timeout: Duration) -> Result<bool, TransportError> {
        let started = Instant::now();
        loop {
            let remaining = timeout.saturating_sub(started.elapsed());
            if !timeout.is_zero() && remaining.is_zero() {
                return Ok(false);
            }
            let timeout_ms = if timeout.is_zero() {
                0
            } else {
                remaining.as_millis().clamp(1, i32::MAX as u128) as i32
            };
            let mut descriptor = libc::pollfd {
                fd: self.file.as_raw_fd(),
                events: libc::POLLIN,
                revents: 0,
            };
            let result = unsafe { libc::poll(&mut descriptor, 1, timeout_ms) };
            if result < 0 {
                let error = io::Error::last_os_error();
                if error.kind() == io::ErrorKind::Interrupted {
                    if timeout.is_zero() {
                        return Ok(false);
                    }
                    continue;
                }
                return Err(TransportError::Io(format!(
                    "Could not poll HID report: {error}"
                )));
            }
            return Ok(result > 0);
        }
    }

    fn drain(&mut self) {
        let mut buffer = [0u8; 64];
        for _ in 0..8 {
            match self.wait_readable(Duration::ZERO) {
                Ok(true) => {}
                _ => return,
            }
            let read = match self.file.read(&mut buffer) {
                Ok(read) => read,
                Err(_) => return,
            };
            if read == 0 {
                return;
            }
        }
    }

    fn write_frame(&mut self, payload: [u8; 16]) -> Result<(), TransportError> {
        let mut frame = [0u8; 17];
        frame[0] = REPORT_ID;
        frame[1..].copy_from_slice(&payload);
        let written = loop {
            match self.file.write(&frame) {
                Ok(written) => break written,
                Err(error) if error.kind() == io::ErrorKind::Interrupted => continue,
                Err(error) => {
                    return Err(TransportError::Io(format!(
                        "Could not write HID report: {error}"
                    )));
                }
            }
        };
        if written != frame.len() {
            return Err(TransportError::ShortWrite {
                written,
                expected: frame.len(),
            });
        }
        Ok(())
    }

    fn read_response(
        &mut self,
        command: u8,
        deadline: Instant,
    ) -> Result<Option<[u8; 16]>, TransportError> {
        let mut buffer = [0u8; 64];
        loop {
            let remaining = deadline.saturating_duration_since(Instant::now());
            if remaining.is_zero() {
                return Ok(None);
            }
            if !self.wait_readable(remaining)? {
                return Ok(None);
            }
            let read = match self.file.read(&mut buffer) {
                Ok(0) => continue,
                Ok(count) => count,
                Err(error)
                    if error.kind() == io::ErrorKind::WouldBlock
                        || error.kind() == io::ErrorKind::Interrupted =>
                {
                    continue;
                }
                Err(error) => {
                    return Err(TransportError::Io(format!(
                        "Could not read HID report: {error}"
                    )));
                }
            };
            if let Some(payload) = extract_payload(&buffer[..read]) {
                if payload[0] == command {
                    return Ok(Some(payload));
                }
            }
        }
    }
}

impl HidTransport for HidRawTransport {
    fn transact(
        &mut self,
        payload: [u8; 16],
        timeout: Duration,
        attempts: u8,
    ) -> Result<Option<[u8; 16]>, TransportError> {
        let command = payload[0];
        for attempt in 0..attempts {
            self.drain();
            self.write_frame(payload)?;
            let response = self.read_response(command, Instant::now() + timeout)?;
            if response.is_some() {
                return Ok(response);
            }
            if attempt + 1 < attempts {
                std::thread::sleep(RETRY_DELAY);
            }
        }
        Ok(None)
    }
}

fn candidate_devices() -> Vec<Candidate> {
    let Ok(entries) = fs::read_dir("/sys/class/hidraw") else {
        return Vec::new();
    };
    let mut hidraw_paths: Vec<PathBuf> = entries
        .filter_map(Result::ok)
        .map(|entry| entry.path())
        .collect();
    hidraw_paths.sort();

    let mut candidates = Vec::new();
    for hidraw_dir in hidraw_paths {
        let Some(hidraw_name) = hidraw_dir.file_name().and_then(|name| name.to_str()) else {
            continue;
        };
        let uevent_path = hidraw_dir.join("device/uevent");
        let Ok(info) = fs::read_to_string(&uevent_path) else {
            continue;
        };
        let Some(hid_id) = info.lines().find_map(|line| line.strip_prefix("HID_ID=")) else {
            continue;
        };
        let parts: Vec<&str> = hid_id.split(':').collect();
        if parts.len() != 3 {
            continue;
        }
        let Ok(vendor_id) = u16::from_str_radix(parts[1], 16) else {
            continue;
        };
        let Ok(product_id) = u16::from_str_radix(parts[2], 16) else {
            continue;
        };
        if vendor_id != VENDOR_ID || (product_id != RECEIVER_PID && product_id != WIRED_FENRIR_PID)
        {
            continue;
        }
        let descriptor = fs::read(hidraw_dir.join("device/report_descriptor")).unwrap_or_default();
        let vendor_interface = descriptor
            .windows(3)
            .any(|window| window == b"\x06\x02\xff")
            && descriptor.windows(2).any(|window| window == b"\x85\x08");
        candidates.push(Candidate {
            priority: if vendor_interface { 0 } else { 1 },
            path: format!("/dev/{hidraw_name}"),
            pid: product_id,
        });
    }
    candidates.sort_by(|left, right| {
        (left.priority, &left.path, left.pid).cmp(&(right.priority, &right.path, right.pid))
    });
    candidates
}

fn random_nonce() -> [u8; 4] {
    let mut nonce = [0u8; 4];
    if let Ok(mut random) = File::open("/dev/urandom") {
        if random.read_exact(&mut nonce).is_ok() {
            return nonce;
        }
    }
    let fallback = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default()
        .as_nanos() as u64
        ^ (u64::from(std::process::id()) << 32);
    nonce.copy_from_slice(&fallback.to_le_bytes()[..4]);
    nonce
}

pub fn open_device() -> Result<GWolvesDevice<HidRawTransport>, crate::core::GWolvesError> {
    let candidates = candidate_devices();
    if candidates.is_empty() {
        return Err(crate::core::GWolvesError::Device(
            "No G-Wolves receiver or supported mouse found".into(),
        ));
    }

    let mut permission_errors = Vec::new();
    for candidate in candidates {
        let mut transport = match HidRawTransport::open(&candidate.path) {
            Ok(transport) => transport,
            Err(error) if error.kind() == io::ErrorKind::PermissionDenied => {
                permission_errors.push(candidate.path);
                continue;
            }
            Err(error) => {
                return Err(crate::core::GWolvesError::Device(format!(
                    "Could not open {}: {error}",
                    candidate.path
                )));
            }
        };

        if candidate.pid == RECEIVER_PID {
            match handshake(&mut transport, random_nonce())? {
                Some((mid, _four_k)) => {
                    let model = model_by_mid(mid).unwrap_or("8K receiver").to_string();
                    return Ok(GWolvesDevice::new(
                        transport,
                        candidate.path,
                        true,
                        Some(mid),
                        model,
                    ));
                }
                None => continue,
            }
        }

        let model = model_by_pid(candidate.pid).unwrap_or("mouse").to_string();
        return Ok(GWolvesDevice::new(
            transport,
            candidate.path,
            false,
            None,
            model,
        ));
    }

    if !permission_errors.is_empty() {
        return Err(crate::core::GWolvesError::Device(format!(
            "Permission denied opening G-Wolves HID device {}. Add a udev uaccess rule for vendor 33e4.",
            permission_errors.join(", ")
        )));
    }
    Err(crate::core::GWolvesError::Device(
        "G-Wolves receiver did not answer the handshake".into(),
    ))
}
