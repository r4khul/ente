use ente_core::{b64, otp};
use zeroize::Zeroizing;

use crate::{Error, Result};

pub const MIGRATION_PREFIX: &str = "otpauth-migration://offline?data=";

pub struct Migration {
    pub otpauth_uris: Vec<String>,
    pub batch_id: i32,
    pub batch_size: i32,
    pub batch_index: i32,
}

pub fn parse_migration(uri: &str) -> Result<Migration> {
    let data = uri
        .strip_prefix(MIGRATION_PREFIX)
        .ok_or(Error::InvalidGoogleAuthPrefix)?;
    let encoded = urlencoding::decode(data).map_err(|_| Error::InvalidGoogleAuthExport)?;
    let payload =
        Zeroizing::new(b64::decode(&encoded).map_err(|_| Error::InvalidGoogleAuthExport)?);
    let mut migration = Migration {
        otpauth_uris: Vec::new(),
        batch_id: 0,
        batch_size: 0,
        batch_index: 0,
    };
    let mut reader = Reader { bytes: &payload };
    while let Some((number, value)) = reader.field()? {
        match (number, value) {
            (1, Value::Bytes(parameters)) => migration.otpauth_uris.push(otpauth_uri(parameters)?),
            (3, Value::Varint(size)) => migration.batch_size = size as i32,
            (4, Value::Varint(index)) => migration.batch_index = index as i32,
            (5, Value::Varint(id)) => migration.batch_id = id as i32,
            _ => {}
        }
    }
    Ok(migration)
}

fn otpauth_uri(bytes: &[u8]) -> Result<String> {
    let mut secret: &[u8] = &[];
    let mut name = "";
    let mut issuer = "";
    let mut algorithm = 0;
    let mut digits = 0;
    let mut kind = 0;
    let mut counter = 0;
    let mut reader = Reader { bytes };
    while let Some((number, value)) = reader.field()? {
        match (number, value) {
            (1, Value::Bytes(value)) => secret = value,
            (2, Value::Bytes(value)) => name = utf8(value)?,
            (3, Value::Bytes(value)) => issuer = utf8(value)?,
            (4, Value::Varint(value)) => algorithm = value,
            (5, Value::Varint(value)) => digits = value,
            (6, Value::Varint(value)) => kind = value,
            (7, Value::Varint(value)) => counter = value,
            _ => {}
        }
    }
    let algorithm = match algorithm {
        0 | 1 => "sha1",
        2 => "sha256",
        3 => "sha512",
        _ => return Err(Error::UnsupportedGoogleAuthAlgorithm),
    };
    let digits = match digits {
        0 | 1 => 6,
        2 => 8,
        _ => return Err(Error::InvalidCodeParameters),
    };
    let issuer = encode_component(issuer);
    let account = encode_component(name);
    let secret = otp::encode_secret(secret);
    let parameters =
        format!("secret={secret}&issuer={issuer}&algorithm={algorithm}&digits={digits}");
    match kind {
        0 | 2 => Ok(format!(
            "otpauth://totp/{issuer}:{account}?{parameters}&period=30"
        )),
        1 => Ok(format!(
            "otpauth://hotp/{issuer}:{account}?{parameters}&counter={}",
            counter as i64
        )),
        _ => Err(Error::UnsupportedGoogleAuthType),
    }
}

fn utf8(bytes: &[u8]) -> Result<&str> {
    std::str::from_utf8(bytes).map_err(|_| Error::InvalidGoogleAuthExport)
}

fn encode_component(value: &str) -> String {
    let mut encoded = String::with_capacity(value.len());
    for byte in value.bytes() {
        if byte.is_ascii_alphanumeric() || b"-_.!~*'()".contains(&byte) {
            encoded.push(byte as char);
        } else {
            encoded.push_str(&format!("%{byte:02X}"));
        }
    }
    encoded
}

enum Value<'a> {
    Varint(u64),
    Bytes(&'a [u8]),
    Fixed,
}

struct Reader<'a> {
    bytes: &'a [u8],
}

impl<'a> Reader<'a> {
    fn field(&mut self) -> Result<Option<(u64, Value<'a>)>> {
        if self.bytes.is_empty() {
            return Ok(None);
        }
        let tag = self.varint()?;
        let number = tag >> 3;
        if number == 0 {
            return Err(Error::InvalidGoogleAuthExport);
        }
        let value = match tag & 7 {
            0 => Value::Varint(self.varint()?),
            1 => {
                self.take(8)?;
                Value::Fixed
            }
            2 => {
                let length =
                    usize::try_from(self.varint()?).map_err(|_| Error::InvalidGoogleAuthExport)?;
                Value::Bytes(self.take(length)?)
            }
            5 => {
                self.take(4)?;
                Value::Fixed
            }
            _ => return Err(Error::InvalidGoogleAuthExport),
        };
        Ok(Some((number, value)))
    }

    fn varint(&mut self) -> Result<u64> {
        let mut value = 0;
        for shift in (0..64).step_by(7) {
            let byte = self.take(1)?[0];
            value |= u64::from(byte & 0x7f) << shift;
            if byte & 0x80 == 0 {
                return Ok(value);
            }
        }
        Err(Error::InvalidGoogleAuthExport)
    }

    fn take(&mut self, length: usize) -> Result<&'a [u8]> {
        if self.bytes.len() < length {
            return Err(Error::InvalidGoogleAuthExport);
        }
        let (taken, rest) = self.bytes.split_at(length);
        self.bytes = rest;
        Ok(taken)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::code::{Code, Kind};

    fn varint(mut value: u64) -> Vec<u8> {
        let mut bytes = Vec::new();
        while value >= 0x80 {
            bytes.push((value as u8 & 0x7f) | 0x80);
            value >>= 7;
        }
        bytes.push(value as u8);
        bytes
    }

    fn varint_field(number: u64, value: i64) -> Vec<u8> {
        [varint(number << 3), varint(value as u64)].concat()
    }

    fn bytes_field(number: u64, value: &[u8]) -> Vec<u8> {
        [&varint(number << 3 | 2), &varint(value.len() as u64), value].concat()
    }

    fn parameters(
        secret: &[u8],
        name: &str,
        issuer: &str,
        algorithm: i64,
        digits: i64,
        kind: i64,
        counter: i64,
    ) -> Vec<u8> {
        bytes_field(
            1,
            &[
                bytes_field(1, secret),
                bytes_field(2, name.as_bytes()),
                bytes_field(3, issuer.as_bytes()),
                varint_field(4, algorithm),
                varint_field(5, digits),
                varint_field(6, kind),
                varint_field(7, counter),
            ]
            .concat(),
        )
    }

    fn link(payload: &[u8]) -> String {
        format!(
            "{MIGRATION_PREFIX}{}",
            urlencoding::encode(&b64::encode(payload))
        )
    }

    const SECRET: &[u8] = &[1, 2, 3, 4, 5, 6, 7, 8];

    #[test]
    fn exports_become_otpauth_uris_with_batch_metadata() {
        let payload = [
            parameters(SECRET, "testdata@ente.io", "GitHub", 2, 2, 2, 0),
            parameters(SECRET, "counter@example.com", "Example", 1, 1, 1, 42),
            parameters(b"\xff", "no issuer & #1 (caf\u{e9}!*')", "", 0, 0, 0, 0),
            varint_field(2, 1),
            varint_field(3, 3),
            varint_field(4, 2),
            varint_field(5, -1_234_567),
        ]
        .concat();
        let migration = parse_migration(&link(&payload)).unwrap();
        assert_eq!(
            migration.otpauth_uris,
            [
                "otpauth://totp/GitHub:testdata%40ente.io?secret=AEBAGBAFAYDQQ===&issuer=GitHub&algorithm=sha256&digits=8&period=30",
                "otpauth://hotp/Example:counter%40example.com?secret=AEBAGBAFAYDQQ===&issuer=Example&algorithm=sha1&digits=6&counter=42",
                "otpauth://totp/:no%20issuer%20%26%20%231%20(caf%C3%A9!*')?secret=74======&issuer=&algorithm=sha1&digits=6&period=30",
            ]
        );
        assert_eq!(
            (
                migration.batch_id,
                migration.batch_size,
                migration.batch_index
            ),
            (-1_234_567, 3, 2)
        );
        let codes: Vec<_> = migration
            .otpauth_uris
            .iter()
            .map(|uri| Code::from_uri(uri).unwrap())
            .collect();
        assert_eq!(codes[0].name(), "GitHub (testdata@ente.io)");
        assert!(matches!(codes[0].kind, Kind::Totp));
        assert_eq!(codes[0].generate(59).unwrap(), ("36687345".into(), 60));
        assert!(matches!(codes[1].kind, Kind::Hotp));
        assert_eq!(codes[2].name(), "no issuer & #1 (caf\u{e9}!*')");
        let empty = parse_migration(&link(&[])).unwrap();
        assert!(empty.otpauth_uris.is_empty());
        assert_eq!(
            (empty.batch_id, empty.batch_size, empty.batch_index),
            (0, 0, 0)
        );
        let padded = link(&varint_field(3, 1));
        assert!(padded.ends_with("%3D"));
        assert_eq!(parse_migration(&padded).unwrap().batch_size, 1);
    }

    #[test]
    fn unsupported_parameters_are_rejected() {
        for (algorithm, digits, kind, expected) in [
            (4, 1, 2, Error::UnsupportedGoogleAuthAlgorithm),
            (5, 1, 2, Error::UnsupportedGoogleAuthAlgorithm),
            (1, 3, 2, Error::InvalidCodeParameters),
            (1, 1, 3, Error::UnsupportedGoogleAuthType),
        ] {
            let payload = parameters(SECRET, "alice", "Example", algorithm, digits, kind, 0);
            let Err(error) = parse_migration(&link(&payload)) else {
                panic!("{algorithm} {digits} {kind} parsed");
            };
            assert_eq!(
                std::mem::discriminant(&error),
                std::mem::discriminant(&expected),
                "{error}"
            );
        }
    }

    #[test]
    fn unknown_and_mismatched_fields_are_skipped() {
        let unknown = [
            varint_field(9, 7),
            [varint(10 << 3 | 1), vec![0; 8]].concat(),
            bytes_field(11, b"future"),
            [varint(12 << 3 | 5), vec![0; 4]].concat(),
            bytes_field(3, b"wrong wire type"),
        ]
        .concat();
        let entry = [
            bytes_field(1, SECRET),
            bytes_field(2, b"alice"),
            unknown.clone(),
            bytes_field(3, b"Example"),
            varint_field(4, 1),
        ]
        .concat();
        let payload = [
            unknown.clone(),
            bytes_field(1, &entry),
            varint_field(4, 1),
            unknown,
            varint_field(3, 2),
        ]
        .concat();
        let migration = parse_migration(&link(&payload)).unwrap();
        assert_eq!(
            migration.otpauth_uris,
            [
                "otpauth://totp/Example:alice?secret=AEBAGBAFAYDQQ===&issuer=Example&algorithm=sha1&digits=6&period=30"
            ]
        );
        assert_eq!(
            (
                migration.batch_id,
                migration.batch_size,
                migration.batch_index
            ),
            (0, 2, 1)
        );
    }

    #[test]
    fn malformed_input_is_rejected() {
        assert!(matches!(
            parse_migration("otpauth://totp/alice?secret=MY"),
            Err(Error::InvalidGoogleAuthPrefix)
        ));
        let payload = parameters(SECRET, "alice", "Example", 1, 1, 2, 0);
        for cut in 1..payload.len() {
            assert!(
                matches!(
                    parse_migration(&link(&payload[..cut])),
                    Err(Error::InvalidGoogleAuthExport)
                ),
                "{cut}"
            );
        }
        for payload in [
            vec![0x80; 11],
            varint_field(0, 1),
            varint(1 << 3 | 3),
            varint(1 << 3 | 4),
            [varint(1 << 3 | 2), varint(u64::MAX)].concat(),
            bytes_field(1, &bytes_field(2, b"\xff")),
        ] {
            assert!(
                matches!(
                    parse_migration(&link(&payload)),
                    Err(Error::InvalidGoogleAuthExport)
                ),
                "{payload:?}"
            );
        }
        for data in ["%zz", "not base64!", "QUJD%80"] {
            assert!(matches!(
                parse_migration(&format!("{MIGRATION_PREFIX}{data}")),
                Err(Error::InvalidGoogleAuthExport)
            ));
        }
    }
}
