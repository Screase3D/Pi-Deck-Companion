import QtQuick
import PiDeck

// Chooses a picture from the folders of the user.
Item {
    id: box

    property bool shown: false
    property var callback: null
    signal closed

    // Films and animations as well.
    property bool moving: false

    function ask(callback: var, moving = false): void {
        box.callback = callback;
        box.moving = moving;
        Pictures.look(moving);
        shown = true;
        opacity = 1;
        cancel.forceActiveFocus();
    }
    function close(): void {
        if (!shown)
            return;
        shown = false;
        opacity = 0;
        closed();
    }

    visible: shown || opacity > 0
    opacity: 0
    Behavior on opacity { NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic } }

    Rectangle { anchors.fill: parent; color: Theme.ground; opacity: 0.86 }
    MouseArea { anchors.fill: parent; enabled: box.shown; onClicked: box.close() }

    Panel {
        box: true
        anchors { fill: parent; margins: 24 }
        MouseArea { anchors.fill: parent }
        Heading { id: head; x: 24; y: 22; text: box.moving ? qsTr("Choose a film, an animation or a picture") : qsTr("Choose a picture"); font.pixelSize: 22 }
        DeckButton {
            id: cancel
            anchors { right: parent.right; top: parent.top; margins: 14 }
            text: qsTr("Cancel")
            onClicked: box.close()
        }
        GridView {
            id: grid
            anchors { fill: parent; topMargin: 72; leftMargin: 16; rightMargin: 4; bottomMargin: 8 }
            topMargin: 8
            leftMargin: 8
            bottomMargin: 12
            clip: true
            cellWidth: Math.floor((width - 8) / 4)
            cellHeight: 158
            keyNavigationEnabled: false
            model: box.shown ? Pictures.found : []
            delegate: Item {
                required property var modelData
                width: grid.cellWidth
                height: grid.cellHeight
                PictureTile {
                    anchors { fill: parent; rightMargin: 12; bottomMargin: 12 }
                    source: parent.modelData.film ? "" : parent.modelData.url
                    sign: parent.modelData.film ? "▶" : ""
                    label: parent.modelData.name
                    onChosen: {
                        const run = box.callback;
                        const url = parent.modelData.url;
                        box.close();
                        run(url);
                    }
                }
            }
        }
        DeckText {
            anchors.centerIn: parent
            width: parent.width - 120
            visible: Pictures.found.length === 0
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            elide: Text.ElideNone
            lineHeight: 1.2
            color: Theme.quiet
            text: Pictures.looking ? qsTr("Looking for pictures …") : qsTr("No pictures found. Put some into the folder Pictures or Downloads, or connect a USB stick.")
        }
    }
}
