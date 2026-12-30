//! How fast the deck really is. The clock is counted, not asked for: a chain
//! of steps that each take exactly one tick says more than any register.

use std::fs::OpenOptions;
use std::io::{Read, Write};
use std::os::unix::fs::OpenOptionsExt;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::time::{Duration, Instant};

use anyhow::{Context, Result};
use pideck_core::stress;
use serde::{Deserialize, Serialize};

use crate::text::say;

/// Points for one round of the stress test in a second. A Pi 5 at its regular
/// clock should be near 1000 with one core.
const POINTS: f64 = 20.0;
/// Results that are kept, one for every setting of the clock.
const KEPT: usize = 12;
const DISK_SIZE: usize = 256 << 20;
const BLOCK: usize = 1 << 20;

#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Measured {
    /// Milliseconds since the Unix epoch.
    pub time: u64,
    /// The highest clock the kernel may use, and the one of the 3D unit.
    pub arm_mhz: Option<u32>,
    pub gpu_mhz: Option<u32>,
    /// What one core really did, and what was left of it with all four busy.
    pub clock_mhz: Option<u32>,
    pub held_mhz: Option<u32>,
    /// Points with one core and with all of them.
    pub single: f64,
    pub multi: f64,
    /// Megabytes in a second, copied in memory.
    pub memory: f64,
    /// Nanoseconds until something far away in memory is there.
    pub latency: f64,
    /// Megabytes in a second.
    pub read: Option<f64>,
    pub write: Option<f64>,
    /// Degrees at the end.
    pub temp_c: Option<f32>,
    /// A wrong result, the clock is too high.
    pub errors: u64,
}

/// Ticks per second of the core this runs on.
#[cfg(any(target_arch = "aarch64", target_arch = "x86_64"))]
fn count_ticks(time: Duration) -> f64 {
    const TURNS: u64 = 20_000;
    const STEPS: u64 = 32;
    /// Every step needs the result of the one before.
    #[inline(never)]
    fn chain(turns: u64) -> u64 {
        let mut x: u64 = 1;
        // SAFETY: only touches the two registers it is given.
        #[cfg(target_arch = "aarch64")]
        unsafe {
            std::arch::asm!(
                "2:",
                ".rept 32",
                "eor {x}, {x}, {n}",
                ".endr",
                "subs {n}, {n}, #1",
                "b.ne 2b",
                x = inout(reg) x,
                n = inout(reg) turns => _,
                options(nomem, nostack),
            );
        }
        // SAFETY: as above.
        #[cfg(target_arch = "x86_64")]
        unsafe {
            std::arch::asm!(
                "2:",
                ".rept 32",
                "xor {x}, {n}",
                ".endr",
                "dec {n}",
                "jnz 2b",
                x = inout(reg) x,
                n = inout(reg) turns => _,
                options(nomem, nostack),
            );
        }
        x
    }
    let end = Instant::now() + time;
    let mut best: f64 = 0.0;
    // The best one was not disturbed by anybody.
    while Instant::now() < end {
        let begin = Instant::now();
        std::hint::black_box(chain(TURNS));
        best = best.max((TURNS * STEPS) as f64 / begin.elapsed().as_secs_f64());
    }
    best
}

#[cfg(not(any(target_arch = "aarch64", target_arch = "x86_64")))]
fn count_ticks(_: Duration) -> f64 {
    0.0
}

fn megahertz(ticks: f64) -> Option<u32> {
    (ticks > 0.0).then(|| (ticks / 1e6).round() as u32)
}

/// The same work for every measurement.
const SEED: u64 = 0x9e37_79b9_7f4a_7c15;

struct Worked {
    points: f64,
    /// Of one core at the end, while the others go on.
    ticks: f64,
    errors: u64,
}

fn work(cores: usize, time: Duration) -> Worked {
    let expected = stress::Bench::default().round(SEED);
    let (rounds, errors) = (AtomicU64::new(0), AtomicU64::new(0));
    let stop = AtomicBool::new(false);
    let begin = Instant::now();
    let labour = |until: &dyn Fn() -> bool| {
        let mut bench = stress::Bench::default();
        while !until() {
            if bench.round(SEED) != expected {
                errors.fetch_add(1, Ordering::Relaxed);
            }
            rounds.fetch_add(1, Ordering::Relaxed);
        }
    };
    std::thread::scope(|scope| {
        for _ in 1..cores {
            scope.spawn(|| labour(&|| stop.load(Ordering::Relaxed)));
        }
        labour(&|| begin.elapsed() >= time);
        let points = rounds.load(Ordering::Relaxed) as f64 / begin.elapsed().as_secs_f64() * POINTS;
        let ticks = count_ticks(Duration::from_millis(250));
        stop.store(true, Ordering::Relaxed);
        Worked {
            points,
            ticks,
            errors: errors.load(Ordering::Relaxed),
        }
    })
}

/// Megabytes in a second from one place in memory to another.
fn copy_memory(time: Duration) -> f64 {
    let from = vec![1u8; 64 << 20];
    let mut to = vec![0u8; 64 << 20];
    let begin = Instant::now();
    let mut done = 0;
    while begin.elapsed() < time {
        to.copy_from_slice(&from);
        std::hint::black_box(&mut to);
        done += from.len();
    }
    done as f64 / begin.elapsed().as_secs_f64() / 1e6
}

/// Nanoseconds for a jump that nobody could prepare.
fn jump_in_memory(time: Duration) -> f64 {
    const CELLS: usize = (64 << 20) / 8;
    // One circle through all places, 64 bytes apart.
    const STRIDE: usize = 8;
    const STOPS: usize = CELLS / STRIDE;
    let mut order: Vec<u32> = (0..STOPS as u32).collect();
    let mut x = SEED;
    for i in (1..STOPS).rev() {
        x ^= x << 13;
        x ^= x >> 7;
        x ^= x << 17;
        order.swap(i, (x % (i as u64 + 1)) as usize);
    }
    let mut cells = vec![0u64; CELLS];
    for pair in order.windows(2) {
        cells[pair[0] as usize * STRIDE] = u64::from(pair[1]);
    }
    cells[order[STOPS - 1] as usize * STRIDE] = u64::from(order[0]);
    let begin = Instant::now();
    let (mut at, mut jumps) = (0, 0u64);
    while begin.elapsed() < time {
        for _ in 0..10_000 {
            at = cells[at * STRIDE] as usize;
        }
        jumps += 10_000;
    }
    std::hint::black_box(at);
    begin.elapsed().as_nanos() as f64 / jumps as f64
}

/// Writes a file past all buffers and reads it again.
fn try_disk(path: &Path) -> Result<(f64, f64)> {
    struct Gone<'a>(&'a Path);
    impl Drop for Gone<'_> {
        fn drop(&mut self) {
            let _ = std::fs::remove_file(self.0);
        }
    }
    let direct = |write: bool| {
        OpenOptions::new()
            .read(!write)
            .write(write)
            .create(write)
            .truncate(write)
            .custom_flags(libc::O_DIRECT)
            .open(path)
    };
    // The kernel wants whole pages, also of the largest kind.
    let mut space = vec![0u8; BLOCK + (64 << 10)];
    let start = space.as_ptr().align_offset(64 << 10);
    let block = space
        .get_mut(start..start + BLOCK)
        .context("no whole pages")?;
    let mut x = SEED;
    for word in block.chunks_exact_mut(8) {
        x ^= x << 13;
        x ^= x >> 7;
        x ^= x << 17;
        word.copy_from_slice(&x.to_le_bytes());
    }
    let mut file = direct(true)?;
    let _gone = Gone(path);
    let speed = |begin: Instant| DISK_SIZE as f64 / begin.elapsed().as_secs_f64() / 1e6;
    let begin = Instant::now();
    for _ in 0..DISK_SIZE / BLOCK {
        file.write_all(block)?;
    }
    file.sync_data()?;
    let write = speed(begin);
    let mut file = direct(false)?;
    let begin = Instant::now();
    for _ in 0..DISK_SIZE / BLOCK {
        file.read_exact(block)?;
    }
    Ok((speed(begin), write))
}

fn number(path: &str) -> Option<u32> {
    std::fs::read_to_string(path).ok()?.trim().parse().ok()
}

/// Invented, but it fits to what the simulation shows elsewhere.
fn pretend(arm: u32) -> Measured {
    let k = f64::from(arm) / 2400.0;
    Measured {
        clock_mhz: Some(arm),
        held_mhz: Some(arm),
        single: 1000.0 * k,
        multi: 3650.0 * k,
        memory: 9400.0,
        latency: 118.0,
        read: Some(841.0),
        write: Some(702.0),
        temp_c: Some(61.0),
        ..Measured::default()
    }
}

fn directory(variable: &str, usual: &str) -> Result<PathBuf> {
    let base = match std::env::var_os(variable).filter(|v| !v.is_empty()) {
        Some(path) => PathBuf::from(path),
        None => PathBuf::from(std::env::var_os("HOME").context("HOME")?).join(usual),
    };
    Ok(base.join("pideck"))
}

/// All results so far, the newest last.
fn known(file: &Path) -> Vec<Measured> {
    std::fs::read(file)
        .ok()
        .and_then(|text| serde_json::from_slice(&text).ok())
        .unwrap_or_default()
}

/// One for every setting, so that they can be compared.
fn remember(mut all: Vec<Measured>, new: &Measured) -> Vec<Measured> {
    all.retain(|m| (m.arm_mhz, m.gpu_mhz) != (new.arm_mhz, new.gpu_mhz));
    all.push(new.clone());
    let spare = all.len().saturating_sub(KEPT);
    all.drain(..spare);
    all
}

pub struct Setting {
    pub simulated: bool,
    /// One line of JSON for every step, for the interface.
    pub json: bool,
    pub arm_mhz: Option<u32>,
    pub gpu_mhz: Option<u32>,
}

pub fn run(setting: &Setting, temperature: impl Fn() -> Option<f32>) -> Result<()> {
    let step = |name: &str, words: &str| {
        if setting.json {
            println!("{}", serde_json::json!({ "step": name }));
        } else {
            println!("{words} …");
        }
        let _ = std::io::stdout().flush();
    };
    let mut result = if setting.simulated {
        for name in ["clock", "single", "multi", "memory", "disk"] {
            step(name, name);
            std::thread::sleep(Duration::from_millis(400));
        }
        pretend(setting.arm_mhz.unwrap_or(2400))
    } else {
        step("clock", say("Zähle den Takt", "Counting the clock"));
        // Wakes the processor up first.
        count_ticks(Duration::from_millis(300));
        let clock = count_ticks(Duration::from_millis(500));
        step("single", say("Ein Kern", "One core"));
        let single = work(1, Duration::from_secs(4));
        step("multi", say("Alle Kerne", "All cores"));
        let cores = std::thread::available_parallelism().map_or(4, usize::from);
        let multi = work(cores, Duration::from_secs(8));
        let temp_c = temperature();
        step("memory", say("Speicher", "Memory"));
        let memory = copy_memory(Duration::from_millis(1200));
        let latency = jump_in_memory(Duration::from_millis(1200));
        step("disk", "SSD");
        let cache = directory("XDG_CACHE_HOME", ".cache")?;
        std::fs::create_dir_all(&cache)?;
        // Not every file system can do this.
        let disk = try_disk(&cache.join("speed.tmp")).ok();
        Measured {
            clock_mhz: megahertz(clock),
            held_mhz: megahertz(multi.ticks),
            single: single.points,
            multi: multi.points,
            memory,
            latency,
            read: disk.map(|d| d.0),
            write: disk.map(|d| d.1),
            temp_c,
            errors: single.errors + multi.errors,
            ..Measured::default()
        }
    };
    result.time = pideck_core::now_ms();
    // The kernel knows best what it may use right now.
    let most = number("/sys/devices/system/cpu/cpufreq/policy0/cpuinfo_max_freq").map(|k| k / 1000);
    result.arm_mhz = if setting.simulated {
        setting.arm_mhz
    } else {
        most.or(setting.arm_mhz)
    };
    result.gpu_mhz = setting.gpu_mhz;

    let base = directory("XDG_DATA_HOME", ".local/share")?;
    std::fs::create_dir_all(&base)?;
    let file = base.join("speed.json");
    let all = remember(known(&file), &result);
    let part = file.with_extension("part");
    std::fs::write(&part, serde_json::to_vec_pretty(&all)?)?;
    std::fs::rename(&part, &file)?;

    if setting.json {
        println!("{}", serde_json::json!({ "result": result }));
    } else {
        print!("{}", describe(&result));
    }
    Ok(())
}

fn describe(m: &Measured) -> String {
    use std::fmt::Write as _;
    let mut text = String::new();
    let mut line = |name: &str, value: String| {
        let _ = writeln!(text, "{name:<26} {value}");
    };
    if let Some(mhz) = m.clock_mhz {
        let most = m
            .arm_mhz
            .map(|a| format!(" ({} {a})", say("eingestellt", "set to")));
        line(
            say("Gezählter Takt", "Counted clock"),
            format!("{mhz} MHz{}", most.unwrap_or_default()),
        );
    }
    if let Some(mhz) = m.held_mhz {
        line(
            say("Unter Volllast", "With all cores busy"),
            format!("{mhz} MHz"),
        );
    }
    line(say("Ein Kern", "One core"), format!("{:.0}", m.single));
    line(say("Alle Kerne", "All cores"), format!("{:.0}", m.multi));
    line(
        say("Speicher", "Memory"),
        format!("{:.0} MB/s, {:.0} ns", m.memory, m.latency),
    );
    if let (Some(read), Some(write)) = (m.read, m.write) {
        line(
            "SSD",
            format!(
                "{read:.0} MB/s {}, {write:.0} MB/s {}",
                say("lesen", "read"),
                say("schreiben", "write")
            ),
        );
    }
    if let Some(degrees) = m.temp_c {
        line(
            say("Temperatur am Ende", "Temperature at the end"),
            format!("{degrees:.0} °C"),
        );
    }
    if m.errors > 0 {
        line(say("Rechenfehler", "Wrong results"), m.errors.to_string());
    }
    text
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn counts_a_plausible_clock() {
        let ticks = count_ticks(Duration::from_millis(60));
        // Whatever this runs on, it is a processor of this century.
        assert!((3e8..8e9).contains(&ticks), "{ticks}");
    }

    #[test]
    fn measures_without_mistakes() {
        let one = work(1, Duration::from_millis(200));
        assert!(one.points > 0.0 && one.ticks > 0.0);
        assert_eq!(one.errors, 0);
        assert!(copy_memory(Duration::from_millis(50)) > 100.0);
        let jump = jump_in_memory(Duration::from_millis(50));
        assert!((2.0..2000.0).contains(&jump), "{jump}");
    }

    #[test]
    fn leaves_nothing_on_the_disk() {
        let dir = tempfile::tempdir().unwrap();
        let file = dir.path().join("speed.tmp");
        // Some file systems for temporary files refuse.
        if let Ok((read, write)) = try_disk(&file) {
            assert!(read > 0.0 && write > 0.0);
        }
        assert!(!file.exists());
    }

    #[test]
    fn keeps_one_result_for_each_setting() {
        let at = |arm: u32, single: f64| Measured {
            arm_mhz: Some(arm),
            single,
            ..Measured::default()
        };
        let mut all = Vec::new();
        for one in [at(2400, 1.0), at(2800, 2.0), at(2400, 3.0)] {
            all = remember(all, &one);
        }
        assert_eq!(all, [at(2800, 2.0), at(2400, 3.0)]);
        for arm in 0..40 {
            all = remember(all, &at(arm, 0.0));
        }
        assert_eq!(all.len(), KEPT);
        assert!(known(Path::new("/nowhere")).is_empty());
    }
}
