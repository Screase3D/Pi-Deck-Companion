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
    // The circle is quicker than any fading.
    Behavior on opacity { enabled: !(Theme.lively && cover.shown); NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic } }
    property real reach: 1
    property real arrival: 1
    ParallelAnimation {
        id: opening
        NumberAnimation { target: cover; property: "reach"; from: 0; to: 1; duration: 1.3 * Theme.slow; easing.type: Easing.InOutCubic }
        SequentialAnimation {
            PropertyAction { target: cover; property: "arrival"; value: 0 }
            PauseAnimation { duration: 0.45 * Theme.slow }
            NumberAnimation { target: cover; property: "arrival"; to: 1; duration: 1.3 * Theme.slow; easing.type: Easing.OutBack }
        }
    }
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
    // In the colour of the icon, like its tile.
    Rectangle {
        id: ground
        readonly property color tone: Theme.shade(cover.program, "")
        readonly property real far: Math.hypot(Math.max(cover.spot.x, cover.width - cover.spot.x), Math.max(cover.spot.y, cover.height - cover.spot.y))
        width: 2 * far * cover.reach
        height: width
        radius: cover.reach < 1 ? width / 2 : 0
        x: cover.spot.x - width / 2
        y: cover.spot.y - height / 2
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.tint(Theme.night.ground, Qt.rgba(ground.tone.r, ground.tone.g, ground.tone.b, 0.85)) }
            GradientStop { position: 1; color: Qt.tint(Theme.night.ground, Qt.rgba(ground.tone.r, ground.tone.g, ground.tone.b, 0.25)) }
        }
    }
    Column {
        anchors.centerIn: parent
        spacing: 26
        scale: Theme.lively ? 0.4 + 0.6 * cover.arrival : 0.92 + 0.08 * cover.opacity
        opacity: Math.min(1, 1.6 * cover.arrival)
        Glass {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 176; height: 176
            radius: 44
            tone: ground.tone
            shine: 0.4
            ProgramIcon {
                anchors.centerIn: parent
                width: 104; height: 104
                program: cover.program
            }
        }
        DeckText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: cover.program.name ?? ""
            color: Theme.onTone
            font.family: Theme.display
            font.weight: Font.ExtraBold
            font.pixelSize: 34
            font.letterSpacing: -0.5
        }
        // Slashes from the logo, one after the other.
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 6
            Repeater {
                model: 5
                Rectangle {
                    id: slash
                    required property int index
                    width: 7; height: 22
                    radius: 2
                    color: Theme.night.accent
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
