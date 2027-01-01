//! Everything with Bluetooth in reach, from BlueZ.

use std::collections::{BTreeMap, HashMap, VecDeque};
use std::sync::Arc;
use std::time::{Duration, Instant};

use anyhow::{Context, Result, bail};
use futures_util::StreamExt;
use serde::Serialize;
use tokio::sync::mpsc;
use zbus::zvariant::{OwnedObjectPath, OwnedValue, Value};
use zbus::{Connection, MatchRule, MessageStream, message};

use super::signs::{self, Heard, Meaning};
use super::{House, News, pretend, tell};

const BLUEZ: &str = "org.bluez";
const DEVICE: &str = "org.bluez.Device1";
/// Whoever has said nothing for that long is gone.
const GONE: Duration = Duration::from_secs(45);
const READINGS: usize = 60;

type Facts = HashMap<String, OwnedValue>;

#[derive(Clone, Debug, Serialize)]
pub struct Thing {
    pub id: String,
    pub address: String,
    /// Changes its address from time to time, so that nobody can follow it.
    pub random: bool,
    pub name: String,
    pub maker: String,
    #[serde(flatten)]
    pub meaning: Meaning,
    /// Smoothed, in dBm. Nothing if it cannot be heard at the moment.
    pub signal: Option<i32>,
    pub history: Vec<i32>,
    pub paired: bool,
    pub connected: bool,
    pub battery: Option<u8>,
    /// What it offers, as far as there is a name for it.
    pub offers: Vec<&'static str>,
    /// Seconds since it was heard first.
    pub since: u64,
    /// Seconds since it was heard last.
    pub quiet: u64,
}

#[derive(Clone, Debug, Serialize)]
pub struct Around {
    pub things: Vec<Thing>,
}

/// What comes from the source, real or made up. A change has only what is new.
#[derive(Debug, Default, Clone)]
pub struct Change {
    pub address: Option<String>,
    pub random: Option<bool>,
    pub name: Option<String>,
    pub class: Option<u32>,
    pub appearance: Option<u16>,
    pub makers: Option<HashMap<u16, Vec<u8>>>,
    pub services: Option<HashMap<u16, Vec<u8>>>,
    pub offers: Option<Vec<u16>>,
    pub signal: Option<i16>,
    pub paired: Option<bool>,
    pub connected: Option<bool>,
    pub battery: Option<u8>,
}

#[derive(Debug)]
pub enum Event {
    Changed(String, Change),
    Gone(String),
}

struct Known {
    all: Change,
    heard: Heard,
    smooth: Option<f32>,
    past: VecDeque<i32>,
    first: Instant,
    last: Instant,
}

/// Follows the wobbling of a signal without its jumps.
fn smooth(before: Option<f32>, now: i16) -> f32 {
    let now = f32::from(now);
    before.map_or(now, |b| b + 0.35 * (now - b))
}

#[derive(Default)]
struct Room(BTreeMap<String, Known>);

impl Room {
    fn take(&mut self, id: &str, change: Change) {
        let now = Instant::now();
        let one = self.0.entry(id.to_owned()).or_insert_with(|| Known {
            all: Change::default(),
            heard: Heard::default(),
            smooth: None,
            past: VecDeque::new(),
            first: now,
            last: now,
        });
        if let Some(signal) = change.signal {
            one.smooth = Some(smooth(one.smooth, signal));
        }
        if change.signal.is_some() || change.makers.is_some() || change.services.is_some() {
            one.last = now;
        }
        // Some say one thing now and another a moment later.
        if let Some(makers) = &change.makers {
            one.heard.makers.extend(makers.clone());
        }
        if let Some(services) = &change.services {
            one.heard.services.extend(services.clone());
        }
        if let Some(offers) = &change.offers {
            one.heard.offers.clone_from(offers);
        }
        let all = &mut one.all;
        macro_rules! keep {
            ($($field:ident)*) => { $(if change.$field.is_some() { all.$field = change.$field; })* };
        }
        keep!(address random name class appearance signal paired connected battery);
    }

    /// Once a second.
    fn show(&mut self, house: &House) -> Vec<Thing> {
        self.0.retain(|_, k| {
            k.last.elapsed() < GONE || k.all.connected == Some(true) || k.all.paired == Some(true)
        });
        let mut things: Vec<Thing> = self
            .0
            .iter_mut()
            .map(|(id, k)| {
                let here = k.last.elapsed() < GONE && k.smooth.is_some();
                let signal = k.smooth.filter(|_| here).map(|s| s.round() as i32);
                if let Some(signal) = signal {
                    k.past.push_back(signal);
                    if k.past.len() > READINGS {
                        k.past.pop_front();
                    }
                }
                describe(id, k, signal, house)
            })
            .collect();
        things.sort_by_key(|t| {
            (
                !t.connected,
                t.signal.is_none(),
                -t.signal.unwrap_or(0),
                t.id.clone(),
            )
        });
        things
    }
}

fn describe(id: &str, known: &Known, signal: Option<i32>, house: &House) -> Thing {
    let all = &known.all;
    let address = all.address.clone().unwrap_or_default();
    let mut meaning = signs::read(&known.heard);
    // What it says itself is better than a guess from a service.
    let told = all
        .class
        .map(signs::class)
        .filter(|k| !k.is_empty())
        .or_else(|| {
            all.appearance
                .map(signs::appearance)
                .filter(|k| !k.is_empty())
        });
    if !matches!(meaning.kind, "tracker" | "beacon" | "sensor") {
        meaning.kind = told.unwrap_or(meaning.kind);
    }
    let random = all.random.unwrap_or(false);
    let mut maker = if random || address.is_empty() {
        String::new()
    } else {
        house.makers.card(&address)
    };
    if maker.is_empty() {
        maker = known
            .heard
            .makers
            .keys()
            .min()
            .map(|n| house.makers.company(*n))
            .unwrap_or_default();
    }
    // Without a name BlueZ takes the address.
    let name = all.name.clone().unwrap_or_default();
    let nameless = name.replace('-', ":").eq_ignore_ascii_case(&address);
    Thing {
        id: id.to_owned(),
        random,
        name: if nameless { String::new() } else { name },
        address,
        maker,
        meaning,
        signal,
        history: known.past.iter().copied().collect(),
        paired: all.paired.unwrap_or(false),
        connected: all.connected.unwrap_or(false),
        battery: all.battery,
        offers: known
            .heard
            .offers
            .iter()
            .map(|n| signs::part(*n))
            .filter(|n| !n.is_empty())
            .collect(),
        since: known.first.elapsed().as_secs(),
        quiet: known.last.elapsed().as_secs(),
    }
}

pub async fn around(house: Arc<House>) -> Result<()> {
    let (tell_us, mut events) = mpsc::channel(256);
    // Ends with this function, and with it the search.
    let source = async {
        if house.pretend {
            pretend::blue(tell_us).await
        } else {
            listen(tell_us).await
        }
    };
    let show = async {
        let mut room = Room::default();
        let mut beat = tokio::time::interval(Duration::from_secs(1));
        let mut early = true;
        loop {
            tokio::select! {
                event = events.recv() => match event {
                    Some(Event::Changed(id, change)) => {
                        if let Some(signal) = change.signal.filter(|_| *house.seek.borrow() == id) {
                            tell(&News::Near { id: id.clone(), signal });
                        }
                        room.take(&id, change);
                    }
                    Some(Event::Gone(id)) => { room.0.remove(&id); }
                    None => return,
                },
                _ = beat.tick() => {
                    // The very first look comes before anything is known.
                    if !std::mem::take(&mut early) {
                        tell(&News::Blue(Around { things: room.show(&house) }));
                    }
                }
            }
        }
    };
    tokio::select! {
        result = source => result,
        () = show => Ok(()),
    }
}

fn text(facts: &Facts, key: &str) -> Option<String> {
    facts
        .get(key)
        .and_then(|v| <&str>::try_from(v).ok())
        .map(str::to_owned)
}

fn bytes(value: &Value<'_>) -> Option<Vec<u8>> {
    match value {
        Value::Value(inner) => bytes(inner),
        Value::Array(list) => list.iter().map(|b| u8::try_from(b).ok()).collect(),
        _ => None,
    }
}

fn change(facts: &Facts) -> Change {
    let yes = |key: &str| facts.get(key).and_then(|v| bool::try_from(v).ok());
    let dict = |key: &str| match facts.get(key).map(|v| &**v) {
        Some(Value::Dict(dict)) => Some(dict),
        _ => None,
    };
    Change {
        address: text(facts, "Address").map(|a| a.to_lowercase()),
        random: text(facts, "AddressType").map(|t| t == "random"),
        name: text(facts, "Alias").or_else(|| text(facts, "Name")),
        class: facts.get("Class").and_then(|v| u32::try_from(v).ok()),
        appearance: facts.get("Appearance").and_then(|v| u16::try_from(v).ok()),
        makers: dict("ManufacturerData").map(|d| {
            d.iter()
                .filter_map(|(k, v)| Some((u16::try_from(k).ok()?, bytes(v)?)))
                .collect()
        }),
        services: dict("ServiceData").map(|d| {
            d.iter()
                .filter_map(|(k, v)| Some((signs::number(<&str>::try_from(k).ok()?)?, bytes(v)?)))
                .collect()
        }),
        offers: match facts.get("UUIDs").map(|v| &**v) {
            Some(Value::Array(list)) => Some(
                list.iter()
                    .filter_map(|u| signs::number(<&str>::try_from(u).ok()?))
                    .collect(),
            ),
            _ => None,
        },
        signal: facts.get("RSSI").and_then(|v| i16::try_from(v).ok()),
        paired: yes("Paired"),
        connected: yes("Connected"),
        battery: None,
    }
}

type Objects = HashMap<OwnedObjectPath, HashMap<String, Facts>>;

pub async fn objects(bus: &Connection) -> Result<Objects> {
    let answer = bus
        .call_method(
            Some(BLUEZ),
            "/",
            Some("org.freedesktop.DBus.ObjectManager"),
            "GetManagedObjects",
            &(),
        )
        .await
        .map_err(|_| anyhow::anyhow!("no-bluetooth"))?;
    Ok(answer.body().deserialize()?)
}

fn battery(facts: &Facts) -> Option<u8> {
    facts.get("Percentage").and_then(|v| u8::try_from(v).ok())
}

async fn listen(out: mpsc::Sender<Event>) -> Result<()> {
    let bus = Connection::system().await?;
    let rule = MatchRule::builder()
        .msg_type(message::Type::Signal)
        .sender(BLUEZ)?
        .build();
    let mut signals = MessageStream::for_match_rule(rule, &bus, Some(512)).await?;
    let objects = objects(&bus).await?;
    let (adapter, facts) = objects
        .iter()
        .find_map(|(path, parts)| Some((path, parts.get("org.bluez.Adapter1")?)))
        .context("no-bluetooth")?;
    if !facts
        .get("Powered")
        .and_then(|v| bool::try_from(v).ok())
        .unwrap_or(false)
    {
        bail!("off");
    }
    for (path, parts) in &objects {
        if let Some(facts) = parts.get(DEVICE) {
            let mut change = change(facts);
            change.battery = parts.get("org.bluez.Battery1").and_then(battery);
            // From some earlier search.
            change.signal = None;
            let _ = out.send(Event::Changed(path.to_string(), change)).await;
        }
    }
    let filter: HashMap<&str, Value<'_>> = HashMap::from([
        ("Transport", Value::from("auto")),
        ("DuplicateData", Value::from(true)),
    ]);
    let to = |method: &'static str| (adapter.clone(), method);
    let (path, method) = to("SetDiscoveryFilter");
    bus.call_method(
        Some(BLUEZ),
        &path,
        Some("org.bluez.Adapter1"),
        method,
        &filter,
    )
    .await?;
    bus.call_method(
        Some(BLUEZ),
        adapter,
        Some("org.bluez.Adapter1"),
        "StartDiscovery",
        &(),
    )
    .await
    .context("the search does not begin")?;
    // BlueZ ends the search by itself when this connection is gone.
    while let Some(signal) = signals.next().await {
        let signal = signal?;
        let head = signal.header();
        let member = head.member().map(ToString::to_string).unwrap_or_default();
        let body = signal.body();
        match member.as_str() {
            "PropertiesChanged" => {
                let Ok((interface, facts, _)) = body.deserialize::<(String, Facts, Vec<String>)>()
                else {
                    continue;
                };
                let Some(id) = head.path().map(ToString::to_string) else {
                    continue;
                };
                match interface.as_str() {
                    DEVICE => {
                        let _ = out.send(Event::Changed(id, change(&facts))).await;
                    }
                    "org.bluez.Battery1" => {
                        let change = Change {
                            battery: battery(&facts),
                            ..Change::default()
                        };
                        let _ = out.send(Event::Changed(id, change)).await;
                    }
                    "org.bluez.Adapter1"
                        if facts
                            .get("Powered")
                            .is_some_and(|v| bool::try_from(v) == Ok(false)) =>
                    {
                        bail!("off");
                    }
                    _ => {}
                }
            }
            "InterfacesAdded" => {
                let Ok((path, parts)) =
                    body.deserialize::<(OwnedObjectPath, HashMap<String, Facts>)>()
                else {
                    continue;
                };
                if let Some(facts) = parts.get(DEVICE) {
                    let _ = out
                        .send(Event::Changed(path.to_string(), change(facts)))
                        .await;
                }
            }
            "InterfacesRemoved" => {
                let gone = body
                    .deserialize::<(OwnedObjectPath, Vec<String>)>()
                    .ok()
                    .filter(|(_, parts)| parts.iter().any(|p| p == DEVICE));
                if let Some((path, _)) = gone {
                    let _ = out.send(Event::Gone(path.to_string())).await;
                }
            }
            _ => {}
        }
    }
    bail!("BlueZ is gone")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_what_bluez_says() {
        let of = |v: Value<'_>| OwnedValue::try_from(v).unwrap();
        let makers: HashMap<u16, Value<'_>> =
            HashMap::from([(0x004c, Value::from(vec![0x10u8, 0x00]))]);
        let services: HashMap<&str, Value<'_>> = HashMap::from([(
            "0000fcd2-0000-1000-8000-00805f9b34fb",
            Value::from(vec![0x40u8, 0x01, 0x5d]),
        )]);
        let facts: Facts = HashMap::from([
            ("Address".into(), of(Value::from("AA:BB:CC:00:11:22"))),
            ("AddressType".into(), of(Value::from("random"))),
            ("RSSI".into(), of(Value::from(-61i16))),
            ("Connected".into(), of(Value::from(false))),
            ("ManufacturerData".into(), of(Value::from(makers))),
            ("ServiceData".into(), of(Value::from(services))),
            (
                "UUIDs".into(),
                of(Value::from(vec!["0000180f-0000-1000-8000-00805f9b34fb"])),
            ),
        ]);
        let change = change(&facts);
        assert_eq!(change.address.as_deref(), Some("aa:bb:cc:00:11:22"));
        assert_eq!(
            (change.random, change.signal, change.connected),
            (Some(true), Some(-61), Some(false))
        );
        assert_eq!(change.makers.unwrap()[&0x004c], [0x10, 0x00]);
        assert_eq!(change.services.unwrap()[&0xfcd2], [0x40, 0x01, 0x5d]);
        assert_eq!(change.offers.unwrap(), [0x180f]);
        assert_eq!(change.paired, None);
    }

    #[test]
    fn a_single_jump_does_not_count_much() {
        let steady = smooth(Some(-60.0), -60);
        assert!((steady + 60.0).abs() < 0.01);
        assert!(smooth(Some(-60.0), -90) > -72.0);
        assert!((smooth(None, -70) + 70.0).abs() < 0.01);
    }
}
