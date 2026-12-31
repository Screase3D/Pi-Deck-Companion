import QtQuick
import PiDeck

// What is on the screen from switching on until the interface is there.
Item {
    id: row

    signal filmRequested(var callback)
    signal confirmRequested(string title, string text, string action, var callback)

    readonly property var present: Daemon.tweaks.start_screen ?? ({ style: "off", possible: false, shown: false, busy: false })
    readonly property var boot: Daemon.boot
    // This start is the first one with it.
    readonly property bool tried: !!boot.trial?.running && !!boot.trial.config.splash && !boot.saved?.splash
    readonly property bool working: Film.busy || keeping || (present.busy ?? false)
    property bool keeping: false
    // Chosen just now: asks for the trial as soon as exactly that is set up,
    // or it would look finished although nothing will be seen.
    property string chosen: ""
    readonly property bool due: wanting && chosen !== "" && chosen === present.style + (present.own ?? "")
    readonly property bool wanting: present.style !== "off" && !present.shown && !tried && !working && (boot.available ?? false)

    onDueChanged: if (due) Qt.callLater(ask)

    function ask(): void {
        if (!due)
            return;
        chosen = "";
        tryIt();
    }
    function choose(style: string): void {
        if (style === "own") {
            filmRequested(url => Film.make(url));
            return;
        }
        chosen = style === "off" ? "" : style;
        Daemon.change("start-screen", { style: style });
        if (style === "off" && boot.saved?.splash)
            Daemon.change("boot", Object.assign({}, boot.saved, { splash: false }));
    }
    function tryIt(): void {
        confirmRequested(qsTr("Restart now for the boot animation?"), qsTr("It only appears after this trial start. If you like it, touch «Keep» afterwards, or the messages of the kernel are back the next time."),
            qsTr("Trial start"), () => Daemon.tryBoot(Object.assign({}, row.boot.saved, { splash: true })));
    }

    visible: present.possible ?? false
    height: visible ? 178 : 0
    Component.onCompleted: Daemon.loadTweaks()
    Timer { interval: 2000; repeat: true; running: row.visible && (row.present.busy ?? false); onTriggered: Daemon.loadTweaks() }
    Connections {
        target: Film
        function onBusyChanged(): void { if (Film.busy) row.keeping = true; }
        function onFailed(reason: string): void {
            row.keeping = false;
            row.confirmRequested(qsTr("That did not become a boot animation"), reason === "missing" ? qsTr("This needs ffmpeg, you find it among the programs.") : reason === "large" ? qsTr("There is too much going on in it. Take a shorter or calmer one.") : qsTr("The file could not be read."), qsTr("Close"), () => {});
        }
    }
    Connections {
        target: Daemon
        function onFramesKept(id: string): void {
            row.keeping = false;
            row.chosen = "own" + id;
            Daemon.change("start-screen", { style: "own", own: id });
        }
        function onFailed(action: string): void { if (action === "frames") row.keeping = false; }
    }

    Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 14; rightMargin: 14 } height: 1; color: Theme.line }
    Column {
        anchors { left: parent.left; leftMargin: 14; right: action.left; rightMargin: 12; top: parent.top; topMargin: 10 }
        spacing: 2
        DeckText { width: parent.width; text: qsTr("Boot animation"); font.pixelSize: 16; font.weight: Font.Medium }
        DeckText {
            width: parent.width
            color: row.working || row.tried || row.wanting ? Theme.accent : Theme.quiet
            font.pixelSize: 14
            text: Film.busy ? qsTr("Reading the film …")
                : row.working ? qsTr("Being set up, please do not pull the cable now")
                : row.tried ? qsTr("On trial for this start")
                : row.wanting ? qsTr("Not active yet, that takes one trial start")
                : qsTr("From switching on until the interface is there, and when switching off")
        }
    }
    DeckButton {
        id: action
        objectName: "startScreenAction"
        anchors { right: parent.right; rightMargin: 8; top: parent.top; topMargin: 8 }
        visible: row.tried || row.wanting
        width: visible ? implicitWidth : 0
        height: 44
        primary: true
        text: row.tried ? qsTr("Keep") : qsTr("Activate")
        onClicked: row.tried ? Daemon.keepBoot() : row.tryIt()
    }
    Row {
        id: tiles
        anchors { left: parent.left; right: parent.right; leftMargin: 14; rightMargin: 14; bottom: parent.bottom; bottomMargin: 10 }
        height: 106
        spacing: 10
        enabled: Daemon.connected && !row.working
        opacity: enabled ? 1 : 0.5
        Repeater {
            model: [
                { value: "off", label: qsTr("System"), sign: "…" },
                { value: "strokes", label: qsTr("Strokes"), sign: "" },
                { value: "terminal", label: qsTr("Terminal"), sign: "" },
                { value: "bars", label: qsTr("Bars"), sign: "" },
                { value: "own", label: qsTr("Own film"), sign: "+" }
            ]
            PictureTile {
                required property var modelData
                objectName: "splash-" + modelData.value
                width: (tiles.width - 4 * tiles.spacing) / 5
                height: tiles.height
                source: modelData.sign === "" ? Scenes.source("splash-" + modelData.value + ".jpg") : ""
                label: modelData.label
                sign: modelData.sign
                selected: row.present.style === modelData.value
                onChosen: row.choose(modelData.value)
            }
        }
    }
}
