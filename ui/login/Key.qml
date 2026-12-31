import QtQuick 2.15

// A button, in the colours of docs/design/tokens.json.
Rectangle {
    id: key

    property string text
    property string icon
    property string label: text
    property bool strong: false
    property bool on: false
    property bool round: false
    property bool small: false
    // Lies on glass, or on something else that is dark.
    property color ground: "#24FFFFFF"
    readonly property color accent: /^#[0-9a-fA-F]{6}$/.test(config.accent || "") ? config.accent : "#E8703A"
    signal used

    width: 48
    height: 48
    radius: round ? height / 2 : 18
    color: strong || on ? (touch.pressed ? Qt.lighter(accent, 1.2) : accent) : touch.pressed ? "#60FFFFFF" : ground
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
        width: Math.min(implicitWidth, parent.width - 16)
        elide: Text.ElideRight
        text: key.text
        color: key.strong || key.on ? "#1A0E07" : "#FAF9F5"
        font { family: "Inter"; pixelSize: key.small ? 15 : 17; weight: Font.DemiBold }
    }
    Image {
        anchors.centerIn: parent
        source: key.icon ? "icons/" + key.icon + ".svg" : ""
        sourceSize: Qt.size(23, 23)
        visible: key.icon !== ""
    }
    MouseArea {
        id: touch
        anchors.fill: parent
        onClicked: key.used()
    }
}
