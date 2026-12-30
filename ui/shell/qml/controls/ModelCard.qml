import QtQuick
import PiDeck

// A language model that can live on the deck.
Panel {
    id: card

    // As in Mind.models.
    property var entry: ({})
    property bool chosen: false
    readonly property bool installed: entry.installed ?? false
    readonly property bool loading: Mind.progress.what === "model" && Mind.progress.model === entry.id
    readonly property real share: loading && Mind.progress.total > 0 ? Mind.progress.done / Mind.progress.total : 0
    signal chooseRequested
    signal removeRequested
    signal loadRequested

    border.color: chosen ? Theme.accent : Theme.line
    border.width: chosen ? 2 : 1

    Rectangle {
        id: badge
        x: 16; y: 14
        width: label.implicitWidth + 18; height: 24
        radius: 12
        color: card.entry.fit === "best" ? Theme.accent : Theme.raised
        DeckText {
            id: label
            anchors.centerIn: parent
            text: card.entry.fit === "best" ? qsTr("Recommended") : card.entry.fit === "quick" ? qsTr("Quick") : qsTr("Strongest")
            color: card.entry.fit === "best" ? Theme.accentText : Theme.quiet
            font.pixelSize: 13
            font.weight: Font.DemiBold
        }
    }
    Column {
        anchors { left: parent.left; right: parent.right; top: badge.bottom; margins: 16; topMargin: 10 }
        spacing: 4
        Heading { width: parent.width; text: card.entry.name ?? ""; font.pixelSize: 19 }
        DeckText { width: parent.width; text: qsTr("by %1").arg(card.entry.maker ?? ""); color: Theme.quiet; font.pixelSize: 13 }
        Item { width: 1; height: 4 }
        DeckText {
            width: parent.width
            wrapMode: Text.Wrap
            elide: Text.ElideNone
            lineHeight: 1.2
            font.pixelSize: 14
            color: Theme.quiet
            text: card.entry.fit === "best" ? qsTr("Good German, uses the tools of the deck reliably. About as fast as you read.")
                : card.entry.fit === "quick" ? qsTr("Answers sooner and needs less memory, but knows less. It only understands plain orders, like \"Open Steam\".")
                : qsTr("Knows and understands the most, for a deck with 8 GB. Takes its time, and is too big next to a game.")
        }
    }
    DeckText {
        anchors { left: parent.left; leftMargin: 16; right: parent.right; rightMargin: 16; bottom: buttons.top; bottomMargin: 10 }
        text: card.loading ? Mind.progress.total > 0 ? qsTr("%1 of %2").arg(Fmt.bytes(Mind.progress.done)).arg(Fmt.bytes(Mind.progress.total)) : qsTr("Starting …")
            : qsTr("%1 on the SSD, %2 in memory").arg(Fmt.bytes(card.entry.size ?? 0)).arg(Fmt.gigabytes(card.entry.memory ?? 0))
        font.pixelSize: 13
        color: card.loading ? Theme.accent : Theme.text
    }
    Row {
        id: buttons
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 14 }
        height: 48
        spacing: 8
        DeckButton {
            objectName: "use-" + (card.entry.id ?? "")
            width: card.installed ? parent.width - 56 : parent.width
            height: parent.height
            padding: 0
            primary: !card.chosen && !card.loading
            enabled: card.loading || card.installed && !card.chosen || !card.installed && Object.keys(Mind.progress).length === 0
            text: card.loading ? qsTr("Stop") : card.chosen ? qsTr("In use") : card.installed ? qsTr("Use this") : qsTr("Download")
            onClicked: card.loading ? Mind.stopFetching() : card.installed ? card.chooseRequested() : card.loadRequested()
        }
        DeckButton {
            visible: card.installed
            width: 48; height: parent.height
            padding: 0
            icon: "trash"
            Accessible.name: qsTr("Remove %1").arg(card.entry.name ?? "")
            onClicked: card.removeRequested()
        }
    }
    Rectangle {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 2 }
        height: 4
        radius: 2
        visible: card.loading
        color: Theme.empty
        Rectangle { width: parent.width * card.share; height: parent.height; radius: 2; color: Theme.accent; Behavior on width { NumberAnimation { duration: 300 } } }
    }
}
