//! Who else is in the own network. Every address is called once, and whoever
//! is there has to say its hardware address, even if it answers nothing else.

use std::collections::{BTreeMap, BTreeSet, HashMap};
use std::net::{Ipv4Addr, SocketAddr};
use std::sync::Arc;
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

use anyhow::{Context, Result, bail};
use serde::{Deserialize, Serialize};
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::{TcpStream, UdpSocket};
use tokio::process::Command;
use tokio::sync::mpsc;

use super::dns::{self, Data};
use super::makers::made_up;
use super::{House, News, pretend, tell};

#[derive(Clone, Debug, Default, PartialEq, Serialize)]
pub struct Device {
    pub ip: String,
    pub mac: String,
    /// The one somebody has given it, or what it calls itself.
    pub name: String,
    pub given: bool,
    pub maker: String,
    /// `router`, `computer`, `phone`, `tv`, `printer` … or empty.
    pub kind: &'static str,
    /// What it offers by itself, for somebody to read.
    pub offers: BTreeSet<&'static str>,
    pub model: String,
    pub own: bool,
    pub gateway: bool,
    /// Seen for the first time within a day.
    pub fresh: bool,
    /// Uses made-up addresses, so it may come back as somebody else.
    pub random: bool,
    /// Another device has used the same address a moment ago.
    pub contested: bool,
    /// Was there before, but not now. Seconds since 1970.
    pub last: Option<u64>,
}

#[derive(Clone, Debug, Default, Serialize)]
pub struct Around {
    /// 0 to 1 while it searches, nothing afterwards.
    pub progress: Option<f32>,
    /// Such as `192.0.2.0/24`.
    pub network: String,
    pub devices: Vec<Device>,
}

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Port {
    pub port: u16,
    pub name: &'static str,
    /// Opens in a browser.
    pub web: Option<&'static str>,
}

/// What people run at home.
const PORTS: [(u16, &str, Option<&str>); 34] = [
    (21, "FTP", None),
    (22, "SSH", None),
    (23, "Telnet", None),
    (53, "DNS", None),
    (80, "Web", Some("http")),
    (139, "NetBIOS", None),
    (443, "Web", Some("https")),
    (445, "SMB", None),
    (515, "LPD", None),
    (554, "RTSP", None),
    (631, "IPP", None),
    (1400, "Sonos", None),
    (1883, "MQTT", None),
    (2049, "NFS", None),
    (2283, "Immich", Some("http")),
    (3000, "Web", Some("http")),
    (3389, "RDP", None),
    (5000, "Web", Some("http")),
    (5001, "Web", Some("https")),
    (5900, "VNC", None),
    (6053, "ESPHome", None),
    (8000, "Web", Some("http")),
    (8006, "Proxmox", Some("https")),
    (8009, "Google Cast", None),
    (8080, "Web", Some("http")),
    (8081, "Web", Some("http")),
    (8096, "Jellyfin", Some("http")),
    (8123, "Home Assistant", Some("http")),
    (8443, "Web", Some("https")),
    (8476, "Pi-Deck", Some("https")),
    (9000, "Web", Some("http")),
    (9090, "Cockpit", Some("https")),
    (9100, "Printer", None),
    (32400, "Plex", Some("http")),
];

/// What devices call out by themselves: the service, a word for it, and what
/// kind of device does that.
const CALLS: [(&str, &str, &str); 26] = [
    ("_googlecast._tcp", "Google Cast", "tv"),
    ("_androidtvremote2._tcp", "Android TV", "tv"),
    ("_airplay._tcp", "AirPlay", "tv"),
    ("_raop._tcp", "AirPlay Audio", "speaker"),
    ("_sonos._tcp", "Sonos", "speaker"),
    ("_spotify-connect._tcp", "Spotify", "speaker"),
    ("_ipp._tcp", "IPP", "printer"),
    ("_ipps._tcp", "IPP", "printer"),
    ("_printer._tcp", "LPD", "printer"),
    ("_pdl-datastream._tcp", "RAW", "printer"),
    ("_scanner._tcp", "Scanner", "printer"),
    ("_esphomelib._tcp", "ESPHome", "home"),
    ("_shelly._tcp", "Shelly", "home"),
    ("_hue._tcp", "Hue", "home"),
    ("_hap._tcp", "HomeKit", "home"),
    ("_matter._tcp", "Matter", "home"),
    ("_wled._tcp", "WLED", "home"),
    ("_home-assistant._tcp", "Home Assistant", "server"),
    ("_mqtt._tcp", "MQTT", "server"),
    ("_smb._tcp", "SMB", "server"),
    ("_nfs._tcp", "NFS", "server"),
    ("_ssh._tcp", "SSH", "computer"),
    ("_workstation._tcp", "Linux", "computer"),
    ("_companion-link._tcp", "Apple", "phone"),
    ("_apple-mobdev2._tcp", "iPhone, iPad", "phone"),
    ("_http._tcp", "Web", ""),
];

/// Which network the deck is in.
#[derive(Clone, Debug, PartialEq)]
pub struct Net {
    pub device: String,
    pub own: Ipv4Addr,
    pub prefix: u8,
    pub gateway: Option<Ipv4Addr>,
}

impl Net {
    fn mask(&self) -> u32 {
        u32::MAX << (32 - self.prefix)
    }
    pub fn contains(&self, ip: Ipv4Addr) -> bool {
        u32::from(ip) & self.mask() == u32::from(self.own) & self.mask()
    }
    /// Everybody who could be there. Of large networks only the part around.
    fn hosts(&self) -> Vec<Ipv4Addr> {
        let near = Self {
            prefix: self.prefix.clamp(22, 30),
            ..self.clone()
        };
        let base = u32::from(self.own) & near.mask();
        (base + 1..base + !near.mask())
            .map(Ipv4Addr::from)
            .filter(|ip| *ip != self.own)
            .collect()
    }
}

async fn json(arguments: &[&str]) -> Result<serde_json::Value> {
    let out = Command::new("ip")
        .args(arguments)
        .output()
        .await
        .context("ip")?;
    Ok(serde_json::from_slice(&out.stdout)?)
}

/// From what `ip` says about routes and addresses.
fn net(routes: &serde_json::Value, addresses: &serde_json::Value) -> Option<Net> {
    let empty = Vec::new();
    let mut ways: Vec<_> = routes
        .as_array()
        .unwrap_or(&empty)
        .iter()
        // A tunnel has no neighbours.
        .filter(|r| r["gateway"].is_string() && r["dev"].is_string())
        .collect();
    ways.sort_by_key(|r| r["metric"].as_u64().unwrap_or(0));
    ways.into_iter().find_map(|way| {
        let device = way["dev"].as_str()?;
        let gateway = way["gateway"].as_str()?.parse().ok();
        let own = addresses
            .as_array()?
            .iter()
            .find(|a| a["ifname"] == device)?;
        own["addr_info"].as_array()?.iter().find_map(|a| {
            Some(Net {
                device: device.to_owned(),
                own: a["local"].as_str()?.parse().ok()?,
                prefix: u8::try_from(a["prefixlen"].as_u64()?)
                    .ok()
                    .filter(|p| (8..=30).contains(p))?,
                gateway,
            })
        })
    })
}

pub async fn network() -> Result<Net> {
    let (routes, addresses) = tokio::join!(
        json(&["-j", "-4", "route", "show", "default"]),
        json(&["-j", "-4", "address", "show", "scope", "global"]),
    );
    net(&routes?, &addresses?).context("no-network")
}

/// Whoever has said its hardware address, from `/proc/net/arp`.
fn neighbours(table: &str, device: &str) -> Vec<(Ipv4Addr, String)> {
    table
        .lines()
        .skip(1)
        .filter_map(|line| {
            let parts: Vec<&str> = line.split_whitespace().collect();
            let [ip, _, flags, mac, _, on] = parts[..] else {
                return None;
            };
            let there = flags != "0x0" && mac != "00:00:00:00:00:00" && on == device;
            there.then(|| Some((ip.parse().ok()?, mac.to_lowercase())))?
        })
        .collect()
}

/// Names somebody has given, and when a device was seen, on the deck only.
#[derive(Clone, Debug, Default, Serialize, Deserialize)]
struct Book {
    /// Whoever was there at the very first search is not new.
    begun: u64,
    known: BTreeMap<String, Entry>,
}

#[derive(Clone, Debug, Default, Serialize, Deserialize)]
struct Entry {
    first: u64,
    last: u64,
    #[serde(default)]
    ip: String,
    #[serde(default)]
    name: String,
    /// What it called itself, for when it is not there.
    #[serde(default)]
    told: String,
}

const DAY: u64 = 86_400;
/// Somebody who has not been there for that long is forgotten.
const FORGET: u64 = 60 * DAY;

fn now() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_or(0, |d| d.as_secs())
}

fn open(house: &House) -> Book {
    std::fs::read(house.place.join("devices.json"))
        .ok()
        .and_then(|text| serde_json::from_slice(&text).ok())
        .unwrap_or_default()
}

fn save(house: &House, book: &Book) {
    let place = house.place.join("devices.json");
    let fresh = house.place.join("devices.json.new");
    let done = serde_json::to_vec(book)
        .map_err(std::io::Error::from)
        .and_then(|text| std::fs::write(&fresh, text))
        .and_then(|()| std::fs::rename(&fresh, &place));
    if let Err(e) = done {
        eprintln!("the names of the devices are not kept: {e}");
    }
}

pub fn name(house: &House, mac: &str, name: &str) {
    let mut book = open(house);
    let entry = book.known.entry(mac.to_lowercase()).or_default();
    entry.name = name.trim().chars().take(40).collect();
    save(house, &book);
}

/// What was found out during one search.
#[derive(Default)]
struct Found {
    macs: BTreeMap<Ipv4Addr, String>,
    names: HashMap<Ipv4Addr, String>,
    offers: HashMap<Ipv4Addr, BTreeSet<usize>>,
    models: HashMap<Ipv4Addr, (String, String)>,
}

fn guess(found: &Found, ip: Ipv4Addr, name: &str, maker: &str, gateway: bool) -> &'static str {
    if gateway {
        return "router";
    }
    let calls = found.offers.get(&ip);
    // The first in the list says the most.
    let told = calls.and_then(|c| c.iter().map(|at| CALLS[*at].2).find(|k| !k.is_empty()));
    let said = format!("{name} {maker}").to_lowercase();
    let has = |words: &[&str]| words.iter().any(|w| said.contains(w));
    if has(&[
        "iphone", "ipad", "pixel", "galaxy", "android", "handy", "phone",
    ]) {
        return "phone";
    }
    if has(&["watch"]) {
        return "watch";
    }
    told.unwrap_or_else(|| match () {
        () if has(&[
            "espressif",
            "tuya",
            "shelly",
            "tasmota",
            "esphome",
            "sonoff",
            "hue",
            "signify",
            "nuki",
            "bosch",
            "miele",
        ]) =>
        {
            "home"
        }
        () if has(&["printer", "epson", "canon", "brother", "lexmark", "drucker"]) => "printer",
        () if has(&["playstation", "nintendo", "xbox"]) => "game",
        () if has(&["tv", "roku", "chromecast", "fire-"]) => "tv",
        () if has(&["sonos", "echo", "speaker"]) => "speaker",
        () if has(&["cam", "hikvision", "reolink", "dahua"]) => "camera",
        () if has(&[
            "proxmox", "nas", "synology", "qnap", "server", "docker", "lxc",
        ]) =>
        {
            "server"
        }
        () if has(&[
            "fritz", "avm", "ubiquiti", "unifi", "tp-link", "router", "switch", "repeater",
            "archer",
        ]) =>
        {
            "router"
        }
        () if has(&[
            "raspberry",
            "intel",
            "desktop",
            "laptop",
            "-pc",
            "dell",
            "lenovo",
            "asus",
            "micro-star",
            "hewlett",
            "hp ",
            "macbook",
        ]) =>
        {
            "computer"
        }
        () => "",
    })
}

/// Puts together what is known about everybody.
fn list(
    house: &House,
    net: &Net,
    found: &Found,
    book: &Book,
    before: &HashMap<Ipv4Addr, (String, Instant)>,
) -> Vec<Device> {
    let time = now();
    let mut devices: Vec<Device> = found
        .macs
        .iter()
        .map(|(ip, mac)| {
            let entry = book.known.get(mac);
            let gateway = net.gateway == Some(*ip);
            let maker = house.makers.card(mac);
            let (told, model) = found.models.get(ip).cloned().unwrap_or_default();
            let own_name = found.names.get(ip).cloned().unwrap_or(told);
            let given = entry.map(|e| e.name.clone()).filter(|n| !n.is_empty());
            let contested = before.get(ip).is_some_and(|(other, at)| {
                // Whoever has simply moved is somewhere else now.
                other != mac
                    && at.elapsed() < Duration::from_secs(900)
                    && !found.macs.values().any(|m| m == other)
            });
            Device {
                ip: ip.to_string(),
                mac: mac.clone(),
                kind: guess(found, *ip, &format!("{own_name} {model}"), &maker, gateway),
                given: given.is_some(),
                name: given.unwrap_or(own_name),
                maker,
                offers: found
                    .offers
                    .get(ip)
                    .map(|c| c.iter().map(|at| CALLS[*at].1).collect())
                    .unwrap_or_default(),
                model,
                own: *ip == net.own,
                gateway,
                fresh: entry.is_some_and(|e| {
                    e.first > book.begun + 600 && time.saturating_sub(e.first) < DAY
                }),
                random: made_up(mac),
                contested,
                last: None,
            }
        })
        .collect();
    // Those who are away, as long as somebody may miss them.
    devices.extend(
        book.known
            .iter()
            .filter(|(mac, e)| {
                time.saturating_sub(e.last) < 7 * DAY
                    && e.last > 0
                    && !made_up(mac)
                    && !found.macs.values().any(|m| m == *mac)
            })
            .map(|(mac, e)| {
                let maker = house.makers.card(mac);
                let name = if e.name.is_empty() {
                    e.told.clone()
                } else {
                    e.name.clone()
                };
                Device {
                    ip: e.ip.clone(),
                    mac: mac.clone(),
                    kind: guess(
                        &Found::default(),
                        Ipv4Addr::UNSPECIFIED,
                        &name,
                        &maker,
                        false,
                    ),
                    given: !e.name.is_empty(),
                    name,
                    maker,
                    last: Some(e.last),
                    ..Device::default()
                }
            }),
    );
    devices
}

/// Asks everybody at once what they offer. The answers come straight back.
async fn calls(out: mpsc::Sender<Said>) -> Result<()> {
    let socket = UdpSocket::bind("0.0.0.0:0").await?;
    let names: Vec<String> = CALLS.iter().map(|(c, _, _)| format!("{c}.local")).collect();
    let mut data = [0; 9000];
    for round in 0..2 {
        // Small enough for one packet each.
        for some in names.chunks(9) {
            let asked: Vec<(&str, u16)> = some.iter().map(|n| (n.as_str(), dns::PTR)).collect();
            socket
                .send_to(&dns::ask(round, &asked), "224.0.0.251:5353")
                .await?;
        }
        let end = tokio::time::Instant::now() + Duration::from_secs(3);
        while let Ok(Ok((size, SocketAddr::V4(from)))) =
            tokio::time::timeout_at(end, socket.recv_from(&mut data)).await
        {
            let _ = out
                .send(Said::Records(*from.ip(), dns::read(&data[..size])))
                .await;
        }
    }
    Ok(())
}

/// The other way devices tell who they are, mostly televisions and routers.
async fn plugs(out: mpsc::Sender<Said>) -> Result<()> {
    let socket = UdpSocket::bind("0.0.0.0:0").await?;
    let question = "M-SEARCH * HTTP/1.1\r\nHOST: 239.255.255.250:1900\r\nMAN: \"ssdp:discover\"\r\nMX: 2\r\nST: upnp:rootdevice\r\n\r\n";
    socket
        .send_to(question.as_bytes(), "239.255.255.250:1900")
        .await?;
    let end = tokio::time::Instant::now() + Duration::from_secs(4);
    let mut data = [0; 2048];
    let mut asked = BTreeSet::new();
    while let Ok(Ok((size, SocketAddr::V4(from)))) =
        tokio::time::timeout_at(end, socket.recv_from(&mut data)).await
    {
        let answer = String::from_utf8_lossy(&data[..size]).into_owned();
        let place = answer.lines().find_map(|l| {
            let (key, value) = l.split_once(':')?;
            key.eq_ignore_ascii_case("location")
                .then(|| value.trim().to_owned())
        });
        if let Some(place) = place {
            if asked.insert(*from.ip()) {
                let (out, ip) = (out.clone(), *from.ip());
                tokio::spawn(async move {
                    if let Ok(Ok(page)) =
                        tokio::time::timeout(Duration::from_secs(3), page(&place, ip)).await
                    {
                        let of = |tag| between(&page, tag);
                        let model = [of("manufacturer"), of("modelName")]
                            .join(" ")
                            .trim()
                            .to_owned();
                        let _ = out.send(Said::Model(ip, of("friendlyName"), model)).await;
                    }
                });
            }
        }
    }
    Ok(())
}

fn between(page: &str, tag: &str) -> String {
    page.split_once(&format!("<{tag}>"))
        .and_then(|(_, rest)| rest.split_once("</"))
        .map(|(text, _)| {
            text.trim()
                .chars()
                .filter(|c| !c.is_control())
                .take(60)
                .collect::<String>()
        })
        .unwrap_or_default()
        .replace("&amp;", "&")
}

/// Only from the device itself, never from where it points to.
async fn page(place: &str, ip: Ipv4Addr) -> Result<String> {
    let rest = place.strip_prefix("http://").context("not a page")?;
    let (host, path) = rest.split_once('/').unwrap_or((rest, ""));
    let port = host.rsplit_once(':').map_or(Ok(80), |(_, p)| p.parse())?;
    if host.split(':').next() != Some(&ip.to_string()) {
        bail!("points somewhere else");
    }
    let mut stream = TcpStream::connect((ip, port)).await?;
    let ask = format!("GET /{path} HTTP/1.0\r\nHost: {host}\r\nConnection: close\r\n\r\n");
    stream.write_all(ask.as_bytes()).await?;
    let mut data = Vec::new();
    stream.take(64 * 1024).read_to_end(&mut data).await?;
    Ok(String::from_utf8_lossy(&data).into_owned())
}

enum Said {
    Records(Ipv4Addr, Vec<dns::Record>),
    Model(Ipv4Addr, String, String),
    Name(Ipv4Addr, String),
}

/// The names the router knows.
async fn names(server: SocketAddr, ips: Vec<Ipv4Addr>, out: mpsc::Sender<Said>) -> Result<()> {
    let socket = UdpSocket::bind("0.0.0.0:0").await?;
    let mut data = [0; 1500];
    for (at, ip) in ips.iter().enumerate() {
        socket
            .send_to(
                &dns::ask(at as u16, &[(&dns::reverse(*ip), dns::PTR)]),
                server,
            )
            .await?;
        tokio::time::sleep(Duration::from_millis(4)).await;
    }
    let end = tokio::time::Instant::now() + Duration::from_secs(2);
    while let Ok(Ok((size, _))) = tokio::time::timeout_at(end, socket.recv_from(&mut data)).await {
        for record in dns::read(&data[..size]) {
            let ip = ips
                .iter()
                .find(|ip| dns::reverse(**ip).eq_ignore_ascii_case(&record.name));
            if let (Some(ip), Data::Name(name)) = (ip, record.data) {
                // Without the name of the network behind it.
                let name = name.split('.').next().unwrap_or_default().to_owned();
                let _ = out.send(Said::Name(*ip, name)).await;
            }
        }
    }
    Ok(())
}

/// The name server from `/etc/resolv.conf`.
pub fn server(text: &str) -> Option<SocketAddr> {
    text.lines().find_map(|l| {
        let ip: Ipv4Addr = l.trim().strip_prefix("nameserver")?.trim().parse().ok()?;
        Some(SocketAddr::from((ip, 53)))
    })
}

fn learn(found: &mut Found, said: Said) {
    match said {
        Said::Name(ip, name) if !name.is_empty() => {
            found.names.insert(ip, name);
        }
        Said::Name(..) => {}
        Said::Model(ip, name, model) => {
            found.models.insert(ip, (name, model));
        }
        Said::Records(ip, records) => {
            for record in records {
                match record.data {
                    Data::Name(instance) => {
                        let at = CALLS.iter().position(|(c, _, _)| {
                            record.name.eq_ignore_ascii_case(&format!("{c}.local"))
                        });
                        if let Some(at) = at {
                            found.offers.entry(ip).or_default().insert(at);
                            // Of those, people choose the name themselves.
                            if matches!(CALLS[at].2, "tv" | "speaker" | "printer" | "home") {
                                let name = instance.split("._").next().unwrap_or_default();
                                let name = name.split_once('@').map_or(name, |(_, n)| n);
                                if !name.is_empty() && !found.names.contains_key(&ip) {
                                    found.names.insert(ip, name.to_owned());
                                }
                            }
                        }
                    }
                    // Better than nothing.
                    Data::Service { host, .. } => {
                        let name = host.trim_end_matches(".local").to_owned();
                        found.names.entry(ip).or_insert(name);
                    }
                    _ => {}
                }
            }
        }
    }
}

type Before = HashMap<Ipv4Addr, (String, Instant)>;

async fn search(house: &Arc<House>, before: &mut Before) -> Result<Around> {
    let net = network().await?;
    let hosts = net.hosts();
    let base = u32::from(net.own) & net.mask();
    let label = format!("{}/{}", Ipv4Addr::from(base), net.prefix);
    let mut found = Found::default();
    let own = std::fs::read_to_string(format!("/sys/class/net/{}/address", net.device))
        .unwrap_or_default();
    found.macs.insert(net.own, own.trim().to_lowercase());
    let hostname = std::fs::read_to_string("/etc/hostname").unwrap_or_default();
    found.names.insert(net.own, hostname.trim().to_owned());

    let (out, mut heard) = mpsc::channel(256);
    tokio::spawn(calls(out.clone()));
    tokio::spawn(plugs(out.clone()));
    let mut book = open(house);
    let show = |found: &Found, book: &Book, before: &Before, progress| {
        let around = Around {
            progress,
            network: label.clone(),
            devices: list(house, &net, found, book, before),
        };
        tell(&News::Lan(around.clone()));
        around
    };
    let knock = UdpSocket::bind("0.0.0.0:0").await?;
    let rounds = 3 * hosts.len();
    let mut resolved = BTreeSet::new();
    let table = async || {
        tokio::fs::read_to_string("/proc/net/arp")
            .await
            .unwrap_or_default()
    };
    // Phones sleep and miss the first call.
    for (at, ip) in hosts.iter().cycle().take(rounds).enumerate() {
        if !found.macs.contains_key(ip) {
            // Nobody listens there. It is only about finding the way.
            let _ = knock.try_send_to(&[0], SocketAddr::from((*ip, 9)));
        }
        if at % 24 == 23 || at + 1 == rounds {
            tokio::time::sleep(Duration::from_millis(110)).await;
            for (ip, mac) in neighbours(&table().await, &net.device) {
                if net.contains(ip) {
                    found.macs.insert(ip, mac);
                }
            }
            while let Ok(said) = heard.try_recv() {
                learn(&mut found, said);
            }
        }
        if at % 96 == 95 {
            let fresh: Vec<Ipv4Addr> = found
                .macs
                .keys()
                .copied()
                .filter(|ip| resolved.insert(*ip))
                .collect();
            let resolver = std::fs::read_to_string("/etc/resolv.conf")
                .ok()
                .and_then(|t| server(&t));
            if let (false, Some(resolver)) = (fresh.is_empty(), resolver) {
                tokio::spawn(names(resolver, fresh, out.clone()));
            }
            show(&found, &book, before, Some(0.9 * at as f32 / rounds as f32));
        }
    }
    // The last ones take their time.
    let end = tokio::time::Instant::now() + Duration::from_millis(3500);
    while let Ok(Some(said)) = tokio::time::timeout_at(end, heard.recv()).await {
        learn(&mut found, said);
    }
    for (ip, mac) in neighbours(&table().await, &net.device) {
        if net.contains(ip) {
            found.macs.insert(ip, mac);
        }
    }
    let time = now();
    if book.begun == 0 {
        book.begun = time;
    }
    for (ip, mac) in &found.macs {
        let entry = book.known.entry(mac.clone()).or_default();
        if entry.first == 0 {
            entry.first = time;
        }
        entry.last = time;
        entry.ip = ip.to_string();
        if let Some(name) = found.names.get(ip) {
            entry.told.clone_from(name);
        }
    }
    book.known
        .retain(|_, e| !e.name.is_empty() || time.saturating_sub(e.last) < FORGET);
    save(house, &book);
    let around = show(&found, &book, before, None);
    for (ip, mac) in found.macs {
        before.insert(ip, (mac, Instant::now()));
    }
    Ok(around)
}

/// Searches when somebody opens the page or asks for it.
/// What the interface wants from the search that is always there.
pub enum Wish {
    Search,
    /// The device with this hardware address has a new name.
    Named(String, String),
}

pub async fn around(house: Arc<House>, mut wishes: mpsc::Receiver<Wish>) {
    /// What was found is good enough for that long.
    const GOOD: Duration = Duration::from_secs(180);
    let mut before = Before::new();
    let mut last: Option<(Instant, Around)> = None;
    loop {
        house.until("lan", true).await;
        // From before anybody was looking.
        while wishes.try_recv().is_ok() {}
        match &last {
            Some((at, around)) if at.elapsed() < GOOD => tell(&News::Lan(around.clone())),
            _ => last = once(&house, &mut before).await,
        }
        loop {
            tokio::select! {
                Some(wish) = wishes.recv() => match wish {
                    Wish::Search => last = once(&house, &mut before).await,
                    Wish::Named(mac, name) => {
                        let Some((_, around)) = &mut last else { continue };
                        for device in around.devices.iter_mut().filter(|d| d.mac == mac) {
                            device.name.clone_from(&name);
                            device.given = true;
                            device.fresh = false;
                        }
                        tell(&News::Lan(around.clone()));
                    }
                },
                () = house.until("lan", false) => break,
            }
        }
    }
}

async fn once(house: &Arc<House>, before: &mut Before) -> Option<(Instant, Around)> {
    let result = if house.pretend {
        Ok(pretend::lan(
            &open(house)
                .known
                .iter()
                .map(|(m, e)| (m.clone(), e.name.clone()))
                .collect(),
        )
        .await)
    } else {
        search(house, before).await
    };
    match result {
        Ok(around) => Some((Instant::now(), around)),
        Err(e) => {
            eprintln!("lan: {e:#}");
            tell(&News::Fault {
                topic: "lan",
                reason: format!("{e:#}"),
            });
            None
        }
    }
}

/// Knocks at the usual doors of one device in the own network.
pub async fn ports(house: Arc<House>, ip: String) {
    let said = |open: &[Port], done| {
        tell(&News::Ports {
            ip: ip.clone(),
            open: open.to_vec(),
            done,
        })
    };
    if house.pretend {
        tokio::time::sleep(Duration::from_millis(400)).await;
        said(&pretend::ports(&ip), true);
        return;
    }
    let inside = match (ip.parse::<Ipv4Addr>(), network().await) {
        (Ok(to), Ok(net)) if net.contains(to) => Some(to),
        _ => None,
    };
    let mut open: Vec<Port> = Vec::new();
    if let Some(to) = inside {
        let mut doors = tokio::task::JoinSet::new();
        for (port, name, web) in PORTS {
            doors.spawn(async move {
                let there = tokio::time::timeout(
                    Duration::from_millis(1200),
                    TcpStream::connect((to, port)),
                )
                .await;
                matches!(there, Ok(Ok(_))).then_some(Port { port, name, web })
            });
        }
        while let Some(door) = doors.join_next().await {
            if let Ok(Some(port)) = door {
                open.push(port);
                open.sort_by_key(|p| p.port);
                said(&open, false);
            }
        }
    }
    said(&open, true);
}

#[cfg(test)]
mod tests {
    use super::*;

    fn home() -> Net {
        Net {
            device: "wlan0".into(),
            own: [192, 0, 2, 10].into(),
            prefix: 24,
            gateway: Some([192, 0, 2, 1].into()),
        }
    }
    fn house(place: &std::path::Path) -> House {
        House {
            pretend: false,
            makers: Default::default(),
            wants: tokio::sync::watch::channel(BTreeSet::new()).0,
            seek: tokio::sync::watch::channel(String::new()).0,
            place: place.into(),
        }
    }

    #[test]
    fn finds_the_network() {
        let routes = serde_json::json!([
            {"dst": "default", "dev": "wg0"},
            {"dst": "default", "gateway": "192.0.2.1", "dev": "wlan0", "metric": 600}
        ]);
        let addresses = serde_json::json!([
            {"ifname": "wg0", "addr_info": [{"local": "10.0.0.2", "prefixlen": 32}]},
            {"ifname": "wlan0", "addr_info": [{"local": "192.0.2.10", "prefixlen": 24}]}
        ]);
        let net = net(&routes, &addresses).unwrap();
        assert_eq!(net, home());
        assert_eq!(net.hosts().len(), 253);
        assert!(net.contains([192, 0, 2, 200].into()) && !net.contains([192, 0, 3, 1].into()));
        // Not the 65 thousand of a large one.
        assert_eq!(
            Net {
                prefix: 16,
                ..home()
            }
            .hosts()
            .len(),
            1021
        );
        assert!(super::net(&serde_json::json!([]), &addresses).is_none());
    }

    #[test]
    fn reads_the_neighbours() {
        let table = "IP address       HW type     Flags       HW address            Mask     Device\n\
            192.0.2.1        0x1         0x2         9C:C7:A6:00:00:01     *        wlan0\n\
            192.0.2.7        0x1         0x0         00:00:00:00:00:00     *        wlan0\n\
            172.17.0.2       0x1         0x2         02:42:ac:11:00:02     *        docker0\n";
        assert_eq!(
            neighbours(table, "wlan0"),
            [([192, 0, 2, 1].into(), "9c:c7:a6:00:00:01".to_owned())]
        );
    }

    #[test]
    fn puts_everything_together() {
        let dir = tempfile::tempdir().unwrap();
        let house = house(dir.path());
        name(&house, "D8:3A:DD:00:00:07", "  Werkbank ");
        let mut found = Found::default();
        found
            .macs
            .insert([192, 0, 2, 1].into(), "9c:c7:a6:00:00:01".into());
        found
            .macs
            .insert([192, 0, 2, 7].into(), "d8:3a:dd:00:00:07".into());
        found
            .macs
            .insert([192, 0, 2, 9].into(), "da:00:00:00:00:09".into());
        let of = |name: &str, data| dns::Record {
            name: name.into(),
            data,
        };
        learn(
            &mut found,
            Said::Records(
                [192, 0, 2, 9].into(),
                vec![
                    of(
                        "_googlecast._tcp.local",
                        Data::Name("Wohnzimmer._googlecast._tcp.local".into()),
                    ),
                    of(
                        "Wohnzimmer._googlecast._tcp.local",
                        Data::Service {
                            port: 8009,
                            host: "abc.local".into(),
                        },
                    ),
                ],
            ),
        );
        let mut book = open(&house);
        book.begun = now() - 5000;
        book.known.insert(
            "da:00:00:00:00:09".into(),
            Entry {
                first: now() - 60,
                last: now(),
                ..Entry::default()
            },
        );
        book.known.insert(
            "00:11:22:33:44:55".into(),
            Entry {
                first: 1,
                last: now() - 500,
                told: "alt".into(),
                ..Entry::default()
            },
        );
        let before = HashMap::from([(
            [192, 0, 2, 7].into(),
            ("00:00:5e:00:00:01".to_owned(), Instant::now()),
        )]);
        let devices = list(&house, &home(), &found, &book, &before);
        assert_eq!(devices.len(), 4);
        assert_eq!((devices[0].kind, devices[0].gateway), ("router", true));
        assert_eq!(
            (
                devices[1].name.as_str(),
                devices[1].given,
                devices[1].contested
            ),
            ("Werkbank", true, true)
        );
        assert_eq!(
            (
                devices[2].name.as_str(),
                devices[2].kind,
                devices[2].fresh,
                devices[2].random
            ),
            ("Wohnzimmer", "tv", true, true)
        );
        assert_eq!(
            (devices[3].name.as_str(), devices[3].last.is_some()),
            ("alt", true)
        );
        // The name goes away again.
        name(&house, "d8:3a:dd:00:00:07", "");
        assert_eq!(open(&house).known["d8:3a:dd:00:00:07"].name, "");
    }

    #[test]
    fn small_things() {
        assert_eq!(
            server("# x\nsearch lan\nnameserver 192.0.2.1\n"),
            Some(SocketAddr::from(([192, 0, 2, 1], 53)))
        );
        assert_eq!(server("nameserver ::1\n"), None);
        assert_eq!(
            between(
                "<a><friendlyName>Box &amp; Co</friendlyName></a>",
                "friendlyName"
            ),
            "Box & Co"
        );
        assert_eq!(between("<a>", "friendlyName"), "");
        assert!(PORTS.windows(2).all(|p| p[0].0 < p[1].0));
    }
}
