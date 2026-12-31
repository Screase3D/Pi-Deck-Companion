//! Who has built something, from the list that systemd brings along.

use std::collections::HashMap;
use std::process::Command;
use std::sync::Mutex;

#[derive(Default)]
pub struct Makers {
    known: Mutex<HashMap<String, String>>,
}

/// Made up by the device itself, so nobody can tell who has built it.
pub fn made_up(address: &str) -> bool {
    address
        .get(..2)
        .and_then(|b| u8::from_str_radix(b, 16).ok())
        .is_some_and(|b| b & 2 != 0)
}

/// Without everything that only lawyers need.
fn short(name: &str) -> String {
    const NOISE: [&str; 28] = [
        "incorporated",
        "inc",
        "inc.",
        "ltd",
        "ltd.",
        "limited",
        "llc",
        "gmbh",
        "corp",
        "corp.",
        "corporation",
        "co",
        "co.",
        "co.,ltd",
        "co.,ltd.",
        "company",
        "ag",
        "s.a.",
        "b.v.",
        "bv",
        "ab",
        "oy",
        "kg",
        "trading",
        "technologies",
        "technology",
        "electronics",
        "international",
    ];
    // Some say it again in other letters.
    let name = name.split('(').next().unwrap_or(name);
    let words: Vec<&str> = name.split([' ', ',']).filter(|w| !w.is_empty()).collect();
    let end = words
        .iter()
        .rposition(|w| !NOISE.contains(&w.to_lowercase().as_str()))
        .map_or(words.len(), |at| at + 1);
    let text = words[..end].join(" ");
    // Some are only written in capitals.
    if text.len() > 5 && text.chars().all(|c| !c.is_lowercase()) {
        text.split(' ')
            .map(|w| {
                let mut letters = w.chars();
                letters.next().map_or_else(String::new, |first| {
                    first.to_string() + &letters.as_str().to_lowercase()
                })
            })
            .collect::<Vec<_>>()
            .join(" ")
    } else {
        text
    }
}

impl Makers {
    fn ask(&self, key: String, field: &str) -> String {
        if let Some(name) = self.known.lock().unwrap().get(&key) {
            return name.clone();
        }
        let name = Command::new("systemd-hwdb")
            .args(["query", &key])
            .output()
            .ok()
            .and_then(|out| {
                String::from_utf8_lossy(&out.stdout)
                    .lines()
                    .find_map(|l| l.strip_prefix(field)?.strip_prefix('=').map(short))
            })
            .unwrap_or_default();
        self.known.lock().unwrap().insert(key, name.clone());
        name
    }

    /// Of a network card, empty if nobody knows.
    pub fn card(&self, address: &str) -> String {
        if made_up(address) {
            return String::new();
        }
        let digits: String = address
            .chars()
            .filter(char::is_ascii_hexdigit)
            .collect::<String>()
            .to_uppercase();
        if digits.len() != 12 {
            return String::new();
        }
        self.ask(format!("OUI:{digits}"), "ID_OUI_FROM_DATABASE")
    }

    /// Of something with Bluetooth, by the number it sends.
    pub fn company(&self, number: u16) -> String {
        self.ask(
            format!("bluetooth:v{number:04X}"),
            "ID_VENDOR_FROM_DATABASE",
        )
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn names_are_short() {
        assert_eq!(short("Raspberry Pi Trading Ltd"), "Raspberry Pi");
        assert_eq!(short("Apple, Inc."), "Apple");
        assert_eq!(short("TP-LINK TECHNOLOGIES CO.,LTD."), "Tp-link");
        assert_eq!(short("AVM GmbH"), "AVM");
        assert_eq!(short("Espressif Inc."), "Espressif");
        // Nothing would be left.
        assert_eq!(short("Limited"), "Limited");
    }

    #[test]
    fn knows_made_up_addresses() {
        assert!(made_up("da:a1:19:00:00:01"));
        assert!(!made_up("d8:3a:dd:00:00:01"));
    }
}
