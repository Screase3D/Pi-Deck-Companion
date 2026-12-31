//! The screen for a browser. wayvnc shows it, noVNC in the browser draws it,
//! and this carries the bytes between them. wayvnc only runs while somebody is
//! looking, and nobody but this user can reach it.
//!
//! It may stop answering without ending. Whoever came after that would wait for
//! a picture forever, so it is asked for a sign of life all the time and gets
//! replaced if there is none.

use std::path::PathBuf;
use std::process::Stdio;
use std::sync::Arc;
use std::sync::Mutex as Quick;
use std::sync::atomic::{AtomicU64, AtomicUsize, Ordering};
use std::time::Duration;

use anyhow::{Context, Result, bail};
use serde::Serialize;
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::UnixStream;
use tokio::process::{Child, Command};
use tokio::sync::{Mutex, watch};
use tokio::time::{Instant, timeout};

use futures_util::{SinkExt, StreamExt};
use tokio_tungstenite::tungstenite::Message;

use super::fine::{self, Before, Picture};
use super::web::Socket;
use super::{News, tell};
use crate::outputs::SHARP;

/// The first words of the protocol come at once.
const GREETING: Duration = Duration::from_secs(4);
const START: Duration = Duration::from_secs(8);
const PULSE: Duration = Duration::from_secs(5);
/// A browser answers every pulse. One that says nothing for so long has lost
/// the network without a word.
const SILENCE: Duration = Duration::from_secs(40);
/// A busy computer may let one question go unanswered.
const MISSED: u32 = 3;
/// More than all the greetings of the protocol together, less than a picture.
const PICTURE: usize = 256;
const FIRST_PICTURE: Duration = Duration::from_secs(12);

/// Whoever reloads the page or loses the network for a moment finds everything
/// as it was, after that a monitor somewhere else counts no more.
const FORGETS: Duration = Duration::from_secs(20);

/// What everybody sees, for the deck and for all browsers.
#[derive(Clone, Debug, Default, PartialEq, Serialize)]
pub struct Shown {
    /// Nothing is the picture of the deck as it is.
    size: Option<(i32, i32)>,
    whole: bool,
    /// Those with the shape of the deck, its own comes first.
    sizes: Vec<(i32, i32)>,
    /// Of whoever has looked last.
    monitor: Option<(i32, i32)>,
    /// The last wish could not be fulfilled.
    refused: bool,
}

#[derive(Default)]
struct Inner {
    child: Option<Child>,
    users: u32,
    /// Another picture than the one on the screen, and what was there before.
    fine: Option<(Picture, Before)>,
    /// How it is for whoever comes. Never the monitor of somebody.
    usual: Option<Picture>,
    /// Chosen while somebody looks, on the deck or in a browser.
    chosen: Option<Option<Picture>>,
    monitor: Option<(i32, i32)>,
    refused: bool,
    /// Counts how often everybody was gone.
    empty: u64,
}

impl Inner {
    fn picture(&self) -> Option<Picture> {
        self.fine.as_ref().map(|(picture, _)| *picture)
    }

    fn choose(&mut self, picture: Option<Picture>) {
        self.refused = false;
        self.chosen = Some(picture);
        if !picture.is_some_and(|p| p.whole) {
            self.usual = picture;
        }
    }

    /// What it should be now. A page that still wants its whole monitor gets it
    /// if nobody has decided anything since, for example after a new start.
    fn wanted(&mut self, asked: Option<Picture>) -> Option<Picture> {
        match (self.chosen, asked) {
            (Some(chosen), _) => chosen,
            (None, Some(picture)) if picture.whole => {
                self.chosen = Some(asked);
                asked
            }
            _ => self.usual,
        }
    }
}

#[derive(Clone)]
pub struct Screens {
    place: PathBuf,
    layout: Arc<Quick<String>>,
    inner: Arc<Mutex<Inner>>,
    shown: Arc<watch::Sender<Shown>>,
}

/// `de(nodeadkeys)` is `de-nodeadkeys` for wayvnc.
fn spoken(layout: &str) -> Option<String> {
    let first = layout.split(',').next()?.trim();
    let plain = !first.is_empty()
        && first
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || "_-()".contains(c));
    plain.then(|| first.replace('(', "-").replace(')', ""))
}

impl Screens {
    pub fn new() -> Result<Self> {
        let place = std::env::var_os("XDG_RUNTIME_DIR")
            .map(PathBuf::from)
            .context("XDG_RUNTIME_DIR is not set")?
            .join("pideck/remote");
        std::fs::create_dir_all(&place)?;
        use std::os::unix::fs::PermissionsExt;
        std::fs::set_permissions(&place, std::fs::Permissions::from_mode(0o700))?;
        Ok(Self {
            place,
            layout: Arc::default(),
            inner: Arc::default(),
            shown: Arc::new(watch::channel(Shown::default()).0),
        })
    }

    pub fn speak(&self, layout: &str) {
        if let Ok(mut own) = self.layout.lock() {
            *own = spoken(layout).unwrap_or_default();
        }
    }

    fn begin(&self, fine: bool) -> Result<Child> {
        let socket = self.place.join("screen");
        let _ = std::fs::remove_file(&socket);
        // Otherwise it would read what somebody has set up for a VNC program,
        // with passwords and an address in the network.
        let config = self.place.join("empty");
        std::fs::write(&config, "")?;
        let mut command = Command::new("wayvnc");
        command
            .arg("--config")
            .arg(&config)
            .arg("--socket")
            .arg(self.place.join("control"))
            .args(["--max-fps", "30", "--unix-socket"]);
        if fine {
            command.args(["--output", SHARP]);
        }
        let layout = self.layout.lock().map(|l| l.clone()).unwrap_or_default();
        if !layout.is_empty() {
            command.arg("--keyboard").arg(layout);
        }
        command
            .arg(&socket)
            .stdin(Stdio::null())
            // The interface reads our output.
            .stdout(Stdio::null())
            .kill_on_drop(true);
        match command.spawn() {
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => bail!("missing"),
            other => other.context("wayvnc"),
        }
    }

    /// The connection, and what has already been read from it. Who has just
    /// chosen another picture gets it `now`, and with him everybody who is
    /// already there.
    async fn enter(&self, wish: Option<Picture>, now: bool) -> Result<(UnixStream, Vec<u8>)> {
        let mut inner = self.inner.lock().await;
        if now {
            inner.choose(wish);
        }
        let wish = inner.wanted(wish);
        if inner.child.is_some() && wish != inner.picture() && (now || inner.users == 0) {
            end(&mut inner).await;
        }
        let running = match &mut inner.child {
            None => false,
            Some(child) => child.try_wait()?.is_none(),
        };
        if running {
            if let Ok(come) = self.knock().await {
                inner.users += 1;
                return Ok(come);
            }
            eprintln!("wayvnc runs but does not answer, it begins anew");
            replace(&mut inner).await;
        }
        if let (Some(picture), None) = (wish, inner.picture()) {
            match tokio::task::spawn_blocking(move || fine::begin(picture)).await? {
                Ok(before) => inner.fine = Some((picture, before)),
                Err(e) => {
                    eprintln!("only the picture of the screen: {e:#}");
                    inner.chosen = Some(None);
                    inner.refused = true;
                }
            }
        }
        inner.child = Some(self.begin(inner.fine.is_some())?);
        let begun = Instant::now();
        while begun.elapsed() < START {
            if let Ok(come) = self.knock().await {
                inner.users += 1;
                return Ok(come);
            }
            let end_of = match &mut inner.child {
                Some(child) => child.try_wait()?,
                None => None,
            };
            if let Some(code) = end_of {
                end(&mut inner).await;
                bail!("wayvnc: {code}");
            }
            tokio::time::sleep(Duration::from_millis(100)).await;
        }
        replace(&mut inner).await;
        end(&mut inner).await;
        bail!("wayvnc does not answer")
    }

    async fn knock(&self) -> Result<(UnixStream, Vec<u8>)> {
        let mut stream = UnixStream::connect(self.place.join("screen")).await?;
        let mut words = vec![0; 64];
        // The kernel lets everybody in, also if nobody is awake behind the door.
        let read = timeout(GREETING, stream.read(&mut words)).await??;
        if !words[..read].starts_with(b"RFB ") {
            bail!("no greeting");
        }
        words.truncate(read);
        Ok((stream, words))
    }

    async fn leave(&self) {
        let mut inner = self.inner.lock().await;
        inner.users = inner.users.saturating_sub(1);
        // At once, so loading the page again always helps.
        if inner.users == 0 {
            end(&mut inner).await;
            inner.empty += 1;
            let (screens, empty) = (self.clone(), inner.empty);
            tokio::spawn(async move {
                tokio::time::sleep(FORGETS).await;
                screens.forget(empty).await;
            });
        }
    }

    /// Nobody has come back.
    async fn forget(&self, empty: u64) {
        {
            let mut inner = self.inner.lock().await;
            if inner.users > 0 || inner.empty != empty {
                return;
            }
            inner.chosen = None;
            inner.monitor = None;
            inner.refused = false;
        }
        self.announce().await;
    }

    /// Another picture for everybody, chosen on the deck. The browsers notice
    /// that this one ends and come back for the other one.
    pub async fn choose(&self, picture: Option<Picture>) {
        {
            let mut inner = self.inner.lock().await;
            inner.choose(picture);
            if inner.users == 0 {
                // Not a word about it to a page that was here a moment ago.
                inner.chosen = None;
            } else if inner.child.is_some() && picture != inner.picture() {
                end(&mut inner).await;
            }
        }
        self.announce().await;
    }

    /// Everybody hears what is shown now and what else there is.
    async fn announce(&self) {
        let sizes = self.choices().await.unwrap_or_default();
        let shown = {
            let inner = self.inner.lock().await;
            let picture = inner.chosen.unwrap_or(inner.usual);
            Shown {
                size: picture.map(|p| p.size),
                whole: picture.is_some_and(|p| p.whole),
                sizes,
                monitor: inner.monitor,
                refused: inner.refused,
            }
        };
        self.shown.send_if_modified(|before| {
            let other = *before != shown;
            if other {
                tell(&News::Picture(shown.clone()));
                *before = shown;
            }
            other
        });
    }

    pub fn follow(&self) -> watch::Receiver<Shown> {
        self.shown.subscribe()
    }

    async fn child(&self) -> Option<u32> {
        self.inner.lock().await.child.as_ref()?.id()
    }

    /// Only the one that was meant, there may be another one by now.
    async fn give_up(&self, child: Option<u32>) {
        let mut inner = self.inner.lock().await;
        if child.is_some() && inner.child.as_ref().and_then(Child::id) == child {
            replace(&mut inner).await;
        }
    }

    /// Whether anybody is awake in there. Pictures say little about that, there
    /// are none as long as nothing moves.
    async fn ask(&self) -> Result<()> {
        let question = async {
            let mut control = UnixStream::connect(self.place.join("control")).await?;
            control.write_all(b"{\"method\":\"version\"}\n").await?;
            let mut words = [0; 256];
            if control.read(&mut words).await? == 0 {
                bail!("no answer");
            }
            anyhow::Ok(())
        };
        timeout(GREETING, question).await?
    }

    /// Ends when nobody is awake any more.
    async fn watch(&self) {
        let mut missed = 0;
        while missed < MISSED {
            // A doubt is settled quickly.
            tokio::time::sleep(if missed == 0 { PULSE } else { PULSE / 5 }).await;
            missed = match self.ask().await {
                Ok(()) => 0,
                Err(_) => missed + 1,
            };
        }
    }

    /// What somebody can choose from.
    pub async fn choices(&self) -> Result<Vec<(i32, i32)>> {
        let known = {
            let inner = self.inner.lock().await;
            inner.fine.as_ref().and_then(|(_, before)| before.size())
        };
        let size = match known {
            Some(size) => size,
            None => tokio::task::spawn_blocking(fine::size).await??,
        };
        Ok(fine::choices(size))
    }

    pub async fn close(&self) {
        end(&mut *self.inner.lock().await).await;
    }

    /// Until one side has had enough. The `query` of the address says which
    /// picture it should be.
    pub async fn show(&self, socket: &mut Socket, query: &str) -> Result<()> {
        let mut parts = query.split('&');
        let monitor = parts.clone().find_map(|p| p.strip_prefix("monitor="));
        if let Some(size) = monitor.and_then(fine::pixels) {
            self.inner.lock().await.monitor = Some(size);
        }
        let now = parts.any(|p| p == "now");
        let entered = self.enter(Picture::wanted(query), now).await;
        self.announce().await;
        let (stream, words) = entered?;
        let _seat = Seat(self.clone());
        let child = self.child().await;
        let result = tokio::select! {
            result = carry(socket, stream, words) => result,
            () = self.watch() => Err(Stuck.into()),
        };
        if result.as_ref().is_err_and(|e| e.is::<Stuck>()) {
            eprintln!("wayvnc does not answer any more, it begins anew");
            self.give_up(child).await;
        }
        result
    }
}

/// Somebody who looks. Who is forgotten in the middle has left too, so this
/// does not wait for the end of [`Screens::show`].
struct Seat(Screens);

impl Drop for Seat {
    fn drop(&mut self) {
        let screens = self.0.clone();
        tokio::spawn(async move { screens.leave().await });
    }
}

/// The browser comes back by itself and finds a new one.
#[derive(Debug)]
struct Stuck;

impl std::fmt::Display for Stuck {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str("stuck")
    }
}

impl std::error::Error for Stuck {}

/// Without asking, it would not hear it.
async fn replace(inner: &mut Inner) {
    if let Some(mut child) = inner.child.take() {
        let _ = timeout(Duration::from_secs(2), child.kill()).await;
    }
}

/// The deck draws only what somebody looks at.
async fn end(inner: &mut Inner) {
    end_child(inner).await;
    if let Some((_, before)) = inner.fine.take() {
        if let Ok(Err(e)) = tokio::task::spawn_blocking(move || fine::end(&before)).await {
            eprintln!("the other picture: {e:#}");
        }
    }
}

/// Politely first, it takes its virtual keyboard along.
async fn end_child(inner: &mut Inner) {
    let Some(mut child) = inner.child.take() else {
        return;
    };
    if let Some(id) = child
        .id()
        .and_then(|id| rustix::process::Pid::from_raw(id as i32))
    {
        let _ = rustix::process::kill_process(id, rustix::process::Signal::TERM);
    }
    if timeout(Duration::from_secs(1), child.wait()).await.is_err() {
        let _ = timeout(Duration::from_secs(2), child.kill()).await;
    }
}

async fn carry(socket: &mut Socket, stream: UnixStream, words: Vec<u8>) -> Result<()> {
    let (mut from_deck, mut to_deck) = stream.into_split();
    let (mut to_browser, mut from_browser) = socket.split();
    let begun = Instant::now();
    // In seconds since then.
    let heard = AtomicU64::new(0);
    let brought = AtomicUsize::new(words.len());
    // Two directions at once, a large picture does not hold up the pointer.
    let out = async {
        to_browser.send(Message::binary(words)).await?;
        let mut pulse = tokio::time::interval(PULSE);
        let mut block = vec![0; 64 * 1024];
        loop {
            tokio::select! {
                read = from_deck.read(&mut block) => {
                    let read = read?;
                    if read == 0 {
                        return anyhow::Ok(());
                    }
                    brought.fetch_add(read, Ordering::Relaxed);
                    to_browser
                        .send(Message::binary(block[..read].to_vec()))
                        .await?;
                }
                _ = pulse.tick() => {
                    to_browser.send(Message::Ping(Vec::new().into())).await?;
                }
            }
        }
    };
    let inwards = async {
        while let Some(message) = from_browser.next().await {
            heard.store(begun.elapsed().as_secs(), Ordering::Relaxed);
            match message? {
                Message::Binary(data) => to_deck.write_all(&data).await?,
                Message::Close(_) => break,
                _ => {}
            }
        }
        anyhow::Ok(())
    };
    // For what neither of them notices while it waits for the other side.
    let doubt = async {
        loop {
            tokio::time::sleep(PULSE).await;
            let last = Duration::from_secs(heard.load(Ordering::Relaxed));
            if begun.elapsed().saturating_sub(last) > SILENCE {
                return anyhow::Ok(());
            }
            // Awake, but it has never got hold of a picture.
            if brought.load(Ordering::Relaxed) < PICTURE && begun.elapsed() > FIRST_PICTURE {
                return Err(Stuck.into());
            }
        }
    };
    tokio::select! {
        end = out => end,
        end = inwards => end,
        end = doubt => end,
    }
}

#[cfg(test)]
mod tests {
    use super::{Inner, Picture, spoken};

    #[test]
    fn one_picture_for_everybody() {
        let fine = Picture::wanted("size=2048x1200");
        let monitor = Picture::wanted("size=3440x1440&whole");
        let mut inner = Inner::default();
        assert_eq!(inner.wanted(fine), None, "a page has no usual size");
        inner.choose(fine);
        assert_eq!(inner.wanted(None), fine);
        inner.choose(monitor);
        assert_eq!(inner.wanted(None), monitor);
        // The deck says something else, the page still remembers its monitor.
        inner.choose(None);
        assert_eq!(inner.wanted(monitor), None);
        // Everybody was gone for a while.
        inner.choose(fine);
        inner.choose(monitor);
        inner.chosen = None;
        assert_eq!(inner.wanted(None), fine);
        assert_eq!(inner.wanted(monitor), monitor);
        assert_eq!(inner.wanted(None), monitor, "and then for the others too");
    }

    #[test]
    fn names_the_layout_the_way_wayvnc_wants_it() {
        assert_eq!(spoken("de").as_deref(), Some("de"));
        assert_eq!(
            spoken("de(nodeadkeys),us").as_deref(),
            Some("de-nodeadkeys")
        );
        assert_eq!(spoken(""), None);
        assert_eq!(spoken("--config=/x"), None);
    }
}
