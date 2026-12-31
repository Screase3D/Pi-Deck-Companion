import QtQuick
import PiDeck

// Comes up from below while somebody talks to the deck.
Item {
    id: sheet

    // The page with the conversation shows all of this by itself.
    property bool covered: false
    readonly property bool wanted: !covered && Mind.spoken && (Mind.busy || linger.running)
    property bool shown: false
    onWantedChanged: shown = wanted
    // The answer can still be read for a moment.
    Timer { id: linger; interval: sheet.missed.title !== "" ? 8000 : 3500 }
    readonly property var missed: Fmt.mindMissed(Mind.missed)
    Connections {
        target: Mind
        function onPhaseChanged(): void { if (!Mind.busy && (Mind.answer !== "" || sheet.missed.title !== "")) linger.restart(); }
    }

    visible: opacity > 0
    opacity: shown ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic } }

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: 1; color: Theme.ground }
        }
    }
    MouseArea { anchors.fill: parent; enabled: sheet.shown; onClicked: { linger.stop(); Mind.stop(); } }
    Panel {
        box: true
        id: panel
        anchors { left: parent.left; leftMargin: Theme.rail + Theme.margin; right: parent.right; rightMargin: Theme.margin; bottom: parent.bottom; bottomMargin: Theme.bottom }
        radius: 28
        height: Math.max(132, words.height + 40)
        transform: Translate { y: (1 - sheet.opacity) * 60 }
        Behavior on height { enabled: Theme.motion; NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic } }
        VoiceOrb {
            id: orb
            anchors { left: parent.left; leftMargin: 18; verticalCenter: parent.verticalCenter }
            width: 96; height: 96
            phase: Mind.phase
            level: Mind.level
        }
        Column {
            id: words
            anchors { left: orb.right; leftMargin: 22; right: close.left; rightMargin: 16; verticalCenter: parent.verticalCenter }
            spacing: 6
            // What it does is always the first line.
            DeckText {
                readonly property var state: Fmt.mindPhase(Mind.phase === "thinking" && Mind.answer !== "" && Mind.tool === "" ? "answering" : Mind.phase, Mind.tool)
                width: parent.width
                visible: Mind.busy
                text: state.title + (state.detail ? " · " + state.detail : "")
                color: Mind.phase === "loading" ? Theme.cool : Theme.accent
                font.pixelSize: Mind.question ? 16 : 20
                font.weight: Font.DemiBold
            }
            Heading { width: parent.width; visible: !Mind.busy && sheet.missed.title !== ""; text: sheet.missed.title; font.pixelSize: 22 }
            DeckText {
                width: parent.width
                visible: !Mind.busy && text !== ""
                text: sheet.missed.detail
                color: Theme.quiet
                font.pixelSize: 16
                wrapMode: Text.Wrap
                elide: Text.ElideNone
            }
            DeckButton {
                objectName: "sayAgain"
                visible: !Mind.busy && sheet.missed.title !== ""
                height: 46
                primary: true
                icon: "microphone"
                text: qsTr("Say it again")
                onClicked: Mind.listen()
            }
            DeckText {
                width: parent.width
                visible: text !== ""
                text: Mind.question
                color: Theme.quiet
                font.pixelSize: 16
                wrapMode: Text.Wrap
                maximumLineCount: 2
            }
            DeckText {
                width: parent.width
                visible: text !== ""
                text: Mind.answer
                font.pixelSize: 18
                lineHeight: 1.2
                wrapMode: Text.Wrap
                maximumLineCount: 6
            }
        }
        DeckButton {
            id: close
            anchors { right: parent.right; rightMargin: 14; top: parent.top; topMargin: 14 }
            width: 44; height: 44
            padding: 0
            icon: "close"
            Accessible.name: qsTr("Stop")
            onClicked: { linger.stop(); Mind.stop(); }
        }
    }
}
