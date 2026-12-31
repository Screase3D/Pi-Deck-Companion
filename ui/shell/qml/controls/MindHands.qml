import QtQuick
import PiDeck

// Tells the assistant on the deck what it has to know and does what it asks
// for. Everything here can be undone with a touch, settings of the system go
// through the service like those of every other assistant.
Item {
    id: hands

    /// Main, which knows how to open things.
    property var deck
    readonly property bool allowed: Daemon.assistant.level !== "off"
    readonly property var present: Mind.models.filter(m => m.installed)
    /// The chosen one, or another one that is there.
    readonly property string model: Mind.models.length === 0 || present.some(m => m.id === Prefs.mindModel) ? Prefs.mindModel : present[0]?.id ?? ""
    // Nobody shall talk to a deck that is locked.
    readonly property bool listens: allowed && !Session.locked

    /// Something has to be downloaded first, `models` or `voice`.
    signal missing(string part)

    onListensChanged: if (!listens && Mind.busy) Mind.stop()

    Binding { target: Mind; property: "model"; value: hands.model }
    Binding { target: Mind; property: "name"; value: hands.listens && Mind.voice.installed !== false ? Prefs.mindName : "" }
    Binding { target: Mind; property: "language"; value: Prefs.mindLanguage }
    Binding { target: Mind; property: "hears"; value: Prefs.mindHears }
    Binding { target: Mind; property: "looksUp"; value: Prefs.mindLooksUp }
    Binding { target: Mind; property: "clearSound"; value: Prefs.mindClear }
    Binding { target: Mind; property: "keep"; value: Prefs.mindKeep }
    Binding { target: Mind; property: "aloud"; value: Prefs.mindAloud }
    Binding { target: Mind; property: "singer"; value: Prefs.mindSinger }
    Binding { target: Mind; property: "strength"; value: Prefs.mindStrength }

    // Only numbers and keys: it speaks the language it has been told to, not
    // the one of the interface.
    function dayInNumbers(day: var): var {
        return day ? { code: day.code, low: day.low, high: day.high, rain: day.rain } : null;
    }
    function brief(): void {
        const now = Daemon.connected ? Daemon.snapshot : {};
        const time = new Date();
        const whole = value => value === undefined || value === null ? undefined : Math.round(value);
        const facts = {
            time: Qt.formatTime(time, "hh:mm"),
            date: Qt.formatDate(time, "yyyy-MM-dd"),
            temp: whole(now.temp_c),
            fan: now.fan?.present ? whole(now.fan.percent) : undefined,
            load: whole(now.cpu?.usage),
            mhz: now.cpu?.mhz,
            memory: now.memory ? Fmt.gigabytes(now.memory.used_mb) + " / " + Fmt.gigabytes(now.memory.total_mb) : undefined,
            disk: now.disk ? Fmt.number(now.disk.total_gb - now.disk.free_gb, 0) + " / " + Fmt.unit(now.disk.total_gb, 0, "GB") : undefined,
            profile: now.profile ?? undefined,
            network: Network.kind === "wifi" ? "Wi-Fi " + Network.name : Network.kind,
            program: deck.active ? "" : Programs.of(Desk.windows[0]?.program ?? "", Desk.windows[0]?.app ?? "").name ?? "",
            ip: Network.address,
            volume: Audio.available ? Math.round(Audio.volume * 100) : undefined,
            charge: Controllers.charge >= 0 && Controllers.names.length > 0 ? Controllers.charge : undefined,
            watts: now.power?.total_w !== undefined && now.power.total_w !== null ? Number(now.power.total_w).toFixed(1) : undefined
        };
        for (const key of Object.keys(facts))
            if (facts[key] === undefined || facts[key] === "")
                delete facts[key];
        Mind.facts = {
            now: facts,
            days: Weather.days.slice(0, 7).map(dayInNumbers),
            weekday: (time.getDay() + 6) % 7,
            timers: Timers.list.map(t => ({ label: t.label, left: Math.max(0, Math.round((t.ends - time.getTime()) / 1000)) })),
            alarm: Timers.alarm.on ? Timers.alarm.time : "",
            ringing: Timers.ringing.kind !== undefined,
            notices: Desk.notices.slice(0, 3).map(n => ({ title: n.title ?? "", text: n.text ?? "" })),
            weather: Weather.days.length > 0 ? { today: dayInNumbers(Weather.days[0]), tomorrow: dayInNumbers(Weather.days[1]) } : {},
            programs: Programs.list.map(p => p.name).concat(Games.list.map(g => g.title)).slice(0, 400),
            owner: Session.user
        };
    }

    Connections {
        target: Mind
        function onPhaseChanged(): void {
            if (Mind.phase === "opening" || Mind.phase === "mending" || Mind.phase === "listening" || Mind.phase === "thinking")
                hands.brief();
        }
        function onWanted(id: int, action: string, args: var): void { Mind.did(id, hands.carryOut(action, args)); }
        function onFetched(what: string, model: string): void {
            if (what === "model") {
                Prefs.mindModel = model;
                hands.deck.tell(qsTr("%1 is there. You can talk to it now.").arg(Mind.models.find(m => m.id === model)?.name ?? ""), false);
            } else if (what === "choir") {
                hands.deck.tell(qsTr("Ten more voices are there, touch one to hear it"), false);
            } else {
                hands.deck.tell(qsTr("The deck can hear and speak now"), false);
            }
        }
        function onFailed(kind: string, text: string): void {
            hands.deck.tell(kind === "memory-secret" ? qsTr("Passwords and PINs it does not remember")
                : kind === "memory-full" ? qsTr("The memory is full, delete something first")
                : kind.startsWith("memory-") ? qsTr("That was not remembered")
                : kind === "offline" ? qsTr("The download does not work, is the internet there?")
                : kind === "disk" ? qsTr("There is not enough room on the SSD")
                : kind === "damaged" ? qsTr("The download was damaged, try it again")
                : kind === "microphone" ? qsTr("No microphone could be opened")
                : kind === "no-model" ? qsTr("The local AI needs a language model first")
                : kind === "parts" ? qsTr("The package espeak-ng is missing for speaking")
                : kind === "no-voice" ? qsTr("Hearing and speaking have to be downloaded first")
                : qsTr("The local AI has stopped: %1").arg(text || qsTr("no reason given")), true);
            if (["no-model", "no-voice", "parts"].includes(kind))
                hands.missing(kind === "no-model" ? "models" : "voice");
        }
    }

    // While another program is in front, the helper shows that it listens and
    // the answer comes as a message.
    readonly property bool outside: Mind.spoken && Mind.busy && !deck.active && !Session.simulated
    Timer {
        interval: 300
        repeat: true
        triggeredOnStart: true
        running: hands.outside && ["opening", "mending", "listening", "understanding", "thinking", "loading"].includes(Mind.phase)
        onTriggered: Desk.showLevel(Mind.phase === "listening" ? "microphone" : "assistant", Mind.phase === "listening" ? Mind.level : 1, Fmt.mindPhase(Mind.phase, "").title)
    }
    Connections {
        target: Mind
        property int seen: 0
        function onMessagesChanged(): void {
            const last = Mind.messages[Mind.messages.length - 1];
            if (hands.outside && Mind.messages.length > seen && last?.who === "assistant")
                Session.notify(Mind.question, last.text, false);
            seen = Mind.messages.length;
        }
    }

    /// `ok`, or why not: a key from `mind/words.py`.
    function carryOut(action: string, args: var): string {
        if (Session.locked)
            return "locked";
        // What the user says in plain words is an order of the user. What the
        // model comes up with is not.
        if (args.model && Daemon.assistant.level === "read")
            return "read-only";
        switch (action) {
        case "volume":
            if (!Audio.available)
                return "no-sound";
            Audio.muted = false;
            Audio.volume = Math.max(0, Math.min(1, args.to !== undefined ? args.to / 100 : Audio.volume + args.by / 100));
            return "ok";
        case "mute":
            Audio.muted = args.on;
            return "ok";
        case "brightness":
            if (!Backlight.available)
                return "no-brightness";
            Backlight.level = Math.max(0.05, Math.min(1, args.to !== undefined ? args.to / 100 : Backlight.level + args.by / 100));
            return "ok";
        case "media":
            if (!Player.available)
                return "nothing-playing";
            if (args.do === "next")
                Player.next();
            else if (args.do === "previous")
                Player.previous();
            else if (Player.playing !== (args.do === "play"))
                Player.playPause();
            return "ok";
        case "timer":
            Timers.start(args.seconds, "");
            return "ok";
        case "power-later":
            Timers.switchOffIn(args.minutes);
            return "ok";
        case "timer-stop":
            for (const one of Timers.list)
                Timers.stop(one.id);
            return "ok";
        case "hush":
            Timers.hush();
            return "ok";
        case "alarm":
            Timers.alarm = args.on ? { on: true, time: args.time, days: [] } : Object.assign({}, Timers.alarm, { on: false });
            return "ok";
        case "switch":
            return flip(args.id, args.on);
        case "connect": {
            const kinds = args.kind === "controller" ? ["game"] : ["headphones", "sound", "speaker", "headset"];
            const one = Bluetooth.devices.find(d => d.known && !d.connected && kinds.includes(d.kind));
            if (!Bluetooth.present || !one && !Bluetooth.devices.some(d => d.connected && kinds.includes(d.kind)))
                return "no-bluetooth";
            Bluetooth.on = true;
            if (one)
                Bluetooth.connectTo(one.path);
            return "ok";
        }
        case "web":
            Programs.open((args.site === "youtube" ? "https://www.youtube.com/results?search_query=" : deck.engines[Prefs.webSearch] ?? deck.engines.duckduckgo) + encodeURIComponent(args.text));
            return "ok";
        case "folder": {
            const path = args.name === "home" ? Places.home : Places.folders.find(f => f.id === ({ Downloads: "downloads", Documents: "documents", Pictures: "pictures", Music: "music", Videos: "videos" })[args.name])?.path;
            if (!path)
                return "impossible";
            comeUp();
            deck.openFolder(path, "");
            return "ok";
        }
        case "film":
            if (!Desk.alone && !Session.simulated)
                return "impossible";
            if (Recorder.running !== args.on)
                deck.take("do", "film");
            return "ok";
        case "windows":
            if (args.do === "all") {
                comeUp();
                deck.showSpaces(0);
                return "ok";
            }
            if (Desk.windows.length < 2)
                return "one-window";
            if (args.do === "next")
                Desk.activate(Desk.windows[1].id);
            else
                Desk.split(Desk.windows[0].id, Desk.windows[1].id, Desk.windows[0].id);
            return "ok";
        case "screen":
            // The answer comes first.
            Qt.callLater(Desk.screenOff);
            return "ok";
        case "lock":
            if (!Session.canLock())
                return "no-lock";
            // Asks once what the password is, which nobody sees from elsewhere.
            if (!Prefs.lockKnown && !deck.active)
                return "lock-first";
            deck.lock();
            return "ok";
        case "screenshot":
            deck.take("do", "picture");
            return "ok";
        case "power":
            if (!deck.active)
                Desk.interrupt();
            deck.take("power", args.do);
            return "ok";
        case "fan": {
            const curve = args.to === "normal" ? null : (Daemon.settings.presets ?? {})[args.to];
            Daemon.change("fan", curve ? { mode: "custom", curve: curve } : { mode: "follow-profile" });
            return "ok";
        }
        case "profile":
            Daemon.change("profile", args.to);
            return "ok";
        case "page":
            show(args.id);
            return "ok";
        case "open": {
            const program = Programs.list.find(p => p.name === args.name), game = Games.list.find(g => g.title === args.name);
            if (program)
                deck.launch(program.id);
            else if (game)
                Games.start(game.path);
            else
                return "no-program";
            return "ok";
        }
        case "close": {
            const front = Desk.windows[0];
            if (!front)
                return "nothing-open";
            Desk.close(front.id);
            return "ok";
        }
        }
        return "impossible";
    }
    // The same as the tiles of the quick menu, but on or off and not the other
    // way round.
    function flip(id: string, on: bool): string {
        if (!tiles.there(id) && !Session.simulated || !tiles.usable(id))
            return "impossible";
        if (tiles.on(id) === on)
            return "ok";
        switch (id) {
        case "wifi": Network.wifiOn = on; break;
        case "bluetooth": Bluetooth.on = on; break;
        case "night": Prefs.nightLight = on ? "evening" : "off"; break;
        case "quiet": Prefs.quiet = on; break;
        case "values": Prefs.overlay = on; break;
        case "bar": Prefs.bar = on; break;
        case "look": Prefs.look = on ? "bright" : "dark"; break;
        case "keyboard": Desk.keyboard = on; break;
        case "tunnel": Tunnels.set(Tunnels.list.find(t => t.on)?.id ?? Tunnels.list[0].id, on); break;
        case "remote":
            // Letting somebody in is up to a finger on the screen.
            if (on)
                show("remote");
            else
                Prefs.remote = false;
            break;
        default: return "impossible";
        }
        return "ok";
    }
    TileList { id: tiles }

    function comeUp(): void {
        if (!deck.active)
            Desk.interrupt();
        Desk.stay();
    }
    function show(id: string): void {
        comeUp();
        if (["bluetooth", "sound", "display", "look", "controller"].includes(id)) {
            deck.openSettings(id);
        } else if (id === "today") {
            deck.take("do", "today");
        } else if (id === "memory" || id === "commands") {
            deck.open("mind");
            deck.arrangeMind(id);
        } else {
            deck.open(id);
        }
    }
}
