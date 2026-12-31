# KI auf dem Deck

Im Bereich „KI“ (Sprechblase oben rechts) stehen zwei Dinge: die lokale KI und Claude. Die Seite „System“, „Diagnose“ hat damit nichts zu tun. Dort prüft das Deck sich selbst nach festen Regeln, auch wenn jede KI ausgeschaltet ist.

## Claude

1. „Programme“, „Entdecken“, „Werkzeuge“: Claude Code installieren. Ein Konto bei Claude mit Pro, Max oder einem anderen bezahlten Tarif ist nötig.
2. „KI“, „Claude“, „Anmelden“: Es öffnet sich ein Terminal mit der Anmeldung von Claude Code.
3. Frage stellen. Will der Assistent etwas ändern, erscheint unten ein Vorschlag mit „Ablehnen“ und „Erlauben“.

Was Claude und die lokale KI dürfen, steht unter „Lokale KI“, Knopf mit den Reglern, „Rechte“.

## Lokale KI, ohne Internet und ohne Konto

„KI“, „Lokale KI“: ein Sprachmodell, das auf dem Pi selbst läuft.

1. Modell laden. Empfohlen ist Gemma 4 E2B (2,6 GB). LFM2.5 1.2B ist schneller und kleiner, Gemma 4 E4B gründlicher und langsamer.
2. Schreiben, was du wissen oder tun willst: „Gibt es Probleme mit dem Deck?“, „Installier VLC“, „Öffne Steam und sag mir in einer halben Stunde Bescheid“.
3. Zum Sprechen auf derselben Seite unter „Sprechen“ auf „Laden“ tippen (600 MB). Danach geht es mit dem Mikrofon-Knopf, mit Super und S oder über die Kachel „Sprechen“ im Schnellmenü. Wer mag, schaltet „Hey Deck“ oder „Computer“ ein, dann hört das Deck auf seinen Namen.

Dort findest du auch:

- **Gedächtnis:** „Merk dir, dass …“ und „Vergiss …“, dazu die Liste zum Löschen. Es bleibt auf dem Deck.
- **Stimme:** Unter „Sprechen“ wählst du, wer antwortet und wie laut. Zehn weitere Stimmen für Deutsch und Englisch kommen mit einem Download von 129 MB. Eine antippen, und sie stellt sich vor.
- **Befehle:** alles, was ohne Nachdenken geht, zum Antippen.
- **Nachschlagen:** Unter „Modelle“ erlaubst du die Suche in der Wikipedia. Dann weiß es mehr, und nur der Suchbegriff verlässt das Deck.

Welche Sprache du sprichst und in welcher das Deck antwortet, stellst du dort getrennt ein, unabhängig von der Sprache der Oberfläche. Mit fester Sprache versteht es mehr.

Die Zeile über dem Eingabefeld sagt immer, was die KI gerade tut: Modell laden, Mikrofon öffnen, zuhören, verstehen, nachdenken, antworten oder sprechen.

Versteht es dich schlecht, hilft der Mikrofon-Test auf derselben Seite: Er zeigt, wie laut du ankommst, und stellt das Mikrofon mit „Lauter stellen“ passend ein. Kam gar nichts an, sagt das Deck auch das. Die genauen Werte dazu stehen im Protokoll: `journalctl -b -t pideck-session | grep microphone:`

Das Mikrofon eines Bluetooth-Lautsprechers funktioniert nur im Telefon-Modus. Solange das Deck zuhört, klingt Musik deshalb schlechter. Die Antwort selbst kommt in voller Qualität: Das Deck schließt das Mikrofon vorher. Zum dauerhaften Zuhören ist ein USB-Mikrofon besser.

Ein so kleines Modell irrt sich öfter als Claude. Für schwierige Fragen zum System ist Claude die bessere Wahl.

## Vom Handy aus

So hilft Claude live auf dem Deck, während du woanders sitzt, zum Beispiel wenn die Oberfläche selbst nicht mehr startet.

1. Auf dem Deck „Einstellungen“, „KI“, „Sitzung starten“. Über SSH geht dasselbe mit `pideckctl ai remote`.
2. Beim ersten Mal fragt Claude Code, ob es dem Ordner vertrauen und die Fernsteuerung einschalten soll. Beides mit `y` bestätigen.
3. In der Claude-App den Code-Bereich öffnen, dort steht die Sitzung. Alternativ den QR-Code scannen, den die Leertaste im Terminal zeigt.

Diese Sitzung ist ein vollständiges Claude Code auf dem Deck. Die Werkzeuge des Decks darf es ohne Rückfrage benutzen, denn die lesen nur und machen Vorschläge. Befehle in der Shell und Änderungen an Dateien musst du in der App einzeln erlauben. Sie endet mit dem Terminal.

Braucht ein Befehl Root-Rechte, benutzt Claude `pkexec`. Dann fragt das Deck selbst nach dem Passwort, sowohl auf dem Desktop als auch in der eigenen Sitzung. So läuft nichts als Root, was du nicht freigegeben hast.

Vorschläge gibst du am Deck frei. Über SSH geht es mit `pideckctl ai` und `sudo pideckctl ai allow NUMMER`.

## Mit einem anderen Programm

Jedes Programm, das MCP über Standardein- und -ausgabe spricht, kann die Werkzeuge nutzen:

```json
{ "mcpServers": { "pideck": { "command": "pideckctl", "args": ["mcp"] } } }
```

Von einem anderen Rechner aus über SSH mit Schlüssel:

```json
{ "mcpServers": { "pideck": { "command": "ssh", "args": ["benutzer@deck", "pideckctl", "mcp"] } } }
```

## Werkzeuge

| Lesen | Vorschlagen |
|---|---|
| `overview`, `check_health`, `read_logs`, `list_services`, `top_processes`, `storage`, `network`, `read_boot_config`, `list_changes`, `list_programs`, `system_settings`, `list_updates`, `list_installed`, `preview_uninstall`, `list_autostart`, `list_suggestions`, `wait_for_decision` | `set_profile`, `set_fan`, `try_clock`, `run_stress_test`, `restart_failed_service`, `set_service_autostart`, `install_program`, `remove_program`, `uninstall_programs`, `set_system`, `update_system`, `undo_change` |

Protokolle des Systems sieht nur, wer zur Gruppe `adm` oder `systemd-journal` gehört. Beim ersten Benutzer von Raspberry Pi OS ist das der Fall.
