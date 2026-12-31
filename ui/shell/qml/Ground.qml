import QtQuick
import PiDeck

// What lies behind every page but the start page: its picture, blurred and
// subdued. The blur is made in advance, so it costs no more than any picture.
Item {
    id: ground

    // Value of `Prefs.background`.
    property string choice: Prefs.background
    property real cut: Prefs.backgroundCut
    property int day: 0
    readonly property var picture: Scenes.find(choice, day, Theme.bright)
    // There is something that can shine through.
    readonly property bool there: !!picture.id || !!picture.own && Pictures.tints[picture.own] !== undefined
    readonly property string accent: picture.accent ?? Pictures.tints[picture.own ?? ""] ?? "orange"

    function look(): void { day = Math.floor((Date.now() - new Date().getTimezoneOffset() * 60000) / 86400000); }
    Component.onCompleted: look()

    clip: true
    Rectangle { anchors.fill: parent; color: Theme.ground }
    Image {
        id: calm
        readonly property real proportion: implicitWidth > 0 && implicitHeight > 0 ? implicitWidth / implicitHeight : 2.5
        source: !ground.there ? "" : ground.picture.own ? Pictures.calm(ground.picture.own) : Scenes.calm(ground.picture)
        height: Math.max(parent.height, parent.width / proportion)
        width: height * proportion
        x: -Scenes.shift(ground.picture, width, parent.width)
        y: (parent.height - height) * (ground.picture.own ? ground.cut : 0)
        asynchronous: true
        smooth: true
        opacity: status === Image.Ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.slow } }
    }
    Rectangle { anchors.fill: parent; visible: ground.there; color: Theme.ground; opacity: Theme.bright ? 0.58 : 0.5 }
}
