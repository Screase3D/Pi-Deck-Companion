//! What Bluetooth devices say about themselves while they wait for somebody:
//! who has built them, what they are, and sometimes what they measure.

use std::collections::HashMap;

use serde::Serialize;

/// What came through the air, as BlueZ hands it on.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Heard {
    pub makers: HashMap<u16, Vec<u8>>,
    /// The key is the short number of the service.
    pub services: HashMap<u16, Vec<u8>>,
    pub offers: Vec<u16>,
}

/// One reading of a sensor.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Reading {
    /// `temperature`, `humidity`, `battery` and so on.
    pub kind: &'static str,
    pub value: f64,
}

#[derive(Clone, Debug, Default, PartialEq, Serialize)]
pub struct Meaning {
    /// `tracker`, `beacon`, `sensor`, `phone`, `headphones`, `watch` …
    pub kind: &'static str,
    /// For somebody to read, such as `iBeacon` or `BTHome`.
    pub label: String,
    pub readings: Vec<Reading>,
    /// Away from whoever it belongs to, so it tells everybody where it is.
    pub alone: bool,
    /// Values belong to somebody who has the key.
    pub locked: bool,
}

fn short(bytes: &[u8]) -> Option<u16> {
    Some(u16::from_le_bytes(bytes.get(..2)?.try_into().ok()?))
}

fn signed(bytes: &[u8]) -> Option<i16> {
    Some(i16::from_le_bytes(bytes.get(..2)?.try_into().ok()?))
}

/// The open format of many home-made and some bought sensors, version 2.
fn bthome(data: &[u8]) -> Option<Meaning> {
    let (&info, mut rest) = data.split_first()?;
    let mut meaning = Meaning {
        kind: "sensor",
        label: "BTHome".into(),
        locked: info & 1 != 0,
        ..Meaning::default()
    };
    if info >> 5 != 2 {
        return None;
    }
    while let (false, Some((&id, more))) = (meaning.locked, rest.split_first()) {
        // Name, length, and what one step of it is worth.
        let (kind, size, step, minus): (_, usize, f64, bool) = match id {
            0x00 => ("", 1, 1.0, false),
            0x01 => ("battery", 1, 1.0, false),
            0x02 => ("temperature", 2, 0.01, true),
            0x03 => ("humidity", 2, 0.01, false),
            0x04 => ("pressure", 3, 0.01, false),
            0x05 => ("light", 3, 0.01, false),
            0x06 => ("mass", 2, 0.01, false),
            0x08 => ("dew-point", 2, 0.01, true),
            0x0a => ("energy", 3, 0.001, false),
            0x0b => ("power", 3, 0.01, false),
            0x0c => ("voltage", 2, 0.001, false),
            0x0d | 0x0e => ("dust", 2, 1.0, false),
            0x12 => ("co2", 2, 1.0, false),
            0x13 => ("tvoc", 2, 1.0, false),
            0x14 => ("moisture", 2, 0.01, false),
            0x2e => ("humidity", 1, 1.0, false),
            0x2f => ("moisture", 1, 1.0, false),
            0x3a => ("button", 1, 1.0, false),
            0x40 => ("", 2, 1.0, false),
            0x45 => ("temperature", 2, 0.1, true),
            0x57 => ("temperature", 1, 1.0, true),
            // On or off: doors, motion, light and so on.
            0x0f..=0x11 | 0x15..=0x2d => ("contact", 1, 1.0, false),
            // Nobody knows how long the rest is.
            _ => break,
        };
        let Some(bytes) = more.get(..size) else { break };
        let mut raw = bytes
            .iter()
            .rev()
            .fold(0i64, |sum, b| (sum << 8) | i64::from(*b));
        if minus && (raw >> (8 * size - 1)) & 1 != 0 {
            raw -= 1 << (8 * size);
        }
        if !kind.is_empty() {
            meaning.readings.push(Reading {
                kind,
                value: round(raw as f64 * step),
            });
        }
        rest = &more[size..];
    }
    Some(meaning)
}

fn round(value: f64) -> f64 {
    (value * 1000.0).round() / 1000.0
}

/// The small thermometers of Xiaomi with the software of others on them.
fn atc(data: &[u8]) -> Option<Meaning> {
    let of = |kind, value: f64| Reading {
        kind,
        value: round(value),
    };
    let big = |at: usize| Some(i16::from_be_bytes(data.get(at..at + 2)?.try_into().ok()?));
    let readings = match data.len() {
        // The first one had everything the other way round.
        13 => vec![
            of("temperature", f64::from(big(6)?) / 10.0),
            of("humidity", f64::from(data[8])),
            of("battery", f64::from(data[9])),
        ],
        15 => vec![
            of("temperature", f64::from(signed(&data[6..])?) / 100.0),
            of("humidity", f64::from(short(&data[8..])?) / 100.0),
            of("battery", f64::from(data[12])),
        ],
        _ => return None,
    };
    Some(Meaning {
        kind: "sensor",
        label: "ATC".into(),
        readings,
        ..Meaning::default()
    })
}

fn ruuvi(data: &[u8]) -> Option<Meaning> {
    if data.first() != Some(&5) || data.len() < 15 {
        return None;
    }
    let word = |at: usize| u16::from_be_bytes([data[at], data[at + 1]]);
    let of = |kind, value: f64| Reading {
        kind,
        value: round(value),
    };
    Some(Meaning {
        kind: "sensor",
        label: "RuuviTag".into(),
        readings: vec![
            of("temperature", f64::from(word(1) as i16) * 0.005),
            of("humidity", f64::from(word(3)) * 0.0025),
            of("pressure", (f64::from(word(5)) + 50_000.0) / 100.0),
            of("voltage", f64::from(1600 + (word(13) >> 5)) / 1000.0),
        ],
        ..Meaning::default()
    })
}

/// Devices of Apple put several messages behind each other.
fn apple(mut data: &[u8]) -> Option<Meaning> {
    let of = |kind, label: &str| Meaning {
        kind,
        label: label.into(),
        ..Meaning::default()
    };
    let mut found = None;
    while let [kind, size, rest @ ..] = data {
        let size = usize::from(*size);
        let body = rest.get(..size)?;
        match kind {
            0x02 if size == 0x15 => return Some(of("beacon", "iBeacon")),
            // Long means that nobody it belongs to has been near for a while.
            0x12 => {
                let alone = size == 0x19;
                let kind = match body.first().map_or(0, |b| (b >> 4) & 3) {
                    1 => Some(("tracker", "AirTag")),
                    2 => Some(("tracker", "Apple Find My")),
                    3 => Some(("headphones", "AirPods")),
                    // Phones and computers take part as well.
                    _ if alone => Some(("tracker", "Apple Find My")),
                    _ => None,
                };
                match kind {
                    Some((kind, label)) => {
                        return Some(Meaning {
                            alone,
                            ..of(kind, label)
                        });
                    }
                    None => found = found.or_else(|| Some(of("phone", "iPhone, iPad, Mac"))),
                }
            }
            0x07 => return Some(of("headphones", "AirPods")),
            0x09 => found = Some(of("tv", "AirPlay")),
            0x0b => found = Some(of("watch", "Apple Watch")),
            0x05 | 0x0c | 0x0e | 0x0f | 0x10 => {
                found = found.or_else(|| Some(of("phone", "iPhone, iPad, Mac")));
            }
            _ => {}
        }
        data = &rest[size..];
    }
    found
}

/// The most telling of everything a device has said.
pub fn read(heard: &Heard) -> Meaning {
    let of = |kind, label: &str| Meaning {
        kind,
        label: label.into(),
        ..Meaning::default()
    };
    let service = |number: u16| heard.services.get(&number);
    // Trackers of others. Those of Google use the number of Eddystone.
    if let Some(data) = service(0xfeaa) {
        return match data.first() {
            Some(kind @ (0x40 | 0x41)) => Meaning {
                alone: *kind == 0x41,
                ..of("tracker", "Google Find Hub")
            },
            _ => of("beacon", "Eddystone"),
        };
    }
    if let Some(data) = service(0xfcb2) {
        return Meaning {
            alone: data.get(1).is_some_and(|b| b & 1 == 0),
            ..of("tracker", "Tracker")
        };
    }
    if let Some(data) = service(0xfd5a) {
        // Three bits say how long nobody has been there.
        let state = data.first().map_or(0, |b| b & 7);
        return Meaning {
            alone: matches!(state, 2 | 3),
            ..of("tracker", "Samsung SmartTag")
        };
    }
    if service(0xfeed).is_some() || heard.offers.contains(&0xfeed) || heard.offers.contains(&0xfeec)
    {
        return of("tracker", "Tile");
    }
    if let Some(meaning) = service(0xfcd2).and_then(|d| bthome(d)) {
        return meaning;
    }
    if let Some(meaning) = service(0x181a).and_then(|d| atc(d)) {
        return meaning;
    }
    if service(0xfe95).is_some() {
        return Meaning {
            locked: true,
            ..of("sensor", "Xiaomi")
        };
    }
    if let Some(meaning) = heard.makers.get(&0x0499).and_then(|d| ruuvi(d)) {
        return meaning;
    }
    if let Some(meaning) = heard.makers.get(&0x004c).and_then(|d| apple(d)) {
        return meaning;
    }
    if service(0xfe2c).is_some() {
        return of("headphones", "Google Fast Pair");
    }
    if let Some(data) = heard.makers.get(&0x0006) {
        // The second message is about a computer in the neighbourhood.
        return if data.first() == Some(&1) {
            of("computer", "Windows")
        } else {
            of("mouse", "Swift Pair")
        };
    }
    if service(0xfff6).is_some() || heard.offers.contains(&0xfff6) {
        return of("home", "Matter");
    }
    if heard.makers.contains_key(&0x07d0) {
        return of("home", "Tuya");
    }
    let offers = |number: u16| heard.offers.contains(&number);
    match () {
        () if offers(0x180d) => of("heart", ""),
        () if offers(0x1812) => of("keyboard", ""),
        () if offers(0x1816) || offers(0x1818) || offers(0x1826) => of("sport", ""),
        () if offers(0x1809) || offers(0x1810) || offers(0x1808) => of("health", ""),
        () if offers(0x181a) => of("sensor", ""),
        () if offers(0x110b) || offers(0x184e) => of("headphones", ""),
        () => Meaning::default(),
    }
}

/// Kinds of devices with the older Bluetooth, from the number they send.
pub fn class(number: u32) -> &'static str {
    match ((number >> 8) & 0x1f, (number >> 2) & 0x3f) {
        (1, _) => "computer",
        (2, _) => "phone",
        (3, _) => "router",
        (4, 1 | 2 | 6) => "headphones",
        (4, 11..=18) => "tv",
        (4, _) => "speaker",
        (5, minor) if minor & 0x10 != 0 => "keyboard",
        (5, minor) if minor & 0x20 != 0 => "mouse",
        (5, 1 | 2) => "controller",
        (6, _) => "printer",
        (7, _) => "watch",
        (9, _) => "health",
        _ => "",
    }
}

/// The same for the newer one.
pub fn appearance(number: u16) -> &'static str {
    match number >> 6 {
        1 => "phone",
        2 => "computer",
        3 => "watch",
        5 => "tv",
        8 => "tracker",
        12 | 21 => "sensor",
        13 => "heart",
        15 => match number & 0x3f {
            1 => "keyboard",
            2 => "mouse",
            3 | 4 => "controller",
            _ => "keyboard",
        },
        18 | 17 => "sport",
        33 => "speaker",
        37 => "headphones",
        _ => "",
    }
}

/// What a device can do, for whoever looks into it.
pub fn part(number: u16) -> &'static str {
    match number {
        0x1800 => "Generic Access",
        0x1801 => "Generic Attribute",
        0x1802 => "Immediate Alert",
        0x1803 => "Link Loss",
        0x1804 => "Tx Power",
        0x1805 => "Current Time",
        0x1808 => "Glucose",
        0x1809 => "Health Thermometer",
        0x180a => "Device Information",
        0x180d => "Heart Rate",
        0x180f => "Battery",
        0x1810 => "Blood Pressure",
        0x1812 => "Human Interface Device",
        0x1814 => "Running Speed and Cadence",
        0x1816 => "Cycling Speed and Cadence",
        0x1818 => "Cycling Power",
        0x181a => "Environmental Sensing",
        0x181b => "Body Composition",
        0x181c => "User Data",
        0x181d => "Weight Scale",
        0x1826 => "Fitness Machine",
        0x1844 => "Volume Control",
        0x184e => "Audio Stream Control",
        0x2a00 => "Device Name",
        0x2a01 => "Appearance",
        0x2a04 => "Preferred Connection",
        0x2a05 => "Service Changed",
        0x2a07 => "Tx Power Level",
        0x2a19 => "Battery Level",
        0x2a23 => "System ID",
        0x2a24 => "Model Number",
        0x2a25 => "Serial Number",
        0x2a26 => "Firmware Revision",
        0x2a27 => "Hardware Revision",
        0x2a28 => "Software Revision",
        0x2a29 => "Manufacturer Name",
        0x2a2b => "Current Time",
        0x2a37 => "Heart Rate Measurement",
        0x2a38 => "Body Sensor Location",
        0x2a50 => "PnP ID",
        0x2a6d => "Pressure",
        0x2a6e => "Temperature",
        0x2a6f => "Humidity",
        0x2aa6 => "Central Address Resolution",
        0x2b29 => "Client Supported Features",
        0x2b2a => "Database Hash",
        0xfe59 => "Nordic DFU",
        0xfcd2 => "BTHome",
        0xfe95 => "Xiaomi",
        0xfff6 => "Matter",
        _ => "",
    }
}

/// The short number in `0000180f-0000-1000-8000-00805f9b34fb`.
pub fn number(uuid: &str) -> Option<u16> {
    let (head, tail) = uuid.split_once('-')?;
    (tail == "0000-1000-8000-00805f9b34fb" && head.starts_with("0000"))
        .then(|| u16::from_str_radix(&head[4..], 16).ok())
        .flatten()
}

/// A value the way somebody can read it.
pub fn show(number: Option<u16>, bytes: &[u8]) -> String {
    let plain = match number {
        Some(0x2a19) => bytes.first().map(|b| format!("{b} %")),
        Some(0x2a6e) => signed(bytes).map(|t| format!("{:.1} °C", f64::from(t) / 100.0)),
        Some(0x2a6f) => short(bytes).map(|h| format!("{:.1} %", f64::from(h) / 100.0)),
        Some(0x2a07) => bytes.first().map(|b| format!("{} dBm", *b as i8)),
        _ => None,
    };
    if let Some(text) = plain {
        return text;
    }
    let ended = bytes.strip_suffix(&[0]).unwrap_or(bytes);
    match std::str::from_utf8(ended) {
        Ok(text) if !text.is_empty() && text.chars().all(|c| !c.is_control()) => text.to_owned(),
        _ => {
            let more = if bytes.len() > 20 { " …" } else { "" };
            bytes
                .iter()
                .take(20)
                .map(|b| format!("{b:02X}"))
                .collect::<Vec<_>>()
                .join(" ")
                + more
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn service(number: u16, data: &[u8]) -> Heard {
        Heard {
            services: HashMap::from([(number, data.to_vec())]),
            ..Heard::default()
        }
    }
    fn maker(number: u16, data: &[u8]) -> Heard {
        Heard {
            makers: HashMap::from([(number, data.to_vec())]),
            ..Heard::default()
        }
    }
    fn values(meaning: &Meaning) -> Vec<(&str, f64)> {
        meaning.readings.iter().map(|r| (r.kind, r.value)).collect()
    }

    #[test]
    fn reads_sensors() {
        // The example of bthome.io: 25.06 degrees, 50.55 percent.
        let one = read(&service(
            0xfcd2,
            &[0x40, 0x02, 0xca, 0x09, 0x03, 0xbf, 0x13],
        ));
        assert_eq!(values(&one), [("temperature", 25.06), ("humidity", 50.55)]);
        // Below zero, and something unknown at the end.
        let cold = read(&service(
            0xfcd2,
            &[0x40, 0x01, 0x5d, 0x02, 0x0c, 0xfe, 0xf0, 1, 2],
        ));
        assert_eq!(values(&cold), [("battery", 93.0), ("temperature", -5.0)]);
        let locked = read(&service(0xfcd2, &[0x41, 0x02, 0xca, 0x09]));
        assert!(locked.locked && locked.readings.is_empty());
        let old = read(&service(
            0x181a,
            &[1, 2, 3, 4, 5, 6, 0x00, 0xd7, 45, 88, 0x0b, 0x7c, 1],
        ));
        assert_eq!(
            values(&old),
            [("temperature", 21.5), ("humidity", 45.0), ("battery", 88.0)]
        );
        // The example from the documents of Ruuvi.
        let tag = read(&maker(
            0x0499,
            &[
                5, 0x12, 0xfc, 0x53, 0x94, 0xc3, 0x7c, 0, 4, 0xff, 0xfc, 4, 0x0c, 0xac, 0x36, 0x42,
                0, 0xcd,
            ],
        ));
        assert_eq!(
            values(&tag),
            [
                ("temperature", 24.3),
                ("humidity", 53.49),
                ("pressure", 1000.44),
                ("voltage", 2.977)
            ]
        );
    }

    #[test]
    fn nothing_breaks_on_half_a_message() {
        for number in [0xfcd2, 0x181a, 0xfeaa, 0xfcb2, 0xfd5a] {
            for size in 0..16 {
                let _ = read(&service(number, &vec![0x42; size]));
            }
        }
        for number in [0x004c, 0x0499, 0x0006] {
            for size in 0..30 {
                let _ = read(&maker(number, &vec![0x05; size]));
                let _ = read(&maker(number, &vec![0xff; size]));
            }
        }
    }

    #[test]
    fn knows_trackers() {
        let mut lost = vec![0x12, 0x19, 0x10];
        lost.extend([0; 24]);
        let tag = read(&maker(0x004c, &lost));
        assert_eq!((tag.label.as_str(), tag.alone), ("AirTag", true));
        let near = read(&maker(0x004c, &[0x12, 0x02, 0x54, 0x01]));
        assert_eq!((near.kind, near.alone), ("tracker", false));
        let phone = read(&maker(0x004c, &[0x12, 0x02, 0x00, 0x01]));
        assert_eq!(phone.kind, "phone");
        assert_eq!(read(&service(0xfd5a, &[0x13, 0])).label, "Samsung SmartTag");
        assert!(read(&service(0xfeaa, &[0x41, 0])).alone);
        assert_eq!(read(&service(0xfeaa, &[0x10, 0])).kind, "beacon");
    }

    #[test]
    fn knows_what_it_is() {
        let mut beacon = vec![0x02, 0x15];
        beacon.extend([0; 21]);
        assert_eq!(read(&maker(0x004c, &beacon)).label, "iBeacon");
        assert_eq!(
            read(&maker(0x004c, &[0x10, 0x02, 0x0b, 0x00])).kind,
            "phone"
        );
        assert_eq!(class(0x24_0404), "headphones");
        assert_eq!(class(0x5a_020c), "phone");
        assert_eq!(class(0x00_2508), "controller");
        assert_eq!(appearance(0x03c1), "keyboard");
        assert_eq!(number("0000180f-0000-1000-8000-00805f9b34fb"), Some(0x180f));
        assert_eq!(number("6e400001-b5a3-f393-e0a9-e50e24dcca9e"), None);
    }

    #[test]
    fn shows_values() {
        assert_eq!(show(Some(0x2a19), &[87]), "87 %");
        assert_eq!(show(Some(0x2a29), b"Espressif\0"), "Espressif");
        assert_eq!(show(None, &[1, 0xff]), "01 FF");
        assert!(show(None, &[0; 64]).ends_with('…'));
        assert_eq!(show(Some(0x2a19), &[]), "");
    }
}
