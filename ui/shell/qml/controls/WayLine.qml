import QtQuick
import PiDeck

// From one station to the next, with something that travels along.
Item {
    id: way

    property string value
    property string detail
    property bool broken: false
    property bool alive: true
    readonly property color tone: broken ? Theme.error : Theme.cool

    Rectangle {
        id: line
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 10 }
        height: 3; radius: 1.5
        color: way.tone
        opacity: way.alive ? 0.45 : 0.2
        Behavior on color { ColorAnimation { duration: Theme.slow } }
    }
    Rectangle {
        id: spark
        anchors.verticalCenter: parent.verticalCenter
        width: 9; height: 9; radius: 4.5
        color: way.tone
        visible: run.running
        x: 10
        SequentialAnimation {
            id: run
            running: way.alive && !way.broken && way.visible && Theme.motion
            loops: Animation.Infinite
            NumberAnimation { target: spark; property: "x"; from: 6; to: way.width - 15; duration: 900; easing.type: Easing.InOutQuad }
            NumberAnimation { target: spark; property: "x"; from: way.width - 15; to: 6; duration: 900; easing.type: Easing.InOutQuad }
        }
    }
    Glyph { anchors.centerIn: parent; visible: way.broken; name: "close"; size: 26; tone: Theme.error }
    DeckText {
        anchors { horizontalCenter: parent.horizontalCenter; bottom: line.top; bottomMargin: 14 }
        text: way.value
        font.family: Theme.display
        font.weight: Font.Bold
        font.pixelSize: 19
    }
    DeckText {
        anchors { horizontalCenter: parent.horizontalCenter; top: line.bottom; topMargin: 14 }
        text: way.detail
        color: way.broken ? Theme.errorText : Theme.quiet
        font.pixelSize: 14
    }
}
