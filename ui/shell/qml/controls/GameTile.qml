import QtQuick
import PiDeck

// A game with its picture, or with its first letters.
Item {
    id: tile

    property var game: ({})
    property bool selected: false
    signal chosen
    signal started
    signal held

    readonly property int focusMargin: 0
    readonly property int radius: Theme.radius
    readonly property Item focusTarget: picture
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: (game.title ?? "") + ", " + (game.consoleName ?? "")
    Accessible.onPressAction: tile.started()
    onActiveFocusChanged: if (activeFocus) chosen()
    Keys.onPressed: event => {
        if (event.isAutoRepeat)
            return;
        if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key))
            tile.started();
        else if (event.key === Qt.Key_F)
            tile.held();
        else
            return;
        event.accepted = true;
    }

    Rectangle {
        id: picture
        opacity: tile.game.away && tile.game.remote ? 0.5 : 1
        width: parent.width
        height: parent.height
        radius: Theme.radius
        // Always the same colour for the same console.
        readonly property var tones: ["#35505f", "#5e3b43", "#3b4563", "#4d5532", "#5e4a32", "#4f3b5e", "#2f5750"]
        color: tones[[...String(tile.game.console ?? "")].reduce((sum, c) => sum + c.charCodeAt(0), 0) % tones.length]
        scale: tap.down ? 0.97 : 1
        Behavior on scale { NumberAnimation { duration: Theme.press; easing.type: Theme.spring } }
        Glass { anchors.fill: parent; visible: !cover.ready; radius: parent.radius; tone: Qt.lighter(picture.color, 1.12) }
        RoundPicture {
            id: cover
            anchors.fill: parent
            source: tile.game.cover ?? ""
            radius: parent.radius
        }
        DeckText {
            anchors { centerIn: parent; verticalCenterOffset: -20 }
            visible: !cover.ready
            text: String(tile.game.title ?? "").split(" ").map(w => w[0]).join("").slice(0, 3)
            color: Theme.onTone
            font.family: Theme.display
            font.weight: Font.ExtraBold
            font.pixelSize: 44
        }
        // The name has to stay readable on every picture.
        Rectangle {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: Math.min(parent.height, 110)
            radius: picture.radius
            gradient: Gradient {
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: 0.55; color: Qt.rgba(0.08, 0.06, 0.05, 0.62) }
                GradientStop { position: 1; color: Qt.rgba(0.08, 0.06, 0.05, 0.9) }
            }
        }
        Column {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 16; rightMargin: 12; bottomMargin: 13 }
            spacing: 1
            DeckText { width: parent.width; text: tile.game.title ?? ""; color: Theme.onTone; font.pixelSize: 17; font.weight: Font.DemiBold; maximumLineCount: 2; wrapMode: Text.Wrap; lineHeight: 0.95 }
            DeckText { width: parent.width; text: tile.game.consoleName ?? ""; color: "#E4DED2"; font.pixelSize: 15 }
        }
        // On a NAS.
        Rectangle {
            anchors { left: parent.left; top: parent.top; margins: 10 }
            visible: tile.game.remote ?? false
            width: 30; height: 30; radius: 10
            color: Theme.ground
            opacity: 0.86
            Glyph { anchors.centerIn: parent; name: "server"; size: 17; tone: tile.game.away ? Theme.quiet : Theme.text }
        }
        Glyph {
            anchors { right: parent.right; top: parent.top; margins: 12 }
            visible: tile.game.favourite ?? false
            name: "star"
            tone: Theme.night.accent
            size: 22
        }
        Rectangle {
            anchors.fill: parent
            radius: Theme.radius
            color: "transparent"
            border { width: 3; color: Theme.text }
            visible: tile.selected
        }
    }
    Tap {
        id: tap
        onHit: {
            // The first touch shows it, the second one starts.
            const again = tile.selected;
            tile.forceActiveFocus();
            tile.chosen();
            if (again)
                tile.started();
        }
        holds: true
        onLongPressed: if (reached) tile.held()
    }
}
