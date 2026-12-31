//! As much of DNS as it takes to ask devices for their names, the same for the
//! name server of the network and for devices that answer by themselves.

use std::net::Ipv4Addr;

pub const A: u16 = 1;
pub const PTR: u16 = 12;
pub const TXT: u16 = 16;
pub const SRV: u16 = 33;

#[derive(Clone, Debug, PartialEq)]
pub enum Data {
    Address(Ipv4Addr),
    Name(String),
    Service { port: u16, host: String },
    Text(Vec<String>),
}

#[derive(Clone, Debug, PartialEq)]
pub struct Record {
    pub name: String,
    pub data: Data,
}

/// A question about several names at once.
pub fn ask(id: u16, names: &[(&str, u16)]) -> Vec<u8> {
    let mut out = Vec::with_capacity(64);
    out.extend(id.to_be_bytes());
    out.extend([1, 0]);
    out.extend((names.len() as u16).to_be_bytes());
    out.extend([0; 6]);
    for (name, kind) in names {
        for part in name.split('.').filter(|p| !p.is_empty() && p.len() < 64) {
            out.push(part.len() as u8);
            out.extend(part.bytes());
        }
        out.push(0);
        out.extend(kind.to_be_bytes());
        out.extend([0, 1]);
    }
    out
}

/// What to ask for the name behind an address.
pub fn reverse(ip: Ipv4Addr) -> String {
    let [a, b, c, d] = ip.octets();
    format!("{d}.{c}.{b}.{a}.in-addr.arpa")
}

fn word(data: &[u8], at: usize) -> Option<u16> {
    Some(u16::from_be_bytes(data.get(at..at + 2)?.try_into().ok()?))
}

/// A name, and where it ends. Names may point at others before them.
fn name(data: &[u8], mut at: usize) -> Option<(String, usize)> {
    let mut text = String::new();
    let mut end = None;
    // Nobody may send it around in circles.
    for _ in 0..64 {
        let size = usize::from(*data.get(at)?);
        match size >> 6 {
            0 if size == 0 => return Some((text, end.unwrap_or(at + 1))),
            0 => {
                if !text.is_empty() {
                    text.push('.');
                }
                text.push_str(&String::from_utf8_lossy(data.get(at + 1..at + 1 + size)?));
                at += 1 + size;
            }
            3 => {
                end = end.or(Some(at + 2));
                at = usize::from(word(data, at)? & 0x3fff);
            }
            _ => return None,
        }
    }
    None
}

/// Everything in an answer that can be understood.
pub fn read(data: &[u8]) -> Vec<Record> {
    let mut records = Vec::new();
    let _ = fill(data, &mut records);
    records
}

fn fill(data: &[u8], records: &mut Vec<Record>) -> Option<()> {
    let questions = word(data, 4)?;
    let answers: u32 = [6, 8, 10]
        .iter()
        .map(|at| word(data, *at).map_or(0, u32::from))
        .sum();
    let mut at = 12;
    for _ in 0..questions {
        at = name(data, at)?.1 + 4;
    }
    for _ in 0..answers {
        let (owner, next) = name(data, at)?;
        let kind = word(data, next)?;
        let size = usize::from(word(data, next + 8)?);
        let start = next + 10;
        let body = data.get(start..start + size)?;
        at = start + size;
        let found = match kind {
            A => <[u8; 4]>::try_from(body)
                .ok()
                .map(|b| Data::Address(b.into())),
            PTR => name(data, start).map(|(n, _)| Data::Name(n)),
            SRV => name(data, start + 6).and_then(|(host, _)| {
                Some(Data::Service {
                    port: word(data, start + 4)?,
                    host,
                })
            }),
            TXT => {
                let mut texts = Vec::new();
                let mut rest = body;
                while let Some((&size, more)) = rest.split_first() {
                    let Some(text) = more.get(..usize::from(size)) else {
                        break;
                    };
                    texts.push(String::from_utf8_lossy(text).into_owned());
                    rest = &more[usize::from(size)..];
                }
                Some(Data::Text(texts))
            }
            _ => None,
        };
        records.extend(found.map(|data| Record { name: owner, data }));
    }
    Some(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn asks_and_reads() {
        let question = ask(7, &[("_ssh._tcp.local", PTR)]);
        assert_eq!(
            &question[12..],
            b"\x04_ssh\x04_tcp\x05local\x00\x00\x0c\x00\x01"
        );
        // The answer to it, with pointers to what was said before.
        let mut answer = question.clone();
        answer[7] = 3;
        // deck._ssh._tcp.local
        answer.extend([0xc0, 12, 0, 12, 0, 1, 0, 0, 0, 9, 0, 7, 4]);
        answer.extend(b"deck");
        answer.extend([0xc0, 12]);
        let instance = question.len() + 12;
        // It is at port 22 of deck.local.
        answer.extend([
            0xc0,
            instance as u8,
            0,
            33,
            0,
            1,
            0,
            0,
            0,
            9,
            0,
            13,
            0,
            0,
            0,
            0,
            0,
            22,
            4,
        ]);
        answer.extend(b"deck");
        answer.extend([0xc0, 22]);
        answer.extend([
            4, b'd', b'e', b'c', b'k', 0xc0, 22, 0, 1, 0, 1, 0, 0, 0, 9, 0, 4, 192, 0, 2, 5,
        ]);
        let records = read(&answer);
        assert_eq!(
            records,
            [
                Record {
                    name: "_ssh._tcp.local".into(),
                    data: Data::Name("deck._ssh._tcp.local".into())
                },
                Record {
                    name: "deck._ssh._tcp.local".into(),
                    data: Data::Service {
                        port: 22,
                        host: "deck.local".into()
                    }
                },
                Record {
                    name: "deck.local".into(),
                    data: Data::Address([192, 0, 2, 5].into())
                },
            ]
        );
    }

    #[test]
    fn nothing_breaks_on_nonsense() {
        // Points at itself.
        let mut circle = ask(1, &[]);
        circle[7] = 1;
        circle.extend([0xc0, 12, 0, 12, 0, 1]);
        assert!(read(&circle).is_empty());
        for size in 0..40 {
            assert!(read(&vec![0xff; size]).is_empty());
        }
    }

    #[test]
    fn turns_addresses_round() {
        assert_eq!(reverse([192, 0, 2, 5].into()), "5.2.0.192.in-addr.arpa");
    }
}
