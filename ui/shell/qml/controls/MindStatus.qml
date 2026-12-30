import QtQuick
import PiDeck

// What the local AI does right now, always at the same place: its name for it,
// a few words more, and how far it is with a question.
Rectangle {
    id: status

    // As in Mind, so that a test can pretend.
    property string phase: Mind.phase
    readonly property bool writes: phase === "thinking" && Mind.answer !== "" && Mind.tool === ""
    readonly property string now: phase === "thinking" && writes ? "answering" : phase
    readonly property var words: Fmt.mindPhase(now, Mind.tool)
    readonly property color tone: now === "loading" ? Theme.cool : now === "listening" ? Theme.accent : now === "idle" ? Theme.quiet : Theme.accentLight
    readonly property bool active: phase !== "idle"
    // How long this part has taken so far.
    property int seconds: 0
    property double since: 0
    onPhaseChanged: {
        // The next time it can say how long it is going to take.
        if (since > 0 && last === "loading" && Mind.loaded !== "" && seconds > 0)
            Prefs.mindWakes = seconds;
        last = phase;
        since = Date.now();
        seconds = 0;
    }
    property string last: "idle"
    Timer {
        interval: 500
        repeat: true
        running: status.active && status.visible
        onTriggered: status.seconds = Math.round((Date.now() - status.since) / 1000)
    }

    height: 46
    radius: Theme.buttonRadius
    color: Theme.surface
    border.color: active ? tone : Theme.line
    Behavior on border.color { ColorAnimation { duration: Theme.normal } }
    clip: true
    Accessible.role: Accessible.StaticText
    Accessible.name: title.text + ", " + detail.text

    // Fills up while the model is being loaded.
    Rectangle {
        width: parent.width * Math.min(0.96, status.seconds / Math.max(3, Prefs.mindWakes))
        height: parent.height
        visible: status.now === "loading"
        color: Theme.cool
        opacity: 0.16
        Behavior on width { enabled: Theme.motion; NumberAnimation { duration: 500 } }
    }
    // Follows the voice while it listens.
    Rectangle {
        width: parent.width * Math.min(1, Mind.level)
        height: parent.height
        visible: status.now === "listening"
        color: Theme.accent
        opacity: 0.18
        Behavior on width { enabled: Theme.motion; NumberAnimation { duration: 90 } }
    }
    Rectangle {
        id: dot
        x: 15
        anchors.verticalCenter: parent.verticalCenter
        width: 12; height: 12; radius: 6
        color: status.active || Mind.loaded !== "" ? status.active ? status.tone : Theme.accent : "transparent"
        border { width: 2; color: status.active ? status.tone : Mind.loaded !== "" ? Theme.accent : Theme.quiet }
        SequentialAnimation on opacity {
            running: status.active && status.visible && Theme.motion
            loops: Animation.Infinite
            onRunningChanged: if (!running) dot.opacity = 1
            NumberAnimation { to: 0.3; duration: 480; easing.type: Easing.InOutQuad }
            NumberAnimation { to: 1; duration: 480; easing.type: Easing.InOutQuad }
        }
    }
    DeckText {
        id: title
        anchors { left: dot.right; leftMargin: 12; verticalCenter: parent.verticalCenter }
        text: status.active ? status.words.title : Mind.loaded !== "" ? qsTr("Ready") : qsTr("Asleep")
        font.pixelSize: 16
        font.weight: Font.DemiBold
        color: status.active ? Theme.text : Theme.quiet
    }
    DeckText {
        id: detail
        anchors { left: title.right; leftMargin: 12; right: steps.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
        color: Theme.quiet
        font.pixelSize: 14
        readonly property string model: Mind.models.find(m => m.id === (Mind.loaded || Mind.model))?.name ?? ""
        text: {
            if (status.now === "loading") {
                const left = Prefs.mindWakes - status.seconds;
                return Prefs.mindWakes > 0 && left > 0 ? qsTr("about %1 s left").arg(left) : status.words.detail;
            }
            if (status.active)
                return status.words.detail + (status.now === "thinking" && status.seconds >= 3 ? (status.words.detail ? " · " : "") + qsTr("%1 s").arg(status.seconds) : "");
            if (Mind.name !== "")
                return qsTr("Hears „%1“").arg(Mind.name === "deck" ? "Hey Deck" : "Computer");
            return Mind.loaded !== "" ? qsTr("%1 is awake and answers at once").arg(model) : qsTr("The next question wakes %1 up").arg(model);
        }
    }
    // The way of a question, the part it is in stands out.
    Row {
        id: steps
        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
        spacing: 8
        visible: status.active
        width: visible ? implicitWidth : 0
        readonly property var way: Mind.spoken ? ["listening", "understanding", "thinking", "speaking"] : ["loading", "thinking", "answering"]
        // Loading and opening come before the first one.
        readonly property int at: Mind.spoken && status.now === "answering" ? 2 : way.indexOf(status.now)
        Repeater {
            model: steps.way
            Row {
                id: step
                required property string modelData
                required property int index
                readonly property bool here: index === steps.at
                readonly property bool past: index < steps.at
                spacing: 8
                DeckText { visible: step.index > 0; text: "/"; color: Theme.line; font.pixelSize: 14; font.family: Theme.display }
                DeckText {
                    text: Fmt.mindPhase(step.modelData, "").step
                    font.pixelSize: 14
                    font.weight: step.here ? Font.DemiBold : Font.Normal
                    color: step.here ? status.tone : step.past ? Theme.text : Theme.quiet
                    opacity: step.here || step.past ? 1 : 0.6
                }
            }
        }
    }
}
