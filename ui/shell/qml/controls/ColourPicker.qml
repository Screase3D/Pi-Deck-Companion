import QtQuick
import PiDeck

// The colour of everything that stands out, as spots to touch. The first one
// goes with the background.
Row {
    id: picker

    readonly property var choices: [{ value: "picture", label: qsTr("From the picture"), color: "transparent" }].concat(Theme.accents)
    readonly property url piece: {
        const picture = Scenes.find(Prefs.background, Math.floor(Date.now() / 86400000), Theme.bright);
        return picture.id ? Scenes.source(picture.id + "-small.jpg") : picture.own ? Pictures.url(picture.own) : "";
    }
    property int size: 54
    spacing: 8
    function focusCurrent(): void { spots.itemAt(Math.max(0, choices.findIndex(a => a.value === Prefs.accent)))?.forceActiveFocus(); }

    Repeater {
        id: spots
        model: picker.choices
        Rectangle {
            id: spot
            required property var modelData
            readonly property bool here: Prefs.accent === modelData.value
            width: (picker.width - picker.spacing * (picker.choices.length - 1)) / picker.choices.length
            height: picker.size
            radius: Theme.buttonRadius
            color: modelData.color
            border.color: here ? Theme.text : "transparent"
            border.width: 3
            activeFocusOnTab: true
            scale: tap.down ? 0.92 : 1
            Behavior on scale { NumberAnimation { duration: Theme.press; easing.type: Theme.spring } }
            Accessible.role: Accessible.RadioButton
            Accessible.name: modelData.label
            Accessible.checked: here
            Accessible.onPressAction: Prefs.accent = modelData.value
            Keys.onPressed: event => {
                if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key) && !event.isAutoRepeat) {
                    event.accepted = true;
                    Prefs.accent = modelData.value;
                }
            }
            // A piece of the background says where its colour comes from.
            RoundPicture {
                anchors { fill: parent; margins: spot.here ? 3 : 0 }
                visible: spot.modelData.value === "picture"
                source: picker.piece
                radius: spot.radius - (spot.here ? 3 : 0)
            }
            Rectangle {
                anchors.centerIn: parent
                visible: spot.modelData.value === "picture"
                width: 24; height: 24; radius: 12
                color: Theme.colours.find(c => c.value === Theme.pictureAccent)?.color ?? Theme.accent
                border { color: Theme.night.text; width: 2 }
            }
            Glyph { anchors.centerIn: parent; visible: spot.here && spot.modelData.value !== "picture"; name: "check"; size: 24; tone: Theme.accentText }
            Tap {
                id: tap
                onHit: {
                    spot.forceActiveFocus();
                    Prefs.accent = spot.modelData.value;
                }
            }
        }
    }
}
