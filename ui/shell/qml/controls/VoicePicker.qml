import QtQuick
import PiDeck

// Who reads the answers aloud, and how loud. Touching a voice lets it speak.
Panel {
    id: picker

    readonly property var singers: Mind.voice.singers ?? []
    readonly property var choir: Mind.voice.choir ?? ({ installed: false, size: 0 })
    readonly property bool loading: Mind.progress.what === "choir"
    function hear(): void { Mind.tryOut(Prefs.mindSinger); }

    height: all.height + 24

    Column {
        id: all
        anchors { left: parent.left; right: parent.right; margins: 14; top: parent.top; topMargin: 12 }
        spacing: 10
        Item {
            width: parent.width
            height: 44
            Column {
                anchors { left: parent.left; right: strength.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                spacing: 2
                DeckText { width: parent.width; text: qsTr("Its voice"); font.pixelSize: 15; font.weight: Font.Medium }
                DeckText { width: parent.width; text: qsTr("Touch one to hear it. On the right is how loud it speaks."); color: Theme.quiet; font.pixelSize: 13 }
            }
            Segmented {
                id: strength
                objectName: "strength"
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                buttonHeight: 42
                padding: 14
                options: [{ value: "soft", label: qsTr("Soft") }, { value: "normal", label: qsTr("Normal") }, { value: "loud", label: qsTr("Loud") }]
                current: Prefs.mindStrength
                onPicked: value => {
                    Prefs.mindStrength = value;
                    picker.hear();
                }
            }
        }
        Flow {
            width: parent.width
            spacing: 8
            Repeater {
                model: picker.singers.filter(s => s.installed)
                DeckButton {
                    required property var modelData
                    objectName: "singer-" + modelData.id
                    height: 44
                    padding: 14
                    fontSize: 15
                    text: modelData.name
                    selected: Prefs.mindSinger === modelData.id || !modelData.id && !picker.choir.installed
                    Accessible.role: Accessible.RadioButton
                    Accessible.description: modelData.woman ? qsTr("Woman") : qsTr("Man")
                    onClicked: {
                        Prefs.mindSinger = modelData.id;
                        picker.hear();
                    }
                }
            }
            DeckButton {
                objectName: "fetchChoir"
                visible: !picker.choir.installed
                height: 44
                padding: 16
                fontSize: 15
                icon: picker.loading ? "stop" : "download"
                enabled: picker.loading || Mind.progress.what === undefined
                text: picker.loading ? qsTr("%1 of %2").arg(Fmt.bytes(Mind.progress.done)).arg(Fmt.bytes(Mind.progress.total)) : qsTr("Ten more voices, %1").arg(Fmt.bytes(picker.choir.size))
                onClicked: picker.loading ? Mind.stopFetching() : Mind.fetchChoir()
            }
        }
    }
}
