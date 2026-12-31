import QtQuick
import PiDeck

// The AI that runs on the deck itself: a conversation, and behind it the models,
// the voice, its memory and what it may do.
Item {
    id: page

    // Set by the host while this page is the open one.
    property bool shown: false
    signal openRequested(string id)
    signal confirmRequested(string title, string text, string action, var then)
    signal inputRequested(var question, var then)

    readonly property bool off: Daemon.assistant.level === "off"
    readonly property bool ready: Mind.state === "ready" && !off
    property bool arranging: false
    /// What is shown while arranging: `models`, `voice`, `memory`, `commands` or
    /// `rights`.
    property string part: "models"
    readonly property bool talking: ready && !arranging
    readonly property bool complete: Mind.voice.parts ?? true
    readonly property bool hears: (Mind.voice.installed ?? false) && complete

    readonly property var hints: talking ? [{ key: "Enter", label: qsTr("Send") }, { key: "Super S", label: qsTr("Talk") }, { key: "Esc", label: qsTr("Back") }]
        : [{ key: "Enter", label: qsTr("Choose") }, { key: "Esc", label: qsTr("Back") }]
    readonly property string note: !talking ? "" : Prefs.mindLooksUp ? qsTr("Only search terms leave the deck") : qsTr("Nothing leaves the deck")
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
        const state = Fmt.mindPhase(Mind.phase, Mind.tool);
        return (state.detail && Mind.tool ? state.detail : state.title) + " …";
    }

    // ------------------------------------------------------- not possible
    Panel {
        anchors { left: parent.left; right: parent.right; margins: Theme.margin; top: parent.top; topMargin: Theme.top; bottom: parent.bottom; bottomMargin: Theme.bottom }
        visible: page.off || !["ready", "empty"].includes(Mind.state)
        Column {
            anchors.centerIn: parent
            width: 620
            spacing: 14
            Heading {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: 24
                text: page.off ? qsTr("The AI is switched off") : Mind.state === "missing" ? qsTr("This does not work here") : qsTr("Looking …")
            }
            DeckText {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                elide: Text.ElideNone
                lineHeight: 1.25
                color: Theme.quiet
                text: page.off ? qsTr("It may not even look. Switched on, it asks before every change.") : Mind.state === "missing" ? qsTr("The local AI needs Python 3.12 or 3.13 and a 64 bit system, as Debian 13 has them.") : ""
            }
            DeckButton {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: page.off
                height: 52
                primary: true
                text: qsTr("Switch on")
                enabled: Daemon.connected
                onClicked: Daemon.change("assistant", "ask")
            }
        }
    }

    // ------------------------------------------------- models and voice
    Item {
        id: workshop
        anchors { fill: parent; leftMargin: Theme.margin; rightMargin: Theme.margin; topMargin: Theme.top; bottomMargin: Theme.bottom }
        visible: !page.off && (Mind.state === "empty" || Mind.state === "ready" && page.arranging)

        Segmented {
            id: parts
            objectName: "parts"
            height: 48
            padding: 16
            floating: true
            options: [{ value: "models", label: qsTr("Models") }, { value: "voice", label: qsTr("Talk") }, { value: "memory", label: qsTr("Its memory") }, { value: "commands", label: qsTr("Commands") }, { value: "rights", label: qsTr("Rights") }]
            current: page.part
            onPicked: value => page.part = value
        }
        DeckText {
            id: lead
            anchors { left: parts.right; leftMargin: 16; right: parent.right; top: parent.top }
            height: 48
            verticalAlignment: Text.AlignVCenter
            wrapMode: Text.Wrap
            maximumLineCount: 2
            color: Theme.quiet
            font.pixelSize: 15
            text: page.part === "models" ? qsTr("Without an account, without the internet, without anybody listening.")
                : page.part === "voice" ? qsTr("Hears and speaks without the internet as well.")
                : page.part === "memory" ? qsTr("What you have told it. It stays on the deck.")
                : page.part === "rights" ? qsTr("Counts for the local AI and for Claude.")
                : qsTr("This works at once, also spoken. Touch one to try it.")
        }
        Row {
            id: cards
            objectName: "models"
            anchors { left: parent.left; right: parent.right; top: lead.bottom; topMargin: 12 }
            visible: page.part === "models"
            height: 280
            spacing: Theme.gap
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
        Panel {
            anchors { left: parent.left; right: parent.right; top: cards.bottom; topMargin: Theme.gap }
            visible: page.part === "models"
            height: habits.height + 8
            Column {
                id: habits
                x: 4; y: 4
                width: parent.width - 8
                ChoiceRow {
                    width: parent.width
                    label: qsTr("Stays in memory after the last question")
                    detail: Mind.loaded !== "" ? qsTr("%1 is awake and answers at once").arg(Mind.models.find(m => m.id === Mind.loaded)?.name ?? "") : qsTr("Asleep, the next question wakes it up")
                    options: [{ value: 10, label: qsTr("%1 min").arg(10) }, { value: 60, label: qsTr("1 h") }, { value: 0, label: qsTr("Always") }]
                    current: Prefs.mindKeep
                    onPicked: value => Prefs.mindKeep = value
                }
                SwitchRow {
                    objectName: "looksUp"
                    plain: true
                    width: parent.width
                    label: qsTr("May look things up in the Wikipedia")
                    detail: qsTr("Knows more and errs less. Only the search term leaves the deck.")
                    on: Prefs.mindLooksUp
                    onToggled: Prefs.mindLooksUp = !Prefs.mindLooksUp
                }
            }
        }
        Flickable {
            id: memory
            readonly property var all: Mind.memory.all ?? []
            readonly property bool on: Mind.memory.on ?? true
            anchors { left: parent.left; right: parent.right; top: lead.bottom; topMargin: Theme.gap; bottom: parent.bottom }
            visible: page.part === "memory"
            contentHeight: things.height
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: things
                width: parent.width
                spacing: 8
                Row {
                    width: parent.width
                    spacing: 8
                    SwitchRow {
                        objectName: "remembers"
                        floating: true
                        width: parent.width - add.width - 8 - (wipe.visible ? wipe.width + 8 : 0)
                        height: 62
                        label: qsTr("Remember things")
                        detail: qsTr("Say \"Remember that …\" or \"Forget …\"")
                        on: memory.on
                        onToggled: Mind.setRemembers(!memory.on)
                    }
                    DeckButton {
                        id: add
                        objectName: "addMemory"
                        floating: true
                        height: 62
                        enabled: memory.on
                        text: qsTr("Add")
                        onClicked: page.inputRequested({ title: qsTr("What shall it remember?"), action: qsTr("Remember"), placeholder: qsTr("I like to play racing games") }, text => Mind.remember(text))
                    }
                    DeckButton {
                        id: wipe
                        floating: true
                        visible: memory.all.length > 1
                        height: 62
                        icon: "trash"
                        text: qsTr("All")
                        onClicked: page.confirmRequested(qsTr("Forget everything?"), qsTr("%n thing(s) are deleted. This cannot be taken back.", "", memory.all.length), qsTr("Forget"), () => Mind.drop(0))
                    }
                }
                DeckText {
                    width: parent.width
                    height: 80
                    visible: memory.all.length === 0
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    color: Theme.quiet
                    text: qsTr("Nothing yet. Passwords and PINs it does not remember.")
                }
                Repeater {
                    model: memory.all
                    Rectangle {
                        id: thing
                        required property var modelData
                        width: things.width
                        height: Math.max(56, fact.height + 22)
                        radius: Theme.buttonRadius
                        color: Theme.pane
                        DeckText {
                            id: fact
                            anchors { left: parent.left; leftMargin: 14; right: day.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                            text: thing.modelData.text
                            wrapMode: Text.Wrap
                            maximumLineCount: 4
                            font.pixelSize: 16
                        }
                        DeckText {
                            id: day
                            anchors { right: gone.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                            text: thing.modelData.day ? new Date(thing.modelData.day).toLocaleDateString(Qt.locale(), Locale.ShortFormat) : ""
                            color: Theme.quiet
                            font.pixelSize: 14
                        }
                        DeckButton {
                            id: gone
                            anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                            width: 44; height: 44
                            padding: 0
                            icon: "trash"
                            Accessible.name: qsTr("Forget %1").arg(thing.modelData.text)
                            onClicked: Mind.drop(thing.modelData.id)
                        }
                    }
                }
            }
        }
        Flickable {
            id: commands
            anchors { left: parent.left; right: parent.right; top: lead.bottom; topMargin: Theme.gap; bottom: parent.bottom }
            visible: page.part === "commands"
            contentHeight: groups.height
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            readonly property var all: [
                { icon: "deck", label: qsTr("Deck"), says: [qsTr("Louder"), qsTr("Volume 40 percent"), qsTr("Brightness 60 percent"), qsTr("Night light on"), qsTr("Do not disturb on"), qsTr("Connect the speaker"), qsTr("Dark mode"), qsTr("Fan quieter"), qsTr("Profile Turbo")] },
                { icon: "grid", label: qsTr("Programs"), says: [qsTr("Open the browser"), qsTr("Show all windows"), qsTr("Next window"), qsTr("Side by side"), qsTr("Show my pictures"), qsTr("Take a screenshot")] },
                { icon: "timer", label: qsTr("Timer, alarm"), says: [qsTr("Set a timer for ten minutes"), qsTr("How long is left on the timer?"), qsTr("Wake me at 7:30"), qsTr("Alarm off"), qsTr("Turn the deck off in 30 minutes")] },
                { icon: "sun", label: qsTr("Weather"), says: [qsTr("What is the weather tomorrow?"), qsTr("Do I need an umbrella today?"), qsTr("Weather on Saturday")] },
                { icon: "search", label: qsTr("Knowledge"), says: [qsTr("Why is the sky blue?"), qsTr("What is 15 percent of 80?"), qsTr("Search the web for pancakes"), qsTr("Flip a coin")] },
                { icon: "music", label: qsTr("Music"), says: [qsTr("Pause"), qsTr("Play"), qsTr("Next song")] },
                { icon: "gauge", label: qsTr("How it is doing"), says: [qsTr("Are there any problems?"), qsTr("How warm is it?"), qsTr("What uses the most memory?"), qsTr("What is your IP address?"), qsTr("Any new notifications?")] },
                { icon: "assistant", label: qsTr("Its memory"), says: [qsTr("Remember that I like racing games"), qsTr("What do you know about me?")] }
            ]
            Column {
                id: groups
                width: parent.width
                spacing: 10
                Repeater {
                    model: commands.all
                    Panel {
                        id: set
                        required property var modelData
                        width: groups.width
                        height: chips.height + 24
                        Glyph { id: sign; x: 16; y: 23; name: set.modelData.icon; size: 22; tone: Theme.accent }
                        DeckText { id: named; anchors { left: sign.right; leftMargin: 12; verticalCenter: sign.verticalCenter } width: 128; text: set.modelData.label; font.pixelSize: 16; font.weight: Font.DemiBold }
                        Flow {
                            id: chips
                            anchors { left: named.right; leftMargin: 8; right: parent.right; rightMargin: 12 }
                            y: 12
                            spacing: 8
                            Repeater {
                                model: set.modelData.says
                                DeckButton {
                                    required property string modelData
                                    height: 44
                                    padding: 14
                                    fontSize: 15
                                    text: modelData
                                    onClicked: {
                                        page.arranging = false;
                                        page.send(modelData);
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        Column {
            objectName: "rights"
            anchors { left: parent.left; right: parent.right; top: lead.bottom; topMargin: 12 }
            visible: page.part === "rights"
            spacing: 8
            Repeater {
                model: [
                    { value: "read", icon: "eye", label: qsTr("Only look and explain"), detail: qsTr("Reads readings, settings and logs, and changes nothing.") },
                    { value: "ask", icon: "check", label: qsTr("Ask before changes"), detail: qsTr("Suggests something, and you decide each time.") },
                    { value: "auto", icon: "bolt", label: qsTr("Fix small things itself"), detail: qsTr("Small means: can be taken back, needs no restart, never raises the clock.") },
                    { value: "off", icon: "close", label: qsTr("Nothing"), detail: qsTr("Switches the local AI and Claude off. The diagnostics go on without them.") }
                ]
                Rectangle {
                    id: right
                    required property var modelData
                    readonly property bool on: Daemon.assistant.level === modelData.value
                    objectName: "right-" + modelData.value
                    width: parent.width
                    height: 66
                    radius: Theme.buttonRadius
                    color: press.down ? Theme.raised : Theme.pane
                    border { width: on ? 2 : 1; color: on ? Theme.accent : Theme.line }
                    opacity: Daemon.connected ? 1 : 0.45
                    activeFocusOnTab: true
                    function choose(): void { if (Daemon.connected) Daemon.change("assistant", modelData.value); }
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: modelData.label
                    Accessible.checked: on
                    Accessible.onPressAction: choose()
                    Keys.onReturnPressed: choose()
                    Keys.onEnterPressed: choose()
                    Keys.onSpacePressed: choose()
                    Glyph { id: mark; x: 16; anchors.verticalCenter: parent.verticalCenter; name: right.modelData.icon; size: 24; tone: right.on ? Theme.accent : Theme.quiet }
                    Column {
                        anchors { left: mark.right; leftMargin: 14; right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                        spacing: 2
                        DeckText { width: parent.width; text: right.modelData.label; font.pixelSize: 16; font.weight: Font.DemiBold }
                        DeckText { width: parent.width; text: right.modelData.detail; color: Theme.quiet; font.pixelSize: 15 }
                    }
                    Tap { id: press; onHit: right.choose() }
                }
            }
        }
        Flickable {
            id: voice
            readonly property bool loading: Mind.progress.what === "voice"
            readonly property var source: Mixer.inputs.find(i => i.chosen) ?? null
            anchors { left: parent.left; right: parent.right; top: lead.bottom; topMargin: Theme.gap; bottom: parent.bottom }
            visible: page.part === "voice"
            contentHeight: rows.height
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: rows
                width: parent.width
                spacing: Theme.gap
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
                            font.pixelSize: 15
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
                VoicePicker {
                    width: parent.width
                    visible: page.hears
                }
                Panel {
                    width: parent.width
                    height: habit.height + 8
                    Column {
                        id: habit
                        x: 4; y: 4
                        width: parent.width - 8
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
                            objectName: "clear"
                            width: parent.width
                            visible: page.hears && (Mixer.outputs.some(o => o.wireless) || !Prefs.mindClear)
                            label: qsTr("Bluetooth speaker with microphone")
                            detail: Prefs.mindClear ? qsTr("Closes the microphone first, the answer comes a second later") : qsTr("Answers at once, but sounds like a telephone")
                            options: [{ value: true, label: qsTr("Full sound") }, { value: false, label: qsTr("Quick") }]
                            current: Prefs.mindClear
                            onPicked: value => Prefs.mindClear = value
                        }
                        ChoiceRow {
                            width: parent.width
                            enabled: page.hears
                            label: qsTr("Reads aloud")
                            options: [{ value: false, label: qsTr("Answers to spoken questions") }, { value: true, label: qsTr("Every answer") }]
                            current: Prefs.mindAloud
                            onPicked: value => Prefs.mindAloud = value
                        }
                    }
                }
                MicrophoneTest {
                    width: parent.width
                    visible: voice.source !== null
                    source: voice.source
                }
                ActionRow {
                    width: parent.width
                    visible: page.hears
                    color: Theme.pane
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

    // ------------------------------------------- at the end of the title line
    DeckButton {
        anchors { right: parent.right; rightMargin: Theme.margin + Theme.aside + 10 }
        y: 4
        visible: Mind.state === "ready" && page.arranging && !page.off
        floating: true
        icon: "back"
        text: qsTr("Conversation")
        onClicked: page.arranging = false
    }
    Row {
        anchors { right: parent.right; rightMargin: Theme.margin + Theme.aside + 10 }
        y: 4
        visible: page.talking
        spacing: 8
        DeckButton {
            width: 48
            padding: 0
            floating: true
            visible: Mind.messages.length > 0
            enabled: !Mind.busy
            icon: "plus"
            Accessible.name: qsTr("New conversation")
            onClicked: Mind.clear()
        }
        DeckButton {
            objectName: "arrange"
            readonly property var model: Mind.models.find(m => m.id === (Mind.loaded || Mind.model)) ?? null
            floating: true
            fontSize: 15
            padding: 16
            icon: "settings"
            text: model ? model.name : qsTr("Models")
            Accessible.name: qsTr("Models and voice")
            onClicked: page.arranging = true
        }
    }

    // -------------------------------------------------------- conversation
    ListView {
        id: list
        anchors { left: parent.left; right: parent.right; margins: Theme.margin; top: parent.top; topMargin: Theme.top; bottom: deed.top; bottomMargin: 12 }
        visible: page.talking
        clip: true
        spacing: 16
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
            readonly property bool open: Mind.busy && !written && !["opening", "mending", "listening"].includes(Mind.phase)
            width: list.width
            height: open ? answer.height + 16 : 0
            visible: open
            Bubble {
                id: answer
                y: 16
                width: parent.width
                who: "assistant"
                text: Mind.answer
                activity: Mind.answer === "" || Mind.tool !== "" ? page.activity : ""
            }
        }
    }
    Column {
        anchors { horizontalCenter: list.horizontalCenter; verticalCenter: list.verticalCenter }
        visible: page.talking && Mind.messages.length === 0 && !(Mind.busy && !Mind.spoken)
        spacing: 20
        DeckText {
            anchors.horizontalCenter: parent.horizontalCenter
            font.family: Theme.display
            font.weight: Font.ExtraBold
            font.pixelSize: 40
            font.letterSpacing: -2
            text: qsTr("What shall I do?")
            Accessible.role: Accessible.Heading
        }
        Grid {
            columns: 2
            spacing: 12
            Repeater {
                model: [
                    qsTr("How is the deck doing?"),
                    qsTr("What uses the most memory?"),
                    qsTr("Set a timer for ten minutes"),
                    qsTr("What can I say?")
                ]
                DeckButton {
                    required property string modelData
                    required property int index
                    width: 380
                    height: 56
                    floating: true
                    text: modelData
                    onClicked: {
                        if (index < 3) {
                            page.send(modelData);
                            return;
                        }
                        page.part = "commands";
                        page.arranging = true;
                    }
                }
            }
        }
    }

    // What it does, with a large button for the voice and a line for the keys.
    Panel {
        id: deed
        anchors { left: parent.left; right: parent.right; leftMargin: Theme.margin; rightMargin: Theme.margin; bottom: parent.bottom; bottomMargin: Theme.bottom }
        height: 170
        radius: 28
        visible: page.talking
        Rectangle {
            id: talk
            objectName: "talk"
            signal clicked
            readonly property bool live: ["opening", "listening"].includes(Mind.phase)
            readonly property bool waits: Mind.busy && !live
            // Goes up quickly and comes down slowly, like a voice.
            property real level: Mind.phase === "listening" ? Mind.level : 0
            Behavior on level { NumberAnimation { duration: 120 } }
            anchors { left: parent.left; leftMargin: 28; verticalCenter: parent.verticalCenter }
            width: 112; height: 112
            radius: 56
            color: waits ? Theme.raised : Theme.accent
            Behavior on color { ColorAnimation { duration: Theme.normal } }
            scale: press.down ? 0.94 : 1
            Behavior on scale { NumberAnimation { duration: Theme.press; easing.type: Theme.spring } }
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: waits ? qsTr("Stop") : qsTr("Talk")
            Accessible.onPressAction: talk.clicked()
            Keys.onPressed: event => {
                if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key) && !event.isAutoRepeat) {
                    event.accepted = true;
                    talk.clicked();
                }
            }
            onClicked: {
                if (waits) {
                    Mind.stop();
                } else if (page.hears) {
                    Mind.listen();
                } else {
                    page.part = "voice";
                    page.arranging = true;
                }
            }
            Rectangle {
                z: -1
                anchors.centerIn: parent
                width: parent.width + 18 + 34 * talk.level; height: width
                radius: width / 2
                color: Theme.accent
                opacity: talk.waits ? 0 : 0.24
            }
            Glyph { anchors.centerIn: parent; name: talk.waits ? "stop" : "microphone"; size: 44; tone: talk.waits ? Theme.text : Theme.accentText }
            Tap { id: press; onHit: talk.clicked() }
        }
        MindStatus {
            id: status
            objectName: "status"
            anchors { left: talk.right; leftMargin: 32; right: parent.right; rightMargin: 20; top: parent.top; topMargin: 16 }
        }
        Rectangle {
            id: field
            anchors { left: status.left; right: go.left; rightMargin: 8; bottom: parent.bottom; bottomMargin: 16 }
            height: 50
            radius: Theme.buttonRadius
            color: Theme.raised
            border { color: input.activeFocus ? Theme.accent : "transparent"; width: 2 }
            clip: true
            TextInput {
                id: input
                anchors { fill: parent; leftMargin: 16; rightMargin: 16 }
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.text
                selectionColor: Theme.accent
                selectedTextColor: Theme.accentText
                font.family: Theme.body
                font.pixelSize: 17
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
            id: go
            anchors { right: parent.right; rightMargin: 20; verticalCenter: field.verticalCenter }
            width: 58; height: 50
            padding: 0
            primary: input.text.trim() !== ""
            enabled: Mind.busy || input.text.trim() !== ""
            icon: Mind.busy ? "stop" : "up"
            Accessible.name: Mind.busy ? qsTr("Stop") : qsTr("Send")
            onClicked: Mind.busy ? Mind.stop() : page.send(input.text)
        }
    }
}
