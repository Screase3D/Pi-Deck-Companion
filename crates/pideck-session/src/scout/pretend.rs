//! A made-up neighbourhood, for tests and for a computer without a radio. It
//! says the same things in the same words as the real one.

use std::collections::{BTreeMap, BTreeSet, HashMap};
use std::fmt::Write;
use std::time::Duration;

use anyhow::Result;
use tokio::sync::mpsc;

use super::blue::{Change, Event};
use super::lan::{Around, Device, Port};
use super::look::{Part, Service};
use super::wifi::Link;
use super::{News, tell};

/// Goes up and down a little, everywhere in another way.
fn wave(step: u32, seed: u32, size: f32) -> f32 {
    let at = f64::from(step) * 0.7 + f64::from(seed) * 1.9;
    (at.sin() * 0.6 + (at * 2.3).sin() * 0.4) as f32 * size
}

struct Router {
    mac: &'static str,
    name: &'static str,
    channel: u32,
    width: u32,
    signal: f32,
    generation: u8,
    lock: &'static str,
    load: u32,
    clients: u32,
}

const ROUTERS: [Router; 11] = [
    Router {
        mac: "d8:3a:dd:10:00:01",
        name: "Werkstatt",
        channel: 36,
        width: 80,
        signal: -47.0,
        generation: 6,
        lock: "wpa3+",
        load: 58,
        clients: 9,
    },
    Router {
        mac: "da:3a:dd:10:00:02",
        name: "Werkstatt",
        channel: 6,
        width: 20,
        signal: -44.0,
        generation: 6,
        lock: "wpa3+",
        load: 92,
        clients: 14,
    },
    Router {
        mac: "9c:c7:a6:20:00:01",
        name: "Nachbar 12",
        channel: 1,
        width: 20,
        signal: -63.0,
        generation: 4,
        lock: "wpa2",
        load: 120,
        clients: 6,
    },
    Router {
        mac: "9c:c7:a6:20:00:02",
        name: "Nachbar 12",
        channel: 100,
        width: 80,
        signal: -74.0,
        generation: 5,
        lock: "wpa2",
        load: 20,
        clients: 2,
    },
    Router {
        mac: "50:91:e3:30:00:01",
        name: "Dachgeschoss",
        channel: 11,
        width: 40,
        signal: -71.0,
        generation: 4,
        lock: "wpa2-tkip",
        load: 77,
        clients: 4,
    },
    Router {
        mac: "50:91:e3:30:00:02",
        name: "Dachgeschoss 5G",
        channel: 44,
        width: 40,
        signal: -79.0,
        generation: 5,
        lock: "wpa2",
        load: 31,
        clients: 3,
    },
    Router {
        mac: "70:3a:cb:40:00:01",
        name: "Praxis",
        channel: 6,
        width: 20,
        signal: -68.0,
        generation: 6,
        lock: "enterprise",
        load: 140,
        clients: 11,
    },
    Router {
        mac: "72:3a:cb:40:00:02",
        name: "Praxis Gast",
        channel: 6,
        width: 20,
        signal: -69.0,
        generation: 6,
        lock: "open",
        load: 140,
        clients: 1,
    },
    Router {
        mac: "00:14:6c:50:00:01",
        name: "",
        channel: 3,
        width: 20,
        signal: -84.0,
        generation: 4,
        lock: "wpa2",
        load: 40,
        clients: 1,
    },
    Router {
        mac: "a4:2b:b0:60:00:01",
        name: "Hinterhaus",
        channel: 1,
        width: 20,
        signal: -86.0,
        generation: 3,
        lock: "wep",
        load: 10,
        clients: 0,
    },
    Router {
        mac: "e8:48:b8:70:00:01",
        name: "Glasfaser-EG",
        channel: 149,
        width: 80,
        signal: -77.0,
        generation: 7,
        lock: "wpa3",
        load: 15,
        clients: 5,
    },
];

pub fn scan(step: u32) -> String {
    let mut out = String::new();
    for (at, r) in ROUTERS.iter().enumerate() {
        let freq = if r.channel < 15 {
            2407 + 5 * r.channel
        } else {
            5000 + 5 * r.channel
        };
        let signal = r.signal + wave(step, at as u32, 4.0);
        let _ = writeln!(
            out,
            "BSS {}(on wlan0){}",
            r.mac,
            if at == 0 { " -- associated" } else { "" }
        );
        let _ = writeln!(
            out,
            "\tfreq: {freq}.0\n\tcapability: ESS{} (0x0411)",
            if r.lock == "open" { "" } else { " Privacy" }
        );
        let _ = writeln!(out, "\tsignal: {signal:.2} dBm\n\tSSID: {}", r.name);
        let _ = writeln!(
            out,
            "\tBSS Load:\n\t\t * station count: {}\n\t\t * channel utilisation: {}/255",
            r.clients, r.load
        );
        let suites = match r.lock {
            "wpa3+" => "PSK SAE",
            "wpa3" => "SAE",
            "enterprise" => "IEEE 802.1X",
            _ => "PSK",
        };
        if !matches!(r.lock, "open" | "wep") {
            let pair = if r.lock == "wpa2-tkip" {
                "CCMP TKIP"
            } else {
                "CCMP"
            };
            let shield = match r.lock {
                "wpa3+" => "MFP-capable ",
                "wpa3" => "MFP-required MFP-capable ",
                _ => "",
            };
            let _ = writeln!(
                out,
                "\tRSN:\t * Version: 1\n\t\t * Pairwise ciphers: {pair}\n\t\t * Authentication suites: {suites}\n\t\t * Capabilities: 16-PTKSA-RC {shield}(0x008c)"
            );
        }
        for (from, name) in [(4, "HT"), (5, "VHT"), (6, "HE"), (7, "EHT")] {
            if r.generation >= from && (name != "VHT" || r.channel > 14) {
                let _ = writeln!(out, "\t{name} capabilities:");
            }
        }
        if r.width > 20 {
            let _ = writeln!(
                out,
                "\tHT operation:\n\t\t * secondary channel offset: {}",
                if r.channel == 11 { "below" } else { "above" }
            );
        }
        if r.width == 80 {
            let _ = writeln!(
                out,
                "\tVHT operation:\n\t\t * channel width: 1 (80 MHz)\n\t\t * center freq segment 1: {}\n\t\t * center freq segment 2: 0",
                r.channel + 6
            );
        }
        // The one the deck is in has a button for guests.
        if at == 0 || at == 4 {
            out.push_str("\tWPS:\t * Version: 1.0\n");
        }
    }
    out
}

pub fn link(step: u32) -> Link {
    let signal = -50.0 + wave(step, 3, 7.0);
    Link {
        connected: true,
        name: "Werkstatt".into(),
        bssid: ROUTERS[0].mac.into(),
        signal: signal.round() as i32,
        channel: 36,
        band: "5",
        width: 80,
        down: Some(390.0 + wave(step, 5, 40.0).round()),
        up: Some(351.0 + wave(step, 6, 30.0).round()),
        lost: Some(u64::from(step / 7)),
    }
}

/// Address, random, name, class, signal, and what it says.
type Sample = (
    &'static str,
    bool,
    &'static str,
    u32,
    f32,
    &'static [(u16, &'static [u8])],
    &'static [(u16, &'static [u8])],
    &'static [u16],
);

const LOST: [u8; 27] = [
    0x12, 0x19, 0x10, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
];

const THINGS: [Sample; 11] = [
    (
        "41:42:7e:00:00:01",
        false,
        "Lautsprecher",
        0x24_0414,
        -42.0,
        &[],
        &[],
        &[0x110b, 0x111e],
    ),
    (
        "e4:17:d8:00:00:02",
        false,
        "Gamepad",
        0x00_2508,
        -51.0,
        &[],
        &[],
        &[0x1812, 0x180f],
    ),
    (
        "a4:c1:38:00:00:03",
        false,
        "Thermo Bad",
        0,
        -66.0,
        &[],
        &[(
            0xfcd2,
            &[0x40, 0x01, 0x5b, 0x02, 0x5a, 0x08, 0x03, 0x9a, 0x17],
        )],
        &[],
    ),
    (
        "a4:c1:38:00:00:04",
        false,
        "Thermo Balkon",
        0,
        -78.0,
        &[],
        &[(
            0xfcd2,
            &[0x40, 0x01, 0x48, 0x02, 0x3e, 0xfe, 0x03, 0x5c, 0x21],
        )],
        &[],
    ),
    (
        "e1:09:4a:00:00:05",
        true,
        "",
        0,
        -58.0,
        &[(0x004c, &LOST)],
        &[],
        &[],
    ),
    (
        "5d:20:9b:00:00:06",
        true,
        "",
        0,
        -73.0,
        &[(0x004c, &[0x10, 0x05, 0x0b, 0x1c, 1, 2, 3])],
        &[],
        &[],
    ),
    (
        "f0:9e:9e:00:00:07",
        false,
        "esp-werkbank",
        0,
        -55.0,
        &[(0x02e5, &[1, 2])],
        &[],
        &[0x180a, 0x180f],
    ),
    (
        "64:1b:2f:00:00:08",
        false,
        "Fernseher",
        0x08_043c,
        -69.0,
        &[(0x0075, &[0x42, 4])],
        &[],
        &[0x110a],
    ),
    (
        "d2:33:5e:00:00:09",
        true,
        "Pulsgurt",
        0,
        -81.0,
        &[],
        &[],
        &[0x180d, 0x180f],
    ),
    (
        "7a:10:c3:00:00:0a",
        true,
        "",
        0,
        -88.0,
        &[(0x0006, &[1, 9, 0x20])],
        &[],
        &[],
    ),
    (
        "ac:23:3f:00:00:0b",
        false,
        "",
        0,
        -84.0,
        &[(
            0x004c,
            &[
                0x02, 0x15, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 2, 0xc5,
            ],
        )],
        &[],
        &[],
    ),
];

fn id(address: &str) -> String {
    format!(
        "/org/bluez/hci0/dev_{}",
        address.replace(':', "_").to_uppercase()
    )
}

pub async fn blue(out: mpsc::Sender<Event>) -> Result<()> {
    let table = |list: &[(u16, &[u8])]| {
        Some(
            list.iter()
                .map(|(n, d)| (*n, d.to_vec()))
                .collect::<HashMap<_, _>>(),
        )
    };
    for (at, (address, random, name, class, signal, makers, services, offers)) in
        THINGS.iter().enumerate()
    {
        let change = Change {
            address: Some((*address).into()),
            random: Some(*random),
            name: Some((*name).into()),
            class: (*class > 0).then_some(*class),
            makers: table(makers),
            services: table(services),
            offers: Some(offers.to_vec()),
            signal: Some(*signal as i16),
            paired: Some(at < 2),
            connected: Some(at == 1),
            battery: (at == 1).then_some(76),
            ..Change::default()
        };
        out.send(Event::Changed(id(address), change)).await?;
    }
    for step in 1u32.. {
        tokio::time::sleep(Duration::from_millis(250)).await;
        for (at, sample) in THINGS.iter().enumerate() {
            // Each of them speaks at its own pace.
            if step % (1 + at as u32 % 3) == 0 {
                let signal = sample.4 + wave(step, at as u32, 6.0);
                let change = Change {
                    signal: Some(signal as i16),
                    ..Change::default()
                };
                out.send(Event::Changed(id(sample.0), change)).await?;
            }
        }
    }
    Ok(())
}

pub fn inside() -> Vec<Service> {
    let part = |uuid: &str, name, can: &[&str], value: &str| Part {
        uuid: uuid.into(),
        name,
        can: can.iter().map(|c| (*c).to_owned()).collect(),
        value: value.into(),
        locked: value.is_empty() && can.contains(&"read"),
    };
    vec![
        Service {
            uuid: "0x180A".into(),
            name: "Device Information",
            parts: vec![
                part("0x2A29", "Manufacturer Name", &["read"], "Werkbank"),
                part("0x2A24", "Model Number", &["read"], "WB-1"),
                part("0x2A26", "Firmware Revision", &["read"], "2.4.1"),
            ],
        },
        Service {
            uuid: "0x180F".into(),
            name: "Battery",
            parts: vec![part("0x2A19", "Battery Level", &["read", "notify"], "83 %")],
        },
        Service {
            uuid: "6e400001-b5a3-f393-e0a9-e50e24dcca9e".into(),
            name: "",
            parts: vec![
                part("6e400002-b5a3-f393-e0a9-e50e24dcca9e", "", &["write"], ""),
                part(
                    "6e400003-b5a3-f393-e0a9-e50e24dcca9e",
                    "",
                    &["read", "notify"],
                    "",
                ),
            ],
        },
    ]
}

pub async fn lan(names: &BTreeMap<String, String>) -> Around {
    let of = |last: u8, mac: &str, name: &str, kind, maker: &str, offers: &[&'static str]| Device {
        ip: format!("192.0.2.{last}"),
        mac: mac.into(),
        given: names.get(mac).is_some_and(|n| !n.is_empty()),
        name: names
            .get(mac)
            .filter(|n| !n.is_empty())
            .cloned()
            .unwrap_or_else(|| name.into()),
        kind,
        maker: maker.into(),
        offers: offers.iter().copied().collect::<BTreeSet<_>>(),
        ..Device::default()
    };
    let all = vec![
        Device {
            gateway: true,
            model: "Heimrouter 7".into(),
            ..of(1, "9c:c7:a6:00:00:01", "router", "router", "AVM", &["Web"])
        },
        of(
            5,
            "f8:b4:6a:00:00:05",
            "proxmox",
            "server",
            "Hewlett Packard",
            &["SSH"],
        ),
        of(
            6,
            "bc:24:11:00:00:06",
            "homeassistant",
            "server",
            "Proxmox",
            &["Home Assistant", "Web"],
        ),
        Device {
            own: true,
            ..of(
                10,
                "d8:3a:dd:00:00:10",
                "pideck",
                "computer",
                "Raspberry Pi",
                &["SSH"],
            )
        },
        of(
            21,
            "34:85:18:00:00:21",
            "Lampe Flur",
            "home",
            "Espressif",
            &["ESPHome"],
        ),
        of(
            22,
            "34:85:18:00:00:22",
            "wetterstation",
            "home",
            "Espressif",
            &["ESPHome", "Web"],
        ),
        of(
            31,
            "64:1b:2f:00:00:31",
            "Wohnzimmer",
            "tv",
            "Samsung Electronics",
            &["AirPlay", "Google Cast"],
        ),
        Device {
            random: true,
            ..of(44, "da:a1:19:00:00:44", "handy", "phone", "", &[])
        },
        Device {
            fresh: true,
            ..of(57, "c8:2e:47:00:00:57", "", "", "Tuya Smart", &[])
        },
        Device {
            contested: true,
            ..of(
                63,
                "3c:2a:f4:00:00:63",
                "drucker",
                "printer",
                "Brother Industries",
                &["IPP"],
            )
        },
    ];
    let network = "192.0.2.0/24".to_owned();
    for step in 1..=5 {
        let some = all.iter().take(all.len() * step / 5).cloned().collect();
        tell(&News::Lan(Around {
            progress: Some(step as f32 / 6.0),
            network: network.clone(),
            devices: some,
        }));
        tokio::time::sleep(Duration::from_millis(90)).await;
    }
    let mut devices = all;
    let day = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map_or(0, |d| d.as_secs())
        - 26 * 3600;
    devices.push(Device {
        last: Some(day),
        ..of(71, "00:1b:63:00:00:71", "laptop", "computer", "Apple", &[])
    });
    let around = Around {
        progress: None,
        network,
        devices,
    };
    tell(&News::Lan(around.clone()));
    around
}

pub fn ports(ip: &str) -> Vec<Port> {
    let of = |port, name, web| Port { port, name, web };
    match ip.rsplit('.').next() {
        Some("1") => vec![
            of(53, "DNS", None),
            of(80, "Web", Some("http")),
            of(443, "Web", Some("https")),
        ],
        Some("5") => vec![of(22, "SSH", None), of(8006, "Proxmox", Some("https"))],
        Some("57") => Vec::new(),
        _ => vec![of(22, "SSH", None), of(80, "Web", Some("http"))],
    }
}

pub const HOPS: (&str, &str) = ("192.0.2.1", "1.1.1.1");

pub fn times(step: u32) -> (Option<f32>, Option<f32>) {
    let near = 3.4 + wave(step, 1, 1.4) + if step % 23 == 11 { 9.0 } else { 0.0 };
    let far = 17.0 + wave(step, 2, 3.0) + if step % 31 == 17 { 24.0 } else { 0.0 };
    (Some(near.max(0.8)), (step % 37 != 29).then_some(far))
}

#[cfg(test)]
mod tests {
    use super::super::{makers::Makers, wifi};
    use super::*;

    #[test]
    fn the_real_reader_understands_it() {
        let nets = wifi::Watch::default().look(&scan(3), &Makers::default());
        assert_eq!(nets.len(), ROUTERS.len());
        assert!(nets[0].mine && nets[0].width == 80 && nets[0].security == "wpa2-wpa3");
        assert!(nets.iter().any(|n| n.name.is_empty()));
        assert!(nets.iter().any(|n| n.security == "wep"));
        assert_eq!(nets.iter().filter(|n| n.same).count(), 1);
        assert!(!wifi::safety(&nets).iter().any(|r| r.kind == "trap"));
    }
}
