import QtQuick
import PiDeck

Item {
    id: page

    // Set by the host while this page is the open one.
    property bool shown: false
    signal openRequested(string id)
    signal launchRequested(string id)
    signal moreRequested(var program)

    // One of `kinds`, or `recent`, or empty for all.
    property string kind: ""
    readonly property var kinds: [
        { id: "", icon: "grid", label: qsTr("All") },
        { id: "recent", icon: "clock", label: qsTr("Used last") },
        { id: "games", icon: "game", label: qsTr("Games") },
        { id: "web", icon: "globe", label: qsTr("Internet") },
        { id: "media", icon: "image", label: qsTr("Pictures and sound") },
        { id: "office", icon: "note", label: qsTr("Office and learning") },
        { id: "code", icon: "code", label: qsTr("Development") },
        { id: "tools", icon: "tools", label: qsTr("Tools") },
        { id: "system", icon: "settings", label: qsTr("System") }
    ]
    function ofKind(kind: string): var {
        if (kind === "")
            return Programs.list;
        if (kind === "recent")
            return Prefs.recent.map(id => Programs.list.find(p => p.id === id)).filter(p => p);
        return Programs.list.filter(p => p.kind === kind);
    }
    // Every word has to be somewhere.
    readonly property var found: {
        const words = search.text.toLowerCase().split(" ").filter(w => w);
        return ofKind(words.length ? "" : kind).filter(p => {
            const all = (p.name + " " + (p.comment ?? "") + " " + p.id).toLowerCase();
            return words.every(w => all.includes(w));
        });
    }
    readonly property var hints: [
        { key: "Enter", label: qsTr("Start") },
        { key: "F", label: qsTr("More, or hold with the finger") },
        { key: "Esc", label: qsTr("Back") }
    ]
    // The first program rather than the search above it.
    readonly property Item entry: (grid.count > 0 && grid.contentHeight > 0 ? grid.itemAtIndex(0)?.tile : null) ?? chips.itemAtIndex(0)
    readonly property string note: qsTr("%n program(s)", "", found.length)

    ListView {
        id: chips
        anchors { left: parent.left; right: search.left; rightMargin: 12; top: parent.top; topMargin: Theme.top - 4 }
        height: 56
        orientation: ListView.Horizontal
        leftMargin: Theme.margin
        rightMargin: 8
        spacing: 8
        clip: true
        keyNavigationEnabled: false
        boundsBehavior: Flickable.StopAtBounds
        cacheBuffer: 2000
        // Kinds without a program stay away.
        model: page.kinds.filter(k => k.id === "" || page.ofKind(k.id).length > 0)
        delegate: DeckButton {
            required property var modelData
            y: 4
            floating: true
            icon: modelData.icon
            text: modelData.label
            selected: page.kind === modelData.id && search.text === ""
            onClicked: {
                search.text = "";
                page.kind = modelData.id;
            }
        }
    }
    TextField {
        id: search
        objectName: "programSearch"
        anchors { right: parent.right; rightMargin: Theme.margin; top: parent.top; topMargin: Theme.top }
        width: 200
        height: 48
        floating: true
        placeholder: qsTr("Search")
        onAccepted: if (page.found.length > 0) page.launchRequested(page.found[0].id)
    }

    GridView {
        id: grid
        // The margins leave room for the focus ring, which is clipped too.
        anchors { fill: parent; topMargin: Theme.top + 56; leftMargin: Theme.margin - 8; rightMargin: Theme.margin - 14 }
        topMargin: 8
        leftMargin: 8
        bottomMargin: Theme.bottom - 14
        clip: true
        readonly property int columns: Math.max(4, Math.floor((width - 8) / 165))
        cellWidth: Math.floor((width - 8) / columns)
        cellHeight: 150
        keyNavigationEnabled: false
        cacheBuffer: 4000
        model: page.found
        delegate: Item {
            required property var modelData
            width: grid.cellWidth
            height: grid.cellHeight
            property alias tile: tile
            AppTile {
                id: tile
                anchors { fill: parent; rightMargin: 14; bottomMargin: 14 }
                program: parent.modelData
                running: Desk.windows.some(w => w.program === program.id)
                pinned: Prefs.pinned.includes(program.id)
                onActivated: page.launchRequested(program.id)
                onHeld: page.moreRequested(program)
            }
        }
    }
    DeckText {
        anchors.centerIn: parent
        visible: page.found.length === 0
        text: Programs.list.length === 0 ? qsTr("No programs found. Under \"Discover\" there is something to install.") : qsTr("Nothing is called like that.")
        color: Theme.quiet
    }
}
