import QtQuick
import PiDeck

// Everything about the deck on one page. Each tile leads to a page of its own.
Item {
    id: page

    // Set by the host while this page is the open one.
    property bool shown: false
    signal openRequested(string id)
    signal growRequested(string id, var tile)
    readonly property var hints: [
        { key: "Enter", label: qsTr("Open") },
        { key: "Esc", label: qsTr("Back") }
    ]
    readonly property string note: snapshot.simulated ? qsTr("Simulated readings") : ""
    readonly property Item entry: processor
    readonly property int historyPoints: 150

    readonly property var snapshot: Daemon.snapshot
    readonly property var throttle: snapshot.throttle ?? {}
    readonly property var finding: Daemon.findings.length > 0 ? Fmt.finding(Daemon.findings[0]) : null
    readonly property var tunnel: Tunnels.list.find(t => t.on) ?? null
    // Changes since the same time a week ago.
    readonly property int recent: {
        const since = Date.now() / 1000 - 7 * 86400;
        return Daemon.journal.filter(e => e.time > since).length;
    }
    onShownChanged: if (shown && Daemon.connected) Daemon.checkHealth()

    Flickable {
        id: scroll
        anchors { fill: parent; topMargin: Theme.top - 6 }
        contentHeight: grid.height + 6 + Theme.bottom
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Item {
            id: grid
            readonly property int gap: Theme.gap
            readonly property real one: (width - 3 * gap) / 4
            readonly property real two: 2 * one + gap
            readonly property int high: 196
            readonly property int low: 124
            function column(n: int): real { return n * (one + gap); }
            function line(n: int): real { return n === 0 ? 0 : high + gap + (n - 1) * (low + gap); }
            x: Theme.margin; y: 6
            width: scroll.width - 2 * Theme.margin
            height: line(4) - gap

            InfoTile {
                objectName: "tile-monitor"
                id: processor
                width: grid.two; height: grid.high
                icon: "chip"
                label: qsTr("Processor")
                aside: qsTr("last 10 minutes")
                onOpened: page.growRequested("monitor", this)
                DeckText {
                    id: heat
                    text: Fmt.degrees(page.snapshot.temp_c)
                    font.family: Theme.display
                    font.weight: Font.ExtraBold
                    font.pixelSize: 46
                    font.letterSpacing: -2
                }
                DeckText {
                    anchors { right: parent.right; baseline: heat.baseline }
                    text: Fmt.clock(page.snapshot.cpu?.mhz) + "   " + qsTr("%1 busy").arg(Fmt.percent(page.snapshot.cpu?.usage))
                    font.weight: Font.Medium
                }
                LineShape {
                    anchors { left: parent.left; right: parent.right; top: heat.bottom; topMargin: 4; bottom: parent.bottom }
                    textureSize: Qt.size(Math.ceil(width * Theme.scale), Math.ceil(height * Theme.scale))
                    color: Theme.cool
                    fill: 0.2
                    lineWidth: 2.5
                    points: {
                        const list = Daemon.history.map(p => p.temp_c).filter(v => v !== undefined && v !== null);
                        if (list.length < 2 || width <= 0)
                            return [];
                        const low = Math.min(35, ...list), high = Math.max(70, ...list);
                        return list.map((v, i) => Qt.point(i / (list.length - 1) * width, 2 + (height - 2) * (1 - (v - low) / (high - low))));
                    }
                }
            }
            InfoTile {
                objectName: "tile-processes"
                x: grid.column(2)
                width: grid.one; height: grid.high
                icon: "list"
                label: qsTr("Memory")
                value: Fmt.number(page.snapshot.memory ? page.snapshot.memory.used_mb / 1024 : undefined, 1)
                unit: page.snapshot.memory ? qsTr("of %1").arg(Fmt.unit(page.snapshot.memory.total_mb / 1024, 0, "GB")) : ""
                detail: Mind.loaded !== "" ? qsTr("local AI is awake") : qsTr("programs and processes")
                share: page.snapshot.memory ? page.snapshot.memory.used_mb / page.snapshot.memory.total_mb : 0
                onOpened: page.growRequested("processes", this)
            }
            InfoTile {
                objectName: "tile-fan"
                x: grid.column(3)
                width: grid.one; height: grid.high
                icon: "fan"
                label: qsTr("Fan")
                value: Fmt.number(page.snapshot.fan?.percent, 0)
                unit: "%"
                detail: page.snapshot.fan?.rpm ? qsTr("%1 rpm").arg(Fmt.number(page.snapshot.fan.rpm, 0)) : qsTr("follows the heat")
                share: (page.snapshot.fan?.percent ?? 0) / 100
                onOpened: page.growRequested("fan", this)
            }

            InfoTile {
                objectName: "tile-storage"
                y: grid.line(1)
                width: grid.one; height: grid.low
                icon: "drive"
                label: qsTr("Storage")
                value: Fmt.number(page.snapshot.disk?.free_gb, 0)
                unit: qsTr("GB free")
                share: page.snapshot.disk ? 1 - page.snapshot.disk.free_gb / page.snapshot.disk.total_gb : 0
                limits: [0.7, 0.85, 0.95]
                onOpened: page.growRequested("storage", this)
            }
            InfoTile {
                objectName: "tile-network"
                x: grid.column(1); y: grid.line(1)
                width: grid.one; height: grid.low
                icon: Network.kind === "ethernet" ? "link" : "wifi"
                label: qsTr("Network")
                word: true
                value: Network.kind === "wifi" ? Network.name : Network.kind ? qsTr("Cable") : qsTr("No network")
                detail: Network.address
                onOpened: page.growRequested("network", this)
            }
            InfoTile {
                objectName: "tile-check"
                id: diagnostics
                x: grid.column(2); y: grid.line(1)
                width: grid.two; height: grid.low
                icon: "shield"
                label: qsTr("Diagnostics")
                aside: Daemon.checking ? qsTr("is looking …") : ""
                word: true
                alarming: page.finding !== null
                value: page.finding ? (Daemon.findings.length > 1 ? qsTr("%n thing(s) to look at", "", Daemon.findings.length) : page.finding.title) : qsTr("Everything is fine")
                detail: page.finding ? (Daemon.findings.length > 1 ? page.finding.title : qsTr("Tap to see what helps")) : qsTr("Scripts look for known problems every half hour")
                onOpened: page.growRequested("check", this)
            }

            InfoTile {
                objectName: "tile-clock"
                y: grid.line(2)
                width: grid.one; height: grid.low
                icon: "gauge"
                label: qsTr("Performance")
                word: true
                value: Fmt.profile(page.snapshot.profile)
                detail: page.throttle.throttled || page.throttle.soft_limit ? qsTr("too hot, slowed down") : qsTr("up to %1").arg(Fmt.clock(page.snapshot.cpu?.limit_mhz))
                onOpened: page.growRequested("clock", this)
            }
            InfoTile {
                objectName: "tile-power"
                x: grid.column(1); y: grid.line(2)
                width: grid.one; height: grid.low
                icon: "bolt"
                label: qsTr("Power")
                alarming: page.throttle.under_voltage ?? false
                value: Fmt.number(page.snapshot.power?.total_w, 1)
                unit: "W"
                detail: page.throttle.under_voltage ? qsTr("voltage too low") : page.throttle.under_voltage_seen ? qsTr("voltage was too low") : qsTr("voltage is fine")
                onOpened: page.growRequested("power", this)
            }
            InfoTile {
                objectName: "tile-updates"
                x: grid.column(2); y: grid.line(2)
                width: grid.one; height: grid.low
                icon: "download"
                label: qsTr("Updates")
                word: true
                alarming: !!Daemon.update.offered
                value: Daemon.update.offered ? qsTr("Version %1").arg(Daemon.update.offered.version ?? "") : qsTr("Up to date")
                detail: Daemon.update.offered ? qsTr("ready to install") : "Pi-Deck " + (Daemon.update.installed ?? Session.version)
                onOpened: page.growRequested("updates", this)
            }
            InfoTile {
                objectName: "tile-history"
                x: grid.column(3); y: grid.line(2)
                width: grid.one; height: grid.low
                icon: "history"
                label: qsTr("History")
                word: true
                value: page.recent > 0 ? qsTr("%n change(s)", "", page.recent) : qsTr("No changes")
                detail: qsTr("this week")
                onOpened: page.growRequested("history", this)
            }

            InfoTile {
                objectName: "tile-tweaks"
                y: grid.line(3)
                width: grid.one; height: grid.low
                icon: "tools"
                label: qsTr("Optimise")
                word: true
                value: qsTr("Switches")
                detail: qsTr("that fit a handheld")
                onOpened: page.growRequested("tweaks", this)
            }
            InfoTile {
                objectName: "tile-services"
                x: grid.column(1); y: grid.line(3)
                width: grid.one; height: grid.low
                icon: "server"
                label: qsTr("Services")
                word: true
                value: qsTr("Background")
                detail: qsTr("start and stop")
                onOpened: page.growRequested("services", this)
            }
            InfoTile {
                objectName: "tile-remote"
                x: grid.column(2); y: grid.line(3)
                width: grid.one; height: grid.low
                icon: "remote"
                label: qsTr("Remote")
                word: true
                value: Prefs.remote ? qsTr("On") : qsTr("Off")
                detail: qsTr("this screen in a browser")
                onOpened: page.growRequested("remote", this)
            }
            InfoTile {
                objectName: "tile-tunnel"
                x: grid.column(3); y: grid.line(3)
                width: grid.one; height: grid.low
                icon: "lock"
                label: "VPN"
                word: true
                value: page.tunnel?.name ?? (Tunnels.list.length > 0 ? qsTr("Off") : qsTr("No tunnel"))
                detail: page.tunnel ? qsTr("everything goes through it") : qsTr("into your own network")
                onOpened: page.growRequested("tunnel", this)
            }
        }
    }
}
