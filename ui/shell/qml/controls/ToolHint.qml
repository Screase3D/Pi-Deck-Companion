import QtQuick
import PiDeck

// Takes the place of everything else if a tool cannot work, with what helps.
Panel {
    id: hint

    property string topic
    readonly property string text: Air.fault(topic, Scout.faults)
    readonly property bool off: Scout.faults[topic] === "off"

    visible: text !== ""
    Column {
        anchors.centerIn: parent
        width: Math.min(parent.width - 60, 460)
        spacing: 16
        Glyph { anchors.horizontalCenter: parent.horizontalCenter; name: hint.topic === "blue" ? "bluetooth" : hint.topic === "lan" || hint.topic === "path" ? "router" : "wifi"; size: 44; tone: Theme.quiet }
        DeckText { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: hint.text; font.pixelSize: 18; wrapMode: Text.Wrap; maximumLineCount: 4 }
        DeckButton {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: hint.off
            text: qsTr("Switch on")
            primary: true
            onClicked: hint.topic === "blue" ? Bluetooth.on = true : Network.wifiOn = true
        }
    }
}
