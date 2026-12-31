# Design

Oberfläche für 7 Zoll, 1024 × 600. Seit 3.0 gilt der Stil „Tiefe“: Der Hintergrund der Startseite liegt weich gezeichnet hinter allen Seiten, die Flächen darauf sind halb durchsichtig, die Bereiche stehen als Leiste am linken Rand.

- `tokens.json` ist die Quelle für Farben, Schriften und Abstände. In QML gibt es dafür **eine** Datei (`Theme.qml`), keine festen Farbwerte in den Ansichten.
- `hintergruende/zeichnen.py` erzeugt die Hintergründe samt der weich gezeichneten Fassungen und der Kopien für den Anmeldebildschirm.
- `bildschirme/` und `quelle/` zeigen den ersten Entwurf (bis 2.3). Aufbau und Maße dort gelten nicht mehr, sie bleiben als Herkunft von Motiv und Texten.

## Regeln

- **Flächen:** `pane` liegt auf dem Hintergrund, `raised` hebt etwas von dem ab, was darunter liegt (Tasten, Zeilen), `surface` ist deckend und für Fenster über einer Seite. Flächen liegen nie in anderen Flächen, innen trennen dünne Linien.
- **Durchsicht kostet nichts extra:** Weichgezeichnet wird vorher, nie beim Zeichnen. „Deckend“ unter Aussehen schaltet die Durchsicht ab. Passt ein helles Bild nicht zum dunklen Aussehen (oder umgekehrt), werden die Flächen dichter (`against`).
- **Kacheln aus Glas:** Programme, der Katalog und Spiele ohne Bild liegen auf `Glass`, derselben Fläche wie überall, oben etwas heller und mit Lichtkante. Kacheln haben nie eine eigene Farbe, die kommt nur vom Symbol. Farbige Flächen (3.1) wirkten neben zwanzig verschiedenen Symbolen wirr
- **Berührung:** Ein Tippen zählt, bis der Finger 48 px verrutscht ist (in Listen 16 px, dann wird gescrollt), egal wie lange er liegt. `Tap.around` vergrößert das Ziel über die Zeichnung hinaus. Am Rand des Bildschirms gibt es keine Lücke zwischen Taste und Rand
- **Akzent:** eine Farbe pro Bildschirm, für das Wichtigste und für „an“. Voreingestellt passt sie zum Hintergrund, acht weitere sind wählbar.
- Motiv sind die beiden Striche aus dem Logo. Sie tauchen in jeder Anzeige auf, die einen Füllstand zeigt (um 20° geneigte Balken).
- Tasten mindestens 44 px hoch, für das Häufigste 48 bis 58 px. Text mindestens 14 px, in Zeilen 16 px.
- Fließtext hat auf jeder Fläche mindestens 4,5 : 1. Kacheln, Einblendungen über Programmen, Sperre und Startbild bleiben dunkel.
- Alles muss auch nur mit Tastatur bedienbar sein. Der Fokus ist sichtbar, sobald eine Taste gedrückt wurde, und verschwindet beim Tippen auf den Bildschirm. Die Fußzeile mit den Tasten erscheint nur dann.
- Farbe trägt nie allein eine Bedeutung, es steht immer Text oder Form dabei.
- Texte werden nicht abgeschnitten, in keiner Sprache. Ein Test prüft das auf jeder Seite.
- Kein Logo und keine Bildelemente von Valve, Raspberry Pi oder Anthropic verwenden.
- JetBrains Mono und Inter stehen unter der OFL. Schriftdateien samt Lizenztext mitliefern.

## Bereiche

Leiste links, von oben nach unten. Die Geschwister einer Seite stehen klein neben ihrem Titel.

| Bereich | Bildschirme |
|---|---|
| Start | Start |
| Spiele | Bibliothek, Streaming, Touch-Tasten |
| Programme | Installiert, Entdecken, Aufräumen, Windows, Projekte |
| Dateien | Dateien, Handy |
| System | Übersicht mit Kacheln, dahinter Monitor, Leistung, Lüfter, Strom, Optimieren, Prozesse, Dienste, Netzwerk, VPN, Fernzugriff, Speicher, Diagnose, Verlauf, Updates |
| Tools | Übersicht mit Kacheln, dahinter WLAN-Scanner, Kanäle, Signal, WLAN-Prüfung, Bluetooth-Scanner, Finder, Tracker, Sensoren, Heimnetz, Verbindung |
| Einstellungen | Einstellungen, Farben |
| Punkt unten | Lokale KI, Claude. Halten spricht sofort |

In der Titelzeile rechts: Suche und die Anzeige mit WLAN, Wert und Uhrzeit. Antippen der Anzeige öffnet das Schnellmenü, die Uhrzeit den Tag mit Wetter und Timern.

Die Ersteinrichtung läuft vor dem ersten Start ohne Leiste.

## Bewegung

Drei Stufen (`Prefs.motion`, `Prefs.lively`): aus, ruhig, lebendig. Dauer und Kurve kommen immer aus `Theme`, nie aus einer Seite.

| Was | Ruhig | Lebendig |
|---|---|---|
| Seitenwechsel | schieben und blenden | dazu steigen die Karten in Leserichtung nacheinander auf (`PageHost.raise`) |
| Kachel der System-Übersicht | schieben und blenden | wächst zur Seite auf, zurück schrumpft sie in die Kachel (`PageHost.origin`) |
| Programm startet | einblenden | die Seite geht, der Hintergrund bleibt, das Symbol wandert von der Kachel in die Mitte (`LaunchCover`) |
| Dialoge, Knöpfe, Kacheln | kurz und gerade | gehen etwas zu weit und kommen zurück (`Theme.pop`, `Theme.spring`) |
| Hell und Dunkel | sofort | das alte Bild blendet über dem neuen aus |
| Start | | die beiden Striche aus dem Logo ziehen den Bildschirm auf (`Curtain`) |

Nichts bewegt sich, wenn niemand etwas tut. Das spart Strom.
