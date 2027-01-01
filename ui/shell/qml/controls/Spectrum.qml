import QtQuick
import PiDeck

// Who sends where. Each network is an arch as wide as the frequencies it takes
// and as high as its signal.
Item {
    id: view

    property var nets: []
    property string band: "2.4"
    property string chosen
    // Names, channels and lines.
    property bool detailed: true
    readonly property var here: nets.filter(n => n.band === band)
    readonly property int below: detailed ? 26 : 0
    readonly property real floor: height - below

    // Between the parts nobody may send, so they stand next to each other.
    readonly property var parts: band === "2.4" ? [[2398, 2486]] : [[5164, 5336], [5484, 5846]]
    readonly property var marks: band === "2.4" ? [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13] : [36, 44, 52, 60, 100, 108, 116, 124, 132, 140, 149, 157, 165]
    readonly property real gap: 16
    readonly property real wide: parts.reduce((sum, p) => sum + p[1] - p[0], 0)
    function at(mhz: real): real {
        const each = (width - gap * (parts.length - 1)) / wide;
        let x = 0;
        for (const part of parts) {
            if (mhz <= part[1])
                return x + Math.max(0, mhz - part[0]) * each;
            x += (part[1] - part[0]) * each + gap;
        }
        return width;
    }
    function middle(channel: int): real { return at(band === "2.4" ? 2407 + 5 * channel : 5000 + 5 * channel); }
    // The strongest are named, as long as there is room.
    readonly property var names: {
        if (!detailed || width <= 0)
            return [];
        const taken = [], list = [];
        const order = here.slice().sort((a, b) => (b.mine - a.mine) || ((b.bssid === chosen) - (a.bssid === chosen)) || b.signal - a.signal);
        for (const net of order) {
            const name = Air.network(net), w = Math.min(130, name.length * 8.2 + 10), x = Math.max(0, Math.min(width - w, (at(net.low) + at(net.high) - w) / 2));
            const y = Math.max(0, floor - Air.share(net.signal) * (floor - 24) - 21);
            if (taken.some(t => x < t.x + t.w + 6 && t.x < x + w + 6 && Math.abs(t.y - y) < 20))
                continue;
            taken.push({ x: x, y: y, w: w });
            list.push({ name: name, x: x, y: y, w: w, bssid: net.bssid, mine: net.mine });
        }
        return list;
    }

    Repeater {
        model: view.detailed ? [0.25, 0.5, 0.75] : []
        Rectangle {
            required property real modelData
            y: view.floor - modelData * (view.floor - 24)
            width: view.width; height: 1
            color: Theme.empty
        }
    }
    Rectangle { y: view.floor; width: view.width; height: 1; color: Theme.empty }
    Repeater {
        model: view.detailed ? view.marks : []
        DeckText {
            required property int modelData
            x: view.middle(modelData) - width / 2
            y: view.floor + 6
            text: modelData
            color: Theme.quiet
            font.family: Theme.display
            font.pixelSize: 14
        }
    }
    KeyedList { id: arches; rows: view.here; key: "bssid" }
    Repeater {
        model: arches
        LineShape {
            id: arch
            required property var row
            readonly property bool chosen: row.bssid === view.chosen
            property real level: 0
            Component.onCompleted: level = Qt.binding(() => Air.share(row.signal))
            Behavior on level { NumberAnimation { duration: 2 * Theme.slow; easing.type: Easing.OutCubic } }
            x: view.at(row.low)
            y: 24 * (view.detailed ? 1 : 0)
            z: row.mine ? 2 : chosen ? 1 : 0
            width: Math.max(4, view.at(row.high) - x)
            height: view.floor - y
            textureSize: Qt.size(Math.ceil(width * Theme.scale), Math.ceil(height * Theme.scale))
            color: row.mine ? Theme.accent : chosen ? Theme.accentLight : Theme.cool
            fill: row.mine || chosen ? 0.3 : 0.1
            lineWidth: row.mine || chosen ? 3 : 1.8
            points: {
                const list = [], top = height - 2;
                for (let i = 0; i <= 24; ++i) {
                    // Steep at the edges and flat on top, as it looks on a
                    // real instrument.
                    const t = i / 24, side = Math.abs(2 * t - 1);
                    list.push(Qt.point(1 + t * (width - 2), height - 1 - level * top * (1 - Math.pow(side, 5))));
                }
                return list;
            }
        }
    }
    Repeater {
        model: view.names
        DeckText {
            required property var modelData
            x: modelData.x; y: modelData.y; z: 3
            width: modelData.w
            horizontalAlignment: Text.AlignHCenter
            text: modelData.name
            color: modelData.mine ? Theme.accent : modelData.bssid === view.chosen ? Theme.accentLight : Theme.quiet
            font.pixelSize: 14
            font.weight: modelData.mine ? Font.Bold : Font.Medium
        }
    }
}
