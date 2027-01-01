<img src="assets/logo/symbol.svg" width="72" alt="">

# Pi-Deck Companion

Turns a Raspberry Pi 5 with a small touch screen into a handheld with an interface of its own: games, files, tuning, system care and an AI assistant, for finger, keyboard or controller.

![Start page](docs/bilder/start.jpg)

| Quick menu with the open programs | System at a glance |
|---|---|
| ![Quick menu](docs/bilder/fenster.jpg) | ![System](docs/bilder/system.jpg) |
| **Games** | **Local AI, colours from the background** |
| ![Library](docs/bilder/spiele.jpg) | ![Local AI](docs/bilder/sprechen.jpg) |
| **Tools** | **Bluetooth scanner** |
| ![Tools](docs/bilder/werkzeuge.jpg) | ![Bluetooth scanner](docs/bilder/funk.jpg) |
| **Performance** | **Diagnostics** |
| ![Performance](docs/bilder/takt.jpg) | ![Findings](docs/bilder/befunde.jpg) |
| **Language models** | **Controller** |
| ![Models](docs/bilder/modelle.jpg) | ![Controller](docs/bilder/controller.jpg) |
| **Bright look** | **Login** |
| ![Bright look](docs/bilder/hell.jpg) | ![Login](docs/bilder/anmeldung.jpg) |
| **Workspaces** | **All programs** |
| ![Workspaces](docs/bilder/flaechen.jpg) | ![Programs](docs/bilder/programm.jpg) |
| **In the browser of a PC** | **Phone as touch pad and controller** |
| ![Remote](docs/bilder/fernzugriff.jpg) | ![Phone](docs/bilder/handy.jpg) |
| **Files** | **Emojis and characters** |
| ![Files](docs/bilder/dateien.jpg) | ![Emojis](docs/bilder/zeichen.jpg) |
| **Day, weather, timers** | **Streaming** |
| ![Day](docs/bilder/tag.jpg) | ![Streaming](docs/bilder/streaming.jpg) |

*Pictures from the simulation, the games are made up. Pi-Deck speaks English and German.*

## What it does

- **The whole interface:** no desktop needed, or a program on top of yours
- **Games:** library by console, touch buttons, a profile per game, streaming with Moonlight, Steam for ARM (beta)
- **Controllers:** every button can be changed, also into keys and a mouse, per program
- **From elsewhere:** see and use the screen in the browser of a PC, or make the phone a touch pad, a keyboard and a controller. Everything runs on the deck
- **Tools:** Wi-Fi scanner with spectrum, channels, signal walk and security check, Bluetooth scanner with radar, finder, trackers and sensors, devices in the home network, connection and speed test. All with the chip of the Pi, no extra hardware
- **Files:** two panes as lists or tiles with previews, NAS, USB, exchange with the phone by QR code
- **Tuning:** overclocking with a trial start, fan curve, power monitor, switches for the system
- **Search:** programs, files, settings, sums, units, commands
- **Programs:** all of Debian and Flathub to search and install, with pictures and sizes, tidy up, switch services, Windows programs with Wine
- **Look:** the background shines through every page and gives the accent colour, or one of eight others, dark, bright or by the time of day
- **Every day:** workspaces with an overview, programs side by side or small in a corner, a slim bar, clipboard with a memory, emojis by name, screenshots to cut and draw on, calendar, weather, timers, alarm
- **System:** Wi-Fi, Bluetooth, sound, screens, WireGuard, updates, backup, camera, self test
- **Assistant:** finds problems and fixes them after you agree, with Claude, [also from the phone](docs/KI.md), or with a language model on the deck itself, which listens, speaks and remembers without the internet
- **History:** nearly every change can be taken back

## Install

Needs a Raspberry Pi 5 with 64-bit Raspberry Pi OS or Debian 13 "Trixie".

```bash
curl -fsSL https://raw.githubusercontent.com/Screase3D/Pi-Deck-Companion/main/install.sh | bash
```

The script looks which desktop and login screen are there and only adds what is missing:

| System | What happens |
|---|---|
| Raspberry Pi OS **Lite** | Pi-Deck becomes the interface, with a login screen, sound, Bluetooth, camera, network folders and programs for every day |
| With a desktop | Pi-Deck is added, the desktop stays. *Settings, Device* makes it the interface |

Options go after `bash -s --`: `--check` only shows the plan, `--minimal` leaves out the extra programs, `--version 3.3.0`, `--uninstall`, `--yes`. Pi-Deck then finds updates itself.

## Keys

| Key | |
|---|---|
| Super | between Pi-Deck and the last program |
| Super + Space | search for everything |
| Super + E, C, T | files, code, terminal |
| Super + K, L, P, R, O | on-screen keyboard, lock, screenshot, record, readings |
| Super + A, V, D, I | quick menu, clipboard, day and timers, settings |
| Super + 1 to 9 | pinned program |
| Super + ← → ↑ ↓ | two programs side by side, one on the whole screen, or small in a corner |
| Super + plus, minus | magnifier |
| Super + . | emojis and special characters by name |
| Super + Shift + P | cut and draw on a screenshot |
| Super + H | shows all keys |
| Super + Tab | all workspaces, drag windows between them |
| Ctrl + Alt + ← → | next workspace, with Shift the program comes along |
| Alt + Tab, Alt + F4 | next window, close |

The handle at the edge does the same for fingers: a tap opens the quick menu, holding it leads to the program before, up and down to other workspaces.

## Without a Pi

```bash
cargo build --workspace
cmake -S ui -B build/ui && cmake --build build/ui --parallel "$(nproc)"
target/debug/pideckd --simulate &
PIDECK_MIND=$PWD/mind/main.py PATH=$PWD/target/debug:$PATH build/ui/shell/pideck-shell --simulate
```

More (in German): [plan](docs/PLAN.md), [architecture](docs/ARCHITEKTUR.md), [hardware](docs/HARDWARE.md), [design](docs/design/README.md).

## Made with Claude

This repository was created with **Claude Opus 5.6** by Anthropic: code, interface, pictures and texts. The deck itself, the ideas and the tests on real hardware are by [Screase3D](https://github.com/Screase3D).

## Licence and credits

Pi-Deck Companion is under the [MIT licence](LICENSE). What it brings along keeps its own, all texts are also in the app under Settings, About:

| Part | Licence |
|---|---|
| [noVNC](https://github.com/novnc/noVNC) 1.7.0, unchanged | [MPL 2.0](third-party/novnc/LICENSE.txt) |
| [pako](https://github.com/nodeca/pako), part of noVNC | MIT and zlib |
| [Inter](https://github.com/rsms/inter) | [SIL OFL 1.1](ui/shell/fonts/Inter-LICENSE.txt) |
| [JetBrains Mono](https://github.com/JetBrains/JetBrainsMono) | [SIL OFL 1.1](ui/shell/fonts/JetBrainsMono-LICENSE.txt) |
| Names of the emojis from [emojibase](https://github.com/milesj/emojibase) | [MIT](ui/shell/signs/LICENSE) |
| [Rust libraries](third-party/licences/rust.txt) | mostly MIT or Apache 2.0 |

The local AI downloads its parts only if you want it: [LiteRT-LM](https://github.com/google-ai-edge/LiteRT-LM) and [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx) (both Apache 2.0), the models Gemma 4 by Google (Apache 2.0) and LFM2.5 by Liquid AI ([LFM Open License](https://www.liquid.ai/lfm-license)), [Parakeet](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3) by NVIDIA (CC BY 4.0), [Silero VAD](https://github.com/snakers4/silero-vad) (MIT), the voice of [Thorsten Müller](https://www.thorsten-voice.de) (CC0), one from [LJ Speech](https://keithito.com/LJ-Speech-Dataset/) (public domain) and ten of [Supertonic 3](https://github.com/supertone-inc/supertonic) by Supertone (OpenRAIL-M).

It stands on programs that come from Debian and are not part of this repository, above all [Qt](https://www.qt.io), [labwc](https://labwc.github.io) and [wayvnc](https://github.com/any1/wayvnc).

[Weather data by Open-Meteo.com](https://open-meteo.com/), places from [GeoNames](https://www.geonames.org), both under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).

Pi-Deck Companion is a private project and not connected to Raspberry Pi, Valve or Anthropic. Their names belong to them.
