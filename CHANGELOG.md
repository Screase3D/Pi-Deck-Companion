# Änderungen

Der Abschnitt der jeweiligen Version erscheint als Text im GitHub-Release und im Update-Werkzeug.

## 3.3.0

Neue Rubrik „Tools“: elf Seiten, die zeigen, was um das Deck herum funkt. Alles mit dem eingebauten Chip des Pi 5, ohne Zubehör.

**WLAN**

- **WLAN-Scanner:** alle Netze in Reichweite mit Signalverlauf, Kanal, Breite, Standard, Verschlüsselung, Auslastung und Hersteller
- **Kanäle:** wer sich den Platz mit deinem WLAN teilt, als Spektrum für 2,4 und 5 GHz, mit dem ruhigsten Kanal als Empfehlung
- **Signal:** Empfang jede Sekunde, dazu ein Rundgang: in jedem Raum einen Platz merken und vergleichen
- **WLAN-Prüfung:** beurteilt dein Netz und erklärt, was im Router zu ändern ist. Warnt, wenn sich ein fremdes Netz als deins ausgibt

**Bluetooth**

- **Bluetooth-Scanner:** Radar und Liste mit allem in Reichweite, auf Wunsch mit einem Blick in die Dienste eigener Geräte
- **Finder:** führt mit „wärmer“ und „kälter“ zu verlegten Kopfhörern, Uhren oder Trackern, auf Wunsch tickt er wie ein Geigerzähler
- **Tracker:** AirTag, SmartTag, Tile und das Google-Netz, mit Hinweis, wenn einer ohne seinen Besitzer bei dir bleibt
- **Sensoren:** liest Temperatur, Feuchte und mehr mit, die BTHome-, Xiaomi- und RuuviTag-Geräte offen senden

**Netzwerk**

- **Heimnetz:** wer da ist, mit Name, Hersteller und Diensten. Neue Geräte und doppelt vergebene Adressen stehen oben. Weboberflächen und SSH öffnen sich mit einem Tipp
- **Verbindung:** zeigt, ob es am WLAN, am Router, am Anbieter oder an der Namensauflösung hakt, und misst das Tempo

Die Tools hören nur zu und fragen nur im eigenen Netz nach. Gesucht wird nur, solange eine der Seiten offen ist, gespeichert werden nur Geräte im Heimnetz und die Plätze vom Rundgang. Die lokale KI führt hin, zum Beispiel mit „Wer ist in meinem WLAN?“ oder „Wo sind meine Kopfhörer?“.

## 3.2.1

Die Spracheingabe über einen Bluetooth-Lautsprecher fällt nicht mehr aus, die Bootanimation läuft zu Ende, und die Bildqualität beim Fernzugriff lässt sich von beiden Seiten ändern.

- **Spracheingabe:** Nach einigen Fragen meldete das System den Lautsprecher noch als Mikrofon, obwohl er schon wieder Musik abspielte. Die KI nahm dann nur Stille auf. Jetzt zählt, was wirklich verbunden ist, und das Mikrofon wird vor jeder Frage ausdrücklich geöffnet
- Bleibt es trotzdem stumm, legt das Deck auf und wählt neu, danach verbindet es den Lautsprecher frisch. Die Anzeige sagt das. Klappt der Wechsel zurück auf Musik nicht sofort, kommt die Antwort als Telefonton statt gar nicht
- **Bootanimation:** Ein Pi mit SSD startet so schnell, dass vom Bild kaum etwas zu sehen war. Die Animation beginnt jetzt erst, wenn der Monitor wach ist, und darf zu Ende laufen, das kostet ein bis drei Sekunden. Nach dem Auswählen fragt das Deck von selbst nach dem Probestart, vorher steht dort „Noch nicht aktiv“
- **Fernzugriff:** Die Bildqualität (wie das Deck, HD, Full HD, QHD, ganzer Monitor) lässt sich auch auf der Seite „Fernzugriff“ am Deck wählen. Browser und Deck zeigen immer dasselbe, und das Deck merkt sich die Wahl für alle Geräte

## 3.2.0

Bootanimationen, eine Spracheingabe, die nicht mehr hängen bleibt, und ruhigere Programmkacheln.

**Lokale KI**

- **Die Spracheingabe bleibt nicht mehr hängen:** Kam vom Mikrofon plötzlich nichts mehr, wartete die KI für immer und ließ sich auch nicht stoppen. Jetzt merkt sie das nach anderthalb Sekunden, öffnet das Mikrofon neu und sagt Bescheid, wenn auch das nicht hilft
- **Bluetooth-Lautsprecher:** Das Umschalten zwischen Musik und Mikrofon übernimmt die KI selbst, statt darauf zu warten, dass der Tondienst es tut. „Hört zu“ erscheint erst, wenn das Mikrofon wirklich offen ist
- Versteht sie nichts, steht da jetzt warum: kein Ton, nichts gehört oder nicht verstanden, mit einer Taste zum Wiederholen
- Dünne und entfernte Stimmen erkennt sie auch dann, wenn die Spracherkennung selbst nicht anspringt

**Bootanimation**

- **Drei Animationen** vom Einschalten bis zur Oberfläche und beim Ausschalten: „Striche“ (das Logo setzt sich zusammen), „Terminal“ (zeigt, was das System gerade startet) und „Balken“
- **Eigener Film:** Video, GIF oder Bild auswählen, das Deck macht daraus eine Animation von bis zu vier Sekunden
- Zu finden unter Einstellungen, Aussehen. Auf Raspberry Pi OS Lite zeigt der Kernel sonst nur Text, dort gibt es zuerst einen Probestart

**Aussehen**

- **Programmkacheln** haben keine eigene Farbe mehr, sondern sind aus demselben Glas wie alles andere. Farbig sind nur noch die Symbole, das gilt auch für Katalog, Projekte und die Übersicht der Arbeitsflächen
- **Programmstart:** Die Seite blendet aus, der Hintergrund bleibt, und das Symbol wandert von der Kachel in die Mitte
- **Anmeldebildschirm:** Die beiden Striche aus dem Logo statt Kürzel und Name. Sie antworten auf jeden Buchstaben, werden bei einem falschen Passwort rot und gehen beim Anmelden auf

**Leistung**

- „Schnellere SSD“, „Voller USB-Strom“ und „Kernel für Wine und Steam“ sind jetzt normale Schalter. Darunter steht, was gerade gilt und ob eine Änderung noch einen Neustart braucht

## 3.1.0

Feinschliff nach den ersten Stunden mit 3.0: Tasten reagieren zuverlässiger, die Leistungsseite ist neu, der Anmeldebildschirm passt zum Rest, und es gibt acht neue Hintergründe.

**Bedienung**

- **Berührungen gehen nicht mehr verloren:** Bisher zählte ein Tippen nicht, wenn der Finger dabei etwas verrutschte oder länger als 0,8 Sekunden liegen blieb. Jetzt darf er das. Außerdem reichen die Tasten der Leiste links bis an den Rand, ohne Lücken dazwischen, und die runden Tasten oben haben mehr Umfeld
- Wie genau dein Touchscreen trifft, zeigt der Selbsttest unter System, Diagnose
- Die Filter unter „Installiert“ sind kürzer, die Suche öffnet sich über die Lupe. Nichts wird mehr abgeschnitten

**Leistung**

- **Eigene Werte direkt einstellen:** Prozessor, Spannung und Grafik als Regler auf der Seite. Die Spannung folgt dem Takt, bis du sie selbst verstellst. Die festen Stufen sind weg
- Neue Werte laufen wie immer erst einen Start lang zur Probe
- „Limit suchen“ und „Stresstest“ stehen oben, die Messung heißt jetzt „Benchmark“

**Aussehen**

- **Anmeldebildschirm** neu: große Uhr, Glasfläche, dein Hintergrund und deine Farbe. Abschalten unter Einstellungen, Aussehen
- **Acht neue Hintergründe:** Glas, Seide, Fjord, Ringplanet, Regen, Wald, Über den Wolken und Papierhügel. Die Auswahl zeigt jetzt zwei Reihen
- **Programmkacheln aus Glas** in der Farbe ihres Symbols, ebenso im Katalog, bei Spielen ohne Bild und auf der Übersicht der Arbeitsflächen
- **Ladebild:** Die Farbe kommt vom Symbol des Programms, vorher wurde sie aus seinem Namen berechnet
- **Bildschirmschoner:** Uhren auf Glas über dem weichgezeichneten Hintergrund. Wer es dunkel mag, stellt „Hinter der Uhr“ auf Schwarz

**Lokale KI**

- **Bluetooth-Lautsprecher mit Mikrofon:** Vor der Antwort schließt die KI das Mikrofon und schaltet den Lautsprecher auf volle Musikqualität zurück. Bisher klang sie dort wie ein Telefon. Die Antwort kommt dafür etwa eine Sekunde später. Unter Lokale KI, Sprechen lässt sich das auf „Schnell“ stellen

**Projekte**

- Die Seite erklärt jetzt, wofür sie da ist, und lässt sich ausblenden. „Pull“ und „Push“ heißen „Abholen“ und „Hochladen“

**Behoben**

- Eine gelöschte Warnung zu niedriger Spannung verschwindet jetzt auch auf der Startseite, unter Strom, Monitor und Leistung. Sie kommt erst wieder, wenn die Spannung erneut einbricht

## 3.0.0

Eine neue Oberfläche. Jede Seite ist neu gezeichnet: Der Hintergrund scheint überall durch, die Bereiche stehen am linken Rand, die Schrift ist größer.

**Aussehen**

- **Hintergrund auf allen Seiten:** Er liegt weich gezeichnet hinter allem, auch eigene Bilder. Darauf liegen halb durchsichtige Flächen mit größeren Rundungen
- **Farbe aus dem Bild:** Die Akzentfarbe passt sich dem Hintergrund an, zum Beispiel Orange auf See und Türkis unter Nordlichtern. Alle acht Farben gibt es weiterhin unter Einstellungen, Aussehen
- **Flächen:** „Glas“ oder „Deckend“, falls dir das ruhiger lieber ist oder etwas ruckelt
- Größere Schrift, größere Tasten, mehr Platz: Die Fußzeile mit den Tasten erscheint nur noch, wenn du die Tastatur benutzt

**Aufbau**

- **Leiste links** statt Reiter oben: Start, Spiele, Programme, Dateien, System, Einstellungen. Der Punkt unten ist die lokale KI, halten spricht sofort
- **System** beginnt mit einer Übersicht: Temperatur mit Verlauf, Speicher, Lüfter, Netzwerk, Diagnose, Strom, Updates und mehr. Jede Kachel führt zu ihrer Seite. Alles aus „Tuning“ liegt jetzt hier
- **Projekte** (früher „Code“) gehören zu den Programmen
- **Schnellmenü:** neu mit großen Reglern, links die offenen Programme. Es öffnet sich über die Anzeige rechts oben, vom Rand oder mit Super + A. Die Uhrzeit öffnet den Tag
- **Spiele:** ein großes Bild des gewählten Spiels, daneben die Bibliothek zum Wischen
- **Lokale KI:** großer Knopf zum Sprechen, Vorschläge zum Antippen, eine Welle zeigt Zuhören und Sprechen
- Startseite, Einstellungen, Ersteinrichtung, Anmeldung und die Übersicht der Arbeitsflächen im selben Stil, ebenso Bildschirmtastatur, Mitteilungen und Lautstärke über anderen Programmen

**Bewegung**

- Kacheln der System-Übersicht wachsen zu ihrer Seite auf und schrumpfen beim Zurückgehen wieder zusammen (Stufe „Lebendig“)

**Behoben**

- Bilder mit runden Ecken waren auf großen Bildschirmen abgeschnitten
- Lange Zeilen brechen um, statt abgeschnitten zu werden

## 2.3.0

Die lokale KI spricht lauter, mit elf Stimmen zur Auswahl, und zeigt immer, was sie gerade tut. KI und Prüfungen sind klar getrennt.

**Lokale KI** (früher „Auf dem Deck“)

- **Lauter:** Gesprochene Antworten sind deutlich lauter als bisher. Unter „Sprechen“ gibt es die Stufen Leise, Normal und Laut
- **Bluetooth-Lautsprecher mit Mikrofon** haben beim Zuhören eine eigene Lautstärke. Sie übernehmen jetzt die eingestellte
- **Zehn weitere Stimmen** für Deutsch und Englisch, fünf Frauen und fünf Männer. Antippen spielt eine Hörprobe. Einmal laden, 129 MB
- **Statuszeile** über dem Eingabefeld: schläft, lädt das Modell (mit Restzeit), öffnet das Mikrofon, hört zu, versteht, denkt nach, antwortet oder spricht. Jeder Schritt hat eigene Worte und eine eigene Farbe
- **Rechte:** Was die lokale KI und Claude dürfen, steht jetzt bei der KI

**System, Diagnose** (neu)

- Befunde und Selbsttest sind eine Seite. Beides sind feste Prüfregeln, keine KI
- **Befunde löschen:** einzeln oder alle. Sie kommen nur wieder, wenn es erneut passiert. Ausblenden gibt es weiterhin für alles, was du schon weißt
- Eine Meldung über Hitze sagt, ob das Deck inzwischen wieder kühl ist
- Die Prüfung läuft alle 30 Minuten und nach jeder Warnung von selbst, ein Punkt am Reiter „System“ zeigt Befunde an

**Behoben**

- Die Zeile „SSD“ auf der Startseite zeigte keinen freien Platz, und die KI kannte ihn nicht

## 2.2.0

Der Fernzugriff im Browser bekommt mehr Auflösungen.

**Fernzugriff**

- Der Knopf **HD** unter dem Bild öffnet die Auswahl: 1536 × 900, 2048 × 1200 und 2458 × 1440 zeichnen Schrift und Symbole schärfer. Der Touchscreen des Decks zeigt dasselbe Bild in seiner Auflösung
- **Ganzer Monitor** füllt deinen Bildschirm in voller Auflösung, zum Beispiel 3440 × 1440, mit mehr Platz für Fenster. Der Touchscreen ist solange aus und geht wieder an, wenn du die Seite schließt
- Der Browser merkt sich die Auflösung. „Ganzer Monitor“ gilt nur, bis du den Tab schließt

**Behoben**

- Die Bildschirmaufnahme startete nicht, wenn ein zweiter Bildschirm angeschlossen war
- Pi-Deck füllt den Bildschirm wieder ganz, wenn ein Fernseher oder Monitor abgezogen wurde

## 2.1.0

Die KI auf dem Deck lernt dazu: Gedächtnis, viele neue Befehle und eine Startseite, die mehr erzählt.

**Assistent, Auf dem Deck**

- **Gedächtnis:** „Merk dir, dass ich am Freitag zum Zahnarzt muss“, „Was weißt du über mich?“, „Vergiss das mit dem Zahnarzt“. Alles steht in einer Liste, in der du einzeln löschst. Es bleibt auf dem Deck, Passwörter und PINs merkt es sich nicht
- **Allgemeine Fragen:** Wissen, Ideen, Texte und Rezepte, ohne immer auf das Deck zu kommen. Rechenaufgaben löst es exakt
- **Nachschlagen:** Auf Wunsch schlägt es in der Wikipedia nach. Nur der Suchbegriff verlässt das Deck, ab Werk ist es aus
- **Neue Befehle:** WLAN, Bluetooth, Nachtlicht, „Nicht stören“, Leiste, Tunnel und helles oder dunkles Design schalten, Lautsprecher verbinden, Wecker stellen, Timer abfragen und stoppen, Fenster wechseln und nebeneinander stellen, Bildschirm aufnehmen, Ordner öffnen, im Internet oder auf YouTube suchen, Mitteilungen vorlesen, Wetter an jedem Tag der Woche
- Mehrere Aufträge auf einmal: „Mach lauter und öffne Steam“
- „Was kann ich sagen?“ zeigt alle Befehle zum Antippen
- „Danke“ oder „Stopp“ beendet das Gespräch, „Wie bitte?“ wiederholt die letzte Antwort
- Du legst fest, wie lange das Modell im RAM bleibt: 10 Minuten, eine Stunde oder immer

**Startseite**

- Die Karte rechts zeigt bis zu drei Zeilen mehr: ob die KI wach ist und wie viel RAM sie belegt, Musik, Timer und Wecker, Controller mit Akku, Befunde und Updates, Netzwerk, Arbeitsspeicher, SSD, Verbrauch oder Bluetooth. Antippen führt direkt hin
- Welche Zeilen das sind, wählst du unter Einstellungen, Startseite

**Behoben**

- Die Spracheingabe brach mit „expected string or bytes-like object“ ab, sobald Spiele in der Bibliothek waren
- Spiele lassen sich mit der KI starten: „Starte“ und der Name des Spiels
- Fragen mit „Temperatur“ beantwortete das Deck immer mit seinem eigenen Messwert

## 2.0.1

Die KI versteht dich auch mit einem sehr leisen Mikrofon.

**Mikrofon und Sprechen**

- Leise Mikrofone, vor allem in Bluetooth-Lautsprechern, verstärkt das Deck für die KI von selbst. Bisher bemerkte es dann oft gar nicht, dass jemand spricht
- Der Mikrofon-Test zeigt, wie laut du ankommst. Zu leise? „Lauter stellen“ dreht das Mikrofon mit einem Tipp passend auf, der Regler geht dafür jetzt über 100 % hinaus
- Beim Anhören ist die Aufnahme immer laut genug
- „Hey Deck“ wird deutlich zuverlässiger erkannt
- Die KI kennt Namen wie WLAN, Bluetooth und die deiner Programme und verhört sich seltener
- „Ich höre zu“ erscheint erst, wenn das Mikrofon wirklich offen ist. Ein Bluetooth-Lautsprecher braucht dafür einen Moment

**Sprache der KI**

- Unabhängig von der Sprache von Pi-Deck: welche Sprache du sprichst und in welcher die KI antwortet. Zu finden unter Assistent, „Auf dem Deck“, Regler unten links, „Sprechen“
- Legst du deine Sprache fest, versteht sie mehr

**Behoben**

- Fragt das Deck nach dem Passwort, während noch ein anderes Fenster offen ist, reagieren die Knöpfe wieder auf Berührung. Das betraf „Installieren“ nach einem Update

## 2.0.0

Das Deck bekommt einen Assistenten, der auf ihm selbst läuft. Du kannst mit ihm sprechen.

**Assistent, Auf dem Deck** (neben Claude)

- Ein Sprachmodell ohne Konto und ohne Internet. Zur Wahl stehen Gemma 4 E2B (empfohlen), LFM2.5 1.2B (flott) und Gemma 4 E4B (gründlich). Geladen wird erst, was du auswählst
- Es kennt Messwerte, Wetter und deine Programme und bedient das Deck: „Gibt es Probleme?“, „Installier VLC“, „Stell den Lüfter leiser“. Änderungen am System gibst du wie bei Claude am Bildschirm frei
- Einfache Aufträge wie „Lauter“, „Öffne Steam“ oder „Timer auf zehn Minuten“ versteht es sofort
- Sprechen und zuhören: mit dem Mikrofon-Knopf, mit Super und S oder über die Kachel „Sprechen“. Auf Wunsch hört das Deck auf „Hey Deck“ oder „Computer“. Antworten liest es vor
- Das Mikrofon eines Bluetooth-Lautsprechers geht nur im Telefon-Modus. Solange das Deck zuhört, klingt der Lautsprecher deshalb schlechter, ein USB-Mikrofon hat das Problem nicht

**Animationen**

- Drei Stufen unter Einstellungen, Aussehen: Aus, Ruhig, Lebendig
- Lebendig heißt: Karten kommen nacheinander herein, Programme öffnen sich aus der Stelle, die du berührst, Kacheln im Schnellmenü federn, Hell und Dunkel blenden ineinander. Beim Start ziehen die beiden Striche aus dem Logo den Bildschirm auf

**Befunde und Selbsttest**

- Acht neue Befunde: hart ausgegangen statt heruntergefahren, Neustart nach neuem Kernel fällig, lange keine Updates, schwaches WLAN, alter Bootloader, SSD zu langsam angebunden, SSD wird nie aufgeräumt, Laufwerk nur noch lesbar
- Der Selbsttest prüft jetzt auch den Takt unter Volllast, Mikrofon, Controller und den Assistenten auf dem Deck

**Behoben**

- „Die KI darf“ zeigt eine neue Stufe sofort an
- Bricht ein Download bei der Installation ab, versucht es das Skript noch zweimal

## 1.10.0

Der neue Steam Controller und eine Leistungsseite, die zeigt, was wirklich ankommt.

**Steam Controller (2026)**

- Kernel vor 7.3 kennen ihn nur als Maus. Pi-Deck liest ihn jetzt selbst und gibt allen Programmen einen vollwertigen Controller, mit Kabel, über Bluetooth und über den Empfänger
- Das rechte Pad bewegt den Zeiger, das linke scrollt, Drücken klickt. ••• zeigt die Bildschirmtastatur, die Steam-Taste führt zu Pi-Deck
- Die vier Tasten auf der Rückseite lassen sich pro Programm belegen, Spiele können ihn vibrieren lassen, der Akkustand steht in den Einstellungen
- Läuft Steam, hält sich Pi-Deck heraus

**Tuning, Leistung** (früher „Takt“)

- Fünf Stufen zum Antippen statt leerer Balken: Normal, Schnell, Sehr schnell, Maximum und eigene Werte
- „Messen“ zählt den Takt wirklich, auch unter Volllast, und misst Rechenleistung, RAM und SSD. Daneben steht, was es gegenüber dem Standardtakt bringt
- Rechts laufen Takt, Auslastung, Temperatur und Drosselung live mit
- Nach einem Probestart führt die Seite durch Prüfen und Behalten. Limit suchen und Stresstest liegen unter „Eigene“
- In der Kommandozeile: `pideckctl bench`

## 1.9.3

Ton über Bluetooth und Controller, die man wiedererkennt.

**Ton**

- Der Regler unter Einstellungen, Ton zeigt und ändert jetzt dieselbe Lautstärke wie das Schnellmenü. Bei Bluetooth-Lautsprechern sprang er bisher zurück
- Nach dem Start ruft das Deck den Lautsprecher oder Kopfhörer vom letzten Mal selbst, einige Minuten lang. Wer ihn von Hand trennt, hat Ruhe, bis er ihn wieder verbindet
- Neu: „Mikrofon testen“ nimmt fünf Sekunden auf, zeigt den Pegel und spielt die Aufnahme ab. Das geht auch mit dem Mikrofon in einem Bluetooth-Lautsprecher, der dabei kurz wie ein Telefon klingt

**Controller**

- Das Bild zeigt Form und Beschriftung passend zum verbundenen Gerät: Xbox, PlayStation, Nintendo oder Steam
- Einstellungen, Controller zeigt dieses Bild bei jedem verbundenen Controller

## 1.9.2

Wessen Arbeit in Pi-Deck steckt.

- Einstellungen, Über: „Lizenzen und Credits“ zeigt alle mitgelieferten Teile mit dem vollen Text ihrer Lizenz, auch ohne Internet
- Pi-Deck Companion steht jetzt unter der MIT-Lizenz
- Dateien: Wird ein Ordner neu gelesen, während du darin stehst, bleibt die Auswahl in der Liste

## 1.9.1

Das Projekt heißt auf GitHub bald **Pi-Deck Companion**.

- Updates kommen unter dem alten und dem neuen Namen an. Installiere diese Version, bevor das Projekt umbenannt wird, ältere finden danach keine Updates mehr
- Paket, Dienst, Ordner und Einstellungen heißen weiter wie bisher

## 1.9.0

Wenn das Deck Pause hat.

**Sperren und Ruhe** (Einstellungen)

- Der Sperrbildschirm bekommt auf Wunsch ein eigenes Bild, unabhängig von der Startseite
- Fünf Uhren für den dunklen Bildschirm: Ziffern, Klappuhr, Zeiger, in Worten oder mit Wetter, Temperatur und Lüfter. Farbe und Helligkeit sind einstellbar, Rot blendet nachts am wenigsten
- Abdunkeln, Ausschalten und Sperren stehen jetzt an einer Stelle

**Netzwerk**

- Benutzt ein anderes Gerät kurz dieselbe IP-Adresse, etwa ein Sensor mit alten Daten, verlor das Deck den Weg ins eigene Netz: Internet ging, SSH und Fernzugriff nicht mehr. Jetzt behält es ihn. Das gilt ab der nächsten Verbindung, starte das Deck nach dem Update also einmal neu
- Ist der Weg schon weg, sagt Pi-Deck das und nennt die MAC des anderen Geräts
- Ein VPN-Tunnel ins eigene Netz lenkt die Antworten des Decks zu Hause nicht mehr um. Er merkt auch von selbst, dass er dort nicht gebraucht wird

**Behoben**

- Ausgeschaltetes Bluetooth bleibt nach einem Neustart aus

## 1.8.1

**Behoben**

- Fernzugriff: Reagierte das Programm, das den Bildschirm überträgt, nicht mehr, kam niemand mehr herein. Jetzt fragt Pi-Deck es ständig nach einem Lebenszeichen, startet es bei Bedarf neu, und der Browser verbindet sich von selbst wieder
- Die Seite im Browser neu zu laden, beginnt die Übertragung ganz von vorn
- Ein Computer, der ohne Abschied aus dem Netz verschwindet, zum Beispiel weil er schläft, hält keinen Platz mehr besetzt
- Fernzugriff sagt jetzt, wenn ein VPN-Tunnel auf dem Deck die Antworten ins eigene Netz umlenkt

**Neu**

- Einstellungen, Über: die aktuelle IP-Adresse und das WLAN. „IP“ in der Suche führt auch dorthin

## 1.8.0

Dateien, die man sieht.

- Bilder und Videos haben im Dateimanager eine Vorschau. Andere Programme nutzen dieselben Vorschaubilder
- Ein Knopf oben rechts wechselt zwischen Liste und Kacheln
- Im Menü eines Bildes: zuschneiden und zeichnen, das Original bleibt, oder als Hintergrund nehmen
- Wer einen Ordner öffnet, ist gleich bei der ersten Datei statt beim Pfeil nach oben

**Behoben**

- Nach „Pakete installieren“ im Fenster „Was ist neu“ verschwindet der Hinweis von selbst
- Im hellen Aussehen hatte die Ersteinrichtung dunkle Flecken neben dem Bild
- Mikrofone haben ein eigenes Symbol
- Tasten direkt hintereinander, etwa Super und gleich danach Super + A, gehen nicht mehr verloren
- Zusammengesetzte Emojis wie ❤️‍🔥 erscheinen in der Auswahl als eines, und bei „Herz“ kommen zuerst die Herzen

## 1.7.0

Eine Suche, die mehr weiß.

- Die Suche rechnet Einheiten um: 5 Zoll in cm, 72 F in C, 1 TB in GiB oder 100 km/h in mph. Auch 255 in hex und 0x1F
- Zuletzt benutzte Dateien stehen in der Suche und unter Dateien bei den Orten, egal mit welchem Programm sie offen waren. Abschalten lässt sich das unter Tastatur und Maus
- Texte in der Zwischenablage lassen sich anheften, zum Beispiel deine Adresse. Sie bleiben nach dem Abmelden

**Behoben**

- Die Tastenliste und die Projektseite sitzen wieder richtig. Auf Englisch stimmen Einzahl und Mehrzahl

## 1.6.0

Kleine Dinge, die man jeden Tag braucht.

**Emojis und Zeichen** mit Super und Punkt

- Fast 2000 Emojis und Zeichen wie €, ß, → oder ½, zu finden über ihren Namen auf Deutsch und Englisch
- Eingabe setzt das Zeichen direkt in das Programm. Was in der Zwischenablage war, bleibt dort

**Bildschirmfotos bearbeiten**

- Super, Umschalt und P öffnet das Foto gleich zum Zuschneiden, Zeichnen, Markieren und Verpixeln
- „Fertig“ speichert es und legt es in die Zwischenablage. Von dort lässt es sich als Bild einfügen
- Nach einem normalen Foto führen Knöpfe in der Mitteilung zum Bearbeiten und aufs Handy

**Weiter, wo du warst**

- Auf Wunsch öffnet Pi-Deck nach dem Einschalten die Programme vom letzten Mal wieder, jedes auf seiner Arbeitsfläche (Einstellungen, Programme)

**Nach einem Update**

- „Was ist neu“ bietet Pakete an, die neue Funktionen brauchen und noch fehlen

**Behoben**

- Beim Tippen vom Handy oder Browser aus konnte der erste Buchstabe verloren gehen
- Wer sich ab- und gleich wieder anmeldete, konnte Pi-Deck doppelt bekommen
- Neue Tastenkürzel gelten nach einem Update sofort und nicht erst nach dem Abmelden

## 1.5.0

Mehr Überblick, wenn Programme laufen.

**Leiste** (Einstellungen, Anzeige, oder als Kachel im Schnellmenü)

- Eine schmale Leiste über Programmen zeigt Arbeitsflächen, Fenstertitel, WLAN, Messwert und Uhrzeit, dazu neue Mitteilungen, Timer und laufende Aufnahmen
- Tippen auf eine Zahl wechselt die Fläche, auf die Uhr öffnet den Tag, auf alles andere das Schnellmenü
- Oben oder unten. Spiele im Vollbild haben weiter den ganzen Bildschirm

**Kleines Fenster**

- Super und Pfeil nach unten legt ein Programm klein in eine Ecke, über alle anderen und auf jeder Fläche. Noch einmal drücken führt durch die Ecken, danach ist es wieder groß
- Im Schnellmenü geht das mit dem Finger. Braucht Pi-Deck den Platz für ein Menü, macht es solange Platz

**Lupe**

- Super mit Plus und Minus vergrößert den ganzen Bildschirm, Super und 0 schaltet sie ein und aus

**Behoben**

- Nach dem Schließen eines Menüs kam manchmal Pi-Deck statt des Programms nach vorn
- Schlägt eine Installation von Flathub fehl, steht jetzt der Grund da
- Auf der Seite Prozesse lag der Schalter für CPU und RAM auf dem Reiter Updates. Jetzt sortiert ein Tippen auf die Spalte
- Die Tastenliste passt wieder in ihr Fenster, abgeschnittene Texte sind kürzer

## 1.4.0

Ordnung für viele Programme.

**Arbeitsflächen**

- Programme liegen auf bis zu sechs Flächen, zu sehen ist immer eine. Zwei nebeneinander bleiben zusammen
- Super und Tab zeigt alle Flächen mit den Bildern ihrer Fenster. Ziehe ein Fenster dahin, wo es hingehört, oder drücke die Zahl der Fläche
- Strg, Alt und die Pfeile links und rechts wechseln die Fläche, mit Umschalt kommt das Programm mit
- Am Griff nach oben oder unten wischen wechselt auch
- Hinter der letzten Fläche ist immer eine neue frei, leere verschwinden von selbst
- Wer ein Programm über Suche, Startseite oder Alt und Tab wählt, landet auf dessen Fläche
- Das Schnellmenü sagt, wo ein Programm liegt, und führt zur Übersicht

Super und Tab öffnete bisher das Schnellmenü, das liegt weiter auf Super und A.

## 1.3.0

Alle Programme an einem Ort.

**Entdecken** (Programme, Entdecken)

- Durchsucht alles aus Debian und Flathub, auf Deutsch und während du tippst. Was es an beiden Stellen gibt, steht nur einmal da
- Neun Bereiche von Spiele bis Werkzeuge, dazu was gerade gefragt, viel installiert oder neu ist
- Zu jedem Programm Bilder, Beschreibung, Version, Größe mit allem, was dazugehört, und die Lizenz. Bei zwei Quellen wählst du
- Installieren braucht nur noch einen Tipp. Danach heißt der Knopf „Öffnen“
- Der Verlauf nimmt auch diese Programme wieder zurück
- Werkzeuge ohne eigene Beschreibung, etwa fürs Terminal, stehen unter „Weitere Pakete“
- Die Schnellsuche bietet für jedes Wort die Suche unter allen Programmen an

Gezeigt wird nur, was auf dem Raspberry Pi läuft. Würde ein Programm andere verdrängen, installiert das Deck es nicht.

## 1.2.0

Das Deck im Browser und in der Hand.

**Fernzugriff** (System, Fernzugriff)

- Den Bildschirm des Decks siehst und bedienst du im Browser eines Computers. Dort muss nichts installiert werden, alles läuft auf dem Deck
- Ein Handy wird zu Touchpad, Tastatur und Controller. Kamera auf den Code halten genügt. Medien, Lautstärke und Suche sind auch dabei
- Text und Zwischenablage gehen in beide Richtungen, mit Umlauten und Emoji
- Neue Geräte brauchen einmal den Code vom Deck. Du kannst sie dir merken lassen und jederzeit wieder vergessen
- Die Verbindung ist verschlüsselt und nur aus dem eigenen Netz oder durch deinen Tunnel möglich. Weil das Zertifikat vom Deck selbst stammt, warnt der Browser beim ersten Mal
- Solange jemand zuschaut, steht das auf dem Bildschirm

## 1.1.0

Installationen, die wirklich fertig werden.

**Pakete**

- Behoben: Pakete, deren Einrichtung etwas ausgibt, blieben über Pi-Deck halb fertig, zum Beispiel `man-db` und VLC. Danach verweigerte apt alles Weitere. Schuld war der Kanal, über den Pi-Deck den Fortschritt liest
- Während ein Programm installiert wird, lässt sich das Deck nicht mehr mittendrin ausschalten. Es bietet an, danach von selbst auszugehen oder neu zu starten
- Ist noch etwas halb fertig oder wurde etwas unterbrochen, zum Beispiel ohne Strom, bringt das Deck es nach dem nächsten Start von selbst zu Ende. Reicht das nicht, bietet Pi-Deck die Reparatur an, statt eine Meldung von apt zu zeigen
- Fehler von apt nennen jetzt die Pakete, um die es geht

**Takt und SSD**

- „Balance“ nutzt jetzt den Takt, den du eingestellt hast, sobald es etwas zu tun gibt. Bisher ging nur „Turbo“ über 2,4 GHz
- PCIe für die SSD stellst du unter Tuning, Takt auf Gen 2 oder Gen 3. Ohne Zutun gilt Gen 2, und Pi-Deck empfiehlt Gen 3 nicht mehr von sich aus

**Einrichten**

- Die Ersteinrichtung stellt das System auf Wunsch gleich mit auf ein Handheld ein
- Die Uhrzeit aus dem Internet ist ein eigener Schalter unter Optimieren
- „Beim Start auf das Netzwerk warten“ steht dort nur noch einmal
- Die Fragen des Installationsskripts sind zu sehen und kommen vor der langen Installation
- Der Selbsttest prüft die Uhrzeit richtig, bisher war sie immer „unklar“. Sein Bericht nennt den höchsten Takt und worum es bei einem Befund geht

## 1.0.0

Ein Handheld von Grund auf. Dafür reicht jetzt Raspberry Pi OS Lite.

**Neu aufsetzen**

- Das Installationsskript holt auf Raspberry Pi OS Lite alles, was ein Rechner für jeden Tag braucht: Ton, Bluetooth, Kamera, USB-Laufwerke, Netzfreigaben, Browser, Editoren, Dateimanager und mehr
- Die Ersteinrichtung fragt nach dem Land und stellt danach Uhr, Sprache, Tastatur und WLAN ein. Alles davon steht auch in den Einstellungen unter Gerät und lässt sich im Verlauf zurücknehmen
- Eine Sicherung merkt sich deine Programme. Nach dem Einspielen holt Pi-Deck die fehlenden auf Wunsch wieder. In der Ersteinrichtung führt „Es gibt eine Sicherung“ dorthin
- Was noch auf seine Installation wartet, geht nach einem Neustart weiter

**Controller**

- Jede Taste lässt sich ändern: in andere Tasten, Tastatur, Maus oder Kombinationen, für alle Spiele oder nur für ein Programm (Einstellungen, Controller)
- In Programmen, die keine Spiele sind, ist der Controller eine Maus
- „Testen“ zeigt, was gerade gedrückt ist. Für Controller von Nintendo lassen sich Bestätigen und Zurück tauschen

**Bluetooth**

- Verbindest du Kopfhörer oder einen Lautsprecher, kommt der Ton von selbst von dort
- Geräte melden sich mit ihrem Akkustand, auch wenn er fast leer ist. Verschwindet ein Controller mitten im Spiel, sagt das Deck Bescheid

**Windows-Programme und Steam**

- Wine mit einem Übersetzer für Intel-Programme steht im Katalog unter Werkzeuge. .exe und .msi öffnest du dann direkt in den Dateien, unter Programme gibt es eine Seite „Windows“
- Steam für ARM steht im Katalog unter Spiele. Es ist eine Beta von Valve und eignet sich nur für leichte Spiele
- Beide brauchen den Kernel mit 4K-Seiten. Pi-Deck bietet ihn nach der Installation als Probestart an

## 0.36.0

Was dir an 0.35 aufgefallen ist.

- Austausch mit dem Handy: Pi-Deck sagt jetzt, warum niemand auf die Seite kommt. Eine Firewall (firewalld oder ufw) lässt sich mit einem Druck für genau diesen Port öffnen und über den Verlauf wieder schließen. Lenkt ein WireGuard-Tunnel die Antworten um, steht das auch da
- Browser, die zuerst verschlüsselt anklopfen, bekommen sofort eine Absage und öffnen die Seite dann normal, statt zu warten
- Der Selbsttest prüft, ob das Handy das Deck erreichen kann
- Beim Einrichten des Wetters liegen die Fenster nicht mehr hinter der Tagesansicht, und während der Suche steht da, dass gesucht wird
- Der Ort fürs Wetter lässt sich ändern: Stift neben dem Ort in der Tagesansicht oder Einstellungen, Gerät
- Dolphin und andere KDE-Programme kennen in der Pi-Deck-Sitzung wieder alle Programme zum Öffnen einer Datei, auch das in den Einstellungen gewählte

## 0.35.0

Schneller zwischen Programmen wechseln.

- Den Griff am Rand gedrückt halten führt direkt zum vorigen Programm, noch einmal halten wieder zurück. Der Griff leuchtet auf, sobald du ihn triffst
- Zwei Programme nebeneinander müssen sich den Bildschirm nicht mehr gleich teilen: 40 zu 60, 50 zu 50 oder 60 zu 40, im Schnellmenü oder mit mehrmals Super + ← oder →
- Nach dem Anordnen bleibt das Programm aktiv, in dem du warst
- Ein langer Druck öffnet jetzt auch auf der Startseite das ganze Menü: neben ein anderes Programm öffnen, anheften, schließen, deinstallieren. Bei Spielen führt es zur Bibliothek
- Das Terminal foot steht nur noch einmal in der Liste und heißt Terminal

## 0.34.0

Das Schnellmenü nach deinem Geschmack.

- Die Kacheln im Schnellmenü lassen sich aussuchen und ordnen: Einstellungen, Schnellmenü. Neu zur Wahl stehen Hell, Tunnel, Tag, Später aus, Sperren, Bildschirm aus, Dateien, Terminal und Handy
- Ein langer Druck auf eine Kachel führt jetzt fast überall zu den passenden Einstellungen
- „Alle schließen“ beendet offene Programme auf einmal. Was noch nicht gespeichert ist, fragt vorher nach
- Die Suche versteht „timer 10 pizza“, „timer 1:30“ und „wecker 7:15“ und findet Tagesansicht, Zwischenablage und Tastenübersicht
- Teilen sich zwei Programme den Bildschirm, zeigt jede Karte nur ihre Hälfte

## 0.33.0

Der Tag auf einen Blick.

- Antippen der Uhr oder Super + D öffnet eine Tagesansicht mit Kalender, Wetter, Timern und Wecker. Aus Programmen kommst du über die Uhr im Schnellmenü dorthin
- Mehrere Timer mit Namen, der nächste läuft oben neben der Uhr mit. Ist einer um, kommt Pi-Deck nach vorn und klingelt, danach geht es zurück ins Spiel oder Programm
- Wecker mit Wochentagen und Schlummern. Das Deck muss dafür an sein
- „Später ausschalten“ im Dialog des Power-Tasters: in 15 Minuten bis 2 Stunden. Eine Minute vorher sagt das Deck Bescheid
- Wetter für einen Ort deiner Wahl, mit den nächsten Tagen und der Regenwahrscheinlichkeit. Ohne Ort fragt Pi-Deck nichts ab. Die Daten kommen von open-meteo.com
- Die Karte rechts auf der Startseite zeigt auf Wunsch Tag und Wetter statt der Messwerte (Einstellungen, Startseite)
- Statt des abgedunkelten Bildschirms kann eine große Uhr stehen (Einstellungen, Anzeige)

## 0.32.0

Mit offenen Programmen arbeiten.

- Das Schnellmenü zeigt offene Programme als kleine Bilder, so wie du sie verlassen hast
- Zwei Programme nebeneinander: der Knopf auf der Karte, „Neben … öffnen“ beim langen Druck auf ein Programm oder Super + ← und →. Beide kommen zusammen wieder, Super + ↑ macht eines wieder groß
- Zwischenablage mit Gedächtnis: Super + V zeigt die letzten Texte und fügt den gewählten direkt ins Programm ein. Kopiertes bleibt auch, wenn das Programm geschlossen wird. Passwörter aus einem Passwortmanager werden nicht gemerkt, und beim Abmelden ist alles weg
- Super + 1 bis 9 startet, was auf der Startseite angeheftet ist. Super + A öffnet das Schnellmenü, Super + I die Einstellungen, Super + H zeigt alle Tasten
- Die Seite „Installiert“ hat eine Suche und Gruppen wie Internet, Bild und Ton oder zuletzt benutzt
- Andere Programme werden mit Pi-Deck hell oder dunkel, das Terminal bekommt gut lesbare Schrift und die Farben von Pi-Deck. Deine eigenen Einstellungen haben Vorrang
- Der Sperrbildschirm zeigt den Hintergrund deiner Startseite
- Wer Pi-Deck entfernt, wird nicht mehr automatisch in eine Sitzung geschickt, die es nicht mehr gibt

## 0.31.0

Pi-Deck braucht keinen Desktop mehr.

- Der Installationsbefehl erkennt, ob ein Desktop und ein Login-Manager da sind, und holt nur, was fehlt. Auf Raspberry Pi OS Lite richtet er alles ein: Anmeldebildschirm, Ton, Netzwerk und ein paar schlanke Programme (Browser, Bilder, Videos, PDF, Texte, Terminal). Mit Desktop kommt nur Pi-Deck dazu
- `--check` zeigt vorher, was passieren würde, `--minimal` lässt die Programme weg. Deinstallieren stellt den alten Zustand her
- Neue Ersteinrichtung: WLAN, Aussehen, Startseite, Programme und die Besonderheiten des Decks in wenigen Schritten. Sie lässt sich unter Einstellungen jederzeit wiederholen
- Programme installieren sich nacheinander. Du kannst mehrere auswählen und weitermachen, statt auf jedes zu warten
- Neue Gruppe „Alltag“ unter Entdecken: LibreOffice, Thunderbird, Notizen mit Stift, Taschenrechner, GIMP und mehr
- Auf Wunsch startet das Deck ohne Passwort (Einstellungen, Gerät)
- Acht Farben statt vier
- Das Readme ist jetzt kurz und auf Englisch

## 0.30.0

Das Deck prüft sich selbst.

- Neuer Selbsttest beim Assistenten, neben den Befunden. 33 Punkte in etwa zwei Minuten: Messwerte, Strom, Lüfter, SSD, Zurücknehmen, Dienste, Freigaben und mehr prüft das Deck allein. Danach fragt es dich nach Rand, Farben, Touch, Tasten, Ton und Kamera
- Am Ende steht ein Bericht unter Dokumente. Er lässt sich kopieren oder per QR-Code aufs Handy holen. Im Terminal macht `pideckctl selftest` dasselbe für alles, was keine Fragen braucht
- Neuer Befund „Pi-Deck könnte mehr“: Updates haben Pakete, die erst später dazukamen, nie nachinstalliert, etwa für Bildschirmaufnahme, Sperre und Kamera. „Beheben“ holt sie nach

Dazu habe ich den Code durchgesehen und Fehler behoben:

- Verschieben auf eine andere Platte oder das NAS ließ nach einer Unterbrechung die Originale stehen. Jetzt geht es genau dort weiter, wo es aufgehört hat, und legt auch keine zweite Kopie an
- Beim Verschieben auf eine andere Platte wird vorher geprüft, ob der Platz reicht
- Eine Sicherung stellt jetzt auch leere Ordner und Verknüpfungen ohne Ziel wieder her
- Verknüpfungen ohne Ziel lassen sich umbenennen und löschen
- „Einstellungen anpassen“ bei PPSSPP und RetroArch fand nach zweimaligem Anpassen nicht mehr zu deinen alten Werten zurück
- Die WLAN-Suche fand nach einem Neustart des Netzwerkdienstes nichts mehr
- Dauerte eine Aufgabe sehr lange, zeigte Pi-Deck kurz keine Verbindung zum Systemdienst
- Suche und Abfragen nehmen Tasten sofort an, vorher ging bei schnellem Tippen der erste Druck verloren
- Alte Update-Pakete werden gelöscht, nur das vorige bleibt

## 0.29.0

Das Deck entrümpeln.

- Neue Seite „Aufräumen“ unter Programme. „Kaum gebraucht“ schlägt vor, was auf einem Handheld meist nur Platz kostet, zum Beispiel LibreOffice, die KDE-Spiele oder die Mail-Programme. Daneben stehen alle Programme und Pakete, sortiert nach Größe
- Vor dem Entfernen siehst du, was mitgeht und wie viel frei wird. Was das Deck braucht, lässt sich nicht entfernen, und der Verlauf holt alles zurück
- Ein langer Druck auf ein Programm unter „Installiert“ führt zu Anheften und Deinstallieren
- Neue Seite „Dienste“ unter Tuning: was im Hintergrund läuft, wozu es da ist, wie viel RAM es braucht und wie lange es beim Start dauert. Aus beendet einen Dienst sofort und auf Dauer
- Fünf neue Schalter unter Optimieren: Ausschalten ohne langes Warten, Systemmeldungen über den Neustart aufheben, Installationsdateien gleich löschen, schneller installieren und keine Dateisuche von Plasma im Hintergrund
- Unter Entdecken gibt es jetzt Dienste: Sicherheitsupdates in der Nacht, das Deck als name.local, EarlyOOM, Fail2ban, Cockpit, Docker, Node Exporter und SMART
- Unter Speicher lassen sich auch Einstellungen längst entfernter Pakete löschen

## 0.28.0

Eine Kamera-App.

- „Kamera“ steht unter Programme und macht Fotos in voller Auflösung und Videos, mit Drehung in 90-Grad-Schritten, Spiegeln, Belichtung, Weißabgleich, Zoom und Selbstauslöser
- Deine Bilder liegen unter Bilder, Kamera und Videos, Kamera. In der App blätterst du sie durch und löschst sie in den Papierkorb
- Findet sie keine Kamera oder ist das Bild nur rot oder schwarz, sagt sie, woran es oft liegt

## 0.27.1

Schneller aus, ruhiger an.

- Ausschalten wartet nicht mehr 25 Sekunden auf Freigaben vom NAS. Pi-Deck trennt sie jetzt, bevor das WLAN weg ist
- Auf dem Anmeldebildschirm blitzt beim Start keine Tastatur mehr auf

## 0.27.0

Ein eigener Anmeldebildschirm.

- Der Bildschirm nach dem Abmelden sieht aus wie Pi-Deck: Uhr, Passwort, Wahl zwischen Pi-Deck und Desktop, Neustart und Ausschalten. Er hat eine eigene Bildschirmtastatur, falls die Rii nicht dran ist
- Einschalten unter Einstellungen, Aussehen, „Anmeldebildschirm von Pi-Deck“. Ausschalten bringt den von KDE zurück
- Es bleibt SDDM, nur mit eigenem Aussehen. Geht daran etwas kaputt, zeigt SDDM seinen eigenen einfachen Bildschirm, und die Anmeldung klappt trotzdem

## 0.26.0

Kräftigere Farben für blasse Bildschirme.

- Neue Seite „Farben des Bildschirms“ unter Einstellungen, Anzeige: Sättigung, Kontrast, Schwarzwert, Mitteltöne und Farbstich, mit Testbild und Vergleich. „Kräftig“ und „Sehr kräftig“ stellen alles auf einmal ein
- Der Pi 5 kann Farben erst mit einem neueren Kernel für alle Programme ändern (Raspberry Pi OS nach 6.18.65). Bis dahin gilt es nur in Pi-Deck selbst, danach von allein überall
- Pegel auf dem HDMI-Kabel wählbar: 0–255 oder 16–235. Passen Deck und Bildschirm da nicht zusammen, wirkt alles ausgewaschen
- Helligkeit auch für Bildschirme ohne eigenen Regler, im Schnellmenü und mit den Tasten. Dann wird das Bild selbst dunkler
- Das Nachtlicht ist ausgegraut, solange der Kernel es nicht kann. Bisher tat es auf dem Pi 5 so, als wäre es an
- Zurück führt von Unterseiten erst eine Ebene hoch

## 0.25.0

Es darf auch hell sein.

- Helles Aussehen: Papier statt Kohle, mit eigenen, kräftigeren Farben. Unter Einstellungen, Aussehen gibt es Dunkel, Hell und Nach Tageszeit, das von 7 bis 19 Uhr hell ist. In der Schnellsuche heißt es „Helles Aussehen“
- Sieben neue Hintergründe: Monument, Raster, Nachtschicht, Leuchtturm, Ballons, Bauplan und Antenne. Die letzten vier sind hell
- „Jeden Tag neu“ nimmt nur Bilder, die zum Aussehen passen. Auf hellen Bildern wird die Schrift dunkel und umgekehrt

## 0.24.0

Befunde, die du schon kennst.

- Das Auge neben einem Befund blendet ihn aus. Er zählt dann auch nicht mehr für den Punkt am Symbol und für den Assistenten. Wird es schlimmer, kommt er zurück
- „Ausgeblendet“ zeigt sie alle und holt sie wieder hervor. Im Terminal: `pideckctl check --hide 1` und `--show 1`

## 0.23.1

Kleinigkeiten.

- Nach einem Update steht im Protokoll keine falsche Meldung mehr über eine fehlende Freigabe
- Neue Bilder in der Beschreibung auf GitHub

## 0.23.0

Was ist neu.

- Nach einem Update zeigt Pi-Deck einmal, was sich seit der letzten Version geändert hat. Später steht es unter „System“, „Updates“

## 0.22.0

Spiele vom NAS.

- Freigaben, USB-Sticks und beliebige Ordner lassen sich in die Bibliothek aufnehmen, in den Einstellungen unter „Spiele“ oder in den Dateien unter „Mehr“
- Große Spiele holt Pi-Deck auf Wunsch aufs Deck, mit Fortschritt, und gibt sie später mit einem Tipp zurück. Spielzeit und Einstellungen wandern mit
- Ist das NAS nicht da, bleiben seine Spiele abgedunkelt sichtbar
- Neue Spiele in den Ordnern erscheinen gleich nach dem Kopieren
- Abmelden und Ausschalten warten nicht mehr auf ein NAS, das nicht antwortet

## 0.21.0

Ein NAS darf verschwinden.

- Bricht das WLAN beim Kopieren ab oder schläft das NAS ein, wartet Pi-Deck bis zu 15 Minuten und macht danach an derselben Stelle weiter
- Ein Ordner auf dem NAS kommt von selbst zurück, sobald es wieder antwortet. Bisher hieß es, es gäbe ihn nicht mehr
- Behoben: Hing das NAS, blieben auch Seiten leer, die nichts damit zu tun haben, zum Beispiel die Prozesse

## 0.20.0

Sperren.

- Super + L, das Ein/Aus-Menü und die Suche sperren das Deck. Zurück geht es mit dem Passwort und einer Tastatur
- Auf Wunsch sperrt es sich auch, wenn der Bildschirm ausgeht (Einstellungen, „Anzeige“)

## 0.19.0

Titelbilder.

- Holt auf Wunsch Titelbilder für die Spiele, von derselben Quelle wie RetroArch. Standardmäßig aus, denn der Server erfährt dabei die Namen deiner Spiele. Einschalten in den Einstellungen unter „Spiele“ oder bei einem Spiel ohne Bild
- Hohe Schachteln sind ganz zu sehen und nicht mehr beschnitten
- Behoben: Auf der Spieleseite lagen die Konsolen über „Touch-Tasten“
- Der Austausch mit dem Handy endet jetzt auch dann nach 15 Minuten, wenn ein Unbekannter anklopft, und eine veränderte Sicherung kann beim Zurückholen nichts außerhalb ihres Ordners anfassen

## 0.18.0

Unterwegs wie zu Hause.

- Tunnel mit WireGuard: Datei vom Router auf das Deck schicken oder einfügen, einschalten, und NAS und PC sind von überall erreichbar. Zu finden unter „System“, „VPN“
- Auf Wunsch geht der Tunnel in fremden Netzen von selbst an und zu Hause wieder aus
- Ein Schloss am Netzsymbol zeigt, dass alles durch den Tunnel geht. In der Suche schaltet „vpn“ ihn um
- Mit einem Tunnel zeigt Pi-Deck weiter das WLAN darunter und dessen Adresse

## 0.17.0

Spiele, die warten, und Emulatoren, die passen.

- Verlässt du ein Spiel, steht es still und braucht keine Leistung, bis du zurückkommst. Streaming läuft weiter. Abschaltbar in den Einstellungen unter „Spiele“
- Fehlt RetroArch der Kern für eine Konsole, holt Pi-Deck ihn auf Wunsch und startet danach das Spiel
- PPSSPP und RetroArch mit einem Schalter ans Deck anpassen: passende Auflösung, weiterspielen, wo du warst, und Spielstände, die alle 30 Sekunden gesichert werden. Beim Ausschalten kommen deine eigenen Einstellungen zurück
- Das Schnellmenü nennt das laufende Spiel beim Namen
- Was du gleich nach dem Anmelden startest, bleibt nicht mehr hinter Pi-Deck stehen

## 0.16.0

Startbild, Aufnahmen und Updates für alles.

- Eigenes Startbild vom Einschalten bis zur Oberfläche und beim Ausschalten, unter „Aussehen“ einschaltbar
- Bildschirm aufnehmen mit Ton: Super + R, im Schnellmenü lange auf „Bild“, oder über die Suche
- Updates des Systems schließen jetzt auch Programme von Flathub ein, also PPSSPP, RetroArch und Moonlight

## 0.15.0

Sicherung auf NAS oder USB-Stick.

- Sichert Spielstände und Emulatoren, Projekte, Dokumente und Bilder, auf Wunsch jeden Tag von selbst. Die Einstellungen von Pi-Deck sind immer dabei
- Jede Sicherung wird gleich gegengelesen und ist ein gewöhnliches Archiv, das jeder Rechner öffnet
- Zurückholen als Ganzes oder in Teilen. Was dabei ersetzt wird, bleibt in einem eigenen Ordner erhalten
- Die letzten zehn bleiben, dazu die erste aus jedem Monat
- Freigaben, die mit `sudo pideckctl` angelegt werden, gehören jetzt dem Nutzer am Deck

## 0.14.0

Vom Handy aufs Deck und zurück.

- Code auf dem Bildschirm mit der Kamera öffnen, Dateien auswählen, fertig. Das Handy braucht keine App, ein PC im selben Netz geht genauso
- Spiele landen im Ordner ihrer Konsole, Bilder bei den Bildern, Dokumente bei den Dokumenten
- Text vom Handy landet in der Zwischenablage des Decks, zum Beispiel lange Passwörter oder Befehle
- Andersherum: im Datei-Explorer unter „Mehr“ auf „Aufs Handy“
- Zu finden im Datei-Explorer unter „Mehr“ und über die Suche mit „handy“

## 0.13.0

Startseite mit Spielen, und der Bildschirm schläft von selbst.

- Zuletzt gespielte Spiele stehen auf der Startseite neben den Programmen, auch die vom PC. PSP-Spiele zeigen dort ihr eigenes großes Bild
- Bildschirm nach einer Weile ausschalten, auch wenn ein anderes Programm vorn ist. Videos, Berührungen und Controller halten ihn an
- Zwei Fenster nebeneinander mit Super + ← und Super + →, praktisch am großen Monitor
- Die Fensterliste hinter Alt + Tab hat jetzt die Farben von Pi-Deck

## 0.12.0

Optimieren: Schalter, die Raspberry Pi OS für ein Handheld einrichten.

- WLAN wach halten, damit Streaming und SSH schneller reagieren
- Mehr Speicher für Spiele: Unbenutztes wandert früher in den komprimierten Speicher
- Deine Programme zuerst: Updates und Dienste im Hintergrund warten, wenn der Prozessor ausgelastet ist
- Neustart von selbst, wenn das Deck hängt
- Cloud-Einrichtung und Dienste wie Drucken oder Mobilfunk-Modems beim Start weglassen
- Ein Knopf schaltet alles ein, was auf diesem Deck sinnvoll ist. Alles steht im Verlauf und lässt sich einzeln zurücknehmen
- Zeigt, ob das Deck ausgeschaltet noch Strom zieht, und wie sich das im Bootloader ändern lässt
- `pideckctl system tweak` zeigt und schaltet dasselbe

## 0.11.0

Streaming vom PC.

- Neue Seite unter „Spiele“: alle Programme und Spiele der mit Moonlight gekoppelten Rechner, mit Titelbild
- Schläft der PC, weckt ihn das Deck und verbindet, sobald er antwortet
- Auflösung (auch genau 1024 × 600), Bildrate, Bitrate und Bildformat einstellbar. HEVC entlastet den Pi 5, weil er es in Hardware dekodiert
- Zeigt, was auf dem PC gerade läuft, und kann es beenden
- Auch die Suche findet die Spiele vom PC

## 0.10.0

Code und Suche.

- Suche über alles mit Super + Leertaste oder der Lupe: Programme, offene Fenster, Spiele, Seiten, Einstellungen, Projekte und Dateien. Rechnet auch, und `> befehl` läuft im Terminal
- Bereich „Code“: findet Ordner mit Git von selbst und zeigt Branch, geänderte Dateien und was noch hochzuladen ist. Von dort in den Editor, ins Terminal, zu Claude Code oder lazygit, dazu Pull und Push
- Projekte von GitHub holen oder neu anlegen
- Angesteckte ESP32 und andere Boards erscheinen mit Namen, ein Tipp öffnet den seriellen Monitor
- Werkzeuge zum Coden unter „Entdecken“: VS Code, Geany, Thonny, Neovim, lazygit, GitHub CLI, picocom, esptool und tmux
- Neue Tasten: Super + E für Dateien, Super + C für Code, Super + T für ein Terminal
- Der Assistent ist jetzt das Zeichen oben rechts, ein Punkt zeigt offene Befunde

## 0.9.0

Spiele: Bibliothek, Touch-Tasten und Controller.

- Bibliothek aus Ordnern wie `Roms/PSP`. PSP-Spiele bringen Titel und Bild selbst mit, für andere zählt ein Bild mit gleichem Namen
- Startet PPSSPP, mGBA, RetroArch, Dolphin und andere, je nachdem, was installiert ist. Spielzeit und Favoriten merkt sich das Deck
- Eigenes Leistungsprofil pro Spiel, danach gilt wieder das vorige
- Touch-Tasten über dem Spiel, die für jedes Programm wie ein Controller aussehen, mit Editor für Lage, Größe, Deckkraft und Dauerfeuer. Je Konsole oder je Spiel
- Controller bedienen Pi-Deck: Steuerkreuz, A und B, Schultertasten für die Bereiche, die mittlere Taste öffnet überall das Schnellmenü

## 0.8.0

Dateien: ein eigener Datei-Explorer mit zwei Seiten.

- Kopieren und Verschieben im Hintergrund, mit Fortschritt, Tempo und Restzeit. Jede Kopie wird mit dem Original verglichen, bevor sie ihren Namen bekommt, und setzt nach einem Abbruch dort fort
- NAS: Freigaben (SMB) verbinden sich von selbst, sobald du hineinschaust. Ist das NAS weg, bleibt die Oberfläche flüssig
- Sticks und Karten öffnen sich beim Einstecken und lassen sich auswerfen
- Papierkorb mit Zurücklegen, Umbenennen, Zip packen und entpacken, Öffnen mit, Terminal im Ordner
- Alles auch mit Tastatur: F2, F5, F6, F7, Entf, Leertaste, Tab
- `pideckctl share` verbindet und trennt Freigaben

## 0.7.0

Geräte und Einstellungen, für die man bisher den Desktop brauchte.

- Bluetooth: Controller, Kopfhörer und Tastaturen koppeln, verbinden und vergessen, mit Akkustand
- Ton: Ausgang und Mikrofon wählen, Lautstärke je Gerät und je Programm
- Anzeige: Programme kleiner oder größer darstellen, Bild drehen, Auflösung, zweiter Bildschirm. Was nicht passt, geht nach 15 Sekunden von selbst zurück
- Tastatur und Maus: Belegung, Wiederholung, Zeigertempo, Scrollrichtung, Linkshänder
- Standardprogramme für Webseiten, Text, Bilder, Videos, Musik und PDF
- Programme, die mit Pi-Deck zusammen starten
- Neue Seite Speicher: Laufwerke, die größten Ordner und Aufräumen
- Einstellungen haben einen eigenen Platz oben rechts
- `pideckctl system clean` zeigt und löscht, was nur Platz kostet

## 0.6.0

Alles, was sonst der Desktop über Programmen zeigt.

- Mitteilungen: erscheinen über jedem Programm, stehen danach im Schnellmenü und lassen sich auf „Nicht stören“ stellen
- Neues Schnellmenü mit Symbolen, offenen Programmen, Mitteilungen und Steuerung für Musik und Filme
- Bildschirmtastatur mit Umlauten, Strg, Alt und Pfeiltasten (Super + K)
- Messwerte über Spielen: Takt, Wärme, Auslastung, Verbrauch und mehr, in der Ecke deiner Wahl (Super + O)
- Bildschirmfotos mit Druck, Super + P oder aus dem Schnellmenü
- Nachtlicht mit wärmeren Farben, auf Wunsch nur abends
- Tasten für Lautstärke und Helligkeit zeigen einen Balken

## 0.5.1

- Der Power-Taster fragt jetzt: Ausschalten, Neu starten, Abmelden oder Bildschirm aus. Was er tun soll, lässt sich einstellen
- Behoben: „Zur Startseite“ und das Wechseln zwischen Programmen führten mit dem Finger zurück ins letzte Programm
- Der Griff am Rand lässt sich anpassen: Breite, Länge, Höhe, Seite und ob er auf Tippen oder Wischen reagiert. Die Fläche ist beim Einstellen sichtbar
- Einstellungen mit Symbolen und mehr Platz
- Behoben: „Pi-Deck neu starten“ beendete in der eigenen Sitzung alles, statt nur die Oberfläche neu zu laden

## 0.5.0

Pi-Deck kann jetzt die ganze Oberfläche sein.

- Eigene Sitzung ohne Desktop: Programme öffnen sich direkt, der Desktop taucht nicht mehr auf. Einschalten unter System, Einstellungen, Gerät. Er bleibt installiert
- Offene Programme im Schnellmenü wechseln und schließen. Die Super-Taste oder der Griff am rechten Rand führt zurück zu Pi-Deck
- Passwortfragen erscheinen in Pi-Deck
- Startseite: sieben Hintergründe, eigene Bilder, Programme anheften, Reihenfolge und Karte wählbar
- Netzwerk: WLAN suchen, verbinden und vergessen
- Gerät: Name, Zeitzone, SSH und was nach dem Einschalten startet
- Updates für das ganze System
- Der Assistent kann auch diese Einstellungen vorschlagen
- Takt: eigene Zeilen in der `config.txt` sind jetzt der Ausgangspunkt, statt übergangen zu werden
- Behoben: Meldungen des Dienstes stehen mit der richtigen Dringlichkeit im Protokoll

## 0.4.1

- Behoben: Claude Code ließ sich nicht aus dem Katalog installieren, weil die Prüfung des Schlüssels abbrach
- Takt: Neben der Zahl steht jetzt, was nach dem Probestart gilt. Die Zahl selbst kommt direkt vom Kernel

## 0.4.0

Ein Assistent, der das Deck kennt, und viel mehr Einstellungen.

- Befunde: findet Unterspannung, Hitze, SSD-Fehler, ausgefallene Dienste und einen langsamen Start, meist mit „Beheben“ daneben. Ganz ohne KI
- Gespräch mit Claude: sieht Messwerte und Protokolle, erklärt und schlägt vor. Du entscheidest über jede Änderung und kannst sie zurücknehmen
- Hilfe vom Handy aus über eine Sitzung von Claude Code auf dem Deck
- Warnungen bei Hitze und Unterspannung, auch über einem Spiel
- Einstellungen in Gruppen, neu: Sprache, Wert neben der Uhr, erste Seite, Bildschirm abdunkeln, Mauszeiger ausblenden, Hitzewarnung, Suche nach Updates
- Claude Code im Katalog
- Behoben: Knöpfe unter einem Dialog oder dem Schnellmenü reagierten auf Berührungen

## 0.3.0

Flüssiger, schneller zu erreichen und mit Übertakten.

- Übergänge zwischen den Seiten, ein Auswahlrahmen, der mitgleitet, und ein Schnellmenü, das am Finger hängt
- Schnellmenü mit Lautstärke, Helligkeit, WLAN und Bluetooth
- Takt: CPU, GPU und Spannung einstellen. Neue Werte gelten erst nur für einen Start, danach entscheidest du
- Auto-Tuner sucht das höchste stabile Limit und macht nach einem Absturz von selbst weiter
- Belastungstest, der auch Rechenfehler findet
- Entdecken: Emulatoren, Browser, Medien, Werkzeuge und Desktops installieren und wieder entfernen
- Prozesse ansehen und beenden
- Einstellungen: weniger Bewegung, Bildrate anzeigen, Start mit dem System
- `install.sh` installiert, aktualisiert und entfernt Pi-Deck

## 0.2.0

Die Oberfläche ist da.

- Start mit deinen installierten Programmen, Zustand und Profil
- Lüfterkurve zum Ziehen, auch mit den Pfeiltasten
- Strom: Verbrauch, Spannung und Laufzeit an der Powerbank
- Monitor für Kerne, GPU, RAM und SSD
- Verlauf und Updates zum Antippen
- Schnellmenü mit Profil, Kühl halten, Desktop, Neustart und Ausschalten
- Alles geht mit Touch und mit der Tastatur, auf Deutsch und Englisch

## 0.1.0

Erste Version zum Ausprobieren: der Systemdienst und die Kommandozeile `pideckctl`.

- Lüfterkurve mit Hysterese, drei Vorlagen und eigener Kurve
- Profile Leise, Balance und Turbo ohne Neustart
- Takt, Temperatur, Lüfter, Spannung, Leistung, Drosselung, RAM und SSD
- Verlauf: jede Änderung lässt sich zurücknehmen, auch nach einem Stromausfall
- Updates direkt von GitHub
- `pideckctl doctor` sammelt die Angaben für die Hardware-Tabelle
