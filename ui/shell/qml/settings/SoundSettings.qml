import QtQuick
import PiDeck

Column {
    id: sound

    required property var owner

    spacing: 8
    Component.onCompleted: Mixer.watching = true
    Component.onDestruction: {
        Mixer.watching = false;
        Microphone.stop();
    }

    // Only as many rows as there are devices, so that a slider survives while
    // it is being moved.
    component Devices: Column {
        id: group
        property string title
        property var entries: []
        property bool choosable: true
        property real limit: 1
        width: sound.width
        spacing: 8
        visible: entries.length > 0
        Heading { leftPadding: 14; topPadding: 4; text: group.title; height: 34 }
        Repeater {
            model: group.entries.length
            DeviceRow {
                required property int index
                readonly property var entry: group.entries[index] ?? ({})
                width: group.width
                icon: entry.kind ?? "sound"
                label: entry.name ?? ""
                choosable: group.choosable
                chosen: entry.chosen ?? false
                muted: entry.muted ?? false
                limit: group.limit
                volume: Math.min(group.limit, entry.volume ?? 0)
                onPicked: Mixer.choose(entry.id)
                onMuteToggled: Mixer.setMuted(entry.id, !muted)
                onVolumeMoved: value => Mixer.setVolume(entry.id, value)
            }
        }
    }

    Devices { title: qsTr("Sound goes to"); entries: Mixer.outputs }
    Devices { title: qsTr("Sound comes from"); entries: Mixer.inputs; limit: Mixer.loudestInput }
    MicrophoneTest {
        inner: true
        width: parent.width
        visible: Mixer.inputs.length > 0
        source: Mixer.inputs.find(i => i.chosen) ?? null
    }
    Devices { title: qsTr("Programs"); entries: Mixer.programs; choosable: false }
    DeckText {
        width: parent.width
        visible: !Mixer.available
        wrapMode: Text.Wrap
        elide: Text.ElideNone
        color: Theme.quiet
        text: qsTr("No sound device was found.")
    }
}
