//! What shows how a deck is being treated: whether it was switched off
//! properly, whether it needs a restart, how old its software is.

use std::fs;
use std::path::Path;
use std::time::{Duration, SystemTime};

use serde::Serialize;

/// The start of the deck the service runs in. Gone after a proper end.
const MARKER: &str = "running";
/// When the deck went off without one, in milliseconds since the epoch.
const STOPS: &str = "hard-stops.json";
const KEPT: usize = 20;

#[derive(Clone, Debug, Default, PartialEq, Serialize)]
pub struct Upkeep {
    pub hard_stops: Vec<u64>,
    /// A kernel that only waits for the next start.
    pub new_kernel: Option<String>,
    /// Days since anybody looked for updates.
    pub lists_days: Option<u64>,
    /// How well the Wi-Fi is received, -50 is good and -80 bad.
    pub wifi_dbm: Option<i32>,
    /// When the bootloader was built, in seconds since the epoch.
    pub bootloader: Option<u64>,
    /// The system cannot write to its own drive.
    pub read_only: bool,
}

/// To be called once when the service starts.
pub fn begin(state: &Path, boot_id: &str, now_ms: u64) -> std::io::Result<()> {
    let marker = state.join(MARKER);
    let last = fs::read_to_string(&marker).unwrap_or_default();
    if !last.trim().is_empty() && last.trim() != boot_id.trim() {
        let mut stops = hard_stops(state);
        stops.push(now_ms);
        let from = stops.len().saturating_sub(KEPT);
        fs::write(state.join(STOPS), serde_json::to_vec(&stops[from..])?)?;
    }
    fs::write(marker, boot_id)
}

/// To be called when the service has been asked to end.
pub fn end(state: &Path) {
    let _ = fs::remove_file(state.join(MARKER));
}

fn hard_stops(state: &Path) -> Vec<u64> {
    fs::read(state.join(STOPS))
        .ok()
        .and_then(|text| serde_json::from_slice(&text).ok())
        .unwrap_or_default()
}

/// `6.12.62+rpt-rpi-2712`: the numbers and what kind of kernel it is.
fn kernel(name: &str) -> Option<(Vec<u32>, &str)> {
    let kind = name.rsplit_once('-')?.1;
    let numbers = name.split(['+', '-']).next()?;
    let numbers: Option<Vec<u32>> = numbers.split('.').map(|n| n.parse().ok()).collect();
    Some((numbers?, kind))
}

fn newer_kernel(running: &str, installed: impl Iterator<Item = String>) -> Option<String> {
    let (now, kind) = kernel(running)?;
    installed
        .filter(|name| kernel(name).is_some_and(|(numbers, k)| k == kind && numbers > now))
        .max_by_key(|name| kernel(name).map(|(numbers, _)| numbers))
}

/// The third number of the first device in `/proc/net/wireless`.
fn wifi_level(text: &str) -> Option<i32> {
    let line = text.lines().find(|l| l.contains(':'))?;
    let level = line.split_whitespace().nth(3)?.trim_end_matches('.');
    level.parse().ok().filter(|dbm| (-120..0).contains(dbm))
}

fn root_is_read_only(mounts: &str) -> bool {
    // The last one with this name counts.
    mounts
        .lines()
        .filter_map(|line| {
            let mut words = line.split_whitespace().skip(1);
            let (at, kind, options) = (words.next()?, words.next()?, words.next()?);
            (at == "/").then(|| kind != "overlay" && options.split(',').any(|o| o == "ro"))
        })
        .next_back()
        .unwrap_or(false)
}

pub fn look(root: &Path, now: SystemTime) -> Upkeep {
    let text = |path: &str| fs::read_to_string(root.join(path)).unwrap_or_default();
    let changed = |path: &str| fs::metadata(root.join(path)).ok()?.modified().ok();
    // The modules would say it too, but systemd hides them from the service.
    let kernels = fs::read_dir(root.join("boot"))
        .into_iter()
        .flatten()
        .flatten()
        .filter_map(|entry| {
            Some(
                entry
                    .file_name()
                    .to_str()?
                    .strip_prefix("vmlinuz-")?
                    .to_owned(),
            )
        });
    let lists = [
        "var/lib/apt/lists",
        "var/lib/apt/lists/partial",
        "var/cache/apt/pkgcache.bin",
    ];
    Upkeep {
        hard_stops: hard_stops(&root.join("var/lib/pideck")),
        new_kernel: newer_kernel(text("proc/sys/kernel/osrelease").trim(), kernels),
        lists_days: lists
            .into_iter()
            .filter_map(changed)
            .max()
            .and_then(|time| now.duration_since(time).ok())
            .map(|age: Duration| age.as_secs() / (24 * 3600)),
        wifi_dbm: wifi_level(&text("proc/net/wireless")),
        bootloader: fs::read(root.join("proc/device-tree/chosen/bootloader/build-timestamp"))
            .ok()
            .and_then(|bytes| Some(u32::from_be_bytes(bytes.try_into().ok()?).into())),
        // The service itself sees everything read only, the first process does
        // not.
        read_only: root_is_read_only(&text("proc/1/mounts")),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn notices_that_nobody_said_goodbye() {
        let dir = tempfile::tempdir().unwrap();
        let state = dir.path();
        begin(state, "one\n", 1000).unwrap();
        assert!(hard_stops(state).is_empty());
        // The service alone was started again.
        begin(state, "one\n", 2000).unwrap();
        assert!(hard_stops(state).is_empty());
        end(state);
        begin(state, "two", 3000).unwrap();
        assert!(hard_stops(state).is_empty());
        begin(state, "three", 4000).unwrap();
        assert_eq!(hard_stops(state), [4000]);
        for number in 0..30 {
            begin(state, &number.to_string(), 5000 + number).unwrap();
        }
        assert_eq!(hard_stops(state).len(), KEPT);
        assert_eq!(hard_stops(state).last(), Some(&5029));
    }

    #[test]
    fn knows_which_kernel_waits() {
        let look = |running: &str, all: &[&str]| {
            newer_kernel(running, all.iter().map(|&name| name.to_owned()))
        };
        let all = [
            "6.12.47+rpt-rpi-2712",
            "6.12.62+rpt-rpi-2712",
            "6.12.62+rpt-rpi-v8",
        ];
        assert_eq!(look("6.12.47+rpt-rpi-2712", &all).as_deref(), Some(all[1]));
        assert_eq!(look("6.12.62+rpt-rpi-2712", &all), None);
        assert_eq!(look("6.12.62+rpt-rpi-v8", &all), None);
        assert_eq!(look("6.12.9+rpt-rpi-2712", &all).as_deref(), Some(all[1]));
        assert_eq!(look("7.1.0-custom", &all), None);
    }

    #[test]
    fn reads_the_signal_and_the_drive() {
        let text = "Inter-| sta-|   Quality        |   Discarded packets\n \
                    face | tus | link level noise |  nwid  crypt\n \
                    wlan0: 0000   40.  -70.  -256        0      0      0\n";
        assert_eq!(wifi_level(text), Some(-70));
        assert_eq!(wifi_level("Inter-| sta-|\n face | tus |\n"), None);
        assert!(root_is_read_only(
            "proc /proc proc rw 0 0\n/dev/nvme0n1p2 / ext4 ro,noatime 0 0\n"
        ));
        assert!(!root_is_read_only(
            "/dev/nvme0n1p2 / ext4 rw,noatime,errors=remount-ro 0 0\n"
        ));
    }

    #[test]
    fn looks_at_a_whole_system() {
        let dir = tempfile::tempdir().unwrap();
        let root = dir.path();
        let put = |path: &str, bytes: &[u8]| {
            let path = root.join(path);
            fs::create_dir_all(path.parent().unwrap()).unwrap();
            fs::write(path, bytes).unwrap();
        };
        put("proc/sys/kernel/osrelease", b"6.12.47+rpt-rpi-2712\n");
        put("boot/vmlinuz-6.12.62+rpt-rpi-2712", b"");
        put("boot/config-6.12.99+rpt-rpi-2712", b"");
        put(
            "proc/device-tree/chosen/bootloader/build-timestamp",
            &1_700_000_000_u32.to_be_bytes(),
        );
        put("var/cache/apt/pkgcache.bin", b"");
        let later = SystemTime::now() + Duration::from_secs(40 * 24 * 3600);
        let seen = look(root, later);
        assert_eq!(seen.new_kernel.as_deref(), Some("6.12.62+rpt-rpi-2712"));
        assert_eq!(seen.bootloader, Some(1_700_000_000));
        assert_eq!(seen.lists_days, Some(40));
        assert_eq!((seen.wifi_dbm, seen.read_only), (None, false));
    }
}
