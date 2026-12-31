//! What is on the screen from switching on until the interface is there. It is
//! drawn by Plymouth, each style is a theme of its own that the package brings
//! along. The user can have pictures of their own as well.

use serde::{Deserialize, Serialize};

use crate::{Error, Result};

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "kebab-case")]
pub enum Style {
    /// Whatever the system had before.
    #[default]
    Off,
    /// The two strokes of the logo meet, the letters come out from behind them.
    Strokes,
    /// What the system starts, line by line.
    Terminal,
    /// Bars that move like music.
    Bars,
    /// Pictures of the user.
    Own,
}

impl Style {
    pub const ALL: [Self; 5] = [
        Self::Off,
        Self::Strokes,
        Self::Terminal,
        Self::Bars,
        Self::Own,
    ];

    pub fn name(self) -> &'static str {
        match self {
            Self::Off => "off",
            Self::Strokes => "strokes",
            Self::Terminal => "terminal",
            Self::Bars => "bars",
            Self::Own => "own",
        }
    }

    /// The theme of Plymouth.
    pub fn theme(self) -> Option<&'static str> {
        match self {
            Self::Off => None,
            // Has been the only one until 3.1.
            Self::Strokes => Some("pideck"),
            Self::Terminal => Some("pideck-terminal"),
            Self::Bars => Some("pideck-bars"),
            Self::Own => Some("pideck-own"),
        }
    }

    pub fn of_theme(theme: &str) -> Self {
        Self::ALL
            .into_iter()
            .find(|style| style.theme() == Some(theme))
            .unwrap_or_default()
    }
}

#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct StartScreen {
    pub style: Style,
    /// Which pictures, for `own`. See `Tweaks::keep_frames`.
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub own: String,
}

impl StartScreen {
    pub fn validate(&self) -> Result<()> {
        let named = self.own.len() == 16 && self.own.chars().all(|c| c.is_ascii_hexdigit());
        match (self.style, self.own.is_empty()) {
            (Style::Own, _) if named => Ok(()),
            (Style::Own, _) => Err(Error::invalid("it needs pictures first")),
            (_, true) => Ok(()),
            _ => Err(Error::invalid("only `own` has pictures")),
        }
    }
}

/// As it stands on this machine.
#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct StartState {
    #[serde(flatten)]
    pub screen: StartScreen,
    /// Plymouth and our themes are there.
    pub possible: bool,
    /// The kernel was told to show one. On a system without a desktop it is
    /// not, see `BootConfig::splash`.
    pub shown: bool,
    /// Still being set up, the deck should not lose its power now.
    pub busy: bool,
}

pub const MOST_FRAMES: usize = 60;
/// All of them together have to be loaded before anything can be seen.
pub const MOST_BYTES: usize = 16 << 20;
const MOST_WIDE: u32 = 1280;
const MOST_HIGH: u32 = 800;

/// Only plain pictures of a sensible size. They are read by Plymouth, as root
/// and before anything else runs, so nothing odd may get there.
pub fn check_frames(rate: u32, frames: &[Vec<u8>]) -> Result<()> {
    if !(1..=30).contains(&rate) {
        return Err(Error::invalid("1 to 30 pictures a second"));
    }
    if frames.is_empty() || frames.len() > MOST_FRAMES {
        return Err(Error::invalid(format!("1 to {MOST_FRAMES} pictures")));
    }
    if frames.iter().map(Vec::len).sum::<usize>() > MOST_BYTES {
        return Err(Error::invalid("the pictures are too large"));
    }
    if frames.iter().all(|frame| is_plain_png(frame)) {
        Ok(())
    } else {
        Err(Error::invalid("not a plain PNG picture"))
    }
}

fn is_plain_png(data: &[u8]) -> bool {
    let number = |at: usize| {
        data.get(at..at + 4)
            .map(|b| u32::from_be_bytes([b[0], b[1], b[2], b[3]]))
    };
    if data.get(..8) != Some(b"\x89PNG\r\n\x1a\n".as_slice()) {
        return false;
    }
    let mut at = 8;
    let mut first = true;
    // Every part says how long it is, and they have to end with the file.
    while let (Some(length), Some(kind)) = (number(at), data.get(at + 4..at + 8)) {
        let end = at + 12 + length as usize;
        if end > data.len() {
            return false;
        }
        if first {
            let (Some(wide), Some(high), Some(rest)) =
                (number(at + 8), number(at + 12), data.get(at + 16..at + 21))
            else {
                return false;
            };
            let sound = kind == b"IHDR"
                && length == 13
                && (1..=MOST_WIDE).contains(&wide)
                && (1..=MOST_HIGH).contains(&high)
                // Eight bits, grey, colours or a palette, not interlaced.
                && rest[0] == 8
                && [0, 2, 3, 6].contains(&rest[1])
                && rest[4] == 0;
            if !sound {
                return false;
            }
            first = false;
        }
        if kind == b"IEND" {
            return !first && end == data.len();
        }
        at = end;
    }
    false
}

/// A name for these pictures, the same for the same ones.
pub fn name_of(rate: u32, frames: &[Vec<u8>]) -> String {
    use std::hash::{DefaultHasher, Hash, Hasher};
    let mut hasher = DefaultHasher::new();
    rate.hash(&mut hasher);
    frames.hash(&mut hasher);
    format!("{:016x}", hasher.finish())
}

/// The files of the theme around the pictures, `script` is that of the others.
pub fn own_theme(rate: u32, count: usize, script: &str) -> [(&'static str, String); 3] {
    let theme = "pideck-own";
    let about = format!(
        "[Plymouth Theme]\nName=Pi-Deck\nDescription=Own pictures\nModuleName=script\n\n\
         [script]\nImageDir=/usr/share/plymouth/themes/{theme}\n\
         ScriptFile=/usr/share/plymouth/themes/{theme}/{theme}.script\n\n\
         [script-env-vars]\nstyle=own\n"
    );
    // Everything in the file above arrives as words, and those do not count.
    let script = format!("frames = {count};\nrate = {rate};\n{script}");
    // Once to the end, after the moment the monitor needs, see `splash-hold`.
    let seconds = count as f32 / rate.max(1) as f32 + 1.6;
    [
        ("pideck-own.plymouth", about),
        ("pideck-own.script", script),
        ("seconds", format!("{:.1}\n", seconds.clamp(4.0, 7.0))),
    ]
}

#[cfg(test)]
pub mod tests {
    use super::*;

    /// A picture without content, but in the right shape.
    pub fn png(wide: u32, high: u32) -> Vec<u8> {
        let mut data = b"\x89PNG\r\n\x1a\n".to_vec();
        let mut part = |kind: &[u8], content: &[u8]| {
            data.extend((content.len() as u32).to_be_bytes());
            data.extend(kind);
            data.extend(content);
            data.extend([0; 4]);
        };
        let size = [wide.to_be_bytes(), high.to_be_bytes()].concat();
        part(b"IHDR", &[&size[..], &[8, 3, 0, 0, 0]].concat());
        part(b"IDAT", &[1, 2, 3]);
        part(b"IEND", &[]);
        data
    }

    #[test]
    fn only_plain_pictures_get_through() {
        let good = png(640, 400);
        assert!(check_frames(12, &[good.clone(), good.clone()]).is_ok());
        assert!(check_frames(0, &[good.clone()]).is_err());
        assert!(check_frames(12, &[]).is_err());
        assert!(check_frames(12, &vec![good.clone(); MOST_FRAMES + 1]).is_err());
        for bad in [
            Vec::new(),
            b"GIF89a".to_vec(),
            png(4000, 400),
            png(0, 400),
            good[..good.len() - 4].to_vec(),
            [good.clone(), vec![0; 9]].concat(),
        ] {
            assert!(check_frames(12, &[good.clone(), bad]).is_err());
        }
    }

    #[test]
    fn a_style_belongs_to_a_theme() {
        for style in Style::ALL {
            assert_eq!(style.theme().map_or(Style::Off, Style::of_theme), style);
        }
        assert_eq!(Style::of_theme("spinner"), Style::Off);
        let own = |own: &str| {
            StartScreen {
                style: Style::Own,
                own: own.into(),
            }
            .validate()
        };
        assert!(own("0123456789abcdef").is_ok());
        assert!(own("").is_err() && own("../../../../etc/x").is_err());
        assert!(StartScreen::default().validate().is_ok());
    }
}
