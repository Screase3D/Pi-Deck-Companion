import QtQuick
import PiDeck

// What the assistant wants to change. The first line comes from Pi-Deck, only
// the reason is in the words of the assistant.
Rectangle {
    id: banner

    property bool shown: true
    readonly property var waiting: (Daemon.assistant.proposals ?? []).filter(p => p.state === "waiting")
    // Stays while it fades out.
    property var current: null
    onWaitingChanged: if (waiting.length > 0) current = waiting[0]
    readonly property bool wanted: shown && waiting.length > 0

    height: 78
    radius: Theme.radius
    color: Theme.solid
    border { color: Theme.accent; width: 2 }
    visible: shown || opacity > 0
    enabled: wanted
    opacity: wanted ? 1 : 0
    transform: Translate { y: (1 - banner.opacity) * 32 }
    Behavior on opacity { NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic } }

    MouseArea { anchors.fill: parent }
    Column {
        anchors { left: parent.left; leftMargin: Theme.margin; right: buttons.left; rightMargin: 16; verticalCenter: parent.verticalCenter }
        spacing: 3
        DeckText {
            width: parent.width
            text: banner.current ? Fmt.request(banner.current.request) + (banner.waiting.length > 1 ? "  +" + (banner.waiting.length - 1) : "") : ""
            font.weight: Font.DemiBold
        }
        DeckText {
            width: parent.width
            text: banner.current?.reason ? qsTr("AI: %1").arg("„" + banner.current.reason + "“") : qsTr("Suggested by the AI")
            color: Theme.quiet
            font.pixelSize: 15
            wrapMode: Text.Wrap
            maximumLineCount: 2
        }
    }
    Row {
        id: buttons
        anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
        spacing: 8
        DeckButton {
            text: qsTr("Refuse")
            onClicked: Daemon.decide(banner.current.id, false)
        }
        DeckButton {
            primary: true
            text: qsTr("Allow")
            onClicked: Daemon.decide(banner.current.id, true)
        }
    }
}
