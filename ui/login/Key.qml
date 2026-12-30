import QtQuick 2.15

// A button, in the colours of docs/design/tokens.json.
Rectangle {
    id: key

    property string text
    property string icon
    property string label: text
    property bool strong: false
    property bool on: false
    // Lies on the picture, or on something else that is dark.
    property color ground: "#B0141312"
    signal used

    width: 48
    height: 48
    radius: 16
    color: strong || on ? (touch.pressed ? "#F2A277" : "#E8703A") : touch.pressed ? "#55524D" : ground
    border.color: activeFocus ? "#FAF9F5" : "transparent"
    border.width: 2
    opacity: enabled ? 1 : 0.45
    Accessible.role: Accessible.Button
    Accessible.name: label
    Keys.onReturnPressed: used()
    Keys.onEnterPressed: used()
    Keys.onSpacePressed: used()

    Text {
        anchors.centerIn: parent
        text: key.text
        color: key.strong || key.on ? "#1A0E07" : "#FAF9F5"
        font { family: "Inter"; pixelSize: 17; weight: Font.DemiBold }
    }
    Image {
        anchors.centerIn: parent
        source: key.icon ? "icons/" + key.icon + ".svg" : ""
        sourceSize: Qt.size(24, 24)
        visible: key.icon !== ""
    }
    MouseArea {
        id: touch
        anchors.fill: parent
        onClicked: key.used()
    }
}
