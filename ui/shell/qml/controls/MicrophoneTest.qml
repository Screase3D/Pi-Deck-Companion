import QtQuick
import PiDeck

// Say something, see that it arrives and hear it again.
Panel {
    id: test

    /// The microphone in use, as in Mixer.inputs.
    property var source
    readonly property bool wireless: source?.wireless ?? false
    /// One touch makes it as loud as it should be, or as loud as it gets.
    readonly property bool raisable: Microphone.verdict === "quiet" && !busy && source !== null && (source?.volume ?? 0) < Mixer.loudestInput - 0.02
    readonly property bool busy: Microphone.state !== "idle"

    height: 128

    // The sound server needs a moment for the new volume.
    Timer { id: settle; interval: 600; onTriggered: Microphone.test(test.wireless) }

    DeckText {
        id: title
        anchors { left: parent.left; leftMargin: 14; right: buttons.left; rightMargin: 12; top: parent.top; topMargin: 12 }
        text: qsTr("Try the microphone")
        font.pixelSize: 15
        font.weight: Font.DemiBold
    }
    DeckText {
        id: words
        anchors { left: title.left; right: title.right; top: title.bottom; topMargin: 2 }
        color: ["nothing", "missing"].includes(Microphone.verdict) && !test.busy ? Theme.errorText : Theme.quiet
        font.pixelSize: 14
        wrapMode: Text.Wrap
        elide: Text.ElideRight
        maximumLineCount: 2
        text: {
            switch (Microphone.state) {
            case "waiting": return qsTr("One moment …");
            case "listening": return qsTr("Say something");
            case "pausing": return qsTr("The speaker changes back, then you hear yourself");
            case "playing": return qsTr("This is how you sound");
            }
            switch (Microphone.verdict) {
            case "good": return qsTr("The microphone works, you are loud enough");
            case "quiet": return test.raisable ? qsTr("It works, but it is very quiet: %1 dB. Turn it up, then say something again.").arg(Microphone.decibels)
                                               : qsTr("Very quiet, %1 dB, although it is turned up all the way. Go closer. The assistant evens out the rest.").arg(Microphone.decibels);
            case "nothing": return qsTr("Nothing arrives, not even noise. Choose another one above or connect it again.");
            case "missing": return qsTr("No microphone could be opened");
            }
            return test.wireless ? qsTr("Five seconds, then you hear yourself. While it listens, the speaker sounds like a telephone.")
                                 : qsTr("Five seconds, then you hear yourself");
        }
    }
    Row {
        id: buttons
        anchors { right: parent.right; rightMargin: 12; top: parent.top; topMargin: 12 }
        spacing: 8
        DeckButton {
            objectName: "again"
            visible: Microphone.recorded
            height: 44
            icon: "play"
            Accessible.name: qsTr("Listen again")
            onClicked: Microphone.replay()
        }
        DeckButton {
            objectName: "raise"
            visible: test.raisable
            height: 44
            primary: true
            icon: "sound"
            text: qsTr("Turn up")
            onClicked: {
                Mixer.setVolume(test.source.id, Math.max(test.source.volume, 0.3) * Microphone.missing);
                settle.start();
            }
        }
        DeckButton {
            objectName: "record"
            height: 44
            icon: test.busy ? "stop" : "microphone"
            text: test.busy ? qsTr("Stop") : qsTr("Record")
            onClicked: test.busy ? Microphone.stop() : Microphone.test(test.wireless)
        }
    }
    // What has been heard so far.
    Row {
        id: picture
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 14 }
        height: 36
        spacing: 3
        Repeater {
            model: 50
            Rectangle {
                required property int index
                readonly property real level: Microphone.levels[index] ?? 0
                anchors.verticalCenter: parent.verticalCenter
                width: (picture.width - 49 * picture.spacing) / 50
                height: Math.max(3, picture.height * level)
                radius: width / 2
                color: level > 0 ? Theme.accent : Theme.empty
                Behavior on height { enabled: Theme.motion; NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
            }
        }
    }
}
