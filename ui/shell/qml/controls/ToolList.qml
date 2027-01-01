import QtQuick
import PiDeck

// Rows that glide to their new place.
ListView {
    id: list

    property alias rows: keyed.rows
    property alias key: keyed.key
    property alias rank: keyed.rank
    property alias first: keyed.first
    property alias slack: keyed.slack
    // Nothing is there, and why.
    property string emptyText

    topMargin: 6
    bottomMargin: 6
    clip: true
    spacing: 4
    keyNavigationEnabled: false
    currentIndex: -1
    function land(): void {
        const top = count > 0 ? itemAtIndex(0) : null;
        (top ? top : nobody).forceActiveFocus();
    }
    boundsBehavior: Flickable.StopAtBounds
    // Those just outside can be reached with the keys.
    cacheBuffer: 400
    model: KeyedList { id: keyed; slack: 5 }
    move: Transition { enabled: Theme.motion; NumberAnimation { properties: "y"; duration: Theme.slow; easing.type: Easing.OutCubic } }
    displaced: Transition { enabled: Theme.motion; NumberAnimation { properties: "y"; duration: Theme.slow; easing.type: Easing.OutCubic } }

    // Somebody with keys is somewhere, also before the first one is found.
    DeckText {
        id: nobody
        activeFocusOnTab: true
        readonly property int focusMargin: 10
        readonly property int radius: Theme.buttonRadius
        anchors.centerIn: parent
        width: parent.width - 40
        visible: list.count === 0
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        maximumLineCount: 5
        text: list.emptyText
        color: Theme.quiet
    }
}
