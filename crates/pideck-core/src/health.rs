//! Looks for the usual troubles of a Raspberry Pi 5 with fixed rules. Works
//! without any assistant, and gives an assistant something to start with.

use serde::{Deserialize, Serialize};
use serde_json::{Map, Value, json};

use crate::alert::{Alert, AlertKind};
use crate::assistant::{Request, Rubbish};
use crate::boot::BootConfig;
use crate::services::{ServiceState, SystemFacts};
use crate::store::Config;
use crate::tweak::{Tweak, TweakState};
use crate::{Error, FanCurve, FanSetting, Profile, Result, Setting, Snapshot};

const DAY_MS: u64 = 24 * 3600 * 1000;
/// Since 22 January 2025 the bootloader sets up the memory so that programs
/// get more out of it.
const FAST_BOOTLOADER: u64 = 1_737_504_000;
/// Days after which updates are overdue.
const LONG_AGO: u64 = 30;
/// Seconds an optional unit may take.
const SLOW_START: f32 = 3.0;

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Severity {
    Problem,
    Warning,
    Hint,
}

/// Whether the user wants to see a finding.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Hidden {
    /// `Finding::id`
    pub id: String,
    /// Hidden as long as it is not worse than this. Nothing shows it again.
    pub from: Option<Severity>,
}

impl Hidden {
    pub fn validate(&self) -> Result<()> {
        check_id(&self.id)
    }
}

/// A finding the user has seen and deleted.
#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
pub struct Gone {
    /// Milliseconds since the Unix epoch. What happens later is news.
    pub time: u64,
    /// Something worse is news as well.
    pub severity: Severity,
}

/// Deletes a finding, or brings it back.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Dismissal {
    /// `Finding::id`
    pub id: String,
    pub gone: Option<Gone>,
}

impl Dismissal {
    pub fn validate(&self) -> Result<()> {
        check_id(&self.id)
    }
}

fn check_id(id: &str) -> Result<()> {
    let plain =
        !id.is_empty() && id.len() < 300 && id.chars().all(|c| c.is_ascii_graphic() || c == ' ');
    if plain {
        Ok(())
    } else {
        Err(Error::invalid("not the id of a finding"))
    }
}

/// These have happened at some time. Everything else is how things are.
const EVENTS: [&str; 7] = [
    "under-voltage",
    "usb-current",
    "heat",
    "ssd-errors",
    "card-errors",
    "out-of-memory",
    "hard-off",
];
/// Longer than any of them is remembered.
const FORGOTTEN: u64 = 8 * DAY_MS;

fn is_event(id: &str) -> bool {
    EVENTS.contains(&id.split(':').next().unwrap_or(id))
}

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Finding {
    /// The kind, and what it is about if there can be several of them.
    pub id: String,
    /// The interface has its own words for each kind.
    pub kind: &'static str,
    pub severity: Severity,
    /// Numbers and names for the text.
    pub args: Map<String, Value>,
    /// In English, for the command line and the assistant.
    pub text: String,
    /// What would help.
    pub remedy: Option<Request>,
    /// The user does not want to hear about it.
    pub hidden: bool,
}

pub struct Situation<'a> {
    pub snapshot: &'a Snapshot,
    pub config: &'a Config,
    pub boot: BootConfig,
    pub alerts: &'a [Alert],
    pub facts: &'a SystemFacts,
}

fn finding(kind: &'static str, severity: Severity, args: Value, text: String) -> Finding {
    let args = match args {
        Value::Object(map) => map,
        _ => Map::new(),
    };
    let about = args
        .get("unit")
        .or(args.get("name"))
        .and_then(Value::as_str);
    Finding {
        id: about.map_or(kind.to_owned(), |about| format!("{kind}:{about}")),
        kind,
        severity,
        args,
        text,
        remedy: None,
        hidden: false,
    }
}

impl Finding {
    fn remedy(mut self, request: Option<Request>) -> Self {
        self.remedy = request;
        self
    }
}

fn set(setting: Setting) -> Option<Request> {
    Some(Request::Set { setting })
}

impl Situation<'_> {
    fn started(&self) -> u64 {
        let up = self.snapshot.uptime_s.saturating_mul(1000);
        self.snapshot.time.saturating_sub(up)
    }

    /// From when on events count for the finding with this id.
    fn since(&self, id: &str, span: u64) -> u64 {
        let gone = self.config.dismissed.get(id).map_or(0, |g| g.time + 1);
        self.snapshot.time.saturating_sub(span).max(gone)
    }

    /// The firmware remembers something until the next start, but not when it
    /// was.
    fn still_counts(&self, kind: &str) -> bool {
        let gone = self.config.dismissed.get(kind);
        gone.is_none_or(|g| g.time < self.started())
    }

    /// What the kernel has said about this.
    fn kernel(&self, kind: &str, words: &[&str]) -> usize {
        let since = self.since(kind, u64::MAX);
        let lines = self.facts.kernel.iter().filter(|line| line.time >= since);
        lines
            .filter(|line| {
                let line = line.text.to_lowercase();
                words
                    .iter()
                    .all(|w| w.split('|').any(|one| line.contains(one)))
            })
            .count()
    }
}

/// What has been deleted and is over, so that it is news the next time. What
/// is only an event keeps the time until nobody would count it any more.
pub fn over(s: &Situation) -> Vec<String> {
    let there: Vec<String> = everything(s).into_iter().map(|f| f.id).collect();
    let old = |gone: &Gone| gone.time + FORGOTTEN < s.snapshot.time;
    let over = |(id, gone): &(&String, &Gone)| {
        old(gone) || !is_event(id) && (gone.time < s.started() || !there.contains(id))
    };
    let all = s.config.dismissed.iter().filter(over);
    all.map(|(id, _)| id.clone()).collect()
}

fn everything(s: &Situation) -> Vec<Finding> {
    let mut found = Vec::new();
    power(s, &mut found);
    heat(s, &mut found);
    storage(s, &mut found);
    system(s, &mut found);
    upkeep(s, &mut found);
    found
}

/// The most urgent ones first.
pub fn check(s: &Situation) -> Vec<Finding> {
    let mut found = everything(s);
    found.retain(|one| {
        let gone = s.config.dismissed.get(&one.id);
        // For an event, only what has happened since then was counted.
        gone.is_none_or(|g| is_event(&one.id) || one.severity < g.severity || g.time < s.started())
    });
    for one in &mut found {
        // Something that got worse shows up again.
        one.hidden = s
            .config
            .hidden
            .get(&one.id)
            .is_some_and(|from| one.severity >= *from);
    }
    found.sort_by_key(|f| (f.hidden, f.severity));
    found
}

fn recent(s: &Situation, kind: AlertKind, since: u64) -> usize {
    s.alerts
        .iter()
        .filter(|a| a.kind == kind && a.time >= since)
        .count()
}

fn power(s: &Situation, found: &mut Vec<Finding>) {
    let throttle = s.snapshot.throttle.unwrap_or_default();
    let count = recent(s, AlertKind::UnderVoltage, s.since("under-voltage", DAY_MS));
    let seen = throttle.under_voltage_seen && s.still_counts("under-voltage");
    if throttle.under_voltage || seen || count > 0 {
        // Better cable or supply is what really helps.
        let remedy = match s.config.profile {
            Profile::Turbo => set(Setting::Profile(Profile::Balanced)),
            _ => None,
        };
        found.push(
            finding(
                "under-voltage",
                Severity::Problem,
                json!({"now": throttle.under_voltage, "count": count, "volts": s.snapshot.power.input_v}),
                format!(
                    "The voltage dropped below 4.63 V{}. Cable, USB PD module or power bank cannot keep up.",
                    if throttle.under_voltage { " and is too low right now" } else { "" }
                ),
            )
            .remedy(remedy),
        );
    }
    if s.kernel("usb-current", &["over-current"]) > 0 {
        found.push(finding(
            "usb-current",
            Severity::Problem,
            json!({}),
            "A USB device draws more current than the port may deliver.".into(),
        ));
    }
}

fn heat(s: &Situation, found: &mut Vec<Finding>) {
    let throttle = s.snapshot.throttle.unwrap_or_default();
    let since = s.since("heat", DAY_MS);
    let now = s.snapshot.temp_c;
    let hottest = s
        .alerts
        .iter()
        .filter(|a| a.kind != AlertKind::UnderVoltage && a.time >= since)
        .filter_map(|a| a.temp_c)
        .chain(now)
        .fold(0.0, f32::max);
    let slows = throttle.throttled || throttle.soft_limit;
    let slowed = slows || recent(s, AlertKind::Throttled, since) > 0;
    if hottest >= 78.0 || recent(s, AlertKind::Hot, since) > 0 || slowed {
        // Hot for a while in a game, and fine again.
        let over = !slows && now.is_some_and(|t| t < 70.0);
        let cool = FanCurve::cool();
        let already = matches!(&s.config.fan, FanSetting::Custom { curve } if *curve == cool);
        found.push(
            finding(
                "heat",
                if slowed {
                    Severity::Problem
                } else {
                    Severity::Warning
                },
                json!({
                    "temp": hottest.round(), "slowed": slowed, "cool": already,
                    "over": over, "now": now.map(f32::round),
                }),
                format!(
                    "The deck reached {hottest:.0} °C in the last day{}{}.",
                    if slowed { " and slowed down" } else { "" },
                    now.filter(|_| over)
                        .map_or(String::new(), |t| format!(", now it is at {t:.0} °C again"))
                ),
            )
            .remedy(if s.snapshot.fan.present && !already {
                set(Setting::Fan(FanSetting::Custom { curve: cool }))
            } else {
                None
            }),
        );
    }
    let fan = &s.snapshot.fan;
    if !fan.present {
        found.push(finding(
            "no-fan",
            Severity::Warning,
            json!({}),
            "No controllable fan was found on the fan connector.".into(),
        ));
    } else if fan.rpm == Some(0) && fan.percent.is_some_and(|p| p >= 50) {
        found.push(finding(
            "fan-stuck",
            Severity::Problem,
            json!({"percent": fan.percent}),
            "The fan should turn but reports no movement.".into(),
        ));
    }
}

fn storage(s: &Situation, found: &mut Vec<Finding>) {
    if let Some(disk) = s.snapshot.disk.filter(|d| d.total_gb > 0.0) {
        let share = disk.free_gb / disk.total_gb;
        if share < 0.1 {
            found.push(
                finding(
                    "disk-full",
                    if share < 0.03 {
                        Severity::Problem
                    } else {
                        Severity::Warning
                    },
                    json!({"free": disk.free_gb.round()}),
                    format!("Only {:.0} GB are free.", disk.free_gb),
                )
                .remedy(Some(Request::Clean {
                    what: Rubbish::Downloads,
                })),
            );
        }
    }
    let nvme = s.kernel("ssd-errors", &["nvme|pcieport", "timeout|error|reset"]);
    if nvme > 0 {
        let calmer = BootConfig {
            pcie_gen3: false,
            ..s.boot
        };
        found.push(
            finding(
                "ssd-errors",
                Severity::Problem,
                json!({"count": nvme, "gen3": s.boot.pcie_gen3}),
                format!("The kernel reports {nvme} errors of the SSD or its connection."),
            )
            .remedy(
                s.boot
                    .pcie_gen3
                    .then_some(Request::TryBoot { config: calmer }),
            ),
        );
    }
    let card = s.kernel("card-errors", &["mmc|mmcblk", "error|timeout"]);
    if card > 0 {
        found.push(finding(
            "card-errors",
            Severity::Problem,
            json!({"count": card}),
            format!("The kernel reports {card} errors of the SD card."),
        ));
    }
    if let Some(ssd) = &s.snapshot.ssd {
        if ssd.temp_c.is_some_and(|t| t >= 70.0) {
            found.push(finding(
                "ssd-hot",
                Severity::Warning,
                json!({"temp": ssd.temp_c}),
                format!("The SSD is at {:.0} °C.", ssd.temp_c.unwrap_or_default()),
            ));
        }
    }
}

fn system(s: &Situation, found: &mut Vec<Finding>) {
    for unit in s.facts.failed.iter().take(5) {
        found.push(
            finding(
                "unit-failed",
                Severity::Warning,
                json!({"unit": unit.name, "description": unit.description}),
                format!("{} has failed ({}).", unit.name, unit.description),
            )
            .remedy(Some(Request::Restart {
                unit: unit.name.clone(),
            })),
        );
    }
    if !s.facts.disorder.is_empty() {
        let names = s.facts.disorder.join(", ");
        found.push(
            finding(
                "packages-broken",
                Severity::Problem,
                json!({"names": names}),
                format!(
                    "An installation was cut off ({names}). Until it is repaired, nothing can be \
                     installed, removed or updated."
                ),
            )
            .remedy(Some(Request::Repair)),
        );
    }
    for conflict in &s.facts.conflicts {
        found.push(finding(
            "address-conflict",
            Severity::Problem,
            json!({"name": conflict.address, "other": conflict.other}),
            format!(
                "Another device ({}) has used the address {} as well, and the direct way into the \
                 own network is gone since then. The internet still works, but SSH, remote access \
                 and the exchange with a phone time out. Connecting the network again brings it \
                 back, and Pi-Deck then keeps the address.",
                conflict.other, conflict.address
            ),
        ));
    }
    let memory = s.snapshot.memory;
    if memory.total_mb > 0 && memory.used_mb * 10 > memory.total_mb * 9 {
        found.push(finding(
            "memory-full",
            Severity::Warning,
            json!({"used": memory.used_mb, "total": memory.total_mb}),
            format!(
                "{} of {} MB memory are in use.",
                memory.used_mb, memory.total_mb
            ),
        ));
    }
    let killed = s.facts.kernel.iter().rev().find_map(|line| {
        let (_, rest) = line.text.split_once("Out of memory: Killed process")?;
        let name = rest.split_once('(')?.1.split_once(')')?.0;
        let since = s.since(&format!("out-of-memory:{name}"), u64::MAX);
        (line.time >= since).then(|| name.to_owned())
    });
    if let Some(name) = killed {
        found.push(finding(
            "out-of-memory",
            Severity::Warning,
            json!({"name": name}),
            format!("The memory was full, the kernel ended {name}."),
        ));
    }
    for unit in &s.facts.optional {
        if unit.enabled && unit.seconds >= SLOW_START {
            found.push(
                finding(
                    "slow-start",
                    Severity::Hint,
                    json!({"unit": unit.unit, "seconds": unit.seconds.round()}),
                    format!(
                        "{} took {:.0} s when the deck started, and it can do without it.",
                        unit.unit, unit.seconds
                    ),
                )
                .remedy(set(Setting::Service(ServiceState {
                    unit: unit.unit.clone(),
                    enabled: false,
                }))),
            );
        }
    }
    if !s.facts.missing.is_empty() {
        let names = s.facts.missing.join(", ");
        found.push(
            finding(
                "parts-missing",
                Severity::Hint,
                json!({"names": names}),
                format!("Pi-Deck can do more with these packages: {names}."),
            )
            .remedy(Some(Request::AddParts)),
        );
    }
    if s.facts.cuts_power == Some(false) {
        found.push(finding(
            "halt-draw",
            Severity::Hint,
            json!({}),
            "A deck that is switched off still draws about a watt, because the bootloader leaves \
             the power chip on. POWER_OFF_ON_HALT=1 and WAKE_ON_GPIO=0 in rpi-eeprom-config \
             change that. The user has to do this himself."
                .into(),
        ));
    }
    if s.facts.clock_synced == Some(false) && s.snapshot.uptime_s > 600 {
        let asks = s.facts.clock_asks != Some(false);
        found.push(
            finding(
                "time-unsynced",
                Severity::Hint,
                json!({"asks": asks}),
                "The time has not been set from the internet.".into(),
            )
            .remedy(if asks {
                None
            } else {
                set(Setting::Tweak(TweakState {
                    id: Tweak::InternetTime,
                    on: true,
                }))
            }),
        );
    }
}

/// How the deck is treated and how old it has become.
fn upkeep(s: &Situation, found: &mut Vec<Finding>) {
    let seen = &s.facts.upkeep;
    if seen.read_only {
        found.push(finding(
            "read-only",
            Severity::Problem,
            json!({}),
            "The system cannot write to its own drive any more, usually because of errors on it. \
             Nothing can be saved or installed. Back up the data first, then start again."
                .into(),
        ));
    }
    let since = s.since("hard-off", 7 * DAY_MS);
    let count = seen
        .hard_stops
        .iter()
        .filter(|time| **time >= since)
        .count();
    if count >= 2 {
        // What a processor does that is too fast looks the same.
        let raised = !s.boot.is_stock() && (s.boot.arm_mhz.is_some() || s.boot.gpu_mhz.is_some());
        found.push(finding(
            "hard-off",
            if count >= 5 { Severity::Problem } else { Severity::Warning },
            json!({"count": count, "raised": raised}),
            format!(
                "The deck went off {count} times in the last week without shutting down{}. That can \
                 damage files.",
                if raised { ", maybe because the clock is too high" } else { "" }
            ),
        ));
    }
    if let Some(kernel) = &seen.new_kernel {
        found.push(finding(
            "restart-due",
            Severity::Hint,
            json!({"kernel": kernel}),
            format!("The new kernel {kernel} is installed and runs after the next restart."),
        ));
    }
    if let Some(days) = seen.lists_days.filter(|days| *days >= LONG_AGO) {
        found.push(
            finding(
                "updates-old",
                if days >= 4 * LONG_AGO {
                    Severity::Warning
                } else {
                    Severity::Hint
                },
                json!({"days": days}),
                format!("Nobody has looked for updates of the system for {days} days."),
            )
            .remedy(Some(Request::Upgrade)),
        );
    }
    if let Some(dbm) = seen.wifi_dbm.filter(|dbm| *dbm <= -75) {
        found.push(finding(
            "wifi-weak",
            if dbm <= -82 {
                Severity::Warning
            } else {
                Severity::Hint
            },
            json!({"dbm": dbm}),
            format!(
                "The Wi-Fi is received badly here, {dbm} dBm. From about -70 on it gets better."
            ),
        ));
    }
    if seen.bootloader.is_some_and(|time| time < FAST_BOOTLOADER) {
        found.push(finding(
            "bootloader-old",
            Severity::Hint,
            json!({}),
            "The bootloader is from before 2025. A newer one makes the memory faster. The user can \
             install it with sudo rpi-eeprom-update -a and a restart."
                .into(),
        ));
    }
    let Some(ssd) = &s.snapshot.ssd else {
        return;
    };
    let wanted = if s.boot.pcie_gen3 { 3 } else { 2 };
    if let Some(link) = ssd.pcie_gen.filter(|link| *link < wanted) {
        found.push(finding(
            "ssd-slow",
            Severity::Warning,
            json!({"link": link, "wanted": wanted}),
            format!(
                "The SSD is connected with PCIe Gen {link} instead of Gen {wanted}. Usually the \
                 flat cable does not sit right."
            ),
        ));
    }
    if s.facts.trims == Some(false) {
        found.push(
            finding(
                "no-trim",
                Severity::Hint,
                json!({}),
                "Nobody tells the SSD what is not needed any more, so it gets slower over time."
                    .into(),
            )
            .remedy(set(Setting::Service(ServiceState {
                unit: "fstrim.timer".into(),
                enabled: true,
            }))),
        );
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::services::{FailedUnit, KernelLine, StartTime};
    use crate::snapshot::{Disk, Fan, Ssd, Throttle};
    use crate::upkeep::Upkeep;

    fn said(text: &str) -> KernelLine {
        KernelLine {
            time: 10 * DAY_MS - 60_000,
            text: text.into(),
        }
    }

    fn calm() -> Snapshot {
        Snapshot {
            time: 10 * DAY_MS,
            uptime_s: 3600,
            temp_c: Some(50.0),
            fan: Fan {
                present: true,
                percent: Some(30),
                rpm: None,
            },
            ..Snapshot::default()
        }
    }

    fn kinds(
        snapshot: &Snapshot,
        config: &Config,
        boot: BootConfig,
        facts: &SystemFacts,
    ) -> Vec<Finding> {
        check(&Situation {
            snapshot,
            config,
            boot,
            alerts: &[],
            facts,
        })
    }

    #[test]
    fn a_healthy_deck_has_nothing_to_report() {
        let found = kinds(
            &calm(),
            &Config::default(),
            BootConfig::default(),
            &SystemFacts::default(),
        );
        assert_eq!(found, []);
    }

    #[test]
    fn sees_how_the_deck_is_treated() {
        let snapshot = Snapshot {
            ssd: Some(Ssd {
                pcie_gen: Some(1),
                ..Ssd::default()
            }),
            ..calm()
        };
        let facts = SystemFacts {
            trims: Some(false),
            upkeep: Upkeep {
                hard_stops: vec![DAY_MS, 9 * DAY_MS, 10 * DAY_MS - 1],
                new_kernel: Some("6.12.62+rpt-rpi-2712".into()),
                lists_days: Some(45),
                wifi_dbm: Some(-83),
                bootloader: Some(1_700_000_000),
                read_only: true,
            },
            ..SystemFacts::default()
        };
        let boot = BootConfig {
            arm_mhz: Some(2800),
            ..BootConfig::default()
        };
        let found = kinds(&snapshot, &Config::default(), boot, &facts);
        let all: Vec<_> = found.iter().map(|f| f.kind).collect();
        assert_eq!(
            all,
            [
                "read-only",
                "hard-off",
                "wifi-weak",
                "ssd-slow",
                "restart-due",
                "updates-old",
                "bootloader-old",
                "no-trim"
            ]
        );
        // The first one was more than a week ago.
        assert_eq!(found[1].args["count"], 2);
        assert_eq!(found[1].args["raised"], true);
        for one in &found {
            if let Some(remedy) = &one.remedy {
                remedy.validate().unwrap();
            }
        }
        // One pulled plug is no pattern, and a good deck is left alone.
        let fine = SystemFacts {
            trims: Some(true),
            upkeep: Upkeep {
                hard_stops: vec![10 * DAY_MS],
                lists_days: Some(3),
                wifi_dbm: Some(-60),
                bootloader: Some(1_760_000_000),
                ..Upkeep::default()
            },
            ..SystemFacts::default()
        };
        assert_eq!(
            kinds(&calm(), &Config::default(), BootConfig::default(), &fine),
            []
        );
    }

    #[test]
    fn offers_to_repair_what_was_cut_off() {
        let facts = SystemFacts {
            disorder: vec!["man-db".into()],
            clock_synced: Some(false),
            clock_asks: Some(false),
            ..SystemFacts::default()
        };
        let found = kinds(&calm(), &Config::default(), BootConfig::default(), &facts);
        assert_eq!(found[0].kind, "packages-broken");
        assert_eq!(found[0].remedy, Some(Request::Repair));
        assert_eq!(found[1].kind, "time-unsynced");
        assert!(found[1].remedy.is_some());
    }

    #[test]
    fn tells_who_else_has_the_address() {
        let facts = SystemFacts {
            conflicts: vec![crate::services::Conflict {
                address: "192.0.2.175".into(),
                other: "02:00:00:2F:8B:8E".into(),
            }],
            ..SystemFacts::default()
        };
        let found = check(&Situation {
            snapshot: &calm(),
            config: &Config::default(),
            boot: BootConfig::default(),
            alerts: &[],
            facts: &facts,
        });
        let one = found.iter().find(|f| f.kind == "address-conflict").unwrap();
        assert_eq!(one.id, "address-conflict:192.0.2.175");
        assert_eq!(one.severity, Severity::Problem);
        assert!(one.text.contains("02:00:00:2F:8B:8E"));
    }

    #[test]
    fn hides_what_the_user_knows_until_it_gets_worse() {
        let disk = |free_gb| Snapshot {
            disk: Some(Disk {
                total_gb: 100.0,
                free_gb,
            }),
            ..calm()
        };
        let mut config = Config::default();
        config.hidden.insert("disk-full".into(), Severity::Warning);
        let look = |snapshot: &Snapshot, config: &Config| {
            let facts = SystemFacts {
                failed: vec![FailedUnit {
                    name: "foo.service".into(),
                    description: "Foo".into(),
                }],
                ..SystemFacts::default()
            };
            kinds(snapshot, config, BootConfig::default(), &facts)
                .into_iter()
                .map(|f| (f.id, f.hidden))
                .collect::<Vec<_>>()
        };
        // The hidden ones come last.
        assert_eq!(
            look(&disk(8.0), &config),
            [
                ("unit-failed:foo.service".into(), false),
                ("disk-full".into(), true)
            ]
        );
        assert_eq!(look(&disk(1.0), &config)[0], ("disk-full".into(), false));
        config
            .hidden
            .insert("unit-failed:foo.service".into(), Severity::Warning);
        assert!(look(&disk(8.0), &config).iter().all(|(_, hidden)| *hidden));
    }

    #[test]
    fn finds_trouble_and_what_helps() {
        let snapshot = Snapshot {
            temp_c: Some(82.0),
            throttle: Some(Throttle::from_bits(0x50000)),
            disk: Some(Disk {
                total_gb: 100.0,
                free_gb: 5.0,
            }),
            ssd: Some(Ssd {
                pcie_gen: Some(3),
                ..Ssd::default()
            }),
            ..calm()
        };
        let facts = SystemFacts {
            failed: vec![FailedUnit {
                name: "foo.service".into(),
                description: "Foo".into(),
            }],
            optional: vec![StartTime {
                unit: "NetworkManager-wait-online.service".into(),
                seconds: 9.0,
                enabled: true,
            }],
            kernel: vec![
                said("nvme nvme0: I/O tag 12 QID 3 timeout, aborting"),
                said("Out of memory: Killed process 812 (chrome) total-vm:1kB"),
            ],
            ..SystemFacts::default()
        };
        let boot = BootConfig {
            pcie_gen3: true,
            ..BootConfig::default()
        };
        let config = Config {
            profile: Profile::Turbo,
            ..Config::default()
        };
        let found = kinds(&snapshot, &config, boot, &facts);
        let kinds: Vec<_> = found.iter().map(|f| f.kind).collect();
        assert_eq!(
            kinds,
            [
                "under-voltage",
                "ssd-errors",
                "heat",
                "disk-full",
                "unit-failed",
                "out-of-memory",
                "slow-start"
            ]
        );
        for f in &found {
            if let Some(remedy) = &f.remedy {
                assert!(remedy.validate().is_ok(), "{}", f.kind);
            }
        }
        assert_eq!(
            found[1].remedy,
            Some(Request::TryBoot {
                config: BootConfig::default()
            })
        );
    }

    /// What is found with these deletions, and which of them are over.
    fn after(
        snapshot: &Snapshot,
        alerts: &[Alert],
        facts: &SystemFacts,
        dismissed: &[(&str, u64, Severity)],
    ) -> (Vec<String>, Vec<String>) {
        let mut config = Config::default();
        for (id, time, severity) in dismissed {
            let (time, severity) = (*time, *severity);
            config
                .dismissed
                .insert((*id).into(), Gone { time, severity });
        }
        let s = Situation {
            snapshot,
            config: &config,
            boot: BootConfig::default(),
            alerts,
            facts,
        };
        (check(&s).into_iter().map(|f| f.id).collect(), over(&s))
    }

    #[test]
    fn a_deleted_event_is_only_news_when_it_happens_again() {
        let now = 10 * DAY_MS;
        let hot = |time| Alert {
            time,
            kind: AlertKind::Hot,
            temp_c: Some(82.0),
        };
        let none = SystemFacts::default();
        let look =
            |alerts: &[Alert], gone: &[(&str, u64, Severity)]| after(&calm(), alerts, &none, gone);
        let early = [hot(now - 7_200_000)];
        assert_eq!(look(&early, &[]).0, ["heat"]);
        let gone = [("heat", now - 3_600_000, Severity::Warning)];
        assert_eq!(look(&early, &gone), (vec![], vec![]));
        let again = [early[0], hot(now - 60_000)];
        assert_eq!(look(&again, &gone).0, ["heat"]);
        // Nobody counts the first one any more, so it can be forgotten.
        let old = [("heat", now - 9 * DAY_MS, Severity::Warning)];
        assert_eq!(look(&[], &old).1, ["heat"]);
        // It is hot right now.
        let burning = Snapshot {
            temp_c: Some(81.0),
            ..calm()
        };
        assert_eq!(after(&burning, &[], &none, &gone).0, ["heat"]);

        let facts = SystemFacts {
            kernel: vec![said("nvme nvme0: I/O timeout, aborting")],
            ..SystemFacts::default()
        };
        let before = [("ssd-errors", now - 120_000, Severity::Problem)];
        assert_eq!(after(&calm(), &[], &facts, &before).0, ["ssd-errors"]);
        let since = [("ssd-errors", now - 30_000, Severity::Problem)];
        assert_eq!(after(&calm(), &[], &facts, &since).0, [""; 0]);
    }

    #[test]
    fn a_deleted_state_comes_back_worse_or_with_the_next_start() {
        let now = 10 * DAY_MS;
        let disk = |free_gb| Snapshot {
            disk: Some(Disk {
                total_gb: 100.0,
                free_gb,
            }),
            ..calm()
        };
        let none = SystemFacts::default();
        let gone = [("disk-full", now - 60_000, Severity::Warning)];
        assert_eq!(after(&disk(8.0), &[], &none, &gone), (vec![], vec![]));
        assert_eq!(after(&disk(1.0), &[], &none, &gone).0, ["disk-full"]);
        // There was room in between, so the next time is news.
        assert_eq!(after(&disk(50.0), &[], &none, &gone).1, ["disk-full"]);
        // The deck is on for an hour.
        let before = [("disk-full", now - 7_200_000, Severity::Warning)];
        let (found, over) = after(&disk(8.0), &[], &none, &before);
        assert_eq!(found, ["disk-full"]);
        assert_eq!(over, ["disk-full"]);
    }

    #[test]
    fn heat_that_is_over_says_so() {
        let alerts = [Alert {
            time: 10 * DAY_MS - 3_600_000,
            kind: AlertKind::Hot,
            temp_c: Some(82.0),
        }];
        let found = check(&Situation {
            snapshot: &calm(),
            config: &Config::default(),
            boot: BootConfig::default(),
            alerts: &alerts,
            facts: &SystemFacts::default(),
        });
        assert_eq!(found[0].args["over"], true);
        assert_eq!(found[0].args["now"], 50.0);
        assert!(found[0].text.contains("now it is at 50 °C again"));
    }
}
