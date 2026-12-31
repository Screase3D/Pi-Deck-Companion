import QtQuick
import PiDeck

// The pictures to choose from, for the start page or the lock screen.
Item {
    id: row

    property alias label: title.text
    property string current
    // Before all the others, such as `{ value: "", label: "…", sign: "=" }`.
    property var first: []
    signal picked(string value)
    signal pictureWanted

    height: 262
    Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 14; rightMargin: 14 } height: 1; color: Theme.line }
    DeckText { id: title; x: 14; y: 10; font.pixelSize: 16; font.weight: Font.Medium }
    // Two rows, so that more than a few can be seen at once.
    GridView {
        anchors { left: parent.left; right: parent.right; margins: 2; bottom: parent.bottom; bottomMargin: 6 }
        height: 2 * cellHeight
        cellWidth: 156
        cellHeight: 110
        leftMargin: 12
        rightMargin: 2
        clip: true
        flow: GridView.FlowTopToBottom
        boundsBehavior: Flickable.StopAtBounds
        keyNavigationEnabled: false
        cacheBuffer: 2000
        model: row.first.concat([{ value: "add", label: qsTr("Own picture"), sign: "+" }])
            .concat(Pictures.own.map((name, i) => ({ value: "own:" + name, label: qsTr("Own %1").arg(Pictures.own.length - i), source: Pictures.url(name) })))
            .concat(Scenes.all.map(s => ({ value: s.id, label: s.label, source: Scenes.source(s.id + "-small.jpg") })))
            .concat([{ value: Scenes.daily, label: qsTr("New every day"), sign: "1–" + Scenes.fitting(Theme.bright).length }, { value: Scenes.plain, label: qsTr("Without picture"), sign: "//" }])
        Component.onCompleted: positionViewAtIndex(Math.max(0, model.findIndex(e => e.value === row.current)), GridView.Contain)
        delegate: PictureTile {
            required property var modelData
            width: 146
            height: 102
            source: modelData.source ?? ""
            label: modelData.label
            sign: modelData.sign ?? ""
            selected: modelData.value === row.current
            onChosen: modelData.value === "add" ? row.pictureWanted() : row.picked(modelData.value)
        }
    }
}
