import QtQuick
import PiDeck

// What the local AI does right now, always at the same place: one large word,
// a few more, and how far it is with a question.
Item {
    id: status

    // As in Mind, so that a test can pretend.
    property string phase: Mind.phase
    readonly property bool writes: phase === "thinking" && Mind.answer !== "" && Mind.tool === ""
    readonly property string now: phase === "thinking" && writes ? "answering" : phase
    readonly property var words: Fmt.mindPhase(now, Mind.tool)
    readonly property color tone: now === "loading" ? Theme.cool : now === "listening" ? Theme.accent : now === "idle" ? Theme.quiet : Theme.accentLight
    readonly property bool active: phase !== "idle"
    readonly property var missed: Fmt.mindMissed(Mind.missed)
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

    height: 78
    Accessible.role: Accessible.StaticText
    Accessible.name: title.text + ", " + detail.text

    DeckText {
        id: title
        anchors { left: parent.left; top: parent.top }
        width: Math.min(implicitWidth, status.width - 250)
        text: status.active ? status.words.title : status.missed.title !== "" ? status.missed.title : Mind.loaded !== "" ? qsTr("Ready") : qsTr("Asleep")
        color: status.active ? status.tone : Theme.text
        Behavior on color { ColorAnimation { duration: Theme.normal } }
        font.family: Theme.display
        font.weight: Font.ExtraBold
        font.pixelSize: 30
        font.letterSpacing: -1
    }
    DeckText {
        id: detail
        anchors { left: parent.left; right: wave.left; rightMargin: 24; top: title.bottom; topMargin: 2 }
        color: Theme.quiet
        readonly property string model: Mind.models.find(m => m.id === (Mind.loaded || Mind.model))?.name ?? ""
        text: {
            if (status.now === "loading") {
                const left = Prefs.mindWakes - status.seconds;
                return Prefs.mindWakes > 0 && left > 0 ? qsTr("about %1 s left").arg(left) : status.words.detail;
            }
            if (status.active)
                return status.words.detail + (status.now === "thinking" && status.seconds >= 3 ? (status.words.detail ? " · " : "") + qsTr("%1 s").arg(status.seconds) : "");
            if (status.missed.detail !== "")
                return status.missed.detail;
            if (Mind.name !== "")
                return qsTr("Hears „%1“").arg(Mind.name === "deck" ? "Hey Deck" : "Computer");
            return Mind.loaded !== "" ? qsTr("%1 is awake").arg(model) : qsTr("The next question wakes %1 up").arg(model);
        }
    }
    MindWave {
        id: wave
        anchors { right: parent.right; rightMargin: 10; top: parent.top; topMargin: -4 }
        width: 330
        height: status.active ? 52 : 40
        phase: status.now
        tone: status.tone
        share: status.seconds / Math.max(3, Prefs.mindWakes)
    }
    // The way of a question, the part it is in stands out.
    Row {
        id: steps
        anchors { right: parent.right; rightMargin: 4; bottom: parent.bottom; bottomMargin: 2 }
        spacing: 8
        visible: status.active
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
                DeckText { visible: step.index > 0; text: "/"; color: Theme.neutral; font.pixelSize: 15; font.family: Theme.display }
                DeckText {
                    text: Fmt.mindPhase(step.modelData, "").step
                    font.pixelSize: 15
                    font.weight: step.here ? Font.DemiBold : Font.Normal
                    color: step.here ? status.tone : step.past ? Theme.text : Theme.quiet
                    opacity: step.here || step.past ? 1 : 0.7
                }
            }
        }
    }
}
