import QtQuick
import PiDeck

// Four bars for how well something can be heard.
Row {
    id: bars

    // In dBm, nothing for not at all.
    property var dbm
    property color tone: Theme.text
    readonly property real share: Air.share(dbm)

    spacing: 3
    Repeater {
        model: 4
        Rectangle {
            required property int index
            anchors.bottom: parent.bottom
            width: 5
            height: 7 + index * 5
            radius: 1.5
            color: bars.share > index * 0.24 ? bars.tone : Theme.empty
            Behavior on color { ColorAnimation { duration: Theme.normal } }
        }
    }
}
