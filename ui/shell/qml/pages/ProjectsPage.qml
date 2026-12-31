import QtQuick
import PiDeck

// Everything with code in it, and the boards at the USB ports.
Item {
    id: page

    // Set by the host while this page is the open one.
    property bool shown: false
    signal toolsRequested
    signal folderRequested(string path, string name)
    signal inputRequested(var question, var callback)
    signal menuRequested(string title, string text, var entries, var callback, var refused)
    signal noticeRequested(string text)
    signal hideRequested
    readonly property var hints: Projects.list.length === 0 ? [{ key: "Esc", label: qsTr("Back") }] : [
        { key: "Enter", label: qsTr("Open") },
        { key: "T", label: qsTr("Terminal") },
        { key: "N", label: qsTr("New") },
        { key: "Esc", label: qsTr("Back") }
    ]
    readonly property string going: Projects.busy ? qsTr("Git is working …") : Projects.looking ? qsTr("Looking for projects …") : ""
    readonly property Item entry: list.contentHeight > 0 ? list.itemAtIndex(Math.max(0, Projects.list.findIndex(p => p.path === project.path))) : null
    onShownChanged: if (shown) Projects.refresh()
    Timer {
        interval: 3000
        repeat: true
        running: page.shown && page.Window.active
        triggeredOnStart: true
        onTriggered: Projects.lookForBoards()
    }

    property string chosen
    readonly property var project: Projects.list.find(p => p.path === chosen) ?? Projects.list[0] ?? ({})

    // Those that take a whole folder, the most capable first.
    readonly property var known: ["code", "code-oss", "codium", "com.visualstudio.code", "com.vscodium.codium", "dev.zed.Zed", "org.kde.kate", "kate", "geany", "sublime_text", "pycharm", "arduino-ide", "org.gnome.TextEditor", "org.xfce.mousepad", "mousepad"]
    readonly property var editors: {
        const place = p => known.indexOf(p.id.replace(/\.desktop$/, ""));
        return Programs.list.filter(p => place(p) >= 0).sort((a, b) => place(a) - place(b));
    }
    readonly property var editor: editors.find(e => e.id === Prefs.editor) ?? editors[0] ?? null

    function has(tool: string): bool { return Projects.tools.includes(tool); }
    function edit(): void {
        if (project.path === undefined)
            return;
        if (editor)
            Programs.open(project.path, editor.id);
        else
            page.toolsRequested();
    }
    function chooseEditor(): void {
        if (editors.length === 0) {
            page.toolsRequested();
            return;
        }
        menuRequested(qsTr("Which editor?"), "", editors.map(e => ({ id: e.id, label: e.name, icon: "code", marked: e.id === editor.id })), id => Prefs.editor = id, null);
    }
    function add(): void {
        menuRequested(qsTr("New project"), qsTr("Goes into %1").arg(Projects.home), [
            { id: "clone", icon: "download", label: qsTr("Get one"), detail: qsTr("From GitHub or another address") },
            { id: "make", icon: "plus", label: qsTr("Start an empty one"), detail: qsTr("A folder with Git") }
        ], id => {
            if (id === "clone")
                inputRequested({ title: qsTr("Which project?"), text: qsTr("On GitHub the short name is enough."), action: qsTr("Get it"), placeholder: qsTr("name/project or address") }, text => Projects.clone(text.trim()));
            else
                inputRequested({ title: qsTr("What shall it be called?"), action: qsTr("Create"), placeholder: qsTr("Name") }, text => Projects.make(text.trim()));
        }, null);
    }
    function explain(): void {
        menuRequested(qsTr("What is this page for?"), qsTr("For your own code. A project comes from GitHub, is changed here in an editor or by Claude, and goes back to GitHub. If you write nothing on the deck, you do not need it."), [
            { id: "add", icon: "download", label: qsTr("New project"), detail: qsTr("From GitHub or an empty one") },
            { id: "hide", icon: "eye-off", label: qsTr("Hide this page"), detail: qsTr("Comes back in the settings under Programs") }
        ], id => id === "add" ? Qt.callLater(add) : hideRequested(), null);
    }
    function listen(board: var): void {
        if (has("picocom"))
            Programs.inTerminal(Places.home, ["picocom", "-b", String(Prefs.serialSpeed), board.port], true);
        else
            page.noticeRequested(qsTr("This needs picocom, you find it among the programs."));
    }
    Keys.onPressed: event => {
        if (event.isAutoRepeat || event.modifiers & ~Qt.ShiftModifier)
            return;
        if (event.key === Qt.Key_T && project.path)
            Programs.openTerminal(project.path);
        else if (event.key === Qt.Key_N)
            add();
        else
            return;
        event.accepted = true;
    }

    Connections {
        target: Projects
        function onDone(what: string, name: string, path: string): void { if (path && what !== "fetch") page.chosen = path; }
    }

    Item {
        id: top
        anchors { left: parent.left; right: parent.right; leftMargin: Theme.margin; rightMargin: Theme.margin; top: parent.top; topMargin: Theme.top }
        height: 48
        Heading {
            anchors.verticalCenter: parent.verticalCenter
            text: Projects.list.length === 1 ? qsTr("One project") : qsTr("%1 projects").arg(Projects.list.length)
            visible: Projects.list.length > 0
            font.pixelSize: 22
        }
        Row {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 8
            Repeater {
                model: Projects.boards
                DeckButton {
                    required property var modelData
                    floating: true
                    icon: "usb"
                    text: modelData.name
                    Accessible.description: qsTr("Serial monitor")
                    width: Math.min(implicitWidth, 260)
                    onClicked: page.listen(modelData)
                }
            }
            DeckButton { floating: true; icon: "plus"; text: qsTr("New project"); visible: Projects.list.length > 0; onClicked: page.add() }
            DeckButton { floating: true; objectName: "explain"; width: 48; padding: 0; icon: "info"; Accessible.name: qsTr("What is this page for?"); visible: Projects.list.length > 0; onClicked: page.explain() }
        }
    }
    ListView {
        id: list
        anchors { left: parent.left; leftMargin: Theme.margin - 6; right: side.left; rightMargin: 10; top: top.bottom; topMargin: 6; bottom: parent.bottom }
        leftMargin: 6
        rightMargin: 6
        topMargin: 6
        bottomMargin: 12
        clip: true
        spacing: 8
        keyNavigationEnabled: false
        cacheBuffer: 1200
        boundsBehavior: Flickable.StopAtBounds
        // Counts, so that nothing is built anew when only a state changes.
        model: Projects.list.length
        delegate: Rectangle {
            id: row
            required property int index
            readonly property var one: Projects.list[index] ?? ({})
            readonly property bool selected: one.path === page.project.path
            width: list.width - 12
            height: 72
            radius: Theme.buttonRadius
            color: Theme.pane
            border { color: selected ? Theme.accent : "transparent"; width: 2 }
            Behavior on border.color { ColorAnimation { duration: Theme.quick } }
            activeFocusOnTab: true
            onActiveFocusChanged: if (activeFocus) page.chosen = one.path
            Accessible.role: Accessible.ListItem
            Accessible.name: one.name ?? ""
            Accessible.selected: selected
            Keys.onPressed: event => {
                if ([Qt.Key_Return, Qt.Key_Enter].includes(event.key) && !event.isAutoRepeat) {
                    event.accepted = true;
                    page.edit();
                }
            }
            Tap {
                onHit: {
                    row.forceActiveFocus();
                    page.chosen = row.one.path;
                }
                onDoubleTapped: if (reached) page.edit()
            }
            DeckText {
                id: name
                anchors { left: parent.left; leftMargin: 16; right: marks.left; rightMargin: 12; top: parent.top; topMargin: 13 }
                text: row.one.name ?? ""
                font.pixelSize: 17
                font.weight: Font.DemiBold
            }
            DeckText {
                anchors { left: name.left; right: name.right; top: name.bottom; topMargin: 3 }
                text: row.one.subject || qsTr("Nothing committed yet")
                color: Theme.quiet
                font.pixelSize: 15
            }
            Row {
                id: marks
                anchors { right: parent.right; rightMargin: 16; top: parent.top; topMargin: 14 }
                spacing: 12
                Mark { icon: "edit"; count: row.one.changes ?? 0; tone: Theme.accent }
                Mark { icon: "up"; count: row.one.ahead ?? 0 }
                Mark { icon: "download"; count: row.one.behind ?? 0 }
            }
            DeckText {
                anchors { right: parent.right; rightMargin: 16; bottom: parent.bottom; bottomMargin: 12 }
                text: Fmt.moment(row.one.time)
                visible: !!row.one.time
                color: Theme.quiet
                font.pixelSize: 14
            }
        }
    }
    component Mark: Row {
        id: mark
        property string icon
        property int count
        property color tone: Theme.quiet
        visible: count > 0
        spacing: 4
        Glyph { anchors.verticalCenter: parent.verticalCenter; name: mark.icon; tone: mark.tone; size: 16 }
        DeckText { anchors.verticalCenter: parent.verticalCenter; text: mark.count; font.family: Theme.display; font.weight: Font.Bold; font.pixelSize: 15 }
    }

    Panel {
        id: side
        anchors { right: parent.right; rightMargin: Theme.margin; top: top.bottom; topMargin: 12; bottom: parent.bottom; bottomMargin: Theme.bottom }
        width: 336
        visible: Projects.list.length > 0
        Column {
            x: 16; y: 14
            width: parent.width - 32
            spacing: 8
            Heading { width: parent.width; text: page.project.name ?? ""; font.pixelSize: 22; elide: Text.ElideRight }
            Row {
                spacing: 6
                visible: !!page.project.branch
                Glyph { anchors.verticalCenter: parent.verticalCenter; name: "branch"; tone: Theme.quiet; size: 17 }
                DeckText {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, side.width - 60)
                    color: Theme.quiet
                    text: {
                        const p = page.project;
                        const state = p.changes === 1 ? qsTr("one file changed") : p.changes > 1 ? qsTr("%1 files changed").arg(p.changes) : qsTr("everything committed");
                        return p.branch + ", " + state;
                    }
                    font.pixelSize: 16
                }
            }
            Item { width: 1; height: 2 }
            Grid {
                id: actions
                readonly property real half: (width - spacing) / 2
                width: parent.width
                columns: 2
                spacing: 8
                DeckButton { width: actions.half; height: 54; padding: 6; icon: "terminal"; text: qsTr("Terminal"); onClicked: Programs.openTerminal(page.project.path) }
                DeckButton { width: actions.half; height: 54; padding: 6; icon: "folder"; text: qsTr("Files"); onClicked: page.folderRequested(page.project.path, "") }
                DeckButton {
                    width: actions.half; height: 54
                    padding: 6
                    icon: "assistant"
                    text: "Claude"
                    onClicked: page.has("claude") ? Programs.inTerminal(page.project.path, ["claude"]) : page.toolsRequested()
                }
                DeckButton {
                    width: actions.half; height: 54
                    padding: 6
                    icon: "branch"
                    text: "lazygit"
                    visible: page.has("lazygit")
                    onClicked: Programs.inTerminal(page.project.path, ["lazygit"])
                }
                DeckButton {
                    width: actions.half; height: 54
                    padding: 6
                    icon: "code"
                    visible: !page.has("lazygit")
                    text: qsTr("Editor …")
                    onClicked: page.chooseEditor()
                }
                DeckButton {
                    width: actions.half; height: 54
                    padding: 6
                    icon: "download"
                    text: qsTr("Get changes")
                    enabled: !!page.project.remote && !Projects.busy
                    onClicked: Projects.sync(page.project.path, "pull")
                }
                DeckButton {
                    width: actions.half; height: 54
                    padding: 6
                    icon: "upload"
                    text: page.project.ahead > 0 ? qsTr("Upload %1").arg(page.project.ahead) : qsTr("Upload")
                    enabled: !!page.project.remote && !Projects.busy && page.project.ahead > 0
                    onClicked: Projects.sync(page.project.path, "push")
                }
            }
        }
        Row {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 16 }
            spacing: 8
            DeckButton {
                objectName: "openProject"
                width: parent.width - 66
                height: 58
                primary: true
                fontSize: 17
                icon: "code"
                text: page.editor?.name ?? qsTr("Get an editor")
                Accessible.name: page.editor ? qsTr("Open in %1").arg(page.editor.name) : text
                onClicked: page.edit()
            }
            DeckButton { width: 58; height: 58; padding: 0; icon: "more"; Accessible.name: qsTr("Choose the editor"); onClicked: page.chooseEditor() }
        }
    }

    // Nothing there yet: what it is good for, in three steps.
    Column {
        anchors { centerIn: parent; verticalCenterOffset: 4 }
        width: parent.width - 2 * Theme.margin
        spacing: 18
        visible: Projects.list.length === 0 && !Projects.looking
        Column {
            width: parent.width
            spacing: 6
            Heading { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: qsTr("A place for your own code"); font.pixelSize: 26 }
            DeckText {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                elide: Text.ElideNone
                color: Theme.quiet
                text: page.has("git") ? qsTr("Folders with Git show up here by themselves. New ones go into %1.").arg(Projects.home)
                                      : qsTr("Git is not installed. You find it among the programs.")
            }
        }
        Row {
            id: steps
            width: parent.width
            spacing: 12
            Repeater {
                model: [
                    { icon: "download", tone: 0, title: qsTr("Get it"), text: qsTr("A project from GitHub, or an empty one") },
                    { icon: "edit", tone: 1, title: qsTr("Change it"), text: qsTr("In an editor, in the terminal or with Claude") },
                    { icon: "upload", tone: 2, title: qsTr("Bring it back"), text: qsTr("One touch and GitHub has the new version") }
                ]
                Panel {
                    id: step
                    required property var modelData
                    required property int index
                    width: (steps.width - 2 * steps.spacing) / 3
                    height: 160
                    Glass {
                        id: badge
                        x: 18; y: 18
                        width: 52; height: 52
                        radius: 18
                        tone: Theme.tones[step.modelData.tone * 2]
                        Glyph { anchors.centerIn: parent; name: step.modelData.icon; tone: "#FAF9F5"; size: 24 }
                    }
                    Heading { anchors { left: badge.right; leftMargin: 14; right: parent.right; rightMargin: 12; verticalCenter: badge.verticalCenter } text: step.modelData.title; font.pixelSize: 19 }
                    DeckText {
                        anchors { left: parent.left; right: parent.right; top: badge.bottom; margins: 18; topMargin: 14 }
                        text: step.modelData.text
                        wrapMode: Text.Wrap
                        elide: Text.ElideNone
                        lineHeight: 1.2
                        color: Theme.quiet
                        font.pixelSize: 16
                    }
                }
            }
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 10
            DeckButton { height: 52; primary: true; icon: "plus"; text: qsTr("New project"); visible: page.has("git"); onClicked: page.add() }
            DeckButton { height: 52; floating: true; text: qsTr("Tools for coding"); onClicked: page.toolsRequested() }
            DeckButton { height: 52; floating: true; icon: "eye-off"; text: qsTr("Hide this page"); onClicked: page.hideRequested() }
        }
    }
}
