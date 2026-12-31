//! Looks into one Bluetooth device: connects, reads what it says about itself,
//! and leaves again. Never writes anything and never pairs.

use std::collections::HashMap;
use std::sync::Arc;
use std::time::Duration;

use anyhow::{Context, Result, bail};
use serde::Serialize;
use zbus::Connection;
use zbus::zvariant::Value;

use super::blue::objects;
use super::{House, News, pretend, signs, tell};

const BLUEZ: &str = "org.bluez";
const DEVICE: &str = "org.bluez.Device1";

#[derive(Clone, Debug, Default, Serialize)]
pub struct Part {
    pub uuid: String,
    pub name: &'static str,
    /// `read`, `write`, `notify` …
    pub can: Vec<String>,
    /// Empty if it keeps that to itself.
    pub value: String,
    /// Only for whoever is paired with it.
    pub locked: bool,
}

#[derive(Clone, Debug, Default, Serialize)]
pub struct Service {
    pub uuid: String,
    pub name: &'static str,
    pub parts: Vec<Part>,
}

#[derive(Clone, Debug, Default, Serialize)]
pub struct Inside {
    pub id: String,
    /// `connecting`, `reading`, `done` or `failed`.
    pub phase: &'static str,
    pub services: Vec<Service>,
}

pub async fn look(house: Arc<House>, id: String) {
    let say = |phase, services| {
        tell(&News::Inside(Inside {
            id: id.clone(),
            phase,
            services,
        }))
    };
    // Whoever only wants to end the one before asks for nothing.
    if id.is_empty() {
        return;
    }
    say("connecting", Vec::new());
    if house.pretend {
        tokio::time::sleep(Duration::from_millis(600)).await;
        say("done", pretend::inside());
        return;
    }
    match read(&id, &say).await {
        Ok(services) => say("done", services),
        Err(e) => {
            eprintln!("a device keeps quiet: {e:#}");
            say("failed", Vec::new());
        }
    }
}

fn plain(uuid: &str) -> String {
    signs::number(uuid).map_or_else(|| uuid.to_owned(), |n| format!("0x{n:04X}"))
}

/// Leaves the device also if somebody loses interest in the middle of it.
struct Leave(Connection, String);

impl Drop for Leave {
    fn drop(&mut self) {
        let (bus, path) = (self.0.clone(), self.1.clone());
        tokio::spawn(async move {
            let _ = bus
                .call_method(Some(BLUEZ), path.as_str(), Some(DEVICE), "Disconnect", &())
                .await;
        });
    }
}

async fn read(id: &str, say: &impl Fn(&'static str, Vec<Service>)) -> Result<Vec<Service>> {
    let bus = Connection::system().await?;
    let is = |all: &HashMap<_, HashMap<String, HashMap<String, zbus::zvariant::OwnedValue>>>,
              key: &str| {
        all.iter()
            .find(|(path, _): &(&zbus::zvariant::OwnedObjectPath, _)| path.as_str() == id)
            .and_then(|(_, parts)| parts.get(DEVICE)?.get(key))
            .and_then(|v| bool::try_from(v).ok())
            .unwrap_or(false)
    };
    let before = objects(&bus).await?;
    let _leave = if is(&before, "Connected") {
        None
    } else {
        let leave = Leave(bus.clone(), id.to_owned());
        tokio::time::timeout(
            Duration::from_secs(20),
            bus.call_method(Some(BLUEZ), id, Some(DEVICE), "Connect", &()),
        )
        .await
        .context("no answer")??;
        Some(leave)
    };
    say("reading", Vec::new());
    let mut all = objects(&bus).await?;
    for _ in 0..40 {
        if is(&all, "ServicesResolved") {
            break;
        }
        if !is(&all, "Connected") {
            bail!("it has hung up");
        }
        tokio::time::sleep(Duration::from_millis(250)).await;
        all = objects(&bus).await?;
    }
    if !is(&all, "ServicesResolved") {
        bail!("it does not say what it can do");
    }
    let text = |facts: &HashMap<String, zbus::zvariant::OwnedValue>, key: &str| {
        facts
            .get(key)
            .and_then(|v| <&str>::try_from(v).ok())
            .unwrap_or_default()
            .to_owned()
    };
    let mut paths: Vec<_> = all
        .iter()
        .filter(|(p, _)| p.as_str().starts_with(&format!("{id}/")))
        .collect();
    paths.sort_by_key(|(path, _)| path.as_str());
    let mut services = Vec::new();
    for (path, parts) in &paths {
        let Some(facts) = parts.get("org.bluez.GattService1") else {
            continue;
        };
        let uuid = text(facts, "UUID");
        let mut service = Service {
            name: signs::number(&uuid).map_or("", signs::part),
            uuid: plain(&uuid),
            parts: Vec::new(),
        };
        for (inner, parts) in &paths {
            let Some(facts) = parts.get("org.bluez.GattCharacteristic1") else {
                continue;
            };
            if !inner.as_str().starts_with(&format!("{path}/")) {
                continue;
            }
            let uuid = text(facts, "UUID");
            let number = signs::number(&uuid);
            let can: Vec<String> = match facts.get("Flags").map(|v| &**v) {
                Some(Value::Array(list)) => list
                    .iter()
                    .filter_map(|f| <&str>::try_from(f).ok())
                    .map(str::to_owned)
                    .collect(),
                _ => Vec::new(),
            };
            let mut part = Part {
                name: number.map_or("", signs::part),
                uuid: plain(&uuid),
                ..Part::default()
            };
            if can.iter().any(|c| c == "read") {
                let none: HashMap<&str, Value<'_>> = HashMap::new();
                let answer = tokio::time::timeout(
                    Duration::from_secs(4),
                    bus.call_method(
                        Some(BLUEZ),
                        *inner,
                        Some("org.bluez.GattCharacteristic1"),
                        "ReadValue",
                        &none,
                    ),
                )
                .await;
                match answer {
                    Ok(Ok(answer)) => {
                        let value: Vec<u8> = answer.body().deserialize().unwrap_or_default();
                        part.value = signs::show(number, &value);
                    }
                    _ => part.locked = true,
                }
            } else if can.iter().any(|c| c.starts_with("encrypt")) {
                part.locked = true;
            }
            part.can = can;
            service.parts.push(part);
        }
        services.push(service);
    }
    Ok(services)
}
