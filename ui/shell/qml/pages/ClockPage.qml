import QtQuick
import PiDeck

Item {
    id: page

    // Set by the host while this page is the open one.
    property bool shown: false
    signal confirmRequested(string title, string text, string action, var callback)

    // Values of one's own instead of the levels.
    property bool own: false
    readonly property var hints: [
        { key: "Enter", label: qsTr("Choose") },
        { key: "Esc", label: own ? qsTr("Levels") : qsTr("Back") }
    ]
    function stepBack(): bool {
        if (!own)
            return false;
        own = false;
        land();
        return true;
    }
    function land(): void { (own ? expert : overview).takeFocus(); }
    readonly property string note: boot.foreign?.length ? qsTr("config.txt has lines of its own: %1").arg(boot.foreign.join(", ")) : ""

    readonly property var boot: Daemon.boot
    readonly property var limits: Daemon.bootLimits
    readonly property var running: boot.running ?? {}
    readonly property var trial: boot.trial
    readonly property bool trialRuns: trial?.running ?? false
    readonly property var test: boot.test ?? {}
    readonly property var tuner: boot.tuner
    readonly property bool usable: Daemon.connected && (boot.available ?? false)
    readonly property bool searching: !!tuner && tuner.stage !== "finished"
    readonly property bool restarting: boot.restart_in !== undefined && boot.restart_in !== null
    readonly property bool busy: searching || restarting || (test.running ?? false)

    readonly property int stockArm: limits.stock_arm_mhz ?? 2400
    readonly property int stockGpu: limits.stock_gpu_mhz ?? 960

    // What the controls show. Follows the deck until the user changes it.
    property int arm: stockArm
    property int millivolts: 0
    property int gpu: stockGpu
    property bool pcie: false
    property bool usb: false
    property bool pages: false
    property bool edited: false

    readonly property var draft: {
        const config = { "voltage-mv": millivolts, "pcie-gen3": pcie, "usb-full-current": usb, "small-pages": pages };
        if (arm !== stockArm)
            config["arm-mhz"] = arm;
        if (gpu !== stockGpu)
            config["gpu-mhz"] = gpu;
        return config;
    }
    readonly property bool draftIsStock: arm === stockArm && gpu === stockGpu && millivolts === 0 && !pcie && !usb && !pages
    readonly property bool different: Fmt.boot(draft) !== Fmt.boot(boot.trial?.config ?? boot.saved)

    function load(): void {
        if (edited || !boot.saved)
            return;
        const from = boot.trial?.config ?? boot.saved;
        arm = from["arm-mhz"] ?? stockArm;
        millivolts = from["voltage-mv"] ?? 0;
        gpu = from["gpu-mhz"] ?? stockGpu;
        pcie = !!from["pcie-gen3"];
        usb = !!from["usb-full-current"];
        pages = !!from["small-pages"];
    }
    function edit(change: var): void {
        edited = true;
        change();
        if (!different)
            edited = false;
    }
    onBootChanged: load()
    Component.onCompleted: load()

    function begin(): void {
        if (draftIsStock) {
            edited = false;
            Daemon.change("boot", {});
            return;
        }
        confirmRequested(qsTr("Restart with %1?").arg(Fmt.boot(draft)),
            qsTr("The new values count for one start only. If the deck hangs, switch it off and on again and everything is as before."),
            qsTr("Trial start"), () => {
                edited = false;
                Daemon.tryBoot(draft);
            });
    }
    function search(): void {
        confirmRequested(qsTr("Look for the highest clock?"),
            qsTr("Pi-Deck raises the clock in steps of 100 MHz and checks each one under full load. The deck restarts by itself many times, that takes about half an hour. Save your work and leave the power connected. If the screen stays dark for more than two minutes, switch it off and on again, the search goes on by itself."),
            qsTr("Start searching"), () => Daemon.searchClock(3000, 45));
    }

    // ---------------------------------------------------------- levels
    // The 3D unit has less room above its regular clock than the processor.
    readonly property var levels: [
        { id: "usual", name: qsTr("Normal"), arm: stockArm, gpu: stockGpu, mv: 0 },
        { id: "fast", name: qsTr("Fast"), arm: 2600, gpu: 1000, mv: 0 },
        { id: "faster", name: qsTr("Very fast"), arm: 2800, gpu: 1000, mv: 20 },
        { id: "most", name: qsTr("Maximum"), arm: 3000, gpu: 1000, mv: 50 }
    ]
    function levelOf(config: var): string {
        if (!config)
            return "";
        const arm = config["arm-mhz"] ?? stockArm;
        const gpu = config["gpu-mhz"] ?? stockGpu;
        const mv = config["voltage-mv"] ?? 0;
        return levels.find(l => l.arm === arm && l.gpu === gpu && l.mv === mv)?.id ?? "own";
    }
    readonly property string runs: levelOf(running)
    readonly property string saved: levelOf(boot.saved)
    property string wish
    readonly property string chosen: wish || (trialRuns ? runs : saved)
    readonly property var target: levels.find(l => l.id === chosen) ?? null
    readonly property int runningArm: running["arm-mhz"] ?? stockArm
    readonly property int runningGpu: running["gpu-mhz"] ?? stockGpu
    // Everything besides the clock stays as it is.
    function configOf(level: var): var {
        const config = Object.assign({}, boot.saved ?? {});
        delete config["arm-mhz"];
        delete config["gpu-mhz"];
        config["voltage-mv"] = level.mv;
        if (level.arm !== stockArm)
            config["arm-mhz"] = level.arm;
        if (level.gpu !== stockGpu)
            config["gpu-mhz"] = level.gpu;
        return config;
    }
    function change(): void {
        const level = target;
        if (!level)
            return;
        const config = configOf(level);
        if (Fmt.boot(config) === Fmt.boot({})) {
            confirmRequested(qsTr("Back to the regular clock?"), qsTr("The deck restarts for this."), qsTr("Restart"), () => {
                wish = "";
                Daemon.change("boot", {});
                Session.reboot();
            });
            return;
        }
        confirmRequested(qsTr("Restart with %1?").arg(Fmt.boot(config)),
            qsTr("The new values count for one start only. If the deck hangs, switch it off and on again and everything is as before."),
            qsTr("Trial start"), () => {
                wish = "";
                Daemon.tryBoot(config);
            });
    }
    Connections {
        target: Speed
        function onFailed(reason: string): void { page.confirmRequested(qsTr("It could not be measured"), reason, qsTr("Close"), () => {}); }
    }

    Item {
        id: overview
        anchors.fill: parent
        visible: opacity > 0
        enabled: !page.own
        opacity: page.own ? 0 : 1
        transform: Translate { x: (overview.opacity - 1) * 40 }
        Behavior on opacity { enabled: Theme.motion; NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic } }
        function takeFocus(): void { cards.itemAt(Math.max(0, page.levels.findIndex(l => l.id === page.chosen)))?.forceActiveFocus(); }

        Panel {
            id: board
            anchors { left: parent.left; leftMargin: Theme.margin; right: now.left; rightMargin: Theme.gap; top: parent.top; topMargin: Theme.top }
            height: 236
            Row {
                id: levelRow
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
                height: 138
                spacing: 8
                enabled: page.usable && !page.busy
                opacity: enabled ? 1 : 0.6
                readonly property real room: (width - 4 * spacing) / 5
                Repeater {
                    id: cards
                    model: page.levels
                    LevelCard {
                        required property var modelData
                        objectName: "level-" + modelData.id
                        width: levelRow.room
                        height: levelRow.height
                        title: modelData.name
                        value: Fmt.number(modelData.arm / 1000, 1)
                        note: modelData.arm === page.stockArm ? qsTr("as delivered") : qsTr("+%1 %").arg(Math.round((modelData.arm / page.stockArm - 1) * 100))
                        level: 0.3 + 0.62 * (modelData.arm - page.stockArm) / 600
                        running: page.runs === modelData.id
                        chosen: page.chosen === modelData.id
                        badge: running ? page.trialRuns ? qsTr("on trial") : qsTr("running")
                            : page.saved === modelData.id && page.boot.restart_needed ? qsTr("after a restart") : ""
                        onPicked: page.wish = modelData.id
                    }
                }
                LevelCard {
                    objectName: "level-own"
                    width: levelRow.room
                    height: levelRow.height
                    title: qsTr("Your own")
                    readonly property bool mine: page.runs === "own"
                    value: mine ? Fmt.number(page.runningArm / 1000, page.runningArm % 100 ? 2 : 1) : "…"
                    unit: mine ? "GHz" : ""
                    note: qsTr("Set them")
                    level: mine ? Math.min(0.95, 0.3 + 0.62 * Math.max(0, page.runningArm - page.stockArm) / 600) : 0.12
                    running: mine
                    chosen: page.chosen === "own"
                    badge: mine ? page.trialRuns ? qsTr("on trial") : qsTr("running") : ""
                    onPicked: { page.own = true; page.land(); }
                }
            }
            DeckText {
                anchors { left: parent.left; leftMargin: 16; right: actions.left; rightMargin: 14; verticalCenter: actions.verticalCenter }
                wrapMode: Text.Wrap
                elide: Text.ElideRight
                maximumLineCount: 3
                lineHeight: 1.15
                font.pixelSize: 15
                color: failed ? Theme.errorText : Theme.quiet
                readonly property bool failed: !!page.test.verdict && !["passed", "cancelled"].includes(page.test.verdict) && page.trialRuns
                text: {
                    if (page.restarting)
                        return qsTr("The deck restarts in %1 s").arg(page.boot.restart_in);
                    if (page.searching)
                        return qsTr("Pi-Deck is looking for the highest clock");
                    if (page.test.running)
                        return qsTr("Checks every result under full load, %1 of %2 s. Programs may be slow meanwhile.").arg(page.test.elapsed).arg(page.test.seconds);
                    if (page.trialRuns && !page.wish) {
                        if (page.test.verdict === "passed")
                            return qsTr("Passed, at most %1. Keep it and it stays after every start.").arg(Fmt.temperature(page.test.peak_c));
                        if (failed)
                            return qsTr("Not passed: %1. A lower level is better for this deck.").arg(Fmt.verdict(page.test.verdict));
                        return qsTr("Runs on trial until the next start. Check it for two minutes, then keep it.");
                    }
                    if (page.boot.restart_needed && !page.wish)
                        return qsTr("Saved, but only a restart brings it.");
                    if (page.target && page.chosen !== page.runs)
                        return page.chosen === "most" ? qsTr("Not every Pi 5 can do this. It is only a trial: if it hangs, switch the deck off and on and it is as before.")
                                                      : qsTr("Needs a restart, the firmware sets the highest clock when it starts. If it hangs, switch the deck off and on and it is as before.");
                    if (page.boot.last && page.boot.last.verdict !== "passed")
                        return qsTr("The last trial with %1 did not work: %2").arg(Fmt.boot(page.boot.last.config)).arg(Fmt.verdict(page.boot.last.verdict));
                    return page.runs === "usual" ? qsTr("The regular clock. A faster level runs on trial first.") : qsTr("Runs with %1.").arg(Fmt.boot(page.running));
                }
            }
            Row {
                id: actions
                anchors { right: parent.right; rightMargin: 14; bottom: parent.bottom; bottomMargin: 14 }
                height: 52
                spacing: 8
                DeckButton {
                    objectName: "stop"
                    visible: page.restarting || page.searching || (page.test.running ?? false)
                    height: parent.height
                    text: qsTr("Stop")
                    onClicked: Daemon.cancelBoot()
                }
                DeckButton {
                    objectName: "drop"
                    visible: page.trialRuns && !page.busy && !page.wish
                    height: parent.height
                    text: qsTr("Drop")
                    onClicked: page.confirmRequested(qsTr("Back to the old values?"), qsTr("The deck restarts for this."), qsTr("Restart"), () => { Daemon.cancelBoot(); Session.reboot(); })
                }
                DeckButton {
                    objectName: "check"
                    visible: page.trialRuns && !page.busy && !page.wish && page.test.verdict !== "passed"
                    height: parent.height
                    primary: true
                    text: qsTr("Check, 2 min")
                    onClicked: Daemon.stressTest(120)
                }
                DeckButton {
                    objectName: "keep"
                    visible: page.trialRuns && !page.busy && !page.wish && page.test.verdict === "passed"
                    height: parent.height
                    primary: true
                    text: qsTr("Keep")
                    onClicked: Daemon.keepBoot()
                }
                DeckButton {
                    visible: !page.busy && !page.wish && !page.trialRuns && (page.boot.restart_needed ?? false)
                    height: parent.height
                    primary: true
                    text: qsTr("Restart")
                    onClicked: page.confirmRequested(qsTr("Restart the deck?"), qsTr("Open programs are closed."), qsTr("Restart"), () => Session.reboot())
                }
                DeckButton {
                    objectName: "change"
                    visible: !page.busy && !!page.target && page.wish !== "" && page.chosen !== page.runs
                    height: parent.height
                    primary: true
                    enabled: page.usable
                    text: qsTr("Switch over")
                    onClicked: page.change()
                }
            }
        }

        Panel {
            id: speed
            anchors { left: board.left; right: board.right; top: board.bottom; topMargin: Theme.gap; bottom: parent.bottom; bottomMargin: Theme.bottom }
            readonly property var result: Speed.results.find(r => r.arm_mhz === page.runningArm && r.gpu_mhz === page.runningGpu) ?? ({})
            readonly property var regular: Speed.results.find(r => r.arm_mhz === page.stockArm && r.gpu_mhz === page.stockGpu) ?? null
            // Without a measurement at the regular clock it can be worked out
            // for the processor, but not for memory and SSD.
            function usual(what: string): var {
                if (page.runs === "usual")
                    return undefined;
                if (regular?.[what])
                    return regular[what];
                return ["single", "multi"].includes(what) && result[what] && result.clock_mhz ? result[what] * page.stockArm / result.clock_mhz : undefined;
            }
            Heading { id: title; x: 16; y: 12; text: qsTr("What it brings"); font.pixelSize: 17 }
            DeckText {
                anchors { left: title.right; leftMargin: 12; right: measure.left; rightMargin: 12; baseline: title.baseline }
                font.pixelSize: 15
                readonly property bool slowed: (speed.result.held_mhz ?? 0) > 0 && speed.result.held_mhz < 0.96 * speed.result.clock_mhz
                color: slowed || speed.result.errors > 0 ? Theme.errorText : Theme.quiet
                text: Speed.running ? qsTr("Takes about 20 seconds …")
                    : speed.result.errors > 0 ? qsTr("Wrong results, this clock is too high")
                    : !speed.result.clock_mhz ? qsTr("Not measured yet at this clock")
                    : slowed ? qsTr("Really %1, only %2 under full load").arg(Fmt.unit(speed.result.clock_mhz, 0, "MHz")).arg(Fmt.unit(speed.result.held_mhz, 0, "MHz"))
                    : qsTr("Holds %1 under full load").arg(Fmt.unit(speed.result.clock_mhz, 0, "MHz"))
            }
            DeckButton {
                id: measure
                objectName: "measure"
                anchors { right: parent.right; rightMargin: 14; top: parent.top; topMargin: 8 }
                height: 40
                enabled: !page.busy
                icon: Speed.running ? "stop" : "gauge"
                text: Speed.running ? qsTr("Stop") : qsTr("Measure")
                onClicked: Speed.running ? Speed.stop() : Speed.measure()
            }
            Column {
                anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 16; rightMargin: 16; topMargin: 64 }
                spacing: 8
                SpeedRow {
                    width: parent.width
                    label: qsTr("One core")
                    value: speed.result.single
                    text: Fmt.number(value, 0)
                    usual: speed.usual("single")
                    most: 1.32 * (speed.regular?.single ?? usual ?? value ?? 1)
                    busy: ["clock", "single"].includes(Speed.step)
                }
                SpeedRow {
                    width: parent.width
                    label: qsTr("All cores")
                    value: speed.result.multi
                    text: Fmt.number(value, 0)
                    usual: speed.usual("multi")
                    most: 1.32 * (speed.regular?.multi ?? usual ?? value ?? 1)
                    busy: Speed.step === "multi"
                }
                SpeedRow {
                    width: parent.width
                    label: "RAM"
                    value: speed.result.memory
                    text: Fmt.unit(value / 1000, 1, "GB/s")
                    usual: speed.usual("memory")
                    most: 1.32 * (speed.regular?.memory ?? value ?? 1)
                    busy: Speed.step === "memory"
                }
                SpeedRow {
                    width: parent.width
                    label: "SSD"
                    value: speed.result.read
                    text: Fmt.unit(value, 0, "MB/s")
                    // What PCIe 3 with one lane can carry.
                    most: 985
                    busy: Speed.step === "disk"
                }
            }
        }

        Panel {
            id: now
            anchors { right: parent.right; rightMargin: Theme.margin; top: board.top; bottom: parent.bottom; bottomMargin: Theme.bottom }
            width: 300
            readonly property var cpu: Daemon.snapshot.cpu ?? {}
            readonly property var throttle: Daemon.snapshot.throttle ?? null
            // The last minute, only while somebody looks.
            property var clocks: []
            Connections {
                target: Daemon
                enabled: page.shown && !page.own
                function onSnapshotChanged(): void {
                    if (now.cpu.mhz)
                        now.clocks = now.clocks.concat([now.cpu.mhz]).slice(-60);
                }
            }
            Heading { x: 16; y: 12; text: qsTr("Now"); font.pixelSize: 17 }
            DeckText {
                id: big
                x: 16; y: 36
                text: Fmt.number((now.cpu.mhz ?? 0) / 1000, 1)
                font.family: Theme.display
                font.weight: Font.ExtraBold
                font.pixelSize: 44
                font.letterSpacing: -2
            }
            DeckText {
                anchors { left: big.right; leftMargin: 8; baseline: big.baseline }
                text: qsTr("of %1 GHz").arg(Fmt.number((now.cpu.max_mhz ?? page.runningArm) / 1000, 1))
                color: Theme.quiet
            }
            HistoryGraph {
                x: 10; y: 96
                width: parent.width - 26
                height: 118
                labelWidth: 34
                from: 1
                to: Math.max(2.4, (now.cpu.max_mhz ?? 2400) / 1000)
                values: now.clocks.map(c => c / 1000)
                label: value => Fmt.number(value, 1)
            }
            Column {
                anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 16; rightMargin: 16; topMargin: 224 }
                ValueRow { width: parent.width; height: 34; label: qsTr("Load"); value: Fmt.percent(now.cpu.usage) }
                ValueRow { width: parent.width; height: 34; label: qsTr("Temperature"); value: Fmt.temperature(Daemon.snapshot.temp_c) }
                ValueRow {
                    width: parent.width; height: 34
                    label: qsTr("Slowed down")
                    readonly property bool bad: !!now.throttle && (now.throttle.throttled || now.throttle.soft_limit || now.throttle.under_voltage || now.throttle.freq_capped)
                    value: !now.throttle ? Fmt.none : now.throttle.under_voltage ? qsTr("too little power") : bad ? qsTr("too hot")
                        : now.throttle.throttled_seen || now.throttle.soft_limit_seen ? qsTr("was too hot") : now.throttle.under_voltage_seen ? qsTr("had too little power") : qsTr("no")
                    tone: bad ? Theme.errorText : Theme.text
                }
                ValueRow {
                    width: parent.width; height: 34
                    label: qsTr("Profile")
                    value: Fmt.profile(Daemon.snapshot.profile)
                }
            }
            DeckText {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 16; bottomMargin: 14 }
                text: qsTr("The clock follows the work. Games that keep only one or two cores busy stay cool, even at the highest level.")
                color: Theme.quiet
                font.pixelSize: 14
                lineHeight: 1.15
                wrapMode: Text.Wrap
                elide: Text.ElideNone
            }
        }
    }

    // ---------------------------------------------------- one's own values
    Item {
        id: expert
        anchors.fill: parent
        visible: opacity > 0
        enabled: page.own
        opacity: page.own ? 1 : 0
        transform: Translate { x: (1 - expert.opacity) * 40 }
        Behavior on opacity { enabled: Theme.motion; NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic } }
        function takeFocus(): void { firstStep.focusTarget?.forceActiveFocus(); }

        Row {
            anchors { right: parent.right; rightMargin: Theme.margin + Theme.aside + 10 }
            y: 4
            spacing: 8
            DeckButton {
                objectName: "search"
                visible: !!page.tuner
                enabled: page.usable && (page.searching || !page.busy)
                text: page.searching ? qsTr("Stop searching") : qsTr("Search again")
                onClicked: page.searching ? Daemon.cancelBoot() : page.search()
            }
            DeckButton {
                icon: "back"
                text: qsTr("Levels")
                onClicked: page.stepBack()
            }
        }

        Panel {
            id: main
            anchors { left: parent.left; leftMargin: Theme.margin; right: side.left; rightMargin: Theme.gap; top: parent.top; topMargin: Theme.top; bottom: parent.bottom; bottomMargin: Theme.bottom }

            Item {
                id: headline
                x: 16; y: 10
                width: parent.width - 32
                height: 58
                DeckText {
                    id: number
                    anchors.bottom: parent.bottom
                    // What the kernel really runs at, whatever config.txt says.
                    readonly property int mhz: Daemon.snapshot.cpu?.max_mhz ?? page.running["arm-mhz"] ?? page.stockArm
                    text: Fmt.number(mhz / 1000, mhz % 100 ? 2 : 1)
                    font.family: Theme.display
                    font.weight: Font.ExtraBold
                    font.pixelSize: 50
                    font.letterSpacing: -2
                }
                Heading {
                    id: unit
                    anchors { left: number.right; leftMargin: 12; baseline: number.baseline }
                    text: "GHz"
                    font.pixelSize: 22
                }
                DeckText {
                    anchors { left: unit.right; leftMargin: 12; right: parent.right; baseline: number.baseline }
                    color: page.edited && page.different ? Theme.accent : Theme.quiet
                    font.weight: page.edited && page.different ? Font.DemiBold : Font.Normal
                    text: {
                        if (page.edited && page.different && !page.busy)
                            return page.draftIsStock ? qsTr("now, then the regular clock again") : qsTr("now, %1 after the trial start").arg(Fmt.boot(page.draft));
                        if (page.restarting)
                            return qsTr("restarting in %1 s").arg(page.boot.restart_in);
                        if (page.searching)
                            return page.test.running ? qsTr("testing %1 GHz").arg(Fmt.number(page.tuner.mhz / 1000, 1)) : qsTr("the search goes on in a moment");
                        if (page.trialRuns)
                            return page.tuner?.best ? qsTr("found, on trial until you keep it") : qsTr("on trial, until the next restart");
                        if (page.boot.restart_needed)
                            return qsTr("after a restart: %1").arg(Fmt.boot(page.boot.saved));
                        if (page.boot.last)
                            return qsTr("last trial with %1: %2").arg(Fmt.boot(page.boot.last.config)).arg(Fmt.verdict(page.boot.last.verdict));
                        return Object.keys(page.running).length && Fmt.boot(page.running) !== Fmt.boot({}) ? Fmt.boot(page.running) : qsTr("the regular clock");
                    }
                }
            }

            // From the regular clock up to the highest one that is worth trying.
            Row {
                id: bars
                readonly property var clocks: {
                    const list = [];
                    const top = Math.max(3000, ...(page.tuner?.steps ?? []).map(s => s.mhz));
                    for (let mhz = page.stockArm; mhz <= top; mhz += 100)
                        list.push(mhz);
                    return list;
                }
                anchors { left: headline.left; right: headline.right; top: headline.bottom; topMargin: 6; bottom: strip.top; bottomMargin: 14 }
                spacing: 12
                visible: !!page.tuner
                Repeater {
                    model: bars.clocks
                    ClockBar {
                        required property int modelData
                        required property int index
                        width: (bars.width - bars.spacing * (bars.clocks.length - 1)) / bars.clocks.length
                        height: bars.height
                        mhz: modelData
                        level: 0.38 + 0.62 * index / Math.max(1, bars.clocks.length - 1)
                        step: page.tuner?.steps.find(s => s.mhz === modelData) ?? null
                        active: page.searching && page.tuner.mhz === modelData
                        progress: page.test.running ? page.test.elapsed / Math.max(1, page.test.seconds) : 0
                    }
                }
            }

            Column {
                anchors { left: headline.left; right: headline.right; verticalCenter: bars.verticalCenter }
                spacing: 14
                visible: !page.tuner
                Heading { text: qsTr("How far does this Pi go?"); font.pixelSize: 19 }
                DeckText {
                    width: parent.width
                    wrapMode: Text.Wrap
                    elide: Text.ElideNone
                    lineHeight: 1.25
                    color: Theme.quiet
                    text: qsTr("Pi-Deck can find the highest clock by itself: it goes up in steps of 100 MHz, checks each one under full load and restarts in between. That takes about half an hour, and it goes on by itself after every start. What it finds is on trial until you keep it.")
                }
                DeckButton {
                    objectName: "search"
                    height: 50
                    enabled: page.usable && !page.busy
                    icon: "gauge"
                    text: qsTr("Find the limit")
                    onClicked: page.search()
                }
            }

            Rectangle {
                id: strip
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 1 }
                height: 80
                color: "transparent"
                Rectangle { x: 16; width: parent.width - 32; height: 1; color: Theme.line }
                Column {
                    anchors { left: parent.left; leftMargin: 16; right: testButtons.left; rightMargin: 16; verticalCenter: parent.verticalCenter }
                    spacing: 1
                    DeckText {
                        width: parent.width
                        text: page.test.running ? qsTr("Stress test, %1 of %2 s").arg(page.test.elapsed).arg(page.test.seconds)
                            : page.test.verdict ? qsTr("Stress test: %1").arg(Fmt.verdict(page.test.verdict)) : qsTr("Stress test")
                        color: page.test.verdict && !["passed", "cancelled"].includes(page.test.verdict) ? Theme.errorText : Theme.text
                        font.weight: Font.DemiBold
                    }
                    DeckText {
                        width: parent.width
                        text: page.test.rounds > 0 ? qsTr("%1 checks, %2 errors, at most %3").arg(Fmt.number(page.test.rounds, 0)).arg(page.test.errors).arg(Fmt.temperature(page.test.peak_c))
                                                   : qsTr("Loads all cores and checks their arithmetic")
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
                        color: Theme.quiet
                        font.pixelSize: 14
                    }
                }
                Row {
                    id: testButtons
                    anchors { right: parent.right; rightMargin: 15; verticalCenter: parent.verticalCenter }
                    spacing: 6
                    DeckButton {
                        visible: !!page.test.running && !page.searching
                        text: qsTr("Stop")
                        onClicked: Daemon.cancelBoot()
                    }
                    Repeater {
                        model: [2, 10, 30]
                        DeckButton {
                            required property int modelData
                            visible: !page.test.running && !page.searching
                            enabled: page.usable && !page.busy
                            padding: 14
                            text: qsTr("%1 min").arg(modelData)
                            onClicked: Daemon.stressTest(modelData * 60)
                        }
                    }
                }
            }
        }

        Panel {
            id: side
            anchors { right: parent.right; rightMargin: Theme.margin; top: main.top; bottom: parent.bottom; bottomMargin: Theme.bottom }
            width: 300
            Column {
                x: 16; y: 12
                width: parent.width - 32
                spacing: 6
                enabled: page.usable && !page.busy
                opacity: enabled ? 1 : 0.6
                Stepper {
                    id: firstStep
                    width: parent.width; height: 48
                    label: qsTr("Processor clock")
                    value: Fmt.unit(page.arm, 0, "MHz")
                    canLess: page.arm > 1500
                    canMore: page.arm < (page.limits.arm_mhz ?? 3200)
                    onLess: page.edit(() => page.arm -= 50)
                    onMore: page.edit(() => page.arm += 50)
                }
                Stepper {
                    width: parent.width; height: 48
                    label: qsTr("Voltage")
                    value: "+" + page.millivolts + " mV"
                    canLess: page.millivolts > 0
                    canMore: page.millivolts < (page.limits.voltage_mv ?? 60)
                    onLess: page.edit(() => page.millivolts -= 5)
                    onMore: page.edit(() => page.millivolts += 5)
                }
                Stepper {
                    width: parent.width; height: 48
                    label: qsTr("GPU clock")
                    value: Fmt.unit(page.gpu, 0, "MHz")
                    canLess: page.gpu > 500
                    canMore: page.gpu < (page.limits.gpu_mhz ?? 1200)
                    onLess: page.edit(() => page.gpu -= 20)
                    onMore: page.edit(() => page.gpu += 20)
                }
                Item { width: 1; height: 2 }
                ChoiceRow {
                    objectName: "pcie"
                    width: parent.width; height: 44
                    buttonHeight: 32
                    padding: 12
                    // Gen 2 is what the Pi does by itself.
                    label: qsTr("SSD, PCIe")
                    options: [{ value: false, label: "Gen 2" }, { value: true, label: "Gen 3" }]
                    current: page.pcie
                    onPicked: value => page.edit(() => page.pcie = value)
                }
                SwitchRow {
                    width: parent.width; height: 44
                    label: qsTr("Full USB current")
                    on: page.usb
                    onToggled: page.edit(() => page.usb = !page.usb)
                }
                SwitchRow {
                    width: parent.width; height: 44
                    enabled: page.boot.small_pages_possible ?? false
                    label: qsTr("4K kernel")
                    on: page.pages
                    onToggled: page.edit(() => page.pages = !page.pages)
                }
            }
            Row {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 14 }
                height: 52
                spacing: 8
                DeckButton {
                    visible: page.restarting || page.trialRuns && !page.searching && !page.edited
                    width: page.restarting ? parent.width : (parent.width - 8) / 2
                    height: parent.height
                    padding: 0
                    text: page.restarting ? qsTr("Stop the restart (%1)").arg(page.boot.restart_in) : qsTr("Drop")
                    onClicked: {
                        if (page.restarting) {
                            Daemon.cancelBoot();
                            return;
                        }
                        page.confirmRequested(qsTr("Back to the old values?"), qsTr("The deck restarts for this."), qsTr("Restart"), () => {
                            Daemon.cancelBoot();
                            Session.reboot();
                        });
                    }
                }
                DeckButton {
                    visible: page.trialRuns && !page.searching && !page.edited && !page.restarting
                    width: (parent.width - 8) / 2
                    height: parent.height
                    padding: 0
                    primary: true
                    fontSize: 17
                    text: qsTr("Keep")
                    onClicked: Daemon.keepBoot()
                }
                DeckButton {
                    // The saved values wait for a restart.
                    visible: !page.restarting && !page.edited && (page.boot.restart_needed ?? false)
                    width: parent.width
                    height: parent.height
                    primary: true
                    fontSize: 17
                    text: qsTr("Restart")
                    onClicked: page.confirmRequested(qsTr("Restart the deck?"), qsTr("Open programs are closed."), qsTr("Restart"), () => Session.reboot())
                }
                DeckButton {
                    visible: !page.restarting && (page.edited || !page.trialRuns && !page.boot.restart_needed || page.searching)
                    width: parent.width
                    height: parent.height
                    primary: page.different
                    fontSize: 17
                    enabled: page.usable && !page.busy && page.different
                    text: page.draftIsStock && page.different ? qsTr("Back to regular") : qsTr("Trial start")
                    onClicked: page.begin()
                    // Nothing on the right counts before this.
                    SequentialAnimation on scale {
                        running: page.shown && page.edited && page.different && !page.busy && Theme.motion
                        loops: 3
                        NumberAnimation { to: 1.03; duration: 260; easing.type: Easing.InOutQuad }
                        NumberAnimation { to: 1; duration: 260; easing.type: Easing.InOutQuad }
                        PauseAnimation { duration: 500 }
                    }
                }
            }
        }
        DeckText {
            anchors.centerIn: main
            width: main.width - 100
            visible: Daemon.connected && page.boot.available === false
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: qsTr("This only works on a Raspberry Pi 5.")
            font.weight: Font.DemiBold
        }
    }
}
