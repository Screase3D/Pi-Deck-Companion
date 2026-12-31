import QtQuick
import QtQuick.Window
import PiDeck

Item {
    id: page

    // Set by the host while this page is the open one.
    property bool shown: false
    signal openRequested(string id)
    signal settingsRequested(string group)
    signal todayRequested
    signal talkRequested
    signal moreRequested(var program)
    signal launchRequested(string id)
    property string chosen: Prefs.lastProgram
    // Pinned ones first, then the order the user has chosen.
    readonly property var programs: {
        const everything = Programs.list.concat(games);
        if (Prefs.startOrder === "name")
            everything.sort((a, b) => a.name.localeCompare(b.name));
        const place = (list, id) => list.includes(id) ? list.indexOf(id) : list.length;
        const recent = Prefs.startOrder === "recent" ? Prefs.recent : [];
        return everything.map((p, i) => ({ p, rank: [place(Prefs.pinned, p.id), place(recent, p.id) - (p.played && Prefs.startOrder === "recent" && !recent.includes(p.id) ? 0.5 : 0), i] }))
            .sort((a, b) => a.rank[0] - b.rank[0] || a.rank[1] - b.rank[1] || a.rank[2] - b.rank[2])
            .slice(0, 14).map(e => e.p);
    }
    // What was played, here or on another computer. New games wait in the library.
    readonly property var games: {
        if (!Prefs.startGames)
            return [];
        const known = Prefs.recent.concat(Prefs.pinned);
        const all = Games.list.map(g => ({ id: "game:" + g.path, name: g.title, comment: g.consoleName, cover: String(g.cover ?? ""), scene: String(g.scene ?? ""), game: true, path: g.path, played: (g.last ?? 0) > 0 }));
        for (const h of Streams.hosts)
            for (const a of h.apps)
                all.push({ id: "game:moonlight:" + h.id + "/" + a.name, name: a.name, comment: qsTr("on %1").arg(h.name), cover: String(a.cover ?? ""), scene: "", game: true, stream: { host: h.id, app: a.name } });
        return all.filter(g => known.includes(g.id) || g.played);
    }
    function isOpen(p: var): bool { return p?.path || p?.stream ? "game:" + Games.running.path === p.id : Desk.windows.some(w => w.program === p?.id); }
    readonly property var program: programs.find(p => p.id === chosen) ?? programs[0]
    readonly property var window: Desk.windows.find(w => w.program === (isOpen(program) && program.game && Games.running.entry ? Games.running.entry : program?.id))
    readonly property var snapshot: Daemon.snapshot
    readonly property var throttle: snapshot.throttle ?? {}
    readonly property string problem: {
        if (throttle.under_voltage)
            return qsTr("Voltage too low, the deck slows down");
        if (throttle.throttled || throttle.soft_limit)
            return qsTr("Too hot, the deck slows down");
        if (throttle.under_voltage_seen)
            return qsTr("Voltage was too low since the start");
        return "";
    }

    readonly property var hints: [
        { key: "Enter", label: window ? qsTr("Continue") : qsTr("Start") },
        { key: "← →", label: qsTr("Choose a program") },
        { key: "Tab", label: qsTr("Next area") }
    ]
    // Colours for everything on the picture, the title line takes them as well.
    readonly property var ink: own.visible ? Theme.night : hero.ink
    readonly property string note: snapshot.simulated ? qsTr("Simulated readings") : ""

    onShownChanged: {
        if (!shown)
            return;
        hero.day = Math.floor((Date.now() - new Date().getTimezoneOffset() * 60000) / 86400000);
        hero.stir();
    }
    onChosenChanged: if (shown) hero.stir()

    /// Where a line of the card leads to.
    function lead(line: string): void {
        switch (line) {
        case "assistant": openRequested("mind"); break;
        case "media": Player.playPause(); break;
        case "timers": todayRequested(); break;
        case "controller": settingsRequested("controller"); break;
        case "findings": openRequested(Daemon.update.offered ? "updates" : "check"); break;
        case "network": openRequested("network"); break;
        case "memory": openRequested("processes"); break;
        case "storage": openRequested("storage"); break;
        case "power": openRequested("power"); break;
        case "speaker": settingsRequested("bluetooth"); break;
        }
    }
    function start(): void {
        if (window && program.game && isOpen(program))
            Desk.activate(window.id);
        else if (program?.stream)
            Streams.start(program.stream.host, program.stream.app);
        else if (program?.path)
            Games.start(program.path);
        else if (program)
            launchRequested(program.id);
    }

    // Reaches behind everything, also behind the line with the keys.
    readonly property real whole: Math.max(height, (Window.height || height) / Theme.scale)
    Backdrop {
        id: hero
        width: parent.width
        height: page.whole
        choice: Prefs.background
        cut: Prefs.backgroundCut
    }
    // A game may bring a picture of its own along.
    Item {
        id: own
        readonly property bool ground: true
        anchors.fill: hero
        clip: true
        visible: opacity > 0
        opacity: page.program?.scene && scene.status === Image.Ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.slow } }
        Image {
            id: scene
            anchors.fill: parent
            source: page.program?.scene ?? ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            smooth: true
        }
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: Qt.rgba(20 / 255, 20 / 255, 19 / 255, 0.78) }
                GradientStop { position: 1; color: Qt.rgba(20 / 255, 20 / 255, 19 / 255, 0.2) }
            }
        }
        Rectangle {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: parent.height * 0.4
            gradient: Gradient {
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: 1; color: Qt.rgba(20 / 255, 20 / 255, 19 / 255, 0.7) }
            }
        }
    }

    Column {
        id: lead
        readonly property real space: row.y - 84
        x: Theme.rail + Theme.margin + 2
        y: 84 + Math.max(0, (space - height) / 2 - 10)
        width: (cards.visible ? cards.x : page.width) - x - 28
        spacing: 4
        DeckText {
            id: subtitle
            width: parent.width
            text: heading.above
            color: page.ink.accentLight
            font.pixelSize: 17
            font.weight: Font.DemiBold
        }
        DeckText {
            id: heading
            property string about
            property string above
            readonly property string wantedText: page.program?.name ?? "Pi-Deck"
            readonly property string wantedAbout: page.program
                ? (page.program.comment || (page.program.game ? qsTr("Game") : wantedAbove === qsTr("Program") ? "" : qsTr("Program"))) : qsTr("No programs found yet")
            readonly property string wantedAbove: !page.program ? qsTr("Welcome") : page.window ? qsTr("Open right now") : page.program.game ? qsTr("Continue playing") : Prefs.recent[0] === page.program.id ? qsTr("Used last") : qsTr("Program")
            function take(): void {
                text = wantedText;
                about = wantedAbout;
                above = wantedAbove;
            }
            Component.onCompleted: take()
            onWantedTextChanged: Theme.motion ? swap.restart() : take()
            onWantedAboutChanged: if (!swap.running) take()
            onWantedAboveChanged: if (!swap.running) take()
            SequentialAnimation {
                id: swap
                NumberAnimation { targets: [heading, subtitle, words]; property: "opacity"; to: 0; duration: Theme.quick * 0.7 }
                ScriptAction { script: heading.take() }
                NumberAnimation { targets: [heading, subtitle, words]; property: "opacity"; to: 1; duration: Theme.normal }
            }
            width: parent.width
            color: page.ink.text
            font.family: Theme.display
            font.weight: Font.ExtraBold
            // Long names get two lines and then smaller letters.
            font.pixelSize: text.length > 28 ? 34 : text.length > 14 ? 44 : 54
            font.letterSpacing: -2
            lineHeight: 0.95
            wrapMode: Text.Wrap
            maximumLineCount: 2
            Accessible.role: Accessible.Heading
        }
        DeckText {
            id: words
            width: parent.width
            text: heading.about
            visible: text !== ""
            color: page.ink.text
            font.pixelSize: 18
        }
        Item { width: 1; height: 14 }
        Row {
            spacing: 12
            DeckButton {
                height: 58
                radius: 20
                padding: 30
                fontSize: 19
                primary: true
                visible: !!page.program
                icon: page.window ? "forward" : "play"
                text: page.window ? qsTr("Continue") : page.program?.game ? qsTr("Play") : qsTr("Start")
                onClicked: page.start()
            }
            component Aside: DeckButton {
                height: 58
                radius: 20
                fontSize: 17
                color: Theme.pane
            }
            Aside {
                visible: !!page.window
                text: qsTr("End")
                onClicked: Desk.close(page.window.id)
            }
            Aside {
                visible: !!page.program
                width: 58
                padding: 0
                icon: "more"
                Accessible.name: qsTr("More about %1").arg(page.program?.name ?? "")
                onClicked: page.moreRequested(page.program)
            }
            Aside {
                visible: !page.program
                text: qsTr("All programs")
                onClicked: page.openRequested("apps")
            }
        }
    }

    // Small windows into the deck, on the right.
    Column {
        id: cards
        readonly property bool today: Prefs.startCard && Prefs.startCardKind === "today"
        visible: Prefs.startCard || page.problem !== ""
        anchors { right: parent.right; rightMargin: Theme.margin; top: parent.top; topMargin: 82 }
        width: 324
        spacing: Theme.gap
        // What the lines below may take without reaching the programs.
        readonly property real spare: row.y - y - (trouble.visible ? trouble.height + 32 + spacing : 0) - (cards.today ? day.height : values.height) - 2 * spacing - 16

        Panel {
            width: parent.width
            height: trouble.height + 32
            visible: page.problem !== ""
            border { color: Theme.error; width: 2 }
            DeckText {
                id: trouble
                x: 20; y: 16
                width: parent.width - 40
                text: page.problem
                color: Theme.errorText
                font.weight: Font.DemiBold
                wrapMode: Text.Wrap
            }
            Tap { onHit: page.openRequested("power") }
        }
        Panel {
            id: day
            width: parent.width
            height: today.height + 32
            visible: cards.today
            TodayCard { id: today; x: 20; y: 16; width: parent.width - 40 }
            Tap { onHit: page.todayRequested() }
        }
        Panel {
            id: values
            width: parent.width
            height: readings.height + 32
            visible: Prefs.startCard && !cards.today
            Column {
                id: readings
                x: 20; y: 14
                width: parent.width - 40
                spacing: 12
                Item {
                    width: parent.width
                    height: 40
                    DeckText {
                        id: temperature
                        anchors.verticalCenter: parent.verticalCenter
                        text: Fmt.degrees(page.snapshot.temp_c)
                        font.family: Theme.display
                        font.weight: Font.ExtraBold
                        font.pixelSize: 36
                        font.letterSpacing: -2
                    }
                    DeckText {
                        anchors { right: parent.right; baseline: temperature.baseline }
                        text: Fmt.clock(page.snapshot.cpu?.mhz) + ", " + qsTr("Fan %1").arg(Fmt.percent(page.snapshot.fan?.percent))
                        color: Theme.quiet
                        font.pixelSize: 15
                    }
                    Tap { onHit: page.openRequested("system") }
                }
                SlashMeter {
                    width: parent.width
                    height: 24
                    bars: 18
                    // 30 °C is empty, 90 °C full.
                    value: Math.max(0, Math.min(1, ((page.snapshot.temp_c ?? 30) - 30) / 60))
                    limits: [0.35, 0.6, 0.83]
                }
                ProfilePicker { width: parent.width; padding: 0 }
            }
        }
        Panel {
            id: extra
            objectName: "startLines"
            width: parent.width
            height: listed.height + 16
            visible: Prefs.startCard && lines.shown.length > 0 && most > 0
            readonly property int most: Math.min(3, Math.floor(cards.spare / 44))
            StartLines { id: lines }
            // The seconds of a timer go on.
            property date now: new Date()
            Timer { interval: 1000; repeat: true; running: page.shown && lines.shown.includes("timers"); triggeredOnStart: true; onTriggered: extra.now = new Date() }
            Column {
                id: listed
                x: 20; y: 8
                width: parent.width - 40
                Repeater {
                    model: lines.shown.slice(0, Math.max(0, extra.most))
                    StartLine {
                        required property string modelData
                        objectName: "line-" + modelData
                        width: listed.width
                        implicitHeight: 44
                        icon: lines.icon(modelData)
                        text: lines.text(modelData)
                        value: lines.value(modelData, extra.now)
                        share: lines.share(modelData)
                        lively: lines.lively(modelData)
                        deed: lines.deed(modelData)
                        deedName: lines.deedName(modelData)
                        onOpened: page.lead(modelData)
                        onDone: modelData === "assistant" ? page.talkRequested() : Player.playPause()
                    }
                }
            }
        }
    }

    ListView {
        id: row
        readonly property int side: 118
        anchors { left: parent.left; leftMargin: Theme.rail; right: parent.right; bottom: parent.bottom; bottomMargin: Theme.bottom }
        height: side + 34
        leftMargin: Theme.margin
        rightMargin: Theme.margin
        orientation: ListView.Horizontal
        spacing: 14
        clip: false
        keyNavigationEnabled: false
        cacheBuffer: 2000
        model: page.programs
        delegate: Item {
            id: spot
            required property var modelData
            width: selected ? 208 : row.side
            height: row.height
            readonly property bool selected: page.program?.id === modelData.id
            Behavior on width { NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic } }
            AppTile {
                program: spot.modelData
                selected: spot.selected
                running: page.isOpen(spot.modelData)
                pinned: Prefs.pinned.includes(spot.modelData.id)
                named: false
                width: parent.width
                height: row.side
                iconSize: 58
                onActiveFocusChanged: if (activeFocus && Navigator.keyboard) page.chosen = spot.modelData.id
                onHeld: page.moreRequested(spot.modelData)
                onActivated: {
                    if (selected)
                        page.start();
                    else
                        page.chosen = spot.modelData.id;
                }
            }
            DeckText {
                anchors { left: parent.left; leftMargin: 2; right: parent.right; bottom: parent.bottom }
                text: spot.modelData.name
                color: page.ink.text
                font.weight: spot.selected ? Font.DemiBold : Font.Medium
            }
        }
    }
}
