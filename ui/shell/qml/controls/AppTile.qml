import QtQuick
import PiDeck

Glass {
    id: tile

    property var program: ({})
    property bool selected: false
    property bool running: false
    property bool pinned: false
    property int iconSize: 64
    // Its name stands inside.
    property bool named: true
    signal activated
    signal held

    radius: Theme.radius
    activeFocusOnTab: true
    readonly property int focusMargin: 5
    Accessible.role: Accessible.Button
    Accessible.name: program.name ?? ""
    Accessible.onPressAction: tile.activated()

    Keys.onPressed: event => {
        if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key) && !event.isAutoRepeat) {
            event.accepted = true;
            tile.activated();
        } else if (event.key === Qt.Key_F && !event.isAutoRepeat) {
            event.accepted = true;
            tile.held();
        }
    }

    RoundPicture {
        id: cover
        anchors { fill: parent; margins: tile.selected ? 3 : 0 }
        source: tile.program.cover ?? ""
        radius: tile.selected ? tile.radius - 3 : tile.radius
        visible: ready
        Rectangle {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            visible: tile.named
            height: 56
            radius: cover.radius
            gradient: Gradient {
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.8) }
            }
        }
    }
    ProgramIcon {
        visible: !cover.visible
        anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter; verticalCenterOffset: tile.named ? -14 : 0 }
        width: tile.iconSize
        height: tile.iconSize
        program: tile.program
        scale: press.down ? 0.92 : 1
        Behavior on scale { NumberAnimation { duration: Theme.press; easing.type: Theme.spring } }
    }
    Rectangle {
        anchors.fill: parent
        visible: tile.selected
        radius: tile.radius
        color: "transparent"
        border { color: Theme.text; width: 3 }
    }
    // Something of it is open.
    Rectangle {
        anchors { right: parent.right; top: parent.top; margins: 12 }
        width: 10; height: 10; radius: 5
        visible: tile.running
        color: Theme.accent
        border.color: Theme.ground
    }
    DeckText {
        anchors { left: parent.left; top: parent.top; margins: 9 }
        visible: tile.pinned
        // The number that starts it together with Super.
        readonly property int number: Desk.alone ? Prefs.pinned.indexOf(tile.program.id ?? "") + 1 : 0
        text: number > 0 && number < 10 ? "★ " + number : "★"
        color: cover.visible ? Theme.night.accentLight : Theme.accentLight
        font.pixelSize: 16
        Accessible.name: qsTr("Pinned")
    }
    DeckText {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 10 }
        horizontalAlignment: Text.AlignHCenter
        visible: tile.named
        text: tile.program.name ?? ""
        color: cover.visible ? Theme.night.text : Theme.text
        font.pixelSize: 16
        font.weight: Font.DemiBold
    }
    Tap {
        id: press
        holds: true
        onLongPressed: if (reached) tile.held()
        onHit: {
            tile.forceActiveFocus();
            tile.activated();
        }
    }
}
