use std::fmt;
use std::time::Duration;

use crate::core::PAYLOAD_LENGTH;

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum TransportError {
    Io(String),
    ShortWrite { written: usize, expected: usize },
}

impl fmt::Display for TransportError {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Io(message) => formatter.write_str(message),
            Self::ShortWrite { written, expected } => {
                write!(formatter, "Short HID write ({written}/{expected} bytes)")
            }
        }
    }
}

impl std::error::Error for TransportError {}

/// Inverted external capability for one request/response HID transaction.
///
/// The adapter owns framing, retries, and timeout mechanics; the device layer
/// only sees complete 16-byte protocol payloads.
pub trait HidTransport {
    fn transact(
        &mut self,
        payload: [u8; PAYLOAD_LENGTH],
        timeout: Duration,
        attempts: u8,
    ) -> Result<Option<[u8; PAYLOAD_LENGTH]>, TransportError>;
}
