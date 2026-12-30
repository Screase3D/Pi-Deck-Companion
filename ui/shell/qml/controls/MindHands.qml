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

    /// Something has to be downloaded first.
    signal missing

    onListensChanged: if (!listens && Mind.busy) Mind.stop()

    Binding { target: Mind; property: "model"; value: hands.model }
    Binding { target: Mind; property: "name"; value: hands.listens && Mind.voice.installed !== false ? Prefs.mindName : "" }
    Binding { target: Mind; property: "aloud"; value: Prefs.mindAloud }

    function dayInWords(day: var, name: string): string {
        return day ? qsTr("%1 %2, between %3 and %4 degrees, %5 percent chance of rain.").arg(name).arg(Fmt.weather(day.code).toLowerCase()).arg(Math.round(day.low)).arg(Math.round(day.high)).arg(day.rain) : "";
    }
    function brief(): void {
        const now = Daemon.connected ? Daemon.snapshot : {};
        const time = new Date();
        const whole = value => value === undefined || value === null ? undefined : Math.round(value);
        const facts = {
            time: Qt.formatTime(time, "hh:mm"),
            date: time.toLocaleDateString(Qt.locale(), Locale.LongFormat),
            temp: whole(now.temp_c),
            fan: now.fan?.present ? whole(now.fan.percent) : undefined,
            load: whole(now.cpu?.usage),
            mhz: now.cpu?.mhz,
            memory: now.memory ? Fmt.gigabytes(now.memory.used_mb) + " / " + Fmt.gigabytes(now.memory.total_mb) : undefined,
            disk: now.disk ? Fmt.gigabytes(now.disk.used_mb) + " / " + Fmt.gigabytes(now.disk.total_mb) : undefined,
            profile: now.profile ? Fmt.profile(now.profile) : undefined,
            network: Network.kind === "wifi" ? "Wi-Fi " + Network.name : Network.kind,
            program: deck.active ? "" : Programs.of(Desk.windows[0]?.program ?? "", Desk.windows[0]?.app ?? "").name ?? "",
            watts: now.power?.total_w !== undefined && now.power.total_w !== null ? Number(now.power.total_w).toFixed(1) : undefined
        };
        for (const key of Object.keys(facts))
            if (facts[key] === undefined || facts[key] === "")
                delete facts[key];
        Mind.facts = {
            now: facts,
            weather: Weather.days.length > 0 ? { today: dayInWords(Weather.days[0], qsTr("Today it is")), tomorrow: dayInWords(Weather.days[1], qsTr("Tomorrow it will be")) } : {},
            programs: Programs.list.map(p => p.name).concat(Games.list.map(g => g.name)).slice(0, 400),
            owner: Session.user
        };
    }

    Connections {
        target: Mind
        function onPhaseChanged(): void {
            if (Mind.phase === "listening" || Mind.phase === "thinking")
                hands.brief();
        }
        function onWanted(id: int, action: string, args: var): void { Mind.did(id, hands.carryOut(action, args)); }
        function onFetched(what: string, model: string): void {
            if (what === "model") {
                Prefs.mindModel = model;
                hands.deck.tell(qsTr("%1 is there. You can talk to it now.").arg(Mind.models.find(m => m.id === model)?.name ?? ""), false);
            } else {
                hands.deck.tell(qsTr("The deck can hear and speak now"), false);
            }
        }
        function onFailed(kind: string, text: string): void {
            hands.deck.tell(kind === "offline" ? qsTr("The download does not work, is the internet there?")
                : kind === "disk" ? qsTr("There is not enough room on the SSD")
                : kind === "damaged" ? qsTr("The download was damaged, try it again")
                : kind === "microphone" ? qsTr("No microphone could be opened")
                : kind === "no-model" ? qsTr("The assistant needs a language model first")
                : kind === "parts" ? qsTr("The package espeak-ng is missing for speaking")
                : kind === "no-voice" ? qsTr("Hearing and speaking have to be downloaded first")
                : qsTr("The assistant on the deck has stopped: %1").arg(text || qsTr("no reason given")), true);
            if (["no-model", "no-voice", "parts"].includes(kind))
                hands.missing();
        }
    }

    // While another program is in front, the helper shows that it listens and
    // the answer comes as a message.
    readonly property bool outside: Mind.spoken && Mind.busy && !deck.active && !Session.simulated
    Timer {
        interval: 300
        repeat: true
        triggeredOnStart: true
        running: hands.outside && ["listening", "understanding", "thinking", "loading"].includes(Mind.phase)
        onTriggered: Desk.showLevel(Mind.phase === "listening" ? "microphone" : "assistant", Mind.phase === "listening" ? Mind.level : 1, Mind.phase === "listening" ? qsTr("Listening") : "…")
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

    /// `ok`, or in English why not. The assistant reads it.
    function carryOut(action: string, args: var): string {
        if (Session.locked)
            return "The deck is locked.";
        // What the user says in plain words is an order of the user. What the
        // model comes up with is not.
        if (args.model && Daemon.assistant.level === "read")
            return "The user only allows looking, not doing.";
        switch (action) {
        case "volume":
            if (!Audio.available)
                return qsTr("There is no sound device.");
            Audio.muted = false;
            Audio.volume = Math.max(0, Math.min(1, args.to !== undefined ? args.to / 100 : Audio.volume + args.by / 100));
            return "ok";
        case "mute":
            Audio.muted = args.on;
            return "ok";
        case "brightness":
            if (!Backlight.available)
                return qsTr("The brightness of this screen cannot be changed.");
            Backlight.level = Math.max(0.05, Math.min(1, args.to !== undefined ? args.to / 100 : Backlight.level + args.by / 100));
            return "ok";
        case "media":
            if (!Player.available)
                return qsTr("Nothing is playing.");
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
        case "screen":
            // The answer comes first.
            Qt.callLater(Desk.screenOff);
            return "ok";
        case "lock":
            if (!Session.canLock())
                return qsTr("The deck cannot be locked.");
            // Asks once what the password is, which nobody sees from elsewhere.
            if (!Prefs.lockKnown && !deck.active)
                return qsTr("Lock once from the power menu first");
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
            const program = Programs.list.find(p => p.name === args.name), game = Games.list.find(g => g.name === args.name);
            if (program)
                deck.launch(program.id);
            else if (game)
                Games.start(game.path);
            else
                return "There is no program with this name.";
            return "ok";
        }
        case "close": {
            const front = Desk.windows[0];
            if (!front)
                return qsTr("No program is open.");
            Desk.close(front.id);
            return "ok";
        }
        }
        return "This is not possible.";
    }
    function show(id: string): void {
        if (!deck.active)
            Desk.interrupt();
        Desk.stay();
        if (["bluetooth", "sound", "display"].includes(id))
            deck.openSettings(id);
        else
            deck.open(id);
    }
}
