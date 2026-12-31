import QtQuick
import PiDeck

// Whose work is in here and under which licence, with the whole texts. They
// are part of the program, so they can be read without a network.
Item {
    id: box

    property bool shown: false
    property int chosen: 0
    signal closed

    readonly property var parts: [
        { name: "Pi-Deck Companion", licence: "MIT", file: "pideck.txt", from: "github.com/Screase3D/Pi-Deck-Companion", about: qsTr("The deck, the ideas and the tests on it are by Screase3D. The code, the interface, the pictures and the texts were created with Claude Opus 5.6 by Anthropic.") },
        { name: "noVNC", licence: "MPL 2.0", file: "novnc.txt", from: "github.com/novnc/noVNC", about: qsTr("Shows the screen in the browser, unchanged") },
        { name: "pako", licence: "MIT, zlib", file: "pako.txt", from: "github.com/nodeca/pako", about: qsTr("Part of noVNC") },
        { name: "Inter", licence: "SIL OFL 1.1", file: "inter.txt", from: "github.com/rsms/inter", about: qsTr("Font of the interface") },
        { name: "JetBrains Mono", licence: "SIL OFL 1.1", file: "jetbrains-mono.txt", from: "github.com/JetBrains/JetBrainsMono", about: qsTr("Font of the titles and numbers") },
        { name: "emojibase", licence: "MIT", file: "emojibase.txt", from: "github.com/milesj/emojibase", about: qsTr("Names of the emojis") },
        { name: qsTr("Rust libraries"), licence: qsTr("mostly MIT"), file: "rust.txt", from: "crates.io", about: qsTr("Inside the service and the session") },
        { name: "Open-Meteo, GeoNames", licence: "CC BY 4.0", file: "", from: "open-meteo.com, geonames.org, creativecommons.org/licenses/by/4.0", about: qsTr("Weather data by Open-Meteo.com, the places come from GeoNames. The values are rounded.") },
        { name: "Gemma, LFM, LiteRT-LM", licence: "Apache 2.0, LFM 1.0", file: "", from: "ai.google.dev/gemma, liquid.ai/lfm-license, github.com/google-ai-edge/LiteRT-LM", about: qsTr("The local AI. Its language models come from Google and Liquid AI, LiteRT-LM runs them. They are only downloaded if you choose one. Companies with a revenue of 10 million dollars or more need a licence of their own for LFM.") },
        { name: "sherpa-onnx, Parakeet, Thorsten, Supertonic", licence: "Apache 2.0, CC BY 4.0, OpenRAIL-M", file: "", from: "github.com/k2-fsa/sherpa-onnx, huggingface.co/nvidia/parakeet-tdt-0.6b-v3, thorsten-voice.de, github.com/supertone-inc/supertonic", about: qsTr("Hearing and speaking, also downloaded only if you want it: Parakeet by NVIDIA (CC BY 4.0) writes down what you say, the German voice is by Thorsten Müller (CC0), the English one learned from LJ Speech (public domain), the ten others are Supertonic 3 by Supertone (OpenRAIL-M), Silero (MIT) notices when somebody speaks.") },
        { name: "Qt, labwc, wayvnc", licence: qsTr("their own"), file: "", from: "qt.io, labwc.github.io, github.com/any1/wayvnc", about: qsTr("Pi-Deck stands on these and other programs. They come from Debian, which keeps their licences in /usr/share/doc.") }
    ]
    readonly property var part: parts[chosen]

    function open(): void {
        chosen = 0;
        shown = true;
        opacity = 1;
        list.itemAt(0).forceActiveFocus();
    }
    function close(): void {
        shown = false;
        opacity = 0;
        closed();
    }
    function choose(index: int): void {
        chosen = index;
        text.positionViewAtBeginning();
    }
    function move(by: real): void { text.contentY = Math.max(text.originY, Math.min(text.originY + Math.max(0, text.contentHeight - text.height), text.contentY + by)); }

    visible: shown || opacity > 0
    opacity: 0
    Behavior on opacity { NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic } }
    Keys.onPressed: event => {
        const steps = { [Qt.Key_PageDown]: 330, [Qt.Key_PageUp]: -330 };
        if (steps[event.key] === undefined)
            return;
        event.accepted = true;
        box.move(steps[event.key]);
    }

    Rectangle { anchors.fill: parent; color: Theme.ground; opacity: 0.88 }
    MouseArea { anchors.fill: parent; enabled: box.shown; onClicked: box.close() }

    Panel {
        box: true
        anchors.centerIn: parent
        scale: 0.94 + 0.06 * Theme.pop(box.opacity)
        width: 960
        height: 556
        MouseArea { anchors.fill: parent }
        DeckText {
            id: title
            x: 24; y: 18
            text: qsTr("Licences and credits")
            font.family: Theme.display
            font.weight: Font.ExtraBold
            font.pixelSize: 26
            font.letterSpacing: -0.5
            Accessible.role: Accessible.Heading
        }
        DeckButton {
            objectName: "licencesDone"
            anchors { right: parent.right; rightMargin: 16; top: parent.top; topMargin: 12 }
            height: 44
            text: qsTr("Close")
            onClicked: box.close()
        }
        Column {
            id: names
            anchors { left: parent.left; leftMargin: 16; top: parent.top; topMargin: 68 }
            width: 268
            spacing: 5
            Repeater {
                id: list
                model: box.parts
                Rectangle {
                    id: entry
                    required property var modelData
                    required property int index
                    readonly property bool on: index === box.chosen
                    width: names.width
                    height: 47
                    radius: Theme.buttonRadius
                    color: on ? Theme.raised : "transparent"
                    border.color: on ? Theme.accent : "transparent"
                    activeFocusOnTab: true
                    // Going through the list is enough to read.
                    onActiveFocusChanged: if (activeFocus && box.shown) box.choose(index)
                    Accessible.role: Accessible.ListItem
                    Accessible.name: modelData.name + ", " + modelData.licence
                    DeckText { x: 12; y: 5; width: parent.width - 20; text: entry.modelData.name; font.pixelSize: 16; font.weight: Font.Medium }
                    DeckText { x: 12; y: 25; width: parent.width - 20; text: entry.modelData.licence; color: Theme.quiet; font.pixelSize: 14 }
                    Tap { onHit: entry.forceActiveFocus() }
                }
            }
        }
        ListView {
            id: text
            objectName: "licenceText"
            anchors { left: names.right; leftMargin: 20; right: parent.right; rightMargin: 16; top: names.top; bottom: parent.bottom; bottomMargin: 8 }
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            keyNavigationEnabled: false
            spacing: 10
            model: box.shown || box.opacity > 0 ? Session.licence(box.part.file) : []
            header: Column {
                width: text.width - 8
                spacing: 4
                bottomPadding: 16
                DeckText { width: parent.width; text: box.part.about; wrapMode: Text.Wrap; elide: Text.ElideNone; lineHeight: 1.15; font.pixelSize: 16 }
                DeckText { width: parent.width; text: box.part.from; wrapMode: Text.Wrap; elide: Text.ElideNone; color: Theme.accent; font.pixelSize: 15 }
            }
            delegate: DeckText {
                required property string modelData
                width: text.width - 8
                text: modelData
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                elide: Text.ElideNone
                color: Theme.quiet
                lineHeight: 1.15
                font.pixelSize: 14
            }
        }
    }
}
