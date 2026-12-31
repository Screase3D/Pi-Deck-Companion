//! What the Wi-Fi around the deck looks like, from what `iw` says. All of it
//! is what routers announce by themselves. Nothing is sent but the usual
//! question who is there, and nobody else's traffic is read.

use std::collections::{BTreeMap, HashMap, VecDeque};

use serde::Serialize;

use super::makers::Makers;

#[derive(Clone, Debug, Default, PartialEq, Serialize)]
pub struct Net {
    pub bssid: String,
    /// Empty if it hides its name.
    pub name: String,
    /// In dBm.
    pub signal: i32,
    pub channel: u32,
    /// `2.4`, `5` or `6`.
    pub band: &'static str,
    pub width: u32,
    /// What it covers, in MHz.
    pub low: u32,
    pub high: u32,
    /// 3 for everything older than Wi-Fi 4.
    pub generation: u8,
    /// `open`, `owe`, `wep`, `wpa`, `wpa2`, `wpa2-wpa3`, `wpa3` or `enterprise`.
    pub security: &'static str,
    /// Old encryption that still is allowed.
    pub tkip: bool,
    /// Messages that end a connection are protected: `no`, `can` or `must`.
    pub protected: &'static str,
    /// A button or a number instead of the password.
    pub wps: bool,
    /// Share of the time somebody sends, if the router tells.
    pub load: Option<f32>,
    pub clients: Option<u32>,
    pub maker: String,
    pub mine: bool,
    /// Has the same name as the network the deck is in.
    pub same: bool,
    /// The last readings, the newest at the end.
    pub history: Vec<i32>,
}

fn band(freq: u32) -> &'static str {
    match freq {
        ..3000 => "2.4",
        3000..5935 => "5",
        _ => "6",
    }
}

pub fn channel(freq: u32) -> u32 {
    match freq {
        2484 => 14,
        ..3000 => freq.saturating_sub(2407) / 5,
        5935.. => freq.saturating_sub(5950) / 5,
        _ => freq.saturating_sub(5000) / 5,
    }
}

fn centre(channel: u32, band: &str) -> u32 {
    match band {
        "2.4" if channel == 14 => 2484,
        "2.4" => 2407 + 5 * channel,
        "6" => 5950 + 5 * channel,
        _ => 5000 + 5 * channel,
    }
}

/// `iw` writes everything that is not plain English as `\xc3`.
fn unescape(text: &str) -> String {
    let mut bytes = Vec::with_capacity(text.len());
    let mut rest = text.as_bytes();
    while let Some((&first, more)) = rest.split_first() {
        let code = (first == b'\\' && more.first() == Some(&b'x'))
            .then(|| std::str::from_utf8(more.get(1..3)?).ok())
            .flatten()
            .and_then(|digits| u8::from_str_radix(digits, 16).ok());
        if let Some(code) = code {
            bytes.push(code);
            rest = &more[3..];
        } else {
            bytes.push(first);
            rest = more;
        }
    }
    let name = String::from_utf8_lossy(&bytes);
    // Hidden ones are sometimes as long as the name, but empty.
    if name.chars().all(|c| c == '\0') {
        String::new()
    } else {
        name.chars().filter(|c| !c.is_control()).collect()
    }
}

/// One network as it is being read.
#[derive(Default)]
struct Draft {
    net: Net,
    freq: u32,
    privacy: bool,
    rsn: Option<String>,
    wpa: Option<String>,
    pairwise: String,
    offset: i32,
    vht: u32,
    centres: [u32; 2],
}

impl Draft {
    fn finish(mut self) -> Option<Net> {
        if self.freq == 0 {
            return None;
        }
        let net = &mut self.net;
        net.band = band(self.freq);
        net.channel = channel(self.freq);
        let (width, middle) = match (self.vht, self.centres) {
            (1, [first, second]) if second > 0 && first.abs_diff(second) == 8 => {
                (160, centre(second, net.band))
            }
            (1, [first, _]) if first > 0 => (80, centre(first, net.band)),
            (2, [first, _]) if first > 0 => (160, centre(first, net.band)),
            _ if self.offset != 0 => (40, self.freq.saturating_add_signed(10 * self.offset)),
            _ => (20, self.freq),
        };
        net.width = width;
        net.low = middle - width / 2;
        net.high = middle + width / 2;
        net.generation = net.generation.max(3);
        net.tkip = self.pairwise.contains("TKIP");
        let suites = self.rsn.as_deref().unwrap_or_default();
        let sae = suites.contains("SAE");
        let psk = suites.split_whitespace().any(|w| w.starts_with("PSK"));
        net.security = match (&self.rsn, &self.wpa) {
            (Some(_), _) if suites.contains("802.1X") => "enterprise",
            (Some(_), _) if suites.contains("OWE") => "owe",
            (Some(_), _) if sae && psk => "wpa2-wpa3",
            (Some(_), _) if sae => "wpa3",
            (Some(_), _) => "wpa2",
            (None, Some(_)) => "wpa",
            (None, None) if self.privacy => "wep",
            (None, None) => "open",
        };
        if net.protected.is_empty() {
            net.protected = "no";
        }
        Some(self.net)
    }
}

/// Reads what `iw dev … scan dump` has said.
pub fn parse(text: &str) -> Vec<Net> {
    let mut nets = Vec::new();
    let mut draft: Option<Draft> = None;
    // Which part of the description the indented lines belong to.
    let mut part = "";
    for line in text.lines() {
        if let Some(rest) = line.strip_prefix("BSS ") {
            nets.extend(draft.take().and_then(Draft::finish));
            let bssid = rest.get(..17).unwrap_or_default().to_lowercase();
            draft = Some(Draft {
                net: Net {
                    bssid,
                    mine: rest.contains("-- associated"),
                    ..Net::default()
                },
                ..Draft::default()
            });
            part = "";
            continue;
        }
        let Some(d) = &mut draft else { continue };
        let one = line.strip_prefix('\t').unwrap_or(line);
        let deeper = one.starts_with(['\t', ' ']);
        let words = one.trim();
        if !deeper {
            part = [
                "RSN",
                "WPA",
                "WPS",
                "BSS Load",
                "HT operation",
                "VHT operation",
                "HT capabilities",
            ]
            .into_iter()
            .find(|p| words.strip_prefix(p).is_some_and(|r| r.starts_with(':')))
            .unwrap_or_default();
            let number = |v: &str| {
                v.trim()
                    .split([' ', '.'])
                    .next()
                    .and_then(|n| n.parse().ok())
            };
            if let Some((key, value)) = words.split_once(':') {
                match key {
                    "freq" => d.freq = number(value).unwrap_or(0),
                    "signal" => {
                        d.net.signal = value
                            .trim()
                            .split(' ')
                            .next()
                            .and_then(|n| n.parse::<f32>().ok())
                            .map_or(-100, |n| n.round() as i32);
                    }
                    "SSID" => d.net.name = unescape(value.strip_prefix(' ').unwrap_or(value)),
                    "capability" => d.privacy = value.contains("Privacy"),
                    "RSN" => d.rsn = Some(String::new()),
                    "WPA" => d.wpa = Some(String::new()),
                    "WPS" => d.net.wps = true,
                    "HT capabilities" => d.net.generation = d.net.generation.max(4),
                    "VHT capabilities" => d.net.generation = d.net.generation.max(5),
                    "HE capabilities" => d.net.generation = d.net.generation.max(6),
                    "EHT capabilities" => d.net.generation = d.net.generation.max(7),
                    _ => {}
                }
            }
        }
        // `RSN:	 * Version: 1` already has something of its own behind it.
        let Some((_, fact)) = words.split_once("* ") else {
            continue;
        };
        let Some((key, value)) = fact.split_once(':') else {
            continue;
        };
        let value = value.trim();
        match (part, key) {
            ("RSN", "Authentication suites") => d.rsn = Some(value.to_owned()),
            ("WPA", "Authentication suites") => d.wpa = Some(value.to_owned()),
            ("RSN" | "WPA", "Pairwise ciphers") => {
                d.pairwise.push_str(value);
                d.pairwise.push(' ');
            }
            ("RSN", "Capabilities") => {
                d.net.protected = if value.contains("MFP-required") {
                    "must"
                } else if value.contains("MFP-capable") {
                    "can"
                } else {
                    "no"
                };
            }
            ("BSS Load", "station count") => d.net.clients = value.parse().ok(),
            ("BSS Load", "channel utilisation") => {
                d.net.load = value
                    .split('/')
                    .next()
                    .and_then(|n| n.parse::<f32>().ok())
                    .map(|n| n / 255.0);
            }
            ("HT operation", "secondary channel offset") => {
                d.offset = match value {
                    "above" => 1,
                    "below" => -1,
                    _ => 0,
                };
            }
            ("VHT operation", "channel width") => {
                d.vht = value
                    .split(' ')
                    .next()
                    .and_then(|n| n.parse().ok())
                    .unwrap_or(0);
            }
            ("VHT operation", "center freq segment 1") => d.centres[0] = value.parse().unwrap_or(0),
            ("VHT operation", "center freq segment 2") => d.centres[1] = value.parse().unwrap_or(0),
            _ => {}
        }
    }
    nets.extend(draft.and_then(Draft::finish));
    nets
}

/// How crowded a channel is for somebody who would send there.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Channel {
    pub band: &'static str,
    pub channel: u32,
    /// 0 is empty, 1 is full.
    pub crowd: f32,
    /// How many others reach into it.
    pub others: u32,
    /// Weather radar comes first here, so a router may have to leave.
    pub radar: bool,
    pub best: bool,
    pub mine: bool,
}

/// How much a network disturbs, by its strength alone.
fn weight(signal: i32) -> f32 {
    ((signal + 92) as f32 / 47.0).clamp(0.04, 1.0)
}

/// Compares the channels a router could use. Its own networks do not count.
pub fn channels(nets: &[Net]) -> Vec<Channel> {
    let own = nets.iter().find(|n| n.mine);
    let mut list = Vec::new();
    // Between them are channels that disturb both neighbours.
    let choices = [1, 6, 11].map(|c| ("2.4", c, false)).into_iter().chain(
        [36, 40, 44, 48].map(|c| ("5", c, false)).into_iter().chain(
            [
                52, 56, 60, 64, 100, 104, 108, 112, 116, 120, 124, 128, 132, 136, 140,
            ]
            .map(|c| ("5", c, true)),
        ),
    );
    for (band, channel, radar) in choices {
        let middle = centre(channel, band);
        let (low, high) = (middle - 10, middle + 10);
        let mut crowd = 0.0;
        let mut others = 0;
        for net in nets.iter().filter(|n| n.band == band && !n.mine && !n.same) {
            let shared = net.high.min(high).saturating_sub(net.low.max(low)) as f32 / 20.0;
            if shared > 0.0 {
                others += 1;
                // Somebody who hardly sends disturbs less.
                crowd += shared * weight(net.signal) * (0.45 + 0.55 * net.load.unwrap_or(0.35));
            }
        }
        list.push(Channel {
            band,
            channel,
            crowd: 1.0 - (-crowd).exp(),
            others,
            radar,
            best: false,
            mine: own.is_some_and(|n| n.band == band && n.low < high && n.high > low),
        });
    }
    for band in ["2.4", "5"] {
        // A quiet one without radar is worth a little more.
        let cost = |c: &Channel| c.crowd + if c.radar { 0.12 } else { 0.0 };
        let best = list
            .iter()
            .enumerate()
            .filter(|(_, c)| c.band == band)
            .min_by(|(_, a), (_, b)| cost(a).total_cmp(&cost(b)))
            .map(|(at, _)| at);
        if let Some(at) = best {
            list[at].best = true;
        }
    }
    list
}

/// Something about the own network that somebody should know.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Remark {
    pub kind: &'static str,
    /// `good`, `hint` or `bad`.
    pub level: &'static str,
    /// Belongs into the text, such as an address.
    pub about: String,
}

/// The first half of an address says who has built it. Routers change a bit
/// or two of it for every further network.
fn family(bssid: &str) -> String {
    let mut parts = bssid.split(':');
    let first = parts
        .next()
        .and_then(|b| u8::from_str_radix(b, 16).ok())
        .unwrap_or(0);
    format!(
        "{:02x}:{}",
        first & 0b1110_0000,
        parts.take(2).collect::<Vec<_>>().join(":")
    )
}

pub fn safety(nets: &[Net]) -> Vec<Remark> {
    let Some(own) = nets.iter().find(|n| n.mine) else {
        return Vec::new();
    };
    let mut remarks = Vec::new();
    let mut say = |kind, level, about: &str| {
        remarks.push(Remark {
            kind,
            level,
            about: about.to_owned(),
        });
    };
    match own.security {
        "open" => say("open", "bad", ""),
        "owe" => say("owe", "hint", ""),
        "wep" => say("wep", "bad", ""),
        "wpa" => say("wpa", "bad", ""),
        "wpa2" => say("wpa2", "good", ""),
        "wpa2-wpa3" => say("wpa2-wpa3", "good", ""),
        "wpa3" => say("wpa3", "good", ""),
        _ => say("enterprise", "good", ""),
    }
    if own.tkip && own.security != "wpa" {
        say("tkip", "bad", "");
    }
    if !matches!(own.security, "open" | "wep") {
        match own.protected {
            "no" => say("unprotected", "hint", ""),
            _ => say("protected", "good", ""),
        }
        if own.wps {
            say("wps", "hint", "");
        } else {
            say("no-wps", "good", "");
        }
    }
    let twins: Vec<&Net> = nets.iter().filter(|n| n.same && !n.mine).collect();
    // The same name without a password, that is how one is lured away.
    if let Some(trap) = twins
        .iter()
        .find(|n| matches!(n.security, "open" | "owe") && !matches!(own.security, "open" | "owe"))
    {
        say("trap", "bad", &trap.bssid);
    }
    let strange: Vec<&&Net> = twins
        .iter()
        .filter(|n| {
            family(&n.bssid) != family(&own.bssid) && (n.maker != own.maker || n.maker.is_empty())
        })
        .collect();
    if let Some(one) = strange.first() {
        say("twin", "hint", &one.bssid);
    } else {
        say("no-twin", "good", "");
    }
    // What needs attention comes first.
    remarks.sort_by_key(|r| match r.level {
        "bad" => 0,
        "hint" => 1,
        _ => 2,
    });
    remarks
}

/// The connection the deck has right now.
#[derive(Clone, Debug, Default, PartialEq, Serialize)]
pub struct Link {
    pub connected: bool,
    pub name: String,
    pub bssid: String,
    pub signal: i32,
    pub channel: u32,
    pub band: &'static str,
    pub width: u32,
    /// In MBit/s, what both sides have agreed on.
    pub down: Option<f32>,
    pub up: Option<f32>,
    /// Packets that did not arrive although they were sent again.
    pub lost: Option<u64>,
}

pub fn link(link: &str, station: &str, info: &str) -> Link {
    let mut now = Link::default();
    let fact = |text: &str, key: &str| {
        text.lines().find_map(|l| {
            l.trim()
                .strip_prefix(key)?
                .strip_prefix(':')
                .map(|v| v.trim().to_owned())
        })
    };
    let first = |text: String| text.split(' ').next().and_then(|n| n.parse::<f32>().ok());
    let Some(rest) = link.strip_prefix("Connected to ") else {
        return now;
    };
    now.connected = true;
    now.bssid = rest.get(..17).unwrap_or_default().to_lowercase();
    now.name = fact(link, "SSID").map(|n| unescape(&n)).unwrap_or_default();
    now.signal = fact(link, "signal")
        .or_else(|| fact(station, "signal"))
        .and_then(first)
        .map_or(-100, |n| n.round() as i32);
    now.down = fact(link, "rx bitrate")
        .or_else(|| fact(station, "rx bitrate"))
        .and_then(first);
    now.up = fact(link, "tx bitrate")
        .or_else(|| fact(station, "tx bitrate"))
        .and_then(first);
    now.lost = fact(station, "tx failed").and_then(|n| n.parse().ok());
    if let Some(freq) = fact(link, "freq").and_then(first) {
        now.channel = channel(freq as u32);
        now.band = band(freq as u32);
    }
    now.width = info
        .split_once("width: ")
        .and_then(|(_, r)| r.split(' ').next()?.parse().ok())
        .unwrap_or(20);
    now
}

/// Remembers the readings of each network for its curve.
#[derive(Default)]
pub struct Watch {
    past: HashMap<String, VecDeque<i32>>,
}

const READINGS: usize = 40;

impl Watch {
    pub fn look(&mut self, text: &str, makers: &Makers) -> Vec<Net> {
        // The same one can be in the list twice, once from before.
        let mut nets: BTreeMap<String, Net> = BTreeMap::new();
        for net in parse(text) {
            match nets.get(&net.bssid) {
                Some(other) if other.mine || other.signal >= net.signal => {}
                _ => {
                    nets.insert(net.bssid.clone(), net);
                }
            }
        }
        let own = nets.values().find(|n| n.mine).map(|n| n.name.clone());
        self.past.retain(|bssid, _| nets.contains_key(bssid));
        let mut list: Vec<Net> = nets.into_values().collect();
        for net in &mut list {
            net.same = !net.mine && !net.name.is_empty() && own.as_ref() == Some(&net.name);
            net.maker = makers.card(&net.bssid);
            let past = self.past.entry(net.bssid.clone()).or_default();
            past.push_back(net.signal);
            while past.len() > READINGS {
                past.pop_front();
            }
            net.history = past.iter().copied().collect();
        }
        list.sort_by_key(|n| (!n.mine, -n.signal, n.bssid.clone()));
        list
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const DUMP: &str = include_str!("samples/scan.txt");

    #[test]
    fn reads_what_routers_say() {
        let nets = parse(DUMP);
        assert_eq!(nets.len(), 6);
        let own = &nets[0];
        assert!(own.mine);
        assert_eq!(own.name, "Zuhause grün");
        assert_eq!((own.channel, own.band, own.width), (36, "5", 80));
        assert_eq!((own.low, own.high), (5170, 5250));
        assert_eq!((own.generation, own.security), (6, "wpa2-wpa3"));
        assert_eq!((own.protected, own.wps, own.signal), ("can", false, -48));
        assert_eq!(own.clients, Some(7));
        assert!((own.load.unwrap() - 0.2).abs() < 0.01);
        let old = &nets[1];
        assert_eq!((old.channel, old.width, old.generation), (6, 40, 4));
        assert_eq!((old.low, old.high), (2427, 2467));
        assert!(old.wps && old.tkip);
        assert_eq!(old.security, "wpa2");
        assert_eq!(
            (nets[2].security, nets[2].name.as_str()),
            ("open", "Zuhause grün")
        );
        assert_eq!(
            (nets[3].security, nets[3].name.as_str(), nets[3].generation),
            ("wep", "", 3)
        );
        assert_eq!(
            (nets[4].width, nets[4].generation, nets[4].security),
            (160, 7, "wpa3")
        );
        assert_eq!((nets[4].low, nets[4].high), (5490, 5650));
        assert_eq!(nets[5].security, "enterprise");
    }

    #[test]
    fn finds_the_quiet_channel() {
        let mut watch = Watch::default();
        let nets = watch.look(DUMP, &Makers::default());
        let list = channels(&nets);
        let best: Vec<u32> = list.iter().filter(|c| c.best).map(|c| c.channel).collect();
        // 6 is taken and reaches into 11. On 1 is only one with the own name.
        assert_eq!(best[0], 1);
        assert!(
            list.iter()
                .filter(|c| c.mine)
                .map(|c| c.channel)
                .eq([36, 40, 44, 48])
        );
        assert!(!list.iter().any(|c| c.best && c.radar), "{list:?}");
        assert!(list.iter().all(|c| (0.0..=1.0).contains(&c.crowd)));
    }

    #[test]
    fn warns_of_a_trap() {
        let mut watch = Watch::default();
        let nets = watch.look(DUMP, &Makers::default());
        let remarks = safety(&nets);
        assert_eq!((remarks[0].kind, remarks[0].level), ("trap", "bad"));
        assert!(
            remarks
                .iter()
                .any(|r| r.kind == "wpa2-wpa3" && r.level == "good")
        );
        // Without a connection there is nothing to say about it.
        assert!(safety(&nets[1..]).is_empty());
    }

    #[test]
    fn a_second_network_of_the_same_router_is_no_stranger() {
        assert_eq!(family("d8:3a:dd:01:02:03"), family("da:3a:dd:01:02:04"));
        assert_ne!(family("d8:3a:dd:01:02:03"), family("d8:3b:dd:01:02:03"));
    }

    #[test]
    fn follows_the_connection() {
        let now = link(
            "Connected to d8:3a:dd:00:00:01 (on wlan0)\n\tSSID: Zuhause gr\\xc3\\xbcn\n\tfreq: 5180.0\n\tsignal: -51 dBm\n\trx bitrate: 433.3 MBit/s VHT-MCS 9 80MHz\n\ttx bitrate: 390.0 MBit/s\n",
            "Station d8:3a:dd:00:00:01 (on wlan0)\n\tsignal:  \t-51 dBm\n\ttx failed:\t12\n",
            "Interface wlan0\n\tchannel 36 (5180 MHz), width: 80 MHz, center1: 5210 MHz\n",
        );
        assert_eq!(
            (now.name.as_str(), now.signal, now.channel, now.width),
            ("Zuhause grün", -51, 36, 80)
        );
        assert_eq!(
            (now.down, now.up, now.lost),
            (Some(433.3), Some(390.0), Some(12))
        );
        assert!(!link("Not connected.\n", "", "").connected);
    }

    #[test]
    fn keeps_a_curve() {
        let mut watch = Watch::default();
        for _ in 0..50 {
            watch.look(DUMP, &Makers::default());
        }
        assert_eq!(
            watch.look(DUMP, &Makers::default())[0].history.len(),
            READINGS
        );
        assert!(watch.look("", &Makers::default()).is_empty());
        assert!(watch.past.is_empty());
    }
}
