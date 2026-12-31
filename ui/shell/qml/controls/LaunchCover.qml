import QtQuick
import PiDeck

// Stays in front from the start of a program until its window is there.
Item {
    id: cover

    property var program: ({})
    property bool shown: false
    signal closed
    signal overdue(string name)

    // It opens from here.
    property point spot: Qt.point(width / 2, height / 2)

    function show(program: var, from: var): void {
        cover.program = program;
        if (from)
            spot = from;
        shown = true;
        opacity = 1;
        if (Theme.lively && !opening.running)
            opening.restart();
        patience.restart();
        forceActiveFocus();
    }
    function close(): void {
        if (!shown)
            return;
        shown = false;
        opacity = 0;
        patience.stop();
        closed();
    }

    visible: shown || opacity > 0
    opacity: 0
    Behavior on opacity { NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic } }
    // 0 while the icon is still where it was touched, 1 in the middle.
    property real arrival: 1
    NumberAnimation { id: opening; target: cover; property: "arrival"; from: 0; to: 1; duration: 1.4 * Theme.slow; easing.type: Easing.OutBack; easing.overshoot: 0.9 }
    Accessible.role: Accessible.AlertMessage
    Accessible.name: qsTr("%1 is starting …").arg(program.name ?? "")

    Timer {
        id: patience
        interval: 20000
        onTriggered: {
            const name = cover.program.name;
            cover.close();
            cover.overdue(name);
        }
    }
    MouseArea { anchors.fill: parent; enabled: cover.shown; onClicked: cover.close() }
    // The page goes, its background stays.
    Ground { anchors.fill: parent }
    Column {
        id: middle
        anchors.centerIn: parent
        spacing: 26
        Glass {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 176; height: 176
            radius: 44
            scale: 0.55 + 0.45 * cover.arrival
            transform: Translate {
                x: (1 - cover.arrival) * (cover.spot.x - cover.width / 2)
                y: (1 - cover.arrival) * (cover.spot.y - (cover.height - middle.height) / 2 - 88)
            }
            ProgramIcon {
                anchors.centerIn: parent
                width: 104; height: 104
                program: cover.program
            }
        }
        DeckText {
            anchors.horizontalCenter: parent.horizontalCenter
            opacity: Math.max(0, 2 * cover.arrival - 1)
            text: cover.program.name ?? ""
            font.family: Theme.display
            font.weight: Font.ExtraBold
            font.pixelSize: 34
            font.letterSpacing: -0.5
        }
        // Slashes from the logo, one after the other.
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            opacity: Math.max(0, 2 * cover.arrival - 1)
            spacing: 6
            Repeater {
                model: 5
                Rectangle {
                    id: slash
                    required property int index
                    width: 7; height: 22
                    radius: 2
                    color: Theme.accent
                    opacity: 0.25
                    transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.36, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
                    SequentialAnimation on opacity {
                        running: cover.shown && Theme.motion
                        loops: Animation.Infinite
                        PauseAnimation { duration: 110 * slash.index }
                        NumberAnimation { to: 1; duration: 180 }
                        NumberAnimation { to: 0.25; duration: 420 }
                        PauseAnimation { duration: 110 * (6 - slash.index) }
                    }
                }
            }
        }
    }
}
