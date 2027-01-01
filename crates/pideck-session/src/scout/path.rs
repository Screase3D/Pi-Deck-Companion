//! Where a connection gets stuck: between deck and router, behind it, or when
//! names are looked up.

use std::collections::VecDeque;
use std::process::Stdio;
use std::sync::Arc;
use std::sync::atomic::{AtomicU64, Ordering};
use std::time::Duration;

use anyhow::{Context, Result};
use serde::Serialize;
use tokio::io::{AsyncBufReadExt, AsyncReadExt, AsyncWriteExt, BufReader};
use tokio::net::{TcpStream, UdpSocket};
use tokio::process::Command;
use tokio::sync::mpsc;

use super::{House, News, dns, lan, pretend, tell};

/// One of the best known addresses, and it answers everywhere.
const OUTSIDE: &str = "1.1.1.1";
/// The page Debian offers for exactly this question.
const PAGE: (&str, &str) = ("network-test.debian.org", "/nm");
const EXPECTED: &str = "NetworkManager is online";
const READINGS: usize = 90;

/// The time to one station on the way.
#[derive(Clone, Debug, Default, PartialEq, Serialize)]
pub struct Hop {
    pub address: String,
    /// In milliseconds, nothing for one that got lost.
    pub history: VecDeque<Option<f32>>,
    pub average: Option<f32>,
    /// How much it varies.
    pub jitter: f32,
    /// Share of those that got lost.
    pub lost: f32,
}

impl Hop {
    pub fn add(&mut self, time: Option<f32>) {
        self.history.push_back(time);
        while self.history.len() > READINGS {
            self.history.pop_front();
        }
        // The last half minute counts.
        let some: Vec<Option<f32>> = self.history.iter().rev().take(30).copied().collect();
        let times: Vec<f32> = some.iter().flatten().copied().collect();
        self.lost = 1.0 - times.len() as f32 / some.len() as f32;
        self.average = (!times.is_empty()).then(|| times.iter().sum::<f32>() / times.len() as f32);
        self.jitter = if times.len() < 2 {
            0.0
        } else {
            times.windows(2).map(|t| (t[0] - t[1]).abs()).sum::<f32>() / (times.len() - 1) as f32
        };
    }
}

#[derive(Clone, Debug, Default, PartialEq, Serialize)]
pub struct Way {
    pub gateway: Hop,
    pub outside: Hop,
    /// How long it takes to look up a name, in milliseconds.
    pub names: Option<f32>,
    /// `online`, `portal`, `none`, or empty as long as nobody knows.
    pub web: &'static str,
    pub verdict: &'static str,
}

/// What is wrong, from the nearest to the farthest.
pub fn judge(way: &Way) -> &'static str {
    let (near, far) = (&way.gateway, &way.outside);
    if near.history.len() < 4 || far.history.len() < 4 || way.web.is_empty() {
        return "";
    }
    let slow = |hop: &Hop, limit: f32| hop.average.is_some_and(|a| a > limit);
    if way.web == "portal" {
        "portal"
    } else if near.lost > 0.12 || slow(near, 60.0) || near.jitter > 35.0 {
        // Some routers do not answer at all, but let everything through.
        if near.average.is_none() && way.web == "online" {
            "good"
        } else {
            "near"
        }
    } else if way.web == "none" && far.average.is_none() {
        "outside"
    } else if way.names.is_none() {
        "names"
    } else if far.average.is_some() && (far.lost > 0.05 || slow(far, 120.0) || far.jitter > 40.0) {
        // Some networks let no pings out, that says nothing.
        "slow"
    } else if way.names.is_some_and(|t| t > 180.0) {
        "names-slow"
    } else {
        "good"
    }
}

enum Said {
    Near(Option<f32>),
    Far(Option<f32>),
    Names(Option<f32>),
    Web(&'static str),
}

/// `time=2.31 ms`, or that there was no answer in time.
fn answer(line: &str) -> Option<Option<f32>> {
    if line.contains("no answer yet") || line.contains("Unreachable") {
        return Some(None);
    }
    let time = line
        .split_once("time=")?
        .1
        .split(' ')
        .next()?
        .parse()
        .ok()?;
    Some(Some(time))
}

async fn ping(
    address: String,
    out: mpsc::Sender<Said>,
    wrap: fn(Option<f32>) -> Said,
) -> Result<()> {
    loop {
        let mut child = Command::new("ping")
            .args(["-n", "-O", "-i", "1", "-W", "2", &address])
            .env("LC_ALL", "C")
            .stdin(Stdio::null())
            .stdout(Stdio::piped())
            .stderr(Stdio::null())
            .kill_on_drop(true)
            .spawn()
            .context("no-ping")?;
        let mut lines = BufReader::new(child.stdout.take().context("ping")?).lines();
        while let Some(line) = lines.next_line().await? {
            if let Some(time) = answer(&line) {
                let _ = out.send(wrap(time)).await;
            }
        }
        // There is no way at all, so it has given up.
        let _ = out.send(wrap(None)).await;
        tokio::time::sleep(Duration::from_secs(1)).await;
    }
}

/// Asks the name server of the network itself, past everything remembered.
async fn names() -> Option<f32> {
    let text = tokio::fs::read_to_string("/etc/resolv.conf").await.ok()?;
    let server = lan::server(&text)?;
    let socket = UdpSocket::bind("0.0.0.0:0").await.ok()?;
    let begun = std::time::Instant::now();
    socket
        .send_to(&dns::ask(1, &[("www.debian.org", dns::A)]), server)
        .await
        .ok()?;
    let mut data = [0; 1500];
    let size = tokio::time::timeout(Duration::from_secs(3), socket.recv(&mut data))
        .await
        .ok()?
        .ok()?;
    // Even an alias is an answer.
    (size > 12).then(|| begun.elapsed().as_secs_f32() * 1000.0)
}

async fn web() -> &'static str {
    let ask = async {
        let mut stream = TcpStream::connect((PAGE.0, 80)).await?;
        let ask = format!(
            "GET {} HTTP/1.0\r\nHost: {}\r\nConnection: close\r\n\r\n",
            PAGE.1, PAGE.0
        );
        stream.write_all(ask.as_bytes()).await?;
        let mut data = Vec::new();
        stream.take(8192).read_to_end(&mut data).await?;
        std::io::Result::Ok(String::from_utf8_lossy(&data).into_owned())
    };
    match tokio::time::timeout(Duration::from_secs(5), ask).await {
        Ok(Ok(page)) if page.contains(EXPECTED) => "online",
        // Somebody else has answered, as in a hotel.
        Ok(Ok(page)) if page.starts_with("HTTP/") => "portal",
        _ => "none",
    }
}

pub async fn follow(house: Arc<House>) -> Result<()> {
    let (out, mut heard) = mpsc::channel(64);
    let mut way = Way::default();
    let mut tasks = tokio::task::JoinSet::new();
    if house.pretend {
        let (near, far) = pretend::HOPS;
        way.gateway.address = near.into();
        way.outside.address = far.into();
        tasks.spawn(async move {
            for step in 0u32.. {
                let (near, far) = pretend::times(step);
                let _ = out.send(Said::Near(near)).await;
                let _ = out.send(Said::Far(far)).await;
                if step == 1 {
                    let _ = out.send(Said::Names(Some(14.0))).await;
                    let _ = out.send(Said::Web("online")).await;
                }
                tokio::time::sleep(Duration::from_millis(if step < 40 { 25 } else { 1000 })).await;
            }
        });
    } else {
        let net = lan::network().await?;
        way.gateway.address = net.gateway.map(|g| g.to_string()).unwrap_or_default();
        way.outside.address = OUTSIDE.into();
        let near = ping(way.gateway.address.clone(), out.clone(), Said::Near);
        let far = ping(OUTSIDE.into(), out.clone(), Said::Far);
        tasks.spawn(async { drop(near.await) });
        tasks.spawn(async { drop(far.await) });
        let other = out.clone();
        tasks.spawn(async move {
            loop {
                let _ = other.send(Said::Names(names().await)).await;
                tokio::time::sleep(Duration::from_secs(5)).await;
            }
        });
        tasks.spawn(async move {
            loop {
                let _ = out.send(Said::Web(web().await)).await;
                tokio::time::sleep(Duration::from_secs(20)).await;
            }
        });
    }
    let mut beat = tokio::time::interval(Duration::from_secs(1));
    loop {
        tokio::select! {
            said = heard.recv() => match said {
                Some(Said::Near(time)) => way.gateway.add(time),
                Some(Said::Far(time)) => way.outside.add(time),
                Some(Said::Names(time)) => way.names = time,
                Some(Said::Web(state)) => way.web = state,
                None => return Ok(()),
            },
            _ = beat.tick() => {
                way.verdict = judge(&way);
                tell(&News::Path(way.clone()));
            }
        }
    }
}

/// How fast it is, in MBit/s.
#[derive(Clone, Debug, Default, PartialEq, Serialize)]
pub struct Speed {
    /// `down`, `up`, `done` or `failed`.
    pub phase: &'static str,
    pub down: f32,
    pub up: f32,
}

const PLACE: &str = "https://speed.cloudflare.com";
const TIME: Duration = Duration::from_secs(8);

/// Counts what goes by, and tells four times a second. The first moment does
/// not count, every connection begins slowly.
async fn count(bytes: Arc<AtomicU64>, mut show: impl FnMut(f32)) -> f32 {
    let warm = Duration::from_millis(1200);
    tokio::time::sleep(warm).await;
    let (first, begun) = (bytes.load(Ordering::Relaxed), std::time::Instant::now());
    let mut now = 0.0;
    while begun.elapsed() + warm < TIME {
        tokio::time::sleep(Duration::from_millis(250)).await;
        let sum = bytes.load(Ordering::Relaxed) - first;
        now = sum as f32 * 8.0 / 1e6 / begun.elapsed().as_secs_f32();
        show(now);
    }
    now
}

fn curl(arguments: &[&str]) -> Result<tokio::process::Child> {
    Command::new("curl")
        .args(["-s", "-f", "--max-time", "12"])
        .args(arguments)
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .kill_on_drop(true)
        .spawn()
        .context("curl")
}

pub async fn speed(house: Arc<House>) {
    let mut now = Speed {
        phase: "down",
        ..Speed::default()
    };
    tell(&News::Speed(now.clone()));
    if house.pretend {
        for (phase, goal) in [("down", 94.0f32), ("up", 38.0)] {
            now.phase = phase;
            for step in 1..=8 {
                let value = goal * (step as f32 / 8.0).sqrt();
                if phase == "down" {
                    now.down = value
                } else {
                    now.up = value
                }
                tell(&News::Speed(now.clone()));
                tokio::time::sleep(Duration::from_millis(60)).await;
            }
        }
        now.phase = "done";
        tell(&News::Speed(now));
        return;
    }
    let bytes = Arc::new(AtomicU64::new(0));
    let load = |bytes: Arc<AtomicU64>| async move {
        loop {
            // Several one after the other, nobody gives out more at once.
            let mut child = curl(&[&format!("{PLACE}/__down?bytes=90000000")])?;
            let mut from = child.stdout.take().context("curl")?;
            let mut room = vec![0; 128 * 1024];
            let mut some = false;
            loop {
                let size = from.read(&mut room).await?;
                if size == 0 {
                    break;
                }
                some = true;
                bytes.fetch_add(size as u64, Ordering::Relaxed);
            }
            if !some {
                anyhow::bail!("nothing comes");
            }
        }
        #[allow(unreachable_code)]
        Ok::<(), anyhow::Error>(())
    };
    let down = tokio::select! {
        result = load(bytes.clone()) => result.map(|()| 0.0),
        value = count(bytes.clone(), |v| { now.down = v; tell(&News::Speed(now.clone())); }) => Ok(value),
    };
    match down {
        Ok(value) if value > 0.0 => now.down = value,
        _ => {
            now.phase = "failed";
            tell(&News::Speed(now));
            return;
        }
    }
    now.phase = "up";
    tell(&News::Speed(now.clone()));
    let bytes = Arc::new(AtomicU64::new(0));
    let send = |bytes: Arc<AtomicU64>| async move {
        let mut child = curl(&[
            "-X",
            "POST",
            "-T",
            "-",
            "-H",
            "Expect:",
            &format!("{PLACE}/__up"),
        ])?;
        let mut to = child.stdin.take().context("curl")?;
        let room = vec![0; 64 * 1024];
        loop {
            to.write_all(&room).await?;
            bytes.fetch_add(room.len() as u64, Ordering::Relaxed);
        }
        #[allow(unreachable_code)]
        Ok::<(), anyhow::Error>(())
    };
    let up = tokio::select! {
        _ = send(bytes.clone()) => 0.0,
        value = count(bytes.clone(), |v| { now.up = v; tell(&News::Speed(now.clone())); }) => value,
    };
    // The way there can be closed while the other is open.
    now.up = up;
    now.phase = "done";
    tell(&News::Speed(now));
}

#[cfg(test)]
mod tests {
    use super::*;

    fn hop(times: &[Option<f32>]) -> Hop {
        let mut hop = Hop::default();
        for time in times {
            hop.add(*time);
        }
        hop
    }

    #[test]
    fn reads_ping() {
        assert_eq!(
            answer("64 bytes from 192.0.2.1: icmp_seq=1 ttl=64 time=2.31 ms"),
            Some(Some(2.31))
        );
        assert_eq!(answer("no answer yet for icmp_seq=2"), Some(None));
        assert_eq!(
            answer("From 192.0.2.10 icmp_seq=1 Destination Host Unreachable"),
            Some(None)
        );
        assert_eq!(
            answer("PING 192.0.2.1 (192.0.2.1) 56(84) bytes of data."),
            None
        );
    }

    #[test]
    fn counts_what_gets_lost() {
        let one = hop(&[Some(2.0), None, Some(4.0), Some(2.0)]);
        assert!((one.lost - 0.25).abs() < 0.001);
        assert!((one.average.unwrap() - 2.667).abs() < 0.01);
        assert!((one.jitter - 2.0).abs() < 0.001);
        assert_eq!(hop(&[Some(1.0); 200]).history.len(), READINGS);
    }

    #[test]
    fn says_where_it_is_stuck() {
        let fine = hop(&[Some(3.0); 10]);
        let far = hop(&[Some(18.0); 10]);
        let gone = hop(&[None; 10]);
        let way = |gateway: &Hop, outside: &Hop, names, web| Way {
            gateway: gateway.clone(),
            outside: outside.clone(),
            names,
            web,
            verdict: "",
        };
        assert_eq!(judge(&way(&fine, &far, Some(12.0), "online")), "good");
        assert_eq!(judge(&way(&fine, &gone, None, "none")), "outside");
        assert_eq!(judge(&way(&gone, &gone, None, "none")), "near");
        assert_eq!(judge(&way(&fine, &gone, Some(12.0), "online")), "good");
        // A router that never answers is still a good one.
        assert_eq!(judge(&way(&gone, &far, Some(12.0), "online")), "good");
        assert_eq!(
            judge(&way(&hop(&[Some(90.0); 9]), &far, Some(12.0), "online")),
            "near"
        );
        assert_eq!(judge(&way(&fine, &far, None, "none")), "names");
        assert_eq!(
            judge(&way(&fine, &far, Some(400.0), "online")),
            "names-slow"
        );
        assert_eq!(
            judge(&way(&fine, &hop(&[Some(300.0); 9]), Some(9.0), "online")),
            "slow"
        );
        assert_eq!(judge(&way(&fine, &far, Some(12.0), "portal")), "portal");
        assert_eq!(judge(&way(&fine, &far, Some(12.0), "")), "", "too early");
    }
}
