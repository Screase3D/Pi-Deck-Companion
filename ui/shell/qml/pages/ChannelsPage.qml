import QtQuick
import PiDeck

// Who shares the air with the own Wi-Fi, and where there is more room.
Item {
    id: page

    // Set by the host while this page is the open one.
    property bool shown: false
    signal openRequested(string id)
    readonly property var hints: [
        { key: "←→", label: qsTr("Choose") },
        { key: "Esc", label: qsTr("Back") }
    ]
    readonly property string note: qsTr("The channel is set in the router")
    readonly property Item entry: null
    function land(): void { bands.focusCurrent(); }

    // Only what somebody sees is worked out again and again.
    property var nets: []
    Binding on nets { value: Scout.nets; when: page.shown; restoreMode: Binding.RestoreNone }
    property var channels: []
    Binding on channels { value: Scout.channels; when: page.shown; restoreMode: Binding.RestoreNone }
    readonly property bool wanted: shown && Window.active
    onWantedChanged: Scout.want("channels", wanted ? ["air"] : [])

    // The own band at first, afterwards whatever was chosen.
    property string asked
    readonly property string band: asked || (Scout.own.band ?? "2.4")
    readonly property var list: page.channels.filter(c => c.band === band)
    readonly property var best: list.find(c => c.best) ?? null
    // The own router may send in both bands.
    readonly property var own: page.nets.find(n => n.mine && n.band === band) ?? page.nets.find(n => n.same && n.band === band) ?? null
    readonly property var mine: {
        if (!own)
            return null;
        const inside = list.filter(c => 5 * Math.abs(c.channel - own.channel) < 10);
        return inside.sort((a, b) => Math.abs(a.channel - own.channel) - Math.abs(b.channel - own.channel))[0] ?? null;
    }
    readonly property bool fine: !!own && !!best && (best.channel === own.channel || (mine?.crowd ?? 1) - best.crowd < 0.12)
    readonly property string advice: !best ? qsTr("Listening …") : !own ? qsTr("Channel %1 is the quietest.").arg(best.channel)
        : fine ? qsTr("Your Wi-Fi is on channel %1. Nothing is clearly quieter, so leave it there.").arg(own.channel)
        : qsTr("Your Wi-Fi is on channel %1. Channel %2 is much quieter, choose it in the router.").arg(own.channel).arg(best.channel)

    Panel {
        id: picture
        anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: Theme.margin; rightMargin: Theme.margin; topMargin: Theme.top; bottom: low.top; bottomMargin: Theme.gap }
        Segmented {
            id: bands
            anchors { right: parent.right; top: parent.top; margins: 12 }
            z: 1
            buttonHeight: 42
            padding: 16
            options: [{ value: "2.4", label: Fmt.number(2.4, 1) + " GHz" }, { value: "5", label: "5 GHz" }]
            current: page.band
            onPicked: value => page.asked = value
        }
        DeckText {
            anchors { left: parent.left; leftMargin: Theme.inner; right: bands.left; rightMargin: 12; verticalCenter: bands.verticalCenter }
            text: qsTr("%n network(s) in this band", "", page.nets.filter(n => n.band === page.band).length)
            color: Theme.quiet
        }
        Spectrum {
            objectName: "spectrum"
            anchors { fill: parent; leftMargin: Theme.inner; rightMargin: Theme.inner; topMargin: 58; bottomMargin: 6 }
            band: page.band
            nets: page.nets
        }
    }
    Panel {
        id: low
        anchors { left: picture.left; right: picture.right; bottom: parent.bottom; bottomMargin: Theme.bottom }
        height: 178
        Column {
            id: words
            anchors { left: parent.left; leftMargin: Theme.inner; verticalCenter: parent.verticalCenter }
            width: 300
            spacing: 6
            Row {
                spacing: 10
                visible: !!page.best
                Glyph { anchors.verticalCenter: parent.verticalCenter; name: page.fine ? "check" : "forward"; size: 24; tone: Theme.accent }
                Heading { text: qsTr("Channel %1").arg(page.fine ? page.own.channel : page.best?.channel ?? ""); font.pixelSize: 24 }
            }
            DeckText { objectName: "advice"; width: parent.width; text: page.advice; color: Theme.quiet; wrapMode: Text.Wrap; maximumLineCount: 4; lineHeight: 1.15 }
        }
        Row {
            id: bars
            anchors { left: words.right; leftMargin: 26; right: parent.right; rightMargin: Theme.inner; top: parent.top; topMargin: 18; bottom: parent.bottom; bottomMargin: 14 }
            spacing: page.list.length > 8 ? 5 : 26
            Repeater {
                model: page.list
                Item {
                    id: bar
                    required property var modelData
                    width: (bars.width - bars.spacing * (page.list.length - 1)) / page.list.length
                    height: bars.height
                    Rectangle {
                        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: number.top; bottomMargin: 5 }
                        radius: Math.min(9, width / 3)
                        color: Theme.raised
                        Rectangle {
                            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                            height: Math.max(6, bar.modelData.crowd * parent.height)
                            radius: parent.radius
                            color: bar.modelData.best ? Theme.accent : bar.modelData.crowd > 0.6 ? Theme.accentLight : Theme.cool
                            opacity: bar.modelData.best ? 1 : 0.7
                        }
                        DeckText { anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 8 } visible: page.list.length < 8; text: bar.modelData.others === 0 ? qsTr("free") : qsTr("%n other(s)", "", bar.modelData.others); font.pixelSize: 14 }
                    }
                    DeckText {
                        id: number
                        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
                        text: bar.modelData.channel
                        color: bar.modelData.best ? Theme.accent : bar.modelData.mine ? Theme.text : Theme.quiet
                        font.family: Theme.display
                        font.weight: bar.modelData.best || bar.modelData.mine ? Font.ExtraBold : Font.Medium
                        font.pixelSize: page.list.length > 8 ? 12 : 16
                    }
                }
            }
        }
    }
    ToolHint { anchors { fill: parent; leftMargin: Theme.margin; rightMargin: Theme.margin; topMargin: Theme.top; bottomMargin: Theme.bottom } topic: "air"; color: Theme.surface }
}
