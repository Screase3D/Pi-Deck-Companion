//! What is going on in the air and in the network around the deck, with
//! nothing but the chip that a Raspberry Pi 5 has on its board.
//!
//! It listens to what routers and devices announce by themselves, and asks the
//! devices of the own network who they are. It never reads the traffic of
//! others, disturbs nobody and guesses no passwords.
//!
//! Runs next to the interface as the same user, only while one of the pages
//! that need it is open. Both talk in lines of JSON, like with the helper.
//! With `--simulate` everything is made up, but goes the same way.

mod blue;
mod card;
mod dns;
mod lan;
mod look;
mod makers;
mod path;
mod pretend;
mod signs;
mod wifi;

use std::collections::BTreeSet;
use std::io::Write;
use std::path::PathBuf;
use std::sync::Arc;
use std::time::Duration;

use anyhow::{Context, Result};
use serde::{Deserialize, Serialize};
use tokio::io::{AsyncBufReadExt, BufReader};
use tokio::sync::{mpsc, watch};

/// To the interface.
#[derive(Clone, Debug, Serialize)]
#[serde(rename_all = "kebab-case")]
enum News {
    /// The networks in reach.
    Air(card::Around),
    /// The connection of the deck, once a second.
    Link(wifi::Link),
    Blue(blue::Around),
    /// How well one device can be heard, as often as it says something.
    Near {
        id: String,
        signal: i16,
    },
    /// What a device has inside.
    Inside(look::Inside),
    Lan(lan::Around),
    /// Services of one device: its address and what answers.
    Ports {
        ip: String,
        open: Vec<lan::Port>,
        done: bool,
    },
    Path(path::Way),
    Speed(path::Speed),
    /// Something does not work at all: `no-card`, `no-bluetooth`, `off` …
    Fault {
        topic: &'static str,
        reason: String,
    },
}

/// From the interface.
#[derive(Debug, Deserialize)]
#[serde(rename_all = "kebab-case")]
enum Order {
    /// Everything that is needed right now: `air`, `link`, `blue`, `lan`,
    /// `path`. The rest falls silent.
    Watch(BTreeSet<String>),
    /// Searches the own network again.
    Search,
    /// Which services this device has.
    Ports(String),
    /// A name for a device, by its hardware address. Empty takes it away.
    Name {
        mac: String,
        name: String,
    },
    /// Connects to a device and reads what it says about itself.
    Look(String),
    /// Follows how well this one can be heard, nothing ends it.
    Seek(String),
    Speed,
}

fn tell(news: &News) {
    let mut out = std::io::stdout().lock();
    let _ = serde_json::to_writer(&mut out, news)
        .map_err(std::io::Error::from)
        .and_then(|()| out.write_all(b"\n"))
        .and_then(|()| out.flush());
}

/// What everything here shares.
struct House {
    pretend: bool,
    makers: makers::Makers,
    wants: watch::Sender<BTreeSet<String>>,
    seek: watch::Sender<String>,
    place: PathBuf,
}

impl House {
    /// Comes back as soon as `topic` is wanted, or not any more.
    async fn until(&self, topic: &str, wanted: bool) {
        let mut wants = self.wants.subscribe();
        // The sender lives as long as the house.
        let _ = wants.wait_for(|w| w.contains(topic) == wanted).await;
    }
}

/// Does `work` whenever somebody looks at it, and stops when nobody does.
async fn keep<F: Future<Output = Result<()>>>(
    house: Arc<House>,
    topic: &'static str,
    work: impl Fn(Arc<House>) -> F,
) {
    loop {
        house.until(topic, true).await;
        let result = tokio::select! {
            result = work(house.clone()) => result,
            () = house.until(topic, false) => continue,
        };
        if let Err(e) = result {
            let reason = format!("{e:#}");
            eprintln!("{topic}: {reason}");
            tell(&News::Fault { topic, reason });
        }
        tokio::select! {
            () = tokio::time::sleep(Duration::from_secs(4)) => {}
            () = house.until(topic, false) => {}
        }
    }
}

/// Where the names of devices lie, only for this user.
fn own_place() -> Result<PathBuf> {
    let base = std::env::var_os("XDG_DATA_HOME")
        .map(PathBuf::from)
        .or_else(|| Some(PathBuf::from(std::env::var_os("HOME")?).join(".local/share")))
        .context("HOME is not set")?;
    let place = base.join("pideck/scout");
    std::fs::create_dir_all(&place)?;
    use std::os::unix::fs::PermissionsExt;
    std::fs::set_permissions(&place, std::fs::Permissions::from_mode(0o700))?;
    Ok(place)
}

pub fn run() -> Result<()> {
    let runtime = tokio::runtime::Builder::new_multi_thread()
        .worker_threads(2)
        .enable_all()
        .build()?;
    let pretend = std::env::args().any(|a| a == "--simulate");
    // What is made up does not belong to what this computer has found.
    let place = if pretend {
        let place = std::env::temp_dir().join(format!("pideck-scout-{}", std::process::id()));
        std::fs::create_dir_all(&place)?;
        place
    } else {
        own_place()?
    };
    let result = runtime.block_on(serve(pretend, place.clone()));
    runtime.shutdown_background();
    if pretend {
        let _ = std::fs::remove_dir_all(place);
    }
    result
}

async fn serve(pretend: bool, place: PathBuf) -> Result<()> {
    let house = Arc::new(House {
        pretend,
        makers: makers::Makers::default(),
        wants: watch::channel(BTreeSet::new()).0,
        seek: watch::channel(String::new()).0,
        place,
    });
    let (wish, wishes) = mpsc::channel(4);
    tokio::spawn(keep(house.clone(), "air", card::around));
    tokio::spawn(keep(house.clone(), "link", card::follow));
    tokio::spawn(keep(house.clone(), "blue", blue::around));
    tokio::spawn(keep(house.clone(), "path", path::follow));
    tokio::spawn(lan::around(house.clone(), wishes));

    // One after the other, a device can hardly take more.
    let mut looking: Option<tokio::task::JoinHandle<()>> = None;
    let mut orders = BufReader::new(tokio::io::stdin()).lines();
    // Without a line the interface is gone.
    while let Some(line) = orders.next_line().await? {
        let order = match serde_json::from_str(&line) {
            Ok(order) => order,
            Err(e) => {
                eprintln!("an order was not understood: {e}");
                continue;
            }
        };
        match order {
            Order::Watch(topics) => {
                house.wants.send_replace(topics);
            }
            Order::Search => {
                // Those that are already waiting are enough.
                let _ = wish.try_send(lan::Wish::Search);
            }
            Order::Ports(ip) => {
                tokio::spawn(lan::ports(house.clone(), ip));
            }
            Order::Name { mac, name } => {
                lan::name(&house, &mac, &name);
                let _ = wish.try_send(lan::Wish::Named(mac, name));
            }
            Order::Look(id) => {
                if let Some(before) = looking.take() {
                    before.abort();
                }
                looking = Some(tokio::spawn(look::look(house.clone(), id)));
            }
            Order::Seek(id) => {
                house.seek.send_replace(id);
            }
            Order::Speed => {
                tokio::spawn(path::speed(house.clone()));
            }
        }
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn understands_the_interface() {
        for line in [
            r#"{"watch":["air","blue"]}"#,
            r#""search""#,
            r#"{"ports":"192.0.2.7"}"#,
            r#"{"name":{"mac":"d8:3a:dd:00:00:01","name":"Deck"}}"#,
            r#"{"look":"/org/bluez/hci0/dev_1"}"#,
            r#"{"seek":""}"#,
            r#""speed""#,
        ] {
            assert!(serde_json::from_str::<Order>(line).is_ok(), "{line}");
        }
    }
}
