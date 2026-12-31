import QtQuick
import PiDeck

Item {
    id: page

    // Set by the host while this page is the open one.
    property bool shown: false
    signal confirmRequested(string title, string text, string action, var callback)

    signal menuRequested(string title, string text, var entries, var callback, var refused)
    readonly property var hints: [
        { key: "← →", label: qsTr("Change") },
        { key: "Tab", label: qsTr("Next area") },
        { key: "Esc", label: qsTr("Back") }
    ]
    function land(): void { firstRow.focusTarget.forceActiveFocus(); }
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
    // The voltage follows the clock until the user wants another one.
    property bool byHand: false
    // What most Pi 5 need.
    function fitting(mhz: int): int { return mhz <= 2600 ? 0 : mhz <= 2800 ? 20 : mhz <= 2900 ? 35 : 50; }
    function clock(mhz: int): void {
        edit(() => {
            arm = mhz;
            if (!byHand)
                millivolts = Math.min(fitting(mhz), limits.voltage_mv ?? 60);
        });
    }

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
        byHand = millivolts !== fitting(arm);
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

    readonly property int runningArm: running["arm-mhz"] ?? stockArm
    readonly property int runningGpu: running["gpu-mhz"] ?? stockGpu
    readonly property bool plain: runningArm === stockArm && runningGpu === stockGpu
    readonly property bool failed: trialRuns && !!test.verdict && !["passed", "cancelled"].includes(test.verdict)
    readonly property bool changing: edited && different && !busy

    // What there is to say, in one place.
    readonly property string story: {
        if (boot.available === false)
            return qsTr("This only works on a Raspberry Pi 5.");
        if (restarting)
            return qsTr("The deck restarts in %1 s").arg(boot.restart_in);
        if (searching)
            return test.running ? qsTr("Tries %1 GHz, %2 of %3 s").arg(Fmt.number(tuner.mhz / 1000, 1)).arg(test.elapsed).arg(test.seconds) : qsTr("The search goes on in a moment");
        if (test.running)
            return qsTr("Checks every result under full load, %1 of %2 s. Programs may be slow meanwhile.").arg(test.elapsed).arg(test.seconds);
        if (changing)
            return draftIsStock ? qsTr("Back to what the Pi does by itself, after a restart.")
                : arm > 2800 ? qsTr("Not every Pi 5 can do this. It is only a trial: if it hangs, switch the deck off and on and it is as before.")
                             : qsTr("Runs on trial for one start. If it hangs, switch the deck off and on and it is as before.");
        if (trialRuns) {
            if (test.verdict === "passed")
                return qsTr("Passed, at most %1. Keep it and it stays after every start.").arg(Fmt.temperature(test.peak_c));
            if (failed)
                return qsTr("Not passed: %1. This deck needs less clock or more voltage.").arg(Fmt.verdict(test.verdict));
            return qsTr("Runs on trial until the next start. Check it for two minutes, then keep it.");
        }
        if (boot.restart_needed)
            return qsTr("Saved, but only a restart brings it.");
        if (test.verdict && test.rounds > 0)
            return qsTr("Last check: %1, %2 errors, at most %3").arg(Fmt.verdict(test.verdict)).arg(test.errors).arg(Fmt.temperature(test.peak_c));
        if (boot.last && boot.last.verdict !== "passed")
            return qsTr("The last trial with %1 did not work: %2").arg(Fmt.boot(boot.last.config)).arg(Fmt.verdict(boot.last.verdict));
        return plain ? qsTr("The regular clock. Move the first slider to make the deck faster.") : qsTr("Runs with %1.").arg(Fmt.boot(running));
    }

    Connections {
        target: Speed
        function onFailed(reason: string): void { page.confirmRequested(qsTr("It could not be measured"), reason, qsTr("Close"), () => {}); }
    }

    Row {
        anchors { right: parent.right; rightMargin: Theme.margin + Theme.aside + 10 }
        y: 4
        spacing: 8
        DeckButton {
            floating: true
            objectName: "search"
            height: 48
            enabled: page.usable && (page.searching || !page.busy)
            icon: page.searching ? "stop" : "up"
            text: page.searching ? qsTr("Stop searching") : qsTr("Find the limit")
            onClicked: page.searching ? Daemon.cancelBoot() : page.search()
        }
        DeckButton {
            floating: true
            objectName: "stress"
            height: 48
            visible: !page.searching
            enabled: page.usable && !page.busy
            icon: "pulse"
            text: qsTr("Stress test")
            onClicked: page.menuRequested(qsTr("Stress test"), qsTr("Loads all cores and checks their arithmetic. It shows whether the clock is stable and how hot the deck gets."),
                [2, 10, 30].map(m => ({ id: String(m), icon: "timer", label: qsTr("%1 minutes").arg(m) })), id => Daemon.stressTest(Number(id) * 60), null)
        }
    }

    Panel {
        id: board
        anchors { left: parent.left; leftMargin: Theme.margin; right: now.left; rightMargin: Theme.gap; top: parent.top; topMargin: Theme.top; bottom: parent.bottom; bottomMargin: Theme.bottom }

        Column {
            id: rows
            x: 18; y: 14
            width: parent.width - 36
            // Little room next to a banner.
            readonly property real spare: board.height - 24 - 3 * 66 - end.height
            readonly property real line: Math.max(46, Math.min(56, spare / 3 - 4))
            spacing: Math.max(0, Math.min(8, (spare - 3 * line - 8) / 7))
            enabled: page.usable && !page.busy
            opacity: page.searching ? 0 : enabled ? 1 : 0.6
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Theme.normal } }
            TuneRow {
                id: firstRow
                objectName: "arm"
                width: parent.width
                label: qsTr("Processor")
                note: page.arm === page.stockArm ? qsTr("as delivered") : page.arm > page.stockArm ? qsTr("+%1 %").arg(Math.round((page.arm / page.stockArm - 1) * 100)) : qsTr("cooler and slower")
                text: Fmt.unit(page.arm / 1000, 2, "GHz")
                from: 1500; to: page.limits.arm_mhz ?? 3200; step: 50
                usual: page.stockArm
                value: page.arm
                changed: page.arm !== page.runningArm
                onMoved: value => page.clock(value)
            }
            TuneRow {
                width: parent.width
                label: qsTr("Voltage")
                note: !page.byHand ? qsTr("follows the clock") : page.millivolts < page.fitting(page.arm) ? qsTr("little for this clock") : page.millivolts > page.fitting(page.arm) ? qsTr("more than usual, runs hotter") : qsTr("suits the clock")
                text: "+" + page.millivolts + " mV"
                from: 0; to: page.limits.voltage_mv ?? 60; step: 5
                value: page.millivolts
                changed: page.millivolts !== (page.running["voltage-mv"] ?? 0)
                onMoved: value => { page.byHand = true; page.edit(() => page.millivolts = value); }
            }
            TuneRow {
                width: parent.width
                label: qsTr("Graphics")
                note: page.gpu === page.stockGpu ? qsTr("as delivered") : qsTr("for games")
                text: Fmt.unit(page.gpu, 0, "MHz")
                from: 500; to: page.limits.gpu_mhz ?? 1200; step: 20
                usual: page.stockGpu
                value: page.gpu
                changed: page.gpu !== page.runningGpu
                onMoved: value => page.edit(() => page.gpu = value)
            }
            Rectangle { width: parent.width; height: 1; color: Theme.line }
            component Extra: SwitchRow {
                property bool running
                x: -14
                width: rows.width + 28
                height: rows.line
                plain: true
                underline: false
                // What it says is how it is, or how it is going to be.
                readonly property bool changed: on !== running
                detailTone: changed ? Theme.accent : Theme.quiet
                property string now
                detail: changed ? qsTr("%1, from the next start").arg(now) : now
            }
            Extra {
                objectName: "pcie"
                label: qsTr("Faster SSD")
                now: on ? qsTr("PCIe Gen 3, about twice as fast") : qsTr("PCIe Gen 2, as delivered")
                on: page.pcie
                running: !!page.running["pcie-gen3"]
                onToggled: page.edit(() => page.pcie = !page.pcie)
            }
            Extra {
                label: qsTr("Full USB current")
                now: on ? qsTr("1.6 A for all ports, needs a 5 A supply") : qsTr("600 mA for all ports together")
                on: page.usb
                running: !!page.running["usb-full-current"]
                onToggled: page.edit(() => page.usb = !page.usb)
            }
            Extra {
                enabled: page.boot.small_pages_possible ?? false
                label: qsTr("Kernel for Wine and Steam")
                now: on ? qsTr("The 4K kernel runs, both need it") : qsTr("The 16K kernel runs, a little faster")
                on: page.pages
                running: !!page.running["small-pages"]
                onToggled: page.edit(() => page.pages = !page.pages)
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
            anchors { left: parent.left; right: parent.right; top: parent.top; bottom: end.top; margins: 18 }
            spacing: 12
            visible: page.searching
            Repeater {
                model: bars.visible ? bars.clocks : []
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

        Item {
            id: end
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 18; rightMargin: 14; bottomMargin: 10 }
            height: 50
            Rectangle { anchors { left: parent.left; right: parent.right; rightMargin: 4; bottom: parent.top; bottomMargin: 2 } height: 1; color: Theme.line }
            DeckText {
                anchors { left: parent.left; right: actions.left; rightMargin: 14; verticalCenter: parent.verticalCenter }
                wrapMode: Text.Wrap
                elide: Text.ElideRight
                maximumLineCount: 3
                font.pixelSize: 15
                lineHeight: 1.1
                color: page.failed && !page.changing ? Theme.errorText : Theme.quiet
                text: page.story
            }
            Row {
                id: actions
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                height: 48
                spacing: 8
                DeckButton {
                    objectName: "stop"
                    visible: page.busy
                    height: parent.height
                    text: qsTr("Stop")
                    onClicked: Daemon.cancelBoot()
                }
                DeckButton {
                    objectName: "undo"
                    visible: page.changing
                    height: parent.height
                    width: 48
                    icon: "undo"
                    Accessible.name: qsTr("As it was")
                    onClicked: { page.edited = false; page.load(); }
                }
                DeckButton {
                    objectName: "drop"
                    visible: page.trialRuns && !page.busy && !page.changing
                    height: parent.height
                    text: qsTr("Drop")
                    onClicked: page.confirmRequested(qsTr("Back to the old values?"), qsTr("The deck restarts for this."), qsTr("Restart"), () => { Daemon.cancelBoot(); Session.reboot(); })
                }
                DeckButton {
                    objectName: "check"
                    visible: page.trialRuns && !page.busy && !page.changing && page.test.verdict !== "passed"
                    height: parent.height
                    primary: true
                    text: qsTr("Check, 2 min")
                    onClicked: Daemon.stressTest(120)
                }
                DeckButton {
                    objectName: "keep"
                    visible: page.trialRuns && !page.busy && !page.changing && page.test.verdict === "passed"
                    height: parent.height
                    primary: true
                    text: qsTr("Keep")
                    onClicked: Daemon.keepBoot()
                }
                DeckButton {
                    visible: !page.busy && !page.changing && !page.trialRuns && (page.boot.restart_needed ?? false)
                    height: parent.height
                    primary: true
                    text: qsTr("Restart")
                    onClicked: page.confirmRequested(qsTr("Restart the deck?"), qsTr("Open programs are closed."), qsTr("Restart"), () => Session.reboot())
                }
                DeckButton {
                    objectName: "change"
                    visible: page.changing
                    height: parent.height
                    primary: true
                    enabled: page.usable
                    text: page.draftIsStock ? qsTr("Restart") : qsTr("Try it")
                    onClicked: page.begin()
                }
            }
        }
    }

    Panel {
        id: speed
        anchors { left: now.left; right: now.right; bottom: parent.bottom; bottomMargin: Theme.bottom }
        height: 232
        readonly property var result: Speed.results.find(r => r.arm_mhz === page.runningArm && r.gpu_mhz === page.runningGpu) ?? ({})
        readonly property var regular: Speed.results.find(r => r.arm_mhz === page.stockArm && r.gpu_mhz === page.stockGpu) ?? null
        // Without a measurement at the regular clock it can be worked out
        // for the processor, but not for memory and SSD.
        function usual(what: string): var {
            if (page.plain)
                return undefined;
            if (regular?.[what])
                return regular[what];
            return ["single", "multi"].includes(what) && result[what] && result.clock_mhz ? result[what] * page.stockArm / result.clock_mhz : undefined;
        }
        Heading { id: title; x: 18; anchors.verticalCenter: measure.verticalCenter; text: qsTr("Benchmark"); font.pixelSize: 17 }
        DeckText {
            anchors { left: parent.left; right: parent.right; leftMargin: 18; rightMargin: 14; top: measure.bottom; topMargin: 6 }
            font.pixelSize: 14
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
            anchors { right: parent.right; rightMargin: 10; top: parent.top; topMargin: 10 }
            height: 40
            enabled: !page.busy
            icon: Speed.running ? "stop" : "gauge"
            text: Speed.running ? qsTr("Stop") : qsTr("Measure")
            onClicked: Speed.running ? Speed.stop() : Speed.measure()
        }
        Grid {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 18; rightMargin: 18; bottomMargin: 14 }
            columns: 2
            columnSpacing: 22
            rowSpacing: 6
            readonly property real one: (width - columnSpacing) / 2
            ResultTile {
                width: parent.one
                label: qsTr("One core")
                value: speed.result.single
                text: Fmt.number(value, 0)
                usual: speed.usual("single")
                most: 1.32 * (speed.regular?.single ?? usual ?? value ?? 1)
                busy: ["clock", "single"].includes(Speed.step)
            }
            ResultTile {
                width: parent.one
                label: qsTr("All cores")
                value: speed.result.multi
                text: Fmt.number(value, 0)
                usual: speed.usual("multi")
                most: 1.32 * (speed.regular?.multi ?? usual ?? value ?? 1)
                busy: Speed.step === "multi"
            }
            ResultTile {
                width: parent.one
                label: "RAM"
                value: speed.result.memory
                text: Fmt.number(value / 1000, 1)
                unit: "GB/s"
                usual: speed.usual("memory")
                most: 1.32 * (speed.regular?.memory ?? value ?? 1)
                busy: Speed.step === "memory"
            }
            ResultTile {
                width: parent.one
                label: "SSD"
                value: speed.result.read
                text: Fmt.number(value, 0)
                unit: "MB/s"
                // What PCIe 3 with one lane can carry.
                most: 985
                busy: Speed.step === "disk"
            }
        }
    }

    Panel {
        id: now
        anchors { right: parent.right; rightMargin: Theme.margin; top: board.top; bottom: speed.top; bottomMargin: Theme.gap }
        width: 280
        readonly property var cpu: Daemon.snapshot.cpu ?? {}
        readonly property var throttle: Daemon.throttle.throttled === undefined ? null : Daemon.throttle
        // The last minute, only while somebody looks.
        property var clocks: []
        Connections {
            target: Daemon
            enabled: page.shown
            function onSnapshotChanged(): void {
                if (now.cpu.mhz)
                    now.clocks = now.clocks.concat([now.cpu.mhz]).slice(-60);
            }
        }
        DeckText { x: 18; y: 14; text: qsTr("Runs right now"); color: Theme.quiet; font.pixelSize: 15 }
        Rectangle {
            anchors { right: parent.right; rightMargin: 14; top: parent.top; topMargin: 11 }
            visible: page.trialRuns
            width: badge.implicitWidth + 18; height: 26; radius: 13
            color: Theme.accent
            DeckText { id: badge; anchors.centerIn: parent; text: qsTr("on trial"); color: Theme.accentText; font.pixelSize: 14; font.weight: Font.DemiBold }
        }
        DeckText {
            id: big
            x: 16; y: 32
            text: Fmt.number((now.cpu.mhz ?? 0) / 1000, 1)
            font.family: Theme.display
            font.weight: Font.ExtraBold
            font.pixelSize: 54
            font.letterSpacing: -3
        }
        DeckText {
            anchors { left: big.right; leftMargin: 9; baseline: big.baseline }
            text: qsTr("of %1 GHz").arg(Fmt.number((now.cpu.max_mhz ?? page.runningArm) / 1000, 1))
            color: Theme.quiet
        }
        HistoryGraph {
            x: 10
            anchors { top: parent.top; topMargin: 100; bottom: facts.top; bottomMargin: 6 }
            visible: height > 50
            width: parent.width - 26
            labelWidth: 34
            from: 1
            to: Math.max(2.4, (now.cpu.max_mhz ?? 2400) / 1000)
            values: now.clocks.map(c => c / 1000)
            label: value => Fmt.number(value, 1)
        }
        Column {
            id: facts
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 18; rightMargin: 18; bottomMargin: 10 }
            ValueRow { width: parent.width; height: 30; label: qsTr("Temperature"); value: Fmt.temperature(Daemon.snapshot.temp_c) }
            ValueRow {
                width: parent.width; height: 30
                label: qsTr("Slowed down")
                readonly property bool bad: !!now.throttle && (now.throttle.throttled || now.throttle.soft_limit || now.throttle.under_voltage || now.throttle.freq_capped)
                value: !now.throttle ? Fmt.none : now.throttle.under_voltage ? qsTr("too little power") : bad ? qsTr("too hot")
                    : now.throttle.throttled_seen || now.throttle.soft_limit_seen ? qsTr("was too hot") : now.throttle.under_voltage_seen ? qsTr("had too little power") : qsTr("no")
                tone: bad ? Theme.errorText : Theme.text
            }
        }
    }
}
