import QtQuick
import PiDeck

// The assistant that runs on the deck itself: a conversation, and behind it
// the models and the voice.
Item {
    id: page

    // Set by the host while this page is the open one.
    property bool shown: false
    signal openRequested(string id)
    signal confirmRequested(string title, string text, string action, var then)

    readonly property bool off: Daemon.assistant.level === "off"
    readonly property bool ready: Mind.state === "ready" && !off
    property bool arranging: false
    /// What is shown while arranging: `models` or `voice`.
    property string part: "models"
    readonly property bool talking: ready && !arranging
    readonly property bool complete: Mind.voice.parts ?? true
    readonly property bool hears: (Mind.voice.installed ?? false) && complete

    readonly property var hints: talking ? [{ key: "Enter", label: qsTr("Send") }, { key: "Super S", label: qsTr("Talk") }, { key: "Esc", label: qsTr("Back") }]
        : [{ key: "Enter", label: qsTr("Choose") }, { key: "Esc", label: qsTr("Back") }]
    readonly property string note: talking ? qsTr("Nothing leaves the deck") : ""
    readonly property Item entry: talking ? input : null

    onShownChanged: if (shown && !off) Mind.refresh()
    // Whoever looks at this page wants to ask something soon.
    readonly property bool soon: shown && talking && Mind.phase === "idle"
    onSoonChanged: if (soon) Mind.warm()
    function stepBack(): bool {
        if (!arranging)
            return false;
        arranging = false;
        return true;
    }
    function send(text: string): void {
        if (!talking || Mind.busy || !text.trim())
            return;
        Mind.send(text);
        input.clear();
    }
    readonly property string activity: {
        switch (Mind.phase) {
        case "loading": return qsTr("waking up, that takes a few seconds …");
        case "opening": return qsTr("opens the microphone …");
        case "listening": return qsTr("listening …");
        case "understanding": return qsTr("understanding …");
        }
        switch (Mind.tool) {
        case "check_health": return qsTr("checks the deck …");
        case "top_processes": return qsTr("looks at the processes …");
        case "storage": return qsTr("looks at the drives …");
        case "network": return qsTr("looks at the network …");
        case "read_errors": return qsTr("reads the logs …");
        case "list_updates": return qsTr("looks for updates …");
        }
        return Mind.tool ? qsTr("looks at the deck …") : qsTr("thinking …");
    }

    // ------------------------------------------------------- not possible
    Panel {
        anchors { left: parent.left; right: parent.right; margins: Theme.margin; top: parent.top; topMargin: 68 }
        height: 422
        visible: page.off || !["ready", "empty"].includes(Mind.state)
        Column {
            anchors.centerIn: parent
            width: 620
            spacing: 14
            Heading {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: 24
                text: page.off ? qsTr("The assistant is switched off") : Mind.state === "missing" ? qsTr("This does not work here") : qsTr("Looking …")
            }
            DeckText {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                elide: Text.ElideNone
                lineHeight: 1.25
                color: Theme.quiet
                text: page.off ? qsTr("Under \"Findings\" you choose what it may do.") : Mind.state === "missing" ? qsTr("The assistant on the deck needs Python 3.12 or 3.13 and a 64 bit system, as Debian 13 has them.") : ""
            }
            DeckButton {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: page.off
                height: 52
                primary: true
                text: qsTr("Show")
                onClicked: page.openRequested("check")
            }
        }
    }

    // ------------------------------------------------- models and voice
    Item {
        id: workshop
        anchors { fill: parent; leftMargin: Theme.margin; rightMargin: Theme.margin; topMargin: 66; bottomMargin: 12 }
        visible: !page.off && (Mind.state === "empty" || Mind.state === "ready" && page.arranging)

        Segmented {
            id: parts
            objectName: "parts"
            height: 44
            buttonHeight: 44
            options: [{ value: "models", label: qsTr("Models") }, { value: "voice", label: qsTr("Talk") }]
            current: page.part
            onPicked: value => page.part = value
        }
        DeckText {
            id: lead
            anchors { left: parts.right; leftMargin: 16; right: done.visible ? done.left : parent.right; rightMargin: 12; top: parent.top }
            height: 44
            verticalAlignment: Text.AlignVCenter
            wrapMode: Text.Wrap
            maximumLineCount: 2
            color: Theme.quiet
            font.pixelSize: 14
            text: page.part === "models" ? qsTr("Runs on the deck itself: without an account, without the internet and without anybody listening.")
                : qsTr("Hears and speaks without the internet as well.")
        }
        DeckButton {
            id: done
            anchors { right: parent.right; top: parent.top }
            visible: Mind.state === "ready"
            height: 44
            icon: "back"
            text: qsTr("Conversation")
            onClicked: page.arranging = false
        }
        Row {
            id: cards
            objectName: "models"
            anchors { left: parent.left; right: parent.right; top: lead.bottom; topMargin: 12 }
            visible: page.part === "models"
            height: 256
            spacing: 10
            Repeater {
                model: Mind.models
                ModelCard {
                    required property var modelData
                    width: (cards.width - 2 * cards.spacing) / 3
                    height: cards.height
                    entry: modelData
                    chosen: modelData.installed && Mind.model === modelData.id
                    onLoadRequested: Mind.fetchModel(modelData.id)
                    onChooseRequested: Prefs.mindModel = modelData.id
                    onRemoveRequested: page.confirmRequested(qsTr("Remove %1?").arg(modelData.name), qsTr("This frees %1. It can be downloaded again at any time.").arg(Fmt.bytes(modelData.size)), qsTr("Remove"), () => Mind.removeModel(modelData.id))
                }
            }
        }
        Flickable {
            id: voice
            readonly property bool loading: Mind.progress.what === "voice"
            readonly property var source: Mixer.inputs.find(i => i.chosen) ?? null
            anchors { left: parent.left; right: parent.right; top: lead.bottom; topMargin: 12; bottom: parent.bottom }
            visible: page.part === "voice"
            contentHeight: rows.height
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: rows
                width: parent.width
                spacing: 8
                Panel {
                    width: parent.width
                    height: 84
                    visible: !page.hears
                    Glyph { id: ear; x: 18; anchors.verticalCenter: parent.verticalCenter; name: "microphone"; size: 28; tone: Theme.quiet }
                    Column {
                        anchors { left: ear.right; leftMargin: 16; right: fetch.left; rightMargin: 14; verticalCenter: parent.verticalCenter }
                        spacing: 3
                        Heading { width: parent.width; font.pixelSize: 18; text: qsTr("Talk to it") }
                        DeckText {
                            width: parent.width
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            color: Theme.quiet
                            font.pixelSize: 14
                            text: voice.loading ? qsTr("%1 of %2").arg(Fmt.bytes(Mind.progress.done)).arg(Fmt.bytes(Mind.progress.total))
                                : !page.complete ? qsTr("One package of Debian is still missing, espeak-ng. It knows how words are pronounced.")
                                : qsTr("Needs a microphone and %1 on the SSD.").arg(Fmt.bytes(Mind.voice.size ?? 0))
                        }
                    }
                    DeckButton {
                        id: fetch
                        objectName: "fetchVoice"
                        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                        height: 48
                        primary: !voice.loading
                        enabled: voice.loading || (page.complete ? Mind.progress.what === undefined && (Mind.voice.possible ?? true) : Daemon.connected && (Daemon.appStatus.phase ?? "idle") === "idle")
                        text: voice.loading ? qsTr("Stop") : page.complete ? qsTr("Download") : qsTr("Install")
                        onClicked: voice.loading ? Mind.stopFetching() : page.complete ? Mind.fetchVoice() : Daemon.carryOut({ do: "add-parts" })
                    }
                }
                ChoiceRow {
                    objectName: "hears"
                    width: parent.width
                    label: qsTr("You speak")
                    detail: Prefs.mindHears ? qsTr("It expects this language and understands more") : qsTr("If you choose a language, it understands more")
                    options: [{ value: "", label: qsTr("Finds out itself") }, { value: "de", label: "Deutsch" }, { value: "en", label: "English" }]
                    current: Prefs.mindHears
                    onPicked: value => Prefs.mindHears = value
                }
                ChoiceRow {
                    objectName: "answers"
                    width: parent.width
                    label: qsTr("It answers in")
                    detail: qsTr("Written and spoken")
                    options: [{ value: "", label: qsTr("Like Pi-Deck") }, { value: "de", label: "Deutsch" }, { value: "en", label: "English" }]
                    current: Prefs.mindLanguage
                    onPicked: value => Prefs.mindLanguage = value
                }
                ChoiceRow {
                    objectName: "names"
                    width: parent.width
                    enabled: page.hears
                    label: qsTr("It listens")
                    detail: Prefs.mindName && voice.source?.wireless ? qsTr("Meanwhile the Bluetooth speaker sounds like a telephone")
                        : Prefs.mindName ? qsTr("What is said before never leaves the memory")
                        : qsTr("Microphone button, Super and S or the tile")
                    options: [{ value: "", label: qsTr("On request") }, { value: "deck", label: "„Hey Deck“" }, { value: "computer", label: "„Computer“" }]
                    current: Prefs.mindName
                    onPicked: value => Prefs.mindName = value
                }
                ChoiceRow {
                    width: parent.width
                    enabled: page.hears
                    label: qsTr("Reads aloud")
                    options: [{ value: false, label: qsTr("Answers to spoken questions") }, { value: true, label: qsTr("Every answer") }]
                    current: Prefs.mindAloud
                    onPicked: value => Prefs.mindAloud = value
                }
                MicrophoneTest {
                    width: parent.width
                    visible: voice.source !== null
                    source: voice.source
                }
                ActionRow {
                    width: parent.width
                    visible: page.hears
                    label: qsTr("Hearing and speaking")
                    detail: qsTr("Takes about 800 MB on the SSD")
                    action: qsTr("Remove")
                    onRequested: page.confirmRequested(qsTr("Remove hearing and speaking?"), qsTr("They can be downloaded again at any time."), qsTr("Remove"), () => { Prefs.mindName = ""; Mind.removeVoice(); })
                }
            }
        }
    }
    // The package may just have been installed.
    Connections {
        target: Daemon
        function onAppStatusChanged(): void { if (page.shown && !page.complete && (Daemon.appStatus.phase ?? "idle") === "idle") Mind.refresh(); }
    }
    Binding { target: Mixer; property: "watching"; value: true; when: page.shown && workshop.visible }
    // A test that nobody watches any more is over.
    onPartChanged: Microphone.stop()
    onTalkingChanged: Microphone.stop()

    // -------------------------------------------------------- conversation
    ListView {
        id: list
        anchors { left: parent.left; right: parent.right; margins: Theme.margin; top: parent.top; topMargin: 66; bottom: bar.top; bottomMargin: 10 }
        visible: page.talking
        clip: true
        spacing: 10
        keyNavigationEnabled: false
        model: Mind.messages
        property bool atEnd: true
        onMovementEnded: atEnd = atYEnd
        onContentHeightChanged: if (atEnd) Qt.callLater(positionViewAtEnd)
        onCountChanged: { atEnd = true; Qt.callLater(positionViewAtEnd); }
        delegate: Bubble {
            required property var modelData
            width: list.width
            who: modelData.who
            text: modelData.text
        }
        footer: Item {
            // A spoken answer stays in Mind.answer while it is being read.
            readonly property bool written: Mind.messages[Mind.messages.length - 1]?.who === "assistant"
            readonly property bool open: Mind.busy && !written && !["opening", "listening"].includes(Mind.phase)
            width: list.width
            height: open ? answer.height + 10 : 0
            visible: open
            Bubble {
                id: answer
                y: 10
                width: parent.width
                who: "assistant"
                text: Mind.answer
                activity: Mind.answer === "" || Mind.tool !== "" ? page.activity : ""
            }
        }
    }
    Column {
        anchors { horizontalCenter: parent.horizontalCenter; bottom: bar.top; bottomMargin: 34 }
        visible: page.talking && Mind.messages.length === 0 && !(Mind.busy && !Mind.spoken)
        spacing: 14
        VoiceOrb {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 118; height: 118
            phase: Mind.phase
            level: Mind.level
            Tap { enabled: page.hears; onHit: Mind.listen() }
        }
        Heading {
            anchors.horizontalCenter: parent.horizontalCenter
            font.pixelSize: 24
            text: Mind.phase === "listening" ? qsTr("I am listening …") : Mind.phase === "opening" ? qsTr("One moment …") : Mind.phase === "loading" ? qsTr("Just waking up …") : qsTr("What shall I do?")
        }
        Grid {
            columns: 2
            spacing: 10
            Repeater {
                model: [
                    qsTr("How is the deck doing?"),
                    qsTr("What uses the most memory?"),
                    qsTr("Set a timer for ten minutes"),
                    qsTr("What can you do for me?")
                ]
                DeckButton {
                    required property string modelData
                    width: 400
                    height: 52
                    text: modelData
                    onClicked: page.send(modelData)
                }
            }
        }
    }

    Item {
        id: bar
        anchors { left: parent.left; right: parent.right; margins: Theme.margin; bottom: parent.bottom; bottomMargin: 12 }
        height: 52
        visible: page.talking
        Row {
            id: left
            spacing: 8
            DeckButton {
                objectName: "arrange"
                width: 52; height: 52
                padding: 0
                icon: "settings"
                Accessible.name: qsTr("Models and voice")
                onClicked: page.arranging = true
            }
            DeckButton {
                width: 52; height: 52
                visible: Mind.messages.length > 0
                enabled: !Mind.busy
                text: "+"
                fontSize: 24
                Accessible.name: qsTr("New conversation")
                onClicked: Mind.clear()
            }
        }
        Rectangle {
            id: field
            anchors { left: left.right; leftMargin: 8; right: talk.left; rightMargin: 8 }
            height: 52
            radius: Theme.buttonRadius
            color: Theme.surface
            border.color: input.activeFocus ? Theme.accent : Theme.line
            clip: true
            TextInput {
                id: input
                anchors { fill: parent; leftMargin: 16; rightMargin: 16 }
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.text
                selectionColor: Theme.accent
                selectedTextColor: Theme.accentText
                font.family: Theme.body
                font.pixelSize: 16
                maximumLength: 1000
                activeFocusOnTab: true
                readonly property Item focusTarget: field
                Accessible.name: qsTr("Your question")
                onAccepted: page.send(text)
                Keys.onPressed: event => {
                    if (event.key !== Qt.Key_PageUp && event.key !== Qt.Key_PageDown)
                        return;
                    event.accepted = true;
                    list.atEnd = false;
                    list.flick(0, event.key === Qt.Key_PageUp ? 1400 : -1400);
                }
            }
            DeckText {
                anchors { left: parent.left; leftMargin: 16; right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                visible: input.text === "" && !input.preeditText
                text: Mind.phase === "listening" ? qsTr("Listening …") : qsTr("Ask or order something")
                color: Theme.quiet
            }
        }
        DeckButton {
            id: talk
            objectName: "talk"
            anchors { right: go.left; rightMargin: 8 }
            width: 52; height: 52
            padding: 0
            selected: Mind.phase === "listening"
            enabled: !Mind.busy || ["opening", "listening"].includes(Mind.phase)
            icon: "microphone"
            Accessible.name: qsTr("Talk")
            onClicked: {
                if (page.hears) {
                    Mind.listen();
                    return;
                }
                page.part = "voice";
                page.arranging = true;
            }
        }
        DeckButton {
            id: go
            anchors.right: parent.right
            height: 52
            primary: !Mind.busy
            enabled: Mind.busy || input.text.trim() !== ""
            text: Mind.busy ? qsTr("Stop") : qsTr("Send")
            onClicked: Mind.busy ? Mind.stop() : page.send(input.text)
        }
    }
}
