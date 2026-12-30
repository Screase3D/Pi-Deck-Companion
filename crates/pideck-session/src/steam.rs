//! The Steam Controller of 2026. Kernels before 7.3 only know the mouse and
//! the keyboard it pretends to be, so Pi-Deck reads it here and gives all
//! programs a controller with its sticks, its buttons and a pointer for its
//! two pads. Steam does the same on its own, so this one keeps out of its way.
//!
//! What the bytes mean comes from SDL, `SDL_hidapi_steam_triton.c`.

use std::fs::{File, OpenOptions};
use std::io::{ErrorKind, Read, Write};
use std::os::fd::{AsFd, AsRawFd, BorrowedFd};
use std::os::unix::fs::OpenOptionsExt;
use std::path::{Path, PathBuf};
use std::sync::mpsc::{Receiver, Sender, channel};
use std::time::{Duration, Instant};

use anyhow::{Context, Result};
use evdev::uinput::VirtualDevice;
use evdev::{
    AbsInfo, AbsoluteAxisCode, AttributeSet, BusType, EventSummary, EventType, FFEffectCode,
    FFEffectKind, InputEvent, InputId, KeyCode, RelativeAxisCode, UInputCode, UinputAbsSetup,
};
use rustix::event::{PollFd, PollFlags, Timespec, poll};
use rustix::fs::inotify;
use serde::Deserialize;

use crate::link::{News, tell};

pub const NAME: &str = "Steam Controller";
const PADS_NAME: &str = "Steam Controller pads";
const VENDOR: u16 = 0x28de;
/// With a cable, over Bluetooth and the two receivers.
const PRODUCTS: [u16; 4] = [0x1302, 0x1303, 0x1304, 0x1305];
/// It goes back to being a mouse if nobody says this again and again.
const REMIND: Duration = Duration::from_millis(2500);
/// It stops by itself after 50 ms.
const RUMBLE: Duration = Duration::from_millis(40);
/// Between two steps of the pointer that still rolls.
const STEP: Duration = Duration::from_millis(8);
/// The way across a pad moves the pointer that far, in pixels.
const ACROSS: f32 = 1100.0;
/// And the wheel that many notches.
const NOTCHES: f32 = 14.0;
/// A finger that only rests moves less, in units of the pad.
const STILL: f32 = 220.0;
/// Pressing a pad moves the finger a bit.
const PRESSED: f32 = 1400.0;

/// The buttons in the order of their bits.
mod bit {
    pub const A: u32 = 1;
    pub const B: u32 = 1 << 1;
    pub const X: u32 = 1 << 2;
    pub const Y: u32 = 1 << 3;
    pub const QUICK: u32 = 1 << 4;
    pub const R3: u32 = 1 << 5;
    /// The small one at the right, with the lines.
    pub const START: u32 = 1 << 6;
    pub const R4: u32 = 1 << 7;
    pub const R5: u32 = 1 << 8;
    pub const R1: u32 = 1 << 9;
    pub const DOWN: u32 = 1 << 10;
    pub const RIGHT: u32 = 1 << 11;
    pub const LEFT: u32 = 1 << 12;
    pub const UP: u32 = 1 << 13;
    pub const SELECT: u32 = 1 << 14;
    pub const L3: u32 = 1 << 15;
    pub const STEAM: u32 = 1 << 16;
    pub const L4: u32 = 1 << 17;
    pub const L5: u32 = 1 << 18;
    pub const L1: u32 = 1 << 19;
    pub const RIGHT_PAD_TOUCH: u32 = 1 << 21;
    pub const RIGHT_PAD: u32 = 1 << 22;
    pub const LEFT_PAD_TOUCH: u32 = 1 << 25;
    pub const LEFT_PAD: u32 = 1 << 26;
}

/// The buttons on the back, as kernels since 6.17 call them.
pub const GRIP_L: KeyCode = KeyCode(0x224);
pub const GRIP_R: KeyCode = KeyCode(0x225);
pub const GRIP_L2: KeyCode = KeyCode(0x226);
pub const GRIP_R2: KeyCode = KeyCode(0x227);
/// The one with the dots, below the Steam button.
pub const QUICK: KeyCode = KeyCode::BTN_TRIGGER_HAPPY1;

const BUTTONS: [(u32, KeyCode); 16] = [
    (bit::A, KeyCode::BTN_SOUTH),
    (bit::B, KeyCode::BTN_EAST),
    // The kernel calls these two after their letters, as on an Xbox.
    (bit::X, KeyCode::BTN_NORTH),
    (bit::Y, KeyCode::BTN_WEST),
    (bit::L1, KeyCode::BTN_TL),
    (bit::R1, KeyCode::BTN_TR),
    (bit::SELECT, KeyCode::BTN_SELECT),
    (bit::START, KeyCode::BTN_START),
    (bit::STEAM, KeyCode::BTN_MODE),
    (bit::L3, KeyCode::BTN_THUMBL),
    (bit::R3, KeyCode::BTN_THUMBR),
    (bit::L4, GRIP_L),
    (bit::R4, GRIP_R),
    (bit::L5, GRIP_L2),
    (bit::R5, GRIP_R2),
    (bit::QUICK, QUICK),
];

/// How the pads feel.
#[derive(Clone, Copy, Debug, PartialEq, Deserialize)]
pub struct Feel {
    /// Of the pointer, 1 is usual.
    #[serde(default = "one")]
    pub speed: f32,
    /// The page follows the finger, as on a phone.
    #[serde(default)]
    pub natural: bool,
    /// The pads move the pointer and scroll.
    #[serde(default = "yes")]
    pub pads: bool,
}

fn one() -> f32 {
    1.0
}

fn yes() -> bool {
    true
}

impl Default for Feel {
    fn default() -> Self {
        Self {
            speed: 1.0,
            natural: false,
            pads: true,
        }
    }
}

/// Everything in one message, in the units of the controller.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
struct Report {
    buttons: u32,
    /// 0 to 32767.
    pull: (i16, i16),
    /// Up is positive.
    left: (i16, i16),
    right: (i16, i16),
    left_pad: (i16, i16),
    right_pad: (i16, i16),
}

#[derive(Debug, PartialEq)]
enum Message {
    State(Report),
    Battery {
        percent: u8,
        charging: bool,
    },
    /// The receiver has found its controller, or lost it.
    There(bool),
}

fn read(data: &[u8]) -> Option<Message> {
    let two = |at: usize| Some(i16::from_le_bytes([*data.get(at)?, *data.get(at + 1)?]));
    match *data.first()? {
        id @ (0x42 | 0x45 | 0x47) if data.len() >= 46 => {
            // Newer ones say when they have looked at the pads.
            let pads = if id == 0x47 { 20 } else { 18 };
            let place = |at: usize| Some((two(at)?, two(at + 2)?));
            Some(Message::State(Report {
                buttons: u32::from_le_bytes(data.get(2..6)?.try_into().ok()?),
                pull: place(6)?,
                left: place(10)?,
                right: place(14)?,
                left_pad: place(pads)?,
                right_pad: place(pads + 6)?,
            }))
        }
        0x43 => Some(Message::Battery {
            percent: (*data.get(2)?).min(100),
            charging: matches!(data.get(1)?, 2 | 4),
        }),
        0x46 | 0x79 => match data.get(1)? {
            1 => Some(Message::There(false)),
            2 => Some(Message::There(true)),
            _ => None,
        },
        _ => None,
    }
}

/// A setting for the controller: a mouse for those who do not know it, or not.
fn lizard(on: bool) -> [u8; 64] {
    const SET: u8 = 0x87;
    const LIZARD: u8 = 9;
    let mut message = [0; 64];
    message[..6].copy_from_slice(&[1, SET, 3, LIZARD, u8::from(on), 0]);
    message
}

/// Both motors, each from 0 to 65535.
fn rumble(strong: u16, weak: u16) -> [u8; 10] {
    let (s, w) = (strong.to_le_bytes(), weak.to_le_bytes());
    [0x80, 0, 0, 0, s[0], s[1], 0, w[0], w[1], 0]
}

/// One finger on one pad, and how it rolls on afterwards.
#[derive(Clone, Copy, Debug, Default)]
struct Finger {
    /// Where it was the last time something came of it.
    last: Option<(f32, f32)>,
    /// Units of the pad per second.
    pace: (f32, f32),
    /// It has gone far enough to mean it.
    going: bool,
    /// Where the pad was pressed.
    pressed: Option<(f32, f32)>,
}

impl Finger {
    /// The way since the last time.
    fn follow(&mut self, at: Option<(i16, i16)>, down: bool, seconds: f32) -> (f32, f32) {
        let Some((x, y)) = at else {
            // Too slow or pressed: it stays where it is.
            if !self.going || self.pressed.is_some() || self.pace.0.hypot(self.pace.1) < 40_000.0 {
                self.pace = (0.0, 0.0);
            }
            self.last = None;
            self.going = false;
            self.pressed = None;
            return (0.0, 0.0);
        };
        // Up is positive on the pad.
        let at = (f32::from(x), -f32::from(y));
        let Some(last) = self.last else {
            *self = Self {
                last: Some(at),
                ..Self::default()
            };
            return (0.0, 0.0);
        };
        if down && self.pressed.is_none() {
            self.pressed = Some(at);
        } else if !down {
            self.pressed = None;
        }
        if let Some(there) = self.pressed {
            if (at.0 - there.0).hypot(at.1 - there.1) < PRESSED {
                self.last = Some(at);
                self.pace = (0.0, 0.0);
                return (0.0, 0.0);
            }
            // From now on something is being dragged.
            self.pressed = Some((f32::INFINITY, f32::INFINITY));
        }
        let way = (at.0 - last.0, at.1 - last.1);
        if !self.going && way.0.hypot(way.1) < STILL {
            return (0.0, 0.0);
        }
        self.going = true;
        self.last = Some(at);
        let k = 0.35;
        let now = seconds.max(0.001);
        self.pace.0 += k * (way.0 / now - self.pace.0);
        self.pace.1 += k * (way.1 / now - self.pace.1);
        way
    }

    /// The way it rolls on without a finger.
    fn roll(&mut self, seconds: f32, last: f32) -> (f32, f32) {
        if self.last.is_some() || self.pace == (0.0, 0.0) {
            return (0.0, 0.0);
        }
        let way = (self.pace.0 * seconds, self.pace.1 * seconds);
        let k = (-seconds / last).exp();
        self.pace = (self.pace.0 * k, self.pace.1 * k);
        if self.pace.0.hypot(self.pace.1) < 4000.0 {
            self.pace = (0.0, 0.0);
        }
        way
    }

    fn rolls(&self) -> bool {
        self.last.is_none() && self.pace != (0.0, 0.0)
    }
}

/// Parts of a step that are left over.
fn whole(left: &mut f32, more: f32) -> i32 {
    *left += more;
    let whole = left.trunc();
    *left -= whole;
    whole as i32
}

/// Turns messages into events.
#[derive(Default)]
struct Voice {
    said: Report,
    pointer: Finger,
    wheel: Finger,
    left: (f32, f32),
    fine: (f32, f32),
    notches: (i32, i32),
}

impl Voice {
    fn buttons(&mut self, now: &Report) -> Vec<InputEvent> {
        use AbsoluteAxisCode as A;
        let old = self.said;
        let mut events = Vec::new();
        for (bit, code) in BUTTONS {
            if (old.buttons ^ now.buttons) & bit != 0 {
                let down = i32::from(now.buttons & bit != 0);
                events.push(InputEvent::new(EventType::KEY.0, code.0, down));
            }
        }
        let mut axis = |code: A, before: i32, after: i32| {
            if before != after {
                events.push(InputEvent::new(EventType::ABSOLUTE.0, code.0, after));
            }
        };
        let up = |v: i16| -i32::from(v).max(-32767);
        for (code, before, after) in [
            (A::ABS_X, i32::from(old.left.0), i32::from(now.left.0)),
            (A::ABS_Y, up(old.left.1), up(now.left.1)),
            (A::ABS_RX, i32::from(old.right.0), i32::from(now.right.0)),
            (A::ABS_RY, up(old.right.1), up(now.right.1)),
        ] {
            axis(code, before, after);
        }
        let pull = |v: i16| i32::from(v.max(0)) >> 5;
        axis(A::ABS_Z, pull(old.pull.0), pull(now.pull.0));
        axis(A::ABS_RZ, pull(old.pull.1), pull(now.pull.1));
        let way = |r: &Report, less: u32, more: u32| {
            i32::from(r.buttons & more != 0) - i32::from(r.buttons & less != 0)
        };
        for (code, less, more) in [
            (A::ABS_HAT0X, bit::LEFT, bit::RIGHT),
            (A::ABS_HAT0Y, bit::UP, bit::DOWN),
        ] {
            axis(code, way(&old, less, more), way(now, less, more));
        }
        events
    }

    /// The right pad moves the pointer, the left one scrolls.
    fn pads(&mut self, now: &Report, feel: Feel, seconds: f32) -> Vec<InputEvent> {
        let mut events = Vec::new();
        for (bit, code) in [
            (bit::RIGHT_PAD, KeyCode::BTN_LEFT),
            (bit::LEFT_PAD, KeyCode::BTN_RIGHT),
        ] {
            if (self.said.buttons ^ now.buttons) & bit != 0 {
                let down = i32::from(now.buttons & bit != 0);
                events.push(InputEvent::new(EventType::KEY.0, code.0, down));
            }
        }
        let touched = |bit: u32, at: (i16, i16)| (now.buttons & bit != 0).then_some(at);
        let way = self.pointer.follow(
            touched(bit::RIGHT_PAD_TOUCH, now.right_pad),
            now.buttons & bit::RIGHT_PAD != 0,
            seconds,
        );
        self.move_by(way, seconds, feel, &mut events);
        let way = self.wheel.follow(
            touched(bit::LEFT_PAD_TOUCH, now.left_pad),
            now.buttons & bit::LEFT_PAD != 0,
            seconds,
        );
        self.scroll_by(way, feel, &mut events);
        events
    }

    fn rolls(&self) -> bool {
        self.pointer.rolls() || self.wheel.rolls()
    }

    fn roll(&mut self, seconds: f32, feel: Feel) -> Vec<InputEvent> {
        let mut events = Vec::new();
        let way = self.pointer.roll(seconds, 0.16);
        self.move_by(way, seconds, feel, &mut events);
        let way = self.wheel.roll(seconds, 0.35);
        self.scroll_by(way, feel, &mut events);
        events
    }

    fn move_by(&mut self, way: (f32, f32), seconds: f32, feel: Feel, events: &mut Vec<InputEvent>) {
        // Small things can be hit slowly, fast ones go further.
        let pace = way.0.hypot(way.1) / seconds.max(0.001) / 65536.0;
        let k = ACROSS / 65536.0 * feel.speed * (0.55 + 0.35 * pace).min(1.9);
        for (code, left, way) in [
            (RelativeAxisCode::REL_X, &mut self.left.0, way.0),
            (RelativeAxisCode::REL_Y, &mut self.left.1, way.1),
        ] {
            let steps = whole(left, way * k);
            if steps != 0 {
                events.push(InputEvent::new(EventType::RELATIVE.0, code.0, steps));
            }
        }
    }

    fn scroll_by(&mut self, way: (f32, f32), feel: Feel, events: &mut Vec<InputEvent>) {
        // Nobody scrolls exactly straight.
        let way = if way.1.abs() * 1.6 >= way.0.abs() {
            (0.0, way.1)
        } else {
            (way.0, 0.0)
        };
        let turn = if feel.natural { -1.0 } else { 1.0 };
        let k = NOTCHES * 120.0 / 65536.0 * turn;
        for (fine_code, code, left, notches, way) in [
            (
                RelativeAxisCode::REL_HWHEEL_HI_RES,
                RelativeAxisCode::REL_HWHEEL,
                &mut self.fine.0,
                &mut self.notches.0,
                way.0,
            ),
            (
                RelativeAxisCode::REL_WHEEL_HI_RES,
                RelativeAxisCode::REL_WHEEL,
                &mut self.fine.1,
                &mut self.notches.1,
                // Up on the wheel is positive.
                -way.1,
            ),
        ] {
            let steps = whole(left, way * k);
            if steps == 0 {
                continue;
            }
            events.push(InputEvent::new(EventType::RELATIVE.0, fine_code.0, steps));
            *notches += steps;
            if *notches / 120 != 0 {
                let full = InputEvent::new(EventType::RELATIVE.0, code.0, *notches / 120);
                events.push(full);
                *notches %= 120;
            }
        }
    }
}

/// The controller other programs see. It has the numbers of the real one:
/// games that read that one by themselves then leave this one alone.
fn controller(product: u16) -> Result<VirtualDevice> {
    let mut keys = AttributeSet::<KeyCode>::new();
    for (_, code) in BUTTONS {
        keys.insert(code);
    }
    let stick = AbsInfo::new(0, -32767, 32767, 0, 900, 0);
    let trigger = AbsInfo::new(0, 0, 1023, 0, 0, 0);
    let hat = AbsInfo::new(0, -1, 1, 0, 0, 0);
    let mut device = VirtualDevice::builder()
        .context("this user may not make a controller")?
        .name(NAME)
        .input_id(InputId::new(BusType::BUS_USB, VENDOR, product, 1))
        .with_keys(&keys)?;
    for (axis, info) in [
        (AbsoluteAxisCode::ABS_X, stick),
        (AbsoluteAxisCode::ABS_Y, stick),
        (AbsoluteAxisCode::ABS_RX, stick),
        (AbsoluteAxisCode::ABS_RY, stick),
        (AbsoluteAxisCode::ABS_Z, trigger),
        (AbsoluteAxisCode::ABS_RZ, trigger),
        (AbsoluteAxisCode::ABS_HAT0X, hat),
        (AbsoluteAxisCode::ABS_HAT0Y, hat),
    ] {
        device = device.with_absolute_axis(&UinputAbsSetup::new(axis, info))?;
    }
    let device = device
        .with_ff(&AttributeSet::from_iter([FFEffectCode::FF_RUMBLE]))?
        .with_ff_effects_max(MOTIONS as u32)
        .build()?;
    // Whoever asks for a rumble must not hold up everything else.
    let flags = rustix::fs::fcntl_getfl(device.as_fd())?;
    rustix::fs::fcntl_setfl(device.as_fd(), flags | rustix::fs::OFlags::NONBLOCK)?;
    Ok(device)
}

fn mouse(product: u16) -> Result<VirtualDevice> {
    let mut axes = AttributeSet::<RelativeAxisCode>::new();
    for code in [
        RelativeAxisCode::REL_X,
        RelativeAxisCode::REL_Y,
        RelativeAxisCode::REL_WHEEL,
        RelativeAxisCode::REL_HWHEEL,
        RelativeAxisCode::REL_WHEEL_HI_RES,
        RelativeAxisCode::REL_HWHEEL_HI_RES,
    ] {
        axes.insert(code);
    }
    let keys = AttributeSet::from_iter([KeyCode::BTN_LEFT, KeyCode::BTN_RIGHT]);
    Ok(VirtualDevice::builder()
        .context("this user may not make a mouse")?
        .name(PADS_NAME)
        .input_id(InputId::new(BusType::BUS_USB, VENDOR, product, 1))
        .with_keys(&keys)?
        .with_relative_axes(&axes)?
        .build()?)
}

/// Rumbles a program may keep ready.
const MOTIONS: usize = 16;

#[derive(Clone, Copy, Debug, Default, PartialEq)]
struct Motion {
    strong: u16,
    weak: u16,
    /// Milliseconds, 0 lasts until it is stopped.
    length: u16,
}

/// What other programs see of one controller.
struct Shown {
    pad: VirtualDevice,
    mouse: VirtualDevice,
    voice: Voice,
    seen: Instant,
    motions: [Option<Motion>; MOTIONS],
    /// Goes on until then.
    rumbles: Option<(Motion, Option<Instant>)>,
}

impl Shown {
    fn new(product: u16) -> Result<Self> {
        Ok(Self {
            pad: controller(product)?,
            mouse: mouse(product)?,
            voice: Voice::default(),
            seen: Instant::now(),
            motions: [None; MOTIONS],
            rumbles: None,
        })
    }

    fn take(&mut self, now: Report, feel: Feel) -> Result<()> {
        let seconds = self.seen.elapsed().as_secs_f32().clamp(0.001, 0.05);
        self.seen = Instant::now();
        let pad = self.voice.buttons(&now);
        let mouse = if feel.pads {
            self.voice.pads(&now, feel, seconds)
        } else {
            Vec::new()
        };
        self.voice.said = now;
        if !pad.is_empty() {
            self.pad.emit(&pad)?;
        }
        if !mouse.is_empty() {
            self.mouse.emit(&mouse)?;
        }
        Ok(())
    }

    /// A game wants to be felt.
    fn listen(&mut self) -> Result<()> {
        let events: Vec<InputEvent> = match self.pad.fetch_events() {
            Ok(events) => events.collect(),
            Err(e) if e.kind() == ErrorKind::WouldBlock => return Ok(()),
            Err(e) => return Err(e.into()),
        };
        for event in events {
            match event.destructure() {
                EventSummary::UInput(event, UInputCode::UI_FF_UPLOAD, ..) => {
                    let mut wish = self.pad.process_ff_upload(event)?;
                    let effect = wish.effect();
                    let slot = usize::try_from(wish.effect_id()).unwrap_or(MOTIONS);
                    let motion = match effect.kind {
                        FFEffectKind::Rumble {
                            strong_magnitude,
                            weak_magnitude,
                        } => Some(Motion {
                            strong: strong_magnitude,
                            weak: weak_magnitude,
                            length: effect.replay.length,
                        }),
                        _ => None,
                    };
                    let known = motion.is_some() && slot < MOTIONS;
                    wish.set_retval(if known { 0 } else { -22 });
                    drop(wish);
                    if known {
                        self.motions[slot] = motion;
                    }
                }
                EventSummary::UInput(event, UInputCode::UI_FF_ERASE, ..) => {
                    let gone = self.pad.process_ff_erase(event)?.effect_id() as usize;
                    if let Some(motion) = self.motions.get_mut(gone) {
                        *motion = None;
                    }
                }
                EventSummary::ForceFeedback(_, effect, times) => {
                    let motion = self.motions.get(usize::from(effect.0)).copied().flatten();
                    self.rumbles = motion.filter(|_| times > 0).map(|m| {
                        let length = Duration::from_millis(u64::from(m.length)) * times as u32;
                        (m, (m.length > 0).then(|| Instant::now() + length))
                    });
                }
                _ => {}
            }
        }
        Ok(())
    }
}

struct Unit {
    file: File,
    product: u16,
    /// Only while there is something to show.
    shown: Option<Shown>,
    battery: Option<(u8, bool)>,
    shaken: Option<Instant>,
}

impl Unit {
    /// The kernel speaks with it as with any mouse, so nobody else does.
    fn open(name: &str, sys: &Path, dev: &Path) -> Option<Self> {
        let device = sys.join(name).join("device");
        let facts = std::fs::read_to_string(device.join("uevent")).ok()?;
        let product = ours(&facts)?;
        let speaks = std::fs::read(device.join("report_descriptor")).ok()?;
        // The other parts are the mouse and the keyboard.
        if !speaks
            .windows(2)
            .any(|w| matches!(w, [0x85, 0x42 | 0x45 | 0x47]))
        {
            return None;
        }
        let file = OpenOptions::new()
            .read(true)
            .write(true)
            .custom_flags(rustix::fs::OFlags::NONBLOCK.bits() as i32)
            .open(dev.join(name))
            .ok()?;
        Some(Self {
            file,
            product,
            shown: None,
            battery: None,
            shaken: None,
        })
    }

    fn send(&self, on: bool) {
        type Ask = [u8; 64];
        const CODE: rustix::ioctl::Opcode = rustix::ioctl::opcode::read_write::<Ask>(b'H', 6);
        let mut message = lizard(on);
        // SAFETY: HIDIOCSFEATURE(64) reads that many bytes, and may write as
        // many.
        let done = unsafe {
            rustix::ioctl::ioctl(
                &self.file,
                rustix::ioctl::Updater::<CODE, Ask>::new(&mut message),
            )
        };
        // A receiver without its controller refuses.
        let _ = done;
    }

    /// Everything it has to say right now. An error means that it is gone.
    fn hear(&mut self, feel: Feel) -> Result<()> {
        let mut data = [0; 64];
        loop {
            let size = match self.file.read(&mut data) {
                Ok(0) => anyhow::bail!("gone"),
                Ok(size) => size,
                Err(e) if e.kind() == ErrorKind::WouldBlock => return Ok(()),
                Err(e) if e.kind() == ErrorKind::Interrupted => continue,
                Err(e) if unplugged(&e) => anyhow::bail!("gone"),
                Err(e) => return Err(e.into()),
            };
            match read(&data[..size]) {
                Some(Message::State(report)) => {
                    if self.shown.is_none() {
                        self.shown = Some(Shown::new(self.product)?);
                        self.send(false);
                    }
                    if let Some(shown) = &mut self.shown {
                        shown.take(report, feel)?;
                    }
                }
                Some(Message::There(there)) => {
                    if there {
                        self.send(false);
                    } else {
                        self.shown = None;
                    }
                }
                Some(Message::Battery { percent, charging }) => {
                    if self.battery != Some((percent, charging)) {
                        self.battery = Some((percent, charging));
                        tell(&News::PadBattery { percent, charging });
                    }
                }
                None => {}
            }
        }
    }

    /// Somebody else listens now.
    fn skip(&mut self) -> Result<()> {
        let mut data = [0; 64];
        loop {
            match self.file.read(&mut data) {
                Ok(0) => anyhow::bail!("gone"),
                Ok(_) => {}
                Err(e) if e.kind() == ErrorKind::WouldBlock => return Ok(()),
                Err(e) if e.kind() == ErrorKind::Interrupted => {}
                Err(e) if unplugged(&e) => anyhow::bail!("gone"),
                Err(e) => return Err(e.into()),
            }
        }
    }

    fn shake(&mut self) {
        let Some(shown) = &mut self.shown else { return };
        let Some((motion, until)) = shown.rumbles else {
            // Whoever stops does not wait for the hardware.
            if self.shaken.take().is_some() {
                let _ = self.file.write(&rumble(0, 0));
            }
            return;
        };
        if self.shaken.is_some_and(|s| s.elapsed() < RUMBLE) {
            return;
        }
        self.shaken = Some(Instant::now());
        let over = until.is_some_and(|u| Instant::now() >= u);
        if over {
            shown.rumbles = None;
            self.shaken = None;
            let _ = self.file.write(&rumble(0, 0));
        } else {
            let _ = self.file.write(&rumble(motion.strong, motion.weak));
        }
    }
}

fn unplugged(error: &std::io::Error) -> bool {
    use rustix::io::Errno;
    let codes = [Errno::IO, Errno::NODEV].map(|c| Some(c.raw_os_error()));
    codes.contains(&error.raw_os_error())
}

/// The product, if it is one of these controllers and only a mouse to the
/// kernel.
fn ours(facts: &str) -> Option<u16> {
    let value = |key: &str| facts.lines().find_map(|l| l.strip_prefix(key));
    let mut id = value("HID_ID=")?.split(':').skip(1);
    let vendor = u32::from_str_radix(id.next()?, 16).ok()?;
    let product = u32::from_str_radix(id.next()?, 16).ok()?;
    let free = value("DRIVER=").is_none_or(|d| d == "hid-generic");
    let product = u16::try_from(product).ok()?;
    (vendor == u32::from(VENDOR) && PRODUCTS.contains(&product) && free).then_some(product)
}

/// Steam reads the controller by itself and would be in our way, as we in its.
fn steam_runs(proc: &Path) -> bool {
    let Ok(entries) = std::fs::read_dir(proc) else {
        return false;
    };
    entries.flatten().any(|e| {
        let number = e
            .file_name()
            .to_string_lossy()
            .starts_with(|c: char| c.is_ascii_digit());
        number && std::fs::read_to_string(e.path().join("comm")).is_ok_and(|c| c.trim() == "steam")
    })
}

pub struct Reader {
    orders: Sender<Feel>,
    bell: std::os::fd::OwnedFd,
}

impl Reader {
    pub fn start() -> Result<Self> {
        let (orders, waiting) = channel();
        let (heard, bell) = rustix::pipe::pipe_with(
            rustix::pipe::PipeFlags::CLOEXEC | rustix::pipe::PipeFlags::NONBLOCK,
        )?;
        std::thread::Builder::new()
            .name("steam-pad".into())
            .spawn(move || {
                if let Err(e) = work(&waiting, heard.as_fd()) {
                    eprintln!("the Steam Controller stays a mouse: {e:#}");
                }
            })?;
        Ok(Self { orders, bell })
    }

    pub fn set(&self, feel: Feel) {
        if self.orders.send(feel).is_ok() {
            let _ = rustix::io::write(&self.bell, b"!");
        }
    }
}

fn work(orders: &Receiver<Feel>, bell: BorrowedFd<'_>) -> Result<()> {
    let watch = inotify::init(inotify::CreateFlags::CLOEXEC | inotify::CreateFlags::NONBLOCK)?;
    // The rights come a moment after the file.
    inotify::add_watch(
        &watch,
        "/dev",
        inotify::WatchFlags::CREATE | inotify::WatchFlags::ATTRIB | inotify::WatchFlags::ONLYDIR,
    )?;
    let (sys, dev) = (Path::new("/sys/class/hidraw"), Path::new("/dev"));
    let mut feel = Feel::default();
    let mut units: Vec<(PathBuf, Unit)> = Vec::new();
    let mut look = true;
    let mut reminded = Instant::now();
    let mut away = false;
    let mut stepped = Instant::now();
    loop {
        if look {
            for entry in std::fs::read_dir(sys).into_iter().flatten().flatten() {
                let path = entry.path();
                if units.iter().any(|(p, _)| *p == path) {
                    continue;
                }
                if let Some(unit) = Unit::open(&entry.file_name().to_string_lossy(), sys, dev) {
                    away = steam_runs(Path::new("/proc"));
                    if !away {
                        unit.send(false);
                    }
                    units.push((path, unit));
                }
            }
            look = false;
        }
        let rolls = units
            .iter()
            .any(|(_, u)| u.shown.as_ref().is_some_and(|s| s.voice.rolls()));
        let shakes = units.iter().any(|(_, u)| {
            u.shaken.is_some() || u.shown.as_ref().is_some_and(|s| s.rumbles.is_some())
        });
        let wait = if units.is_empty() {
            None
        } else if rolls {
            Some(STEP)
        } else if shakes {
            Some(RUMBLE)
        } else {
            Some(REMIND.saturating_sub(reminded.elapsed()))
        };
        let mut fds = vec![
            PollFd::new(&watch, PollFlags::IN),
            PollFd::new(&bell, PollFlags::IN),
        ];
        for (_, unit) in &units {
            fds.push(PollFd::new(&unit.file, PollFlags::IN));
            if let Some(shown) = &unit.shown {
                // SAFETY: the device lives longer than this list.
                let fd = unsafe { BorrowedFd::borrow_raw(shown.pad.as_raw_fd()) };
                fds.push(PollFd::from_borrowed_fd(fd, PollFlags::IN));
            }
        }
        let wait = wait.map(|w| Timespec {
            tv_sec: w.as_secs() as i64,
            tv_nsec: i64::from(w.subsec_nanos()),
        });
        match poll(&mut fds, wait.as_ref()) {
            Ok(_) | Err(rustix::io::Errno::INTR) => {}
            Err(e) => return Err(e.into()),
        }
        drop(fds);

        let mut bytes = [0; 4096];
        while rustix::io::read(&watch, &mut bytes).is_ok_and(|n| n > 0) {
            look = true;
        }
        while rustix::io::read(bell, &mut bytes).is_ok_and(|n| n > 0) {}
        while let Ok(new) = orders.try_recv() {
            feel = new;
        }
        if reminded.elapsed() >= REMIND {
            reminded = Instant::now();
            if !units.is_empty() {
                away = steam_runs(Path::new("/proc"));
            }
            for (_, unit) in &mut units {
                if away {
                    unit.shown = None;
                } else {
                    unit.send(false);
                }
            }
        }
        let since = stepped.elapsed();
        let step = since >= STEP / 2;
        if step {
            stepped = Instant::now();
        }
        units.retain_mut(|(_, unit)| {
            let heard = if away { unit.skip() } else { unit.hear(feel) };
            if let Err(e) = heard {
                if e.to_string() != "gone" {
                    eprintln!("the Steam Controller is gone: {e:#}");
                }
                return false;
            }
            if let Some(shown) = &mut unit.shown {
                if let Err(e) = shown.listen() {
                    eprintln!("no rumble: {e:#}");
                }
                if step && shown.voice.rolls() {
                    let events = shown.voice.roll(since.as_secs_f32().min(0.05), feel);
                    if !events.is_empty() {
                        let _ = shown.mouse.emit(&events);
                    }
                }
            }
            unit.shake();
            true
        });
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn state(id: u8, report: Report) -> Vec<u8> {
        let mut data = vec![id, 7];
        data.extend(report.buttons.to_le_bytes());
        let places = [report.pull, report.left, report.right];
        for (a, b) in places {
            data.extend(a.to_le_bytes());
            data.extend(b.to_le_bytes());
        }
        if id == 0x47 {
            data.extend([9, 9]);
        }
        for (a, b) in [report.left_pad, report.right_pad] {
            data.extend(a.to_le_bytes());
            data.extend(b.to_le_bytes());
            data.extend([0, 0]);
        }
        data.resize(46, 0);
        data
    }

    fn value(events: &[InputEvent], kind: EventType, code: u16) -> Option<i32> {
        let found = |e: &&InputEvent| e.event_type() == kind && e.code() == code;
        events.iter().find(found).map(|e| e.value())
    }

    #[test]
    fn reads_all_three_kinds_of_messages() {
        let report = Report {
            buttons: bit::A | bit::L4 | bit::UP,
            pull: (32767, 100),
            left: (-32768, 32767),
            right: (5, -6),
            left_pad: (1000, -2000),
            right_pad: (-3000, 4000),
        };
        for id in [0x42, 0x45, 0x47] {
            assert_eq!(read(&state(id, report)), Some(Message::State(report)));
        }
        // Half a message is none.
        assert_eq!(read(&state(0x42, report)[..30]), None);
        assert_eq!(
            read(&[0x43, 2, 81, 0, 0]),
            Some(Message::Battery {
                percent: 81,
                charging: true
            })
        );
        assert_eq!(read(&[0x79, 1]), Some(Message::There(false)));
        assert_eq!(read(&[0x46, 2]), Some(Message::There(true)));
        assert_eq!(read(&[]), None);
        assert_eq!(read(&[1, 2, 3]), None);
    }

    #[test]
    fn speaks_its_language() {
        assert_eq!(lizard(false)[..7], [1, 0x87, 3, 9, 0, 0, 0]);
        assert_eq!(lizard(true)[4], 1);
        assert_eq!(
            rumble(0x1234, 0xff),
            [0x80, 0, 0, 0, 0x34, 0x12, 0, 0xff, 0, 0]
        );
    }

    #[test]
    fn buttons_and_sticks_become_a_controller() {
        use AbsoluteAxisCode as A;
        let mut voice = Voice::default();
        let now = Report {
            buttons: bit::X | bit::R5 | bit::LEFT,
            pull: (32767, 0),
            left: (0, 32767),
            right: (0, -32768),
            ..Report::default()
        };
        let events = voice.buttons(&now);
        assert_eq!(
            value(&events, EventType::KEY, KeyCode::BTN_NORTH.0),
            Some(1)
        );
        assert_eq!(value(&events, EventType::KEY, GRIP_R2.0), Some(1));
        assert_eq!(
            value(&events, EventType::ABSOLUTE, A::ABS_HAT0X.0),
            Some(-1)
        );
        assert_eq!(value(&events, EventType::ABSOLUTE, A::ABS_Z.0), Some(1023));
        // Up is negative for the kernel.
        assert_eq!(
            value(&events, EventType::ABSOLUTE, A::ABS_Y.0),
            Some(-32767)
        );
        assert_eq!(
            value(&events, EventType::ABSOLUTE, A::ABS_RY.0),
            Some(32767)
        );
        voice.said = now;
        assert!(voice.buttons(&now).is_empty());
        let events = voice.buttons(&Report::default());
        assert_eq!(
            value(&events, EventType::KEY, KeyCode::BTN_NORTH.0),
            Some(0)
        );
        assert_eq!(value(&events, EventType::ABSOLUTE, A::ABS_HAT0X.0), Some(0));
    }

    /// A finger that goes somewhere in so many messages of 4 ms.
    fn swipe(
        voice: &mut Voice,
        bits: u32,
        from: (i16, i16),
        to: (i16, i16),
        count: i32,
    ) -> Vec<InputEvent> {
        let mut all = Vec::new();
        for i in 0..=count {
            let at =
                |a: i16, b: i16| (i32::from(a) + (i32::from(b) - i32::from(a)) * i / count) as i16;
            let place = (at(from.0, to.0), at(from.1, to.1));
            let now = Report {
                buttons: bits,
                left_pad: place,
                right_pad: place,
                ..Report::default()
            };
            all.extend(voice.pads(&now, Feel::default(), 0.004));
            voice.said = now;
        }
        all
    }

    fn sum(events: &[InputEvent], code: RelativeAxisCode) -> i32 {
        let ours = |e: &&InputEvent| e.event_type() == EventType::RELATIVE && e.code() == code.0;
        events.iter().filter(ours).map(|e| e.value()).sum()
    }

    #[test]
    fn the_right_pad_is_a_pointer() {
        let mut voice = Voice::default();
        let events = swipe(
            &mut voice,
            bit::RIGHT_PAD_TOUCH,
            (-16000, 0),
            (16000, 8000),
            60,
        );
        let (x, y) = (
            sum(&events, RelativeAxisCode::REL_X),
            sum(&events, RelativeAxisCode::REL_Y),
        );
        assert!((300..900).contains(&x), "{x}");
        assert!((-240..-70).contains(&y), "{y}");
        assert_eq!(sum(&events, RelativeAxisCode::REL_WHEEL), 0);
        // Let go in full motion, it rolls on for a moment and stops.
        voice.pads(&Report::default(), Feel::default(), 0.004);
        assert!(voice.rolls());
        let mut far = 0;
        for _ in 0..200 {
            far += sum(&voice.roll(0.008, Feel::default()), RelativeAxisCode::REL_X);
        }
        assert!((20..700).contains(&far), "{far}");
        assert!(!voice.rolls());
        // A finger that only rests moves nothing.
        let events = swipe(&mut voice, bit::RIGHT_PAD_TOUCH, (0, 0), (150, -120), 40);
        assert!(events.is_empty());
        voice.pads(&Report::default(), Feel::default(), 0.004);
        assert!(!voice.rolls());
    }

    #[test]
    fn a_click_does_not_slip() {
        let mut voice = Voice::default();
        swipe(&mut voice, bit::RIGHT_PAD_TOUCH, (0, 0), (4000, 0), 20);
        let bits = bit::RIGHT_PAD_TOUCH | bit::RIGHT_PAD;
        let events = swipe(&mut voice, bits, (4000, 0), (4900, 300), 10);
        assert_eq!(value(&events, EventType::KEY, KeyCode::BTN_LEFT.0), Some(1));
        assert_eq!(sum(&events, RelativeAxisCode::REL_X), 0);
        // Further than that, something is dragged.
        let events = swipe(&mut voice, bits, (4900, 300), (20000, 300), 40);
        assert!(sum(&events, RelativeAxisCode::REL_X) > 100);
        let events = voice.pads(&Report::default(), Feel::default(), 0.004);
        assert_eq!(value(&events, EventType::KEY, KeyCode::BTN_LEFT.0), Some(0));
        assert!(!voice.rolls());
    }

    #[test]
    fn the_left_pad_scrolls() {
        let mut voice = Voice::default();
        // The finger goes down, the page as with a wheel turned to you.
        let events = swipe(
            &mut voice,
            bit::LEFT_PAD_TOUCH,
            (0, 20000),
            (3000, -20000),
            60,
        );
        let turned = sum(&events, RelativeAxisCode::REL_WHEEL);
        assert!((-10..-6).contains(&turned), "{turned}");
        assert_eq!(sum(&events, RelativeAxisCode::REL_HWHEEL_HI_RES), 0);
        assert_eq!(sum(&events, RelativeAxisCode::REL_X), 0);
        let mut other = Voice::default();
        let natural = Feel {
            natural: true,
            ..Feel::default()
        };
        let mut turned = 0;
        for y in [0, -4000, -8000, -12000] {
            let now = Report {
                buttons: bit::LEFT_PAD_TOUCH,
                left_pad: (0, y),
                ..Report::default()
            };
            turned += sum(
                &other.pads(&now, natural, 0.004),
                RelativeAxisCode::REL_WHEEL_HI_RES,
            );
        }
        assert!(turned > 200, "{turned}");
    }

    #[test]
    fn finds_only_what_nobody_else_drives() {
        let facts =
            |driver: &str, id: &str| format!("DRIVER={driver}\nHID_ID=0003:{id}\nHID_NAME=Valve\n");
        assert_eq!(
            ours(&facts("hid-generic", "000028DE:00001302")),
            Some(0x1302)
        );
        assert_eq!(
            ours(&facts("hid-generic", "000028DE:00001304")),
            Some(0x1304)
        );
        assert_eq!(ours(&facts("hid-steam", "000028DE:00001302")), None);
        assert_eq!(ours(&facts("hid-generic", "000028DE:00001205")), None);
        assert_eq!(ours(&facts("hid-generic", "0000045E:00001302")), None);
        assert_eq!(ours("nonsense"), None);
    }

    #[test]
    fn sees_steam_from_afar() {
        let proc = std::env::temp_dir().join(format!("pideck-steam-{}", std::process::id()));
        for (number, name) in [("12", "bash"), ("345", "steamwebhelper")] {
            std::fs::create_dir_all(proc.join(number)).unwrap();
            std::fs::write(proc.join(number).join("comm"), format!("{name}\n")).unwrap();
        }
        assert!(!steam_runs(&proc));
        std::fs::write(proc.join("12/comm"), "steam\n").unwrap();
        assert!(steam_runs(&proc));
        std::fs::remove_dir_all(&proc).unwrap();
    }
}
