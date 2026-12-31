//! The Wi-Fi chip: asks for the networks in reach and follows the connection.

use std::path::Path;
use std::sync::Arc;
use std::time::Duration;

use anyhow::{Context, Result, bail};
use serde::Serialize;
use tokio::process::Command;

use super::wifi::{self, Channel, Link, Net, Remark, Watch};
use super::{House, News, pretend, tell};

/// NetworkManager does not look more often while there is a connection.
const AGAIN: Duration = Duration::from_secs(8);
/// How long a look at all channels takes at most.
const LOOK: Duration = Duration::from_secs(4);

#[derive(Clone, Debug, Serialize)]
pub struct Around {
    pub nets: Vec<Net>,
    pub channels: Vec<Channel>,
    pub remarks: Vec<Remark>,
}

/// The first one that can do Wi-Fi.
pub fn device() -> Result<String> {
    let mut names: Vec<String> = std::fs::read_dir("/sys/class/net")?
        .flatten()
        .filter(|e| Path::new(&e.path()).join("phy80211").exists())
        .map(|e| e.file_name().to_string_lossy().into_owned())
        .collect();
    names.sort();
    names.into_iter().next().context("no-card")
}

async fn iw(arguments: &[&str]) -> Result<String> {
    // Not in the way of a normal user.
    let program = ["/usr/sbin/iw", "/usr/bin/iw", "/sbin/iw"]
        .into_iter()
        .find(|p| Path::new(p).exists())
        .context("no-iw")?;
    let out = Command::new(program)
        .args(arguments)
        .env("LC_ALL", "C")
        .kill_on_drop(true)
        .output()
        .await?;
    if !out.status.success() {
        bail!("{}", String::from_utf8_lossy(&out.stderr).trim());
    }
    Ok(String::from_utf8_lossy(&out.stdout).into_owned())
}

/// Asks NetworkManager to look around. Only a user who is there may do that,
/// and it says no if it has just looked.
async fn ask(bus: &zbus::Connection, device: &str) -> zbus::Result<()> {
    const NM: &str = "org.freedesktop.NetworkManager";
    let path: zbus::zvariant::OwnedObjectPath = bus
        .call_method(
            Some(NM),
            "/org/freedesktop/NetworkManager",
            Some(NM),
            "GetDeviceByIpIface",
            &device,
        )
        .await?
        .body()
        .deserialize()?;
    let options: std::collections::HashMap<&str, zbus::zvariant::Value<'_>> = Default::default();
    bus.call_method(
        Some(NM),
        &path,
        Some("org.freedesktop.NetworkManager.Device.Wireless"),
        "RequestScan",
        &options,
    )
    .await?;
    Ok(())
}

pub async fn around(house: Arc<House>) -> Result<()> {
    let mut watch = Watch::default();
    let mut show = |text: &str| {
        let nets = watch.look(text, &house.makers);
        tell(&News::Air(Around {
            channels: wifi::channels(&nets),
            remarks: wifi::safety(&nets),
            nets,
        }));
    };
    if house.pretend {
        for step in 0.. {
            show(&pretend::scan(step));
            tokio::time::sleep(Duration::from_secs(2)).await;
        }
    }
    let device = device()?;
    let blocked =
        std::fs::read_to_string(format!("/sys/class/net/{device}/flags")).unwrap_or_default();
    if u32::from_str_radix(blocked.trim().trim_start_matches("0x"), 16).is_ok_and(|f| f & 1 == 0) {
        bail!("off");
    }
    let bus = zbus::Connection::system().await?;
    // What is known already, at once.
    let mut before = iw(&["dev", &device, "scan", "dump"]).await?;
    show(&before);
    loop {
        let begun = tokio::time::Instant::now();
        if let Err(e) = ask(&bus, &device).await {
            eprintln!("cannot look around: {e}");
        }
        // Shows what has changed as soon as it is there.
        while begun.elapsed() < LOOK {
            tokio::time::sleep(Duration::from_millis(900)).await;
            let now = iw(&["dev", &device, "scan", "dump"]).await?;
            if now != before {
                show(&now);
                before = now;
            }
        }
        tokio::time::sleep_until(begun + AGAIN).await;
    }
}

pub async fn follow(house: Arc<House>) -> Result<()> {
    let mut beat = tokio::time::interval(Duration::from_secs(1));
    beat.set_missed_tick_behavior(tokio::time::MissedTickBehavior::Skip);
    if house.pretend {
        for step in 0.. {
            beat.tick().await;
            tell(&News::Link(pretend::link(step)));
        }
    }
    let device = device()?;
    let mut before: Option<Link> = None;
    loop {
        beat.tick().await;
        let link = iw(&["dev", &device, "link"]).await;
        let station = iw(&["dev", &device, "station", "dump"]).await;
        let info = iw(&["dev", &device, "info"]).await;
        let now = wifi::link(
            &link?,
            &station.unwrap_or_default(),
            &info.unwrap_or_default(),
        );
        // Every reading counts, but nobody has to hear twice that there is none.
        if now.connected || before.as_ref() != Some(&now) {
            tell(&News::Link(now.clone()));
        }
        before = Some(now);
    }
}
