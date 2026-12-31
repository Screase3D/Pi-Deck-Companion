//! Another picture of the deck for a browser than the one on its screen.
//!
//! Sharper: a screen that does not exist lies exactly over the real one, so
//! both show the same, but programs draw their letters for the finer one. The
//! screen of the deck keeps its own size.
//!
//! As large as the monitor in front of the browser: that has another shape, so
//! it cannot lie over the real one. The real one is off as long as this lasts.
//!
//! The compositor makes such a screen with a key, see `rc.xml`. It must not
//! stay behind, so whoever begins this ends it as well. If that goes wrong,
//! the helper switches the real one on again as soon as there is no other.

use std::process::{Command, Stdio};
use std::time::{Duration, Instant};

use anyhow::{Context, Result, bail};
use wayland_client::globals::{GlobalListContents, registry_queue_init};
use wayland_client::protocol::wl_output::Transform;
use wayland_client::protocol::wl_registry::{self, WlRegistry};
use wayland_client::{
    Connection, Dispatch, EventQueue, Proxy, QueueHandle, WEnum, event_created_child,
};
use wayland_protocols_wlr::output_management::v1::client::{
    zwlr_output_configuration_head_v1::ZwlrOutputConfigurationHeadV1,
    zwlr_output_configuration_v1::{self as configuration, ZwlrOutputConfigurationV1},
    zwlr_output_head_v1::{self as head, ZwlrOutputHeadV1},
    zwlr_output_manager_v1::{self as manager, ZwlrOutputManagerV1},
    zwlr_output_mode_v1::{self as mode, ZwlrOutputModeV1},
};

use crate::outputs::{Mode, SHARP};

/// How many times finer it can be. On the deck that makes 900, 1200 and 1440
/// lines.
const FINER: [f64; 3] = [1.5, 2.0, 2.4];
/// More than that is more than the deck can send.
const WIDEST: i32 = 2600;
/// The same for a whole monitor, where nothing smaller fits.
const MONITOR: std::ops::RangeInclusive<i32> = 800..=3840;
const MONITOR_LINES: std::ops::RangeInclusive<i32> = 600..=2160;
const PATIENCE: Duration = Duration::from_secs(3);

/// What somebody wants to see.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Picture {
    pub size: (i32, i32),
    /// A shape of its own, without the screen of the deck.
    pub whole: bool,
}

impl Picture {
    /// `size=2048x1200`, with `whole` for a monitor.
    pub fn wanted(query: &str) -> Option<Self> {
        let mut parts = query.split('&');
        let size = pixels(parts.clone().find_map(|p| p.strip_prefix("size="))?)?;
        let whole = parts.any(|p| p == "whole");
        Some(Self { size, whole })
    }
}

/// `3440x1440`, if somebody could have a monitor like that.
pub fn pixels(text: &str) -> Option<(i32, i32)> {
    let (w, h) = text.split_once('x')?;
    let size: (i32, i32) = (w.parse().ok()?, h.parse().ok()?);
    let fits = MONITOR.contains(&size.0) && MONITOR_LINES.contains(&size.1);
    fits.then_some(size)
}

/// What has to be there again afterwards.
#[derive(Clone, Debug, PartialEq)]
struct Was {
    name: String,
    mode: Mode,
    position: (i32, i32),
    scale: f64,
    transform: Transform,
}

/// The screens that were on.
#[derive(Debug, Default)]
pub struct Before(Vec<Was>);

#[derive(Debug)]
struct Head {
    proxy: ZwlrOutputHeadV1,
    name: String,
    on: bool,
    position: (i32, i32),
    scale: f64,
    transform: Transform,
    current: Option<ZwlrOutputModeV1>,
    modes: Vec<(ZwlrOutputModeV1, Mode)>,
}

/// In pixels, the way one looks at it.
fn upright((w, h, _): Mode, transform: Transform) -> (i32, i32) {
    let turned = matches!(
        transform,
        Transform::_90 | Transform::_270 | Transform::Flipped90 | Transform::Flipped270
    );
    if turned { (h, w) } else { (w, h) }
}

impl Head {
    fn mode(&self) -> Option<Mode> {
        let current = self.current.as_ref()?;
        self.modes
            .iter()
            .find(|(m, _)| m == current)
            .map(|(_, mode)| *mode)
    }

    fn size(&self) -> Option<(i32, i32)> {
        Some(upright(self.mode()?, self.transform))
    }
}

#[derive(Default)]
struct Desk {
    heads: Vec<Head>,
    serial: Option<u32>,
    accepted: Option<bool>,
}

struct Wire {
    queue: EventQueue<Desk>,
    manager: ZwlrOutputManagerV1,
    desk: Desk,
}

/// What becomes of a screen.
enum Place<'a> {
    AsItIs,
    Off,
    Back(&'a Was),
    New((i32, i32), f64, (i32, i32)),
}

fn finer(size: (i32, i32), times: f64) -> (i32, i32) {
    let more = |n: i32| (f64::from(n) * times).round() as i32;
    (more(size.0), more(size.1))
}

/// The sizes with the shape of the screen that are worth it.
fn sharper(size: (i32, i32)) -> impl Iterator<Item = (f64, (i32, i32))> {
    FINER
        .into_iter()
        .map(move |times| (times, finer(size, times)))
        .filter(|(_, (w, h))| *w > 0 && *h > 0 && *w.max(h) <= WIDEST)
}

/// How large everything is on a monitor, in quarters: about 960 lines of room.
fn comfortable(lines: i32) -> f64 {
    ((f64::from(lines) / 960.0 * 4.0).round() / 4.0).clamp(1.0, 3.0)
}

impl Wire {
    fn open() -> Result<Self> {
        let connection = Connection::connect_to_env().context("no compositor")?;
        let (globals, mut queue) = registry_queue_init::<Desk>(&connection)?;
        let manager = globals
            .bind(&queue.handle(), 1..=4, ())
            .context("the compositor does not let anybody arrange its screens")?;
        let mut desk = Desk::default();
        queue.roundtrip(&mut desk)?;
        queue.roundtrip(&mut desk)?;
        Ok(Self {
            queue,
            manager,
            desk,
        })
    }

    fn real(&self) -> impl Iterator<Item = &Head> {
        self.desk.heads.iter().filter(|h| h.on && h.name != SHARP)
    }

    fn there(&self) -> bool {
        self.desk.heads.iter().any(|h| h.name == SHARP)
    }

    fn wait(&mut self, there: bool) -> Result<bool> {
        let begun = Instant::now();
        while begun.elapsed() < PATIENCE {
            self.queue.roundtrip(&mut self.desk)?;
            if self.there() == there {
                self.queue.roundtrip(&mut self.desk)?;
                return Ok(true);
            }
            std::thread::sleep(Duration::from_millis(50));
        }
        Ok(false)
    }

    fn lay<'a>(&mut self, place: impl Fn(&Head) -> Place<'a>) -> Result<()> {
        let serial = self.desk.serial.context("the screens are not known")?;
        let q = self.queue.handle();
        let setup = self.manager.create_configuration(serial, &q, ());
        for one in &self.desk.heads {
            let place = place(one);
            if matches!(place, Place::Off) || (matches!(place, Place::AsItIs) && !one.on) {
                setup.disable_head(&one.proxy);
                continue;
            }
            let part = setup.enable_head(&one.proxy, &q, ());
            match place {
                Place::New(size, scale, position) => {
                    part.set_custom_mode(size.0, size.1, 0);
                    part.set_scale(scale);
                    part.set_position(position.0, position.1);
                }
                Place::Back(was) => {
                    match one.modes.iter().find(|(_, mode)| *mode == was.mode) {
                        Some((mode, _)) => part.set_mode(mode),
                        None => part.set_custom_mode(was.mode.0, was.mode.1, was.mode.2),
                    }
                    part.set_scale(was.scale);
                    part.set_transform(was.transform);
                    part.set_position(was.position.0, was.position.1);
                }
                // It says once more where it is. Without that the two end up
                // side by side.
                _ => part.set_position(one.position.0, one.position.1),
            }
        }
        self.desk.accepted = None;
        setup.apply();
        let begun = Instant::now();
        while self.desk.accepted.is_none() && begun.elapsed() < PATIENCE {
            self.queue.roundtrip(&mut self.desk)?;
        }
        if self.desk.accepted != Some(true) {
            bail!("the compositor does not want this picture");
        }
        // The news about it come afterwards.
        self.queue.roundtrip(&mut self.desk)?;
        Ok(())
    }
}

/// Presses a key that nobody has on a keyboard.
fn press(key: &str) -> Result<()> {
    let done = Command::new("wtype")
        .args(["-M", "ctrl", "-M", "alt", "-k", key])
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .status()
        .context("wtype")?;
    if !done.success() {
        bail!("wtype: {done}");
    }
    Ok(())
}

impl Before {
    /// The screen itself may be off now.
    pub fn size(&self) -> Option<(i32, i32)> {
        self.0.first().map(|was| upright(was.mode, was.transform))
    }
}

/// The size of the screen of the deck.
pub fn size() -> Result<(i32, i32)> {
    let wire = Wire::open()?;
    let size = wire.real().next().and_then(Head::size);
    size.context("no screen is on")
}

/// That one as it is, and then those that are sharper.
pub fn choices(size: (i32, i32)) -> Vec<(i32, i32)> {
    std::iter::once(size)
        .chain(sharper(size).map(|(_, size)| size))
        .collect()
}

/// Makes the picture, and says what was there before.
pub fn begin(picture: Picture) -> Result<Before> {
    let mut wire = Wire::open()?;
    let real = wire.real().next().context("no screen is on")?;
    let place = if picture.whole {
        Place::New(picture.size, comfortable(picture.size.1), (0, 0))
    } else {
        let own = real.size().context("the size of the screen is not known")?;
        let (times, size) = sharper(own)
            .find(|(_, size)| *size == picture.size)
            .context("not one of the sizes")?;
        Place::New(size, real.scale * times, real.position)
    };
    let Place::New(size, scale, position) = place else {
        bail!("no place");
    };
    let before = Before(
        wire.real()
            .filter_map(|h| {
                Some(Was {
                    name: h.name.clone(),
                    mode: h.mode()?,
                    position: h.position,
                    scale: h.scale,
                    transform: h.transform,
                })
            })
            .collect(),
    );
    if !wire.there() {
        press("XF86Launch8")?;
        if !wire.wait(true)? {
            bail!("the compositor has made no second screen");
        }
    }
    let new = |other: fn() -> Place<'static>| {
        move |one: &Head| {
            if one.name == SHARP {
                Place::New(size, scale, position)
            } else {
                other()
            }
        }
    };
    // The windows need somewhere to go before the real one is off. And if it
    // stays on, it is back where it was with the second time.
    let laid = wire.lay(new(|| Place::AsItIs)).and_then(|()| {
        wire.lay(new(if picture.whole {
            || Place::Off
        } else {
            || Place::AsItIs
        }))
    });
    if let Err(e) = laid {
        end(&before)?;
        return Err(e);
    }
    Ok(before)
}

/// Everything as it was, if it is not already.
pub fn end(before: &Before) -> Result<()> {
    let mut wire = Wire::open()?;
    if !wire.there() {
        return Ok(());
    }
    let missing = |h: &Head| !h.on && before.0.iter().any(|w| w.name == h.name);
    if wire.desk.heads.iter().any(missing) {
        let back = wire.lay(
            |one| match before.0.iter().find(|w| !one.on && w.name == one.name) {
                Some(was) => Place::Back(was),
                None => Place::AsItIs,
            },
        );
        // The helper does it as well, as soon as there is no other.
        if let Err(e) = back {
            eprintln!("the screen of the deck: {e:#}");
        }
    }
    press("XF86Launch9")?;
    if !wire.wait(false)? {
        bail!("the picture stays");
    }
    Ok(())
}

impl Dispatch<WlRegistry, GlobalListContents> for Desk {
    fn event(
        _: &mut Self,
        _: &WlRegistry,
        _: wl_registry::Event,
        _: &GlobalListContents,
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
    }
}

impl Dispatch<ZwlrOutputManagerV1, ()> for Desk {
    fn event(
        desk: &mut Self,
        _: &ZwlrOutputManagerV1,
        event: manager::Event,
        (): &(),
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
        match event {
            manager::Event::Head { head } => desk.heads.push(Head {
                proxy: head,
                name: String::new(),
                on: false,
                position: (0, 0),
                scale: 1.0,
                transform: Transform::Normal,
                current: None,
                modes: Vec::new(),
            }),
            manager::Event::Done { serial } => desk.serial = Some(serial),
            _ => {}
        }
    }

    event_created_child!(Desk, ZwlrOutputManagerV1, [
        manager::EVT_HEAD_OPCODE => (ZwlrOutputHeadV1, ()),
    ]);
}

impl Dispatch<ZwlrOutputHeadV1, ()> for Desk {
    fn event(
        desk: &mut Self,
        proxy: &ZwlrOutputHeadV1,
        event: head::Event,
        (): &(),
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
        if matches!(event, head::Event::Finished) {
            desk.heads.retain(|h| h.proxy != *proxy);
            return;
        }
        let Some(one) = desk.heads.iter_mut().find(|h| h.proxy == *proxy) else {
            return;
        };
        match event {
            head::Event::Name { name } => one.name = name,
            head::Event::Enabled { enabled } => one.on = enabled != 0,
            head::Event::Mode { mode } => one.modes.push((mode, (0, 0, 0))),
            head::Event::CurrentMode { mode } => one.current = Some(mode),
            head::Event::Position { x, y } => one.position = (x, y),
            head::Event::Scale { scale } => one.scale = scale,
            head::Event::Transform {
                transform: WEnum::Value(transform),
            } => one.transform = transform,
            _ => {}
        }
    }

    event_created_child!(Desk, ZwlrOutputHeadV1, [
        head::EVT_MODE_OPCODE => (ZwlrOutputModeV1, ()),
    ]);
}

impl Dispatch<ZwlrOutputModeV1, ()> for Desk {
    fn event(
        desk: &mut Self,
        proxy: &ZwlrOutputModeV1,
        event: mode::Event,
        (): &(),
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
        for one in &mut desk.heads {
            if matches!(event, mode::Event::Finished) {
                one.modes.retain(|(m, _)| m != proxy);
            } else if let Some((_, known)) = one.modes.iter_mut().find(|(m, _)| m == proxy) {
                match event {
                    mode::Event::Size { width, height } => (known.0, known.1) = (width, height),
                    mode::Event::Refresh { refresh } => known.2 = refresh,
                    _ => {}
                }
            }
        }
    }
}

impl Dispatch<ZwlrOutputConfigurationV1, ()> for Desk {
    fn event(
        desk: &mut Self,
        setup: &ZwlrOutputConfigurationV1,
        event: configuration::Event,
        (): &(),
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
        desk.accepted = Some(matches!(event, configuration::Event::Succeeded));
        setup.destroy();
    }
}

impl Dispatch<ZwlrOutputConfigurationHeadV1, ()> for Desk {
    fn event(
        _: &mut Self,
        _: &ZwlrOutputConfigurationHeadV1,
        _: <ZwlrOutputConfigurationHeadV1 as Proxy>::Event,
        (): &(),
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn sizes(size: (i32, i32)) -> Vec<(i32, i32)> {
        sharper(size).map(|(_, size)| size).collect()
    }

    #[test]
    fn sharper_but_not_without_end() {
        assert_eq!(
            sizes((1024, 600)),
            [(1536, 900), (2048, 1200), (2458, 1440)]
        );
        assert_eq!(
            sizes((600, 1024)),
            [(900, 1536), (1200, 2048), (1440, 2458)]
        );
        assert!(sizes((1920, 1080)).is_empty());
        assert!(sizes((0, 0)).is_empty());
    }

    #[test]
    fn a_monitor_has_room_for_windows() {
        assert!((comfortable(1440) - 1.5).abs() < 0.01);
        assert!((comfortable(1080) - 1.25).abs() < 0.01);
        assert!((comfortable(2160) - 2.25).abs() < 0.01);
        assert!((comfortable(720) - 1.0).abs() < 0.01);
    }

    #[test]
    fn a_wish_comes_with_the_address() {
        let wanted = |size, whole| Some(Picture { size, whole });
        assert_eq!(
            Picture::wanted("size=2048x1200&now"),
            wanted((2048, 1200), false)
        );
        assert_eq!(
            Picture::wanted("whole&size=3440x1440"),
            wanted((3440, 1440), true)
        );
        for wrong in [
            "",
            "size=",
            "size=9x9",
            "size=99999x1440",
            "size=3440x-1",
            "size=axb",
        ] {
            assert_eq!(Picture::wanted(wrong), None, "{wrong}");
        }
    }
}
