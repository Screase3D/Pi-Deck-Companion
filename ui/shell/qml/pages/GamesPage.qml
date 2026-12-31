import QtQuick
import PiDeck

Item {
    id: page

    // Set by the host while this page is the open one.
    property bool shown: false
    signal offerRequested(string title, string text, string action, var callback)
    signal confirmRequested(string title, string text, string action, var callback)
    signal openRequested(string id)
    signal menuRequested(string title, string text, var entries, var callback, var refused)
    readonly property var hints: Games.list.length === 0 ? [{ key: "Esc", label: qsTr("Back") }] : [
        { key: "Enter", label: qsTr("Play") },
        { key: "F", label: qsTr("Favourite") },
        { key: "Esc", label: qsTr("Back") }
    ]
    readonly property string going: Transfers.current.kind ? Fmt.transfer(Transfers.current) : Games.looking ? qsTr("Looking for games …") : ""
    readonly property Item entry: grid.contentHeight > 0 ? grid.itemAtIndex(Math.max(0, grid.at))?.tile ?? null : null
    onShownChanged: {
        if (shown) {
            sortAgain();
            Games.refresh();
        }
    }

    // What was played last comes first, but nothing moves while somebody looks.
    property var ranks: ({})
    function sortAgain(): void {
        const next = {};
        [...Games.list].sort((a, b) => (b.last ?? 0) - (a.last ?? 0)).forEach((g, i) => next[g.path] = i);
        ranks = next;
    }
    Connections {
        target: Games
        function onListChanged(): void {
            if (!page.shown || Games.list.some(g => page.ranks[g.path] === undefined))
                page.sortAgain();
        }
    }

    // An id of a console, `favourites`, or empty for all.
    property string filter: ""
    readonly property var games: {
        const all = Games.list;
        const some = filter === "" ? all : filter === "favourites" ? all.filter(g => g.favourite) : all.filter(g => g.console === filter);
        return [...some].sort((a, b) => (ranks[a.path] ?? 0) - (ranks[b.path] ?? 0));
    }
    property string chosen
    readonly property var game: games.find(g => g.path === chosen) ?? games[0] ?? ({})

    ListView {
        id: filters
        anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: Theme.top - 4 }
        height: 56
        orientation: ListView.Horizontal
        leftMargin: Theme.margin
        rightMargin: Theme.margin
        spacing: 8
        keyNavigationEnabled: false
        interactive: contentWidth > width
        boundsBehavior: Flickable.StopAtBounds
        visible: Games.list.length > 0
        model: [{ id: "", name: qsTr("All") }].concat(Games.list.some(g => g.favourite) ? [{ id: "favourites", name: qsTr("Favourites") }] : [], Games.consoles)
        delegate: DeckButton {
            required property var modelData
            y: 4
            floating: true
            text: modelData.name
            selected: page.filter === modelData.id
            onClicked: page.filter = modelData.id
        }
    }

    // The chosen one, large.
    Rectangle {
        id: stage
        anchors { left: parent.left; leftMargin: Theme.margin; top: filters.bottom; topMargin: 10; bottom: parent.bottom; bottomMargin: Theme.bottom }
        width: 420
        visible: Games.list.length > 0
        radius: 28
        color: Theme.tone(page.game.title ?? "")
        clip: false
        // What can be set for this game lies over its picture.
        property bool setting: false
        readonly property string picture: String(page.game.scene ?? "") || String(page.game.cover ?? "")
        // Small pictures only get blurred when they fill everything.
        readonly property bool tiny: cover.ready && cover.original.width < 240
        Glass { anchors.fill: parent; visible: !cover.ready; radius: stage.radius; tone: Theme.tone(page.game.title ?? "") }
        RoundPicture {
            id: cover
            anchors { fill: parent; margins: stage.tiny ? 70 : 0; bottomMargin: stage.tiny ? 150 : 0 }
            source: stage.picture
            whole: stage.tiny
            radius: stage.tiny ? 14 : stage.radius
        }
        DeckText {
            anchors { centerIn: parent; verticalCenterOffset: -50 }
            visible: !cover.ready
            text: String(page.game.title ?? "").split(" ").map(w => w[0]).join("").slice(0, 3)
            color: Theme.onTone
            font.family: Theme.display
            font.weight: Font.ExtraBold
            font.pixelSize: 96
        }
        Rectangle {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: parent.height * 0.62
            radius: stage.radius
            gradient: Gradient {
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: 0.6; color: Qt.rgba(0.08, 0.06, 0.05, 0.66) }
                GradientStop { position: 1; color: Qt.rgba(0.08, 0.06, 0.05, 0.92) }
            }
        }
        Column {
            anchors { left: parent.left; right: parent.right; bottom: deeds.top; leftMargin: 24; rightMargin: 24; bottomMargin: 16 }
            spacing: 4
            opacity: stage.setting ? 0 : 1
            DeckText {
                width: parent.width
                text: page.game.title ?? ""
                color: Theme.onTone
                font.family: Theme.display
                font.weight: Font.ExtraBold
                font.pixelSize: text.length > 18 ? 27 : 34
                font.letterSpacing: -1.5
                wrapMode: Text.Wrap
                maximumLineCount: 2
                lineHeight: 0.95
                Accessible.role: Accessible.Heading
            }
            DeckText {
                width: parent.width
                color: "#EFE9DE"
                text: (page.game.consoleName ?? "") + (page.game.seconds > 59 ? ", " + qsTr("played for %1").arg(Fmt.duration(page.game.seconds)) : "")
            }
        }
        Rectangle {
            id: options
            anchors { left: parent.left; right: parent.right; top: parent.top; bottom: deeds.top; margins: 12 }
            radius: 20
            color: Qt.rgba(Theme.night.surface.r, Theme.night.surface.g, Theme.night.surface.b, 0.95)
            visible: opacity > 0
            enabled: stage.setting
            opacity: stage.setting ? 1 : 0
            transform: Translate { y: (1 - options.opacity) * 24 }
            Behavior on opacity { NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic } }
            MouseArea { anchors.fill: parent }
            Column {
                x: 12; y: 12
                width: parent.width - 24
                spacing: 8
                component Line: Rectangle {
                    id: line
                    property string label
                    property string value
                    signal used
                    width: parent.width
                    height: 52
                    radius: Theme.buttonRadius
                    color: press.down ? "#40FAF9F5" : Theme.night.raised
                    activeFocusOnTab: true
                    Accessible.role: Accessible.Button
                    Accessible.name: label + ", " + value
                    Keys.onPressed: event => {
                        if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key) && !event.isAutoRepeat) {
                            event.accepted = true;
                            line.used();
                        }
                    }
                    DeckText { anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter } text: line.label; color: Theme.night.quiet; font.pixelSize: 16 }
                    DeckText { anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } text: line.value; color: Theme.night.text; font.pixelSize: 16; font.weight: Font.DemiBold }
                    Tap {
                        id: press
                        onHit: {
                            line.forceActiveFocus();
                            line.used();
                        }
                    }
                }
                Line {
                    id: first
                    label: qsTr("Profile")
                    value: page.profileName(page.game.profile ?? Prefs.gameProfile)
                    onUsed: page.next("profile", ["quiet", "balanced", "turbo", "keep"], page.game.profile ?? Prefs.gameProfile)
                }
                Line {
                    visible: Desk.alone || Session.simulated
                    label: qsTr("Touch buttons")
                    value: page.padName(page.game.pad ?? "auto")
                    onUsed: page.next("pad", ["auto", "on", "off"], page.game.pad ?? "auto")
                }
                Line {
                    readonly property var players: Games.playersFor(page.game.console ?? "")
                    label: qsTr("Runs with")
                    value: (players.find(p => p.id === page.game.player) ?? players[0])?.name ?? qsTr("nothing yet")
                    onUsed: {
                        if (players.length > 1)
                            page.next("player", players.map(p => p.id), page.game.player || players[0].id);
                        else if (players.length === 0)
                            Games.start(page.game.path);
                    }
                }
                Line {
                    visible: !page.game.cover && !Prefs.covers && page.game.console !== "arcade" && !place.visible
                    label: qsTr("Cover")
                    value: qsTr("Search")
                    onUsed: page.confirmRequested(qsTr("Get covers?"), qsTr("They come from thumbnails.libretro.com, where RetroArch gets them from as well. The server learns the names of your games. New games get theirs by themselves, until you switch it off in the settings."), qsTr("Get them"), () => Prefs.covers = true)
                }
                Line {
                    id: place
                    visible: !!page.game.remote || !!page.game.source
                    label: qsTr("Place")
                    readonly property bool coming: !!page.game.remote && Transfers.current.name === page.game.path.split("/").pop()
                    value: coming ? qsTr("is being fetched") : page.game.away ? (page.game.remote ? qsTr("NAS, away") : qsTr("Deck")) : page.game.remote ? qsTr("NAS, fetch") : qsTr("Deck, give back")
                    onUsed: {
                        const game = page.game;
                        if (game.away || coming)
                            return;
                        if (game.remote)
                            page.offerRequested(qsTr("Fetch it to the deck?"), qsTr("%1 are copied to %2. The game stays on the NAS as well.").arg(Fmt.bytes(game.size)).arg(Games.home), qsTr("Fetch"), () => Games.fetch(game.path));
                        else
                            page.confirmRequested(qsTr("Give it back?"), qsTr("The copy on the deck is deleted. The game on the NAS and what you have saved stay."), qsTr("Delete the copy"), () => Games.giveBack(game.path));
                    }
                }
            }
        }
        Row {
            id: deeds
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 20 }
            spacing: 10
            DeckButton {
                width: parent.width - 2 * 68
                height: 58
                radius: 20
                primary: true
                fontSize: 18
                icon: "play"
                enabled: page.game.path !== undefined
                text: Games.running.path === page.game.path && page.game.path ? qsTr("Runs already") : qsTr("Play")
                onClicked: Games.start(page.game.path)
            }
            component Deed: DeckButton {
                width: 58; height: 58
                radius: 20
                padding: 0
                color: selected ? Theme.accent : "#99141312"
                tone: selected ? Theme.accentText : "#FAF9F5"
            }
            Deed {
                objectName: "favourite"
                icon: "star"
                selected: page.game.favourite ?? false
                Accessible.name: qsTr("Favourite")
                onClicked: Games.set(page.game.path, "favourite", !page.game.favourite)
            }
            Deed {
                objectName: "options"
                icon: "settings"
                selected: stage.setting
                Accessible.name: qsTr("Settings of this game")
                onClicked: {
                    stage.setting = !stage.setting;
                    if (stage.setting && Navigator.keyboard)
                        first.forceActiveFocus();
                }
            }
        }
    }
    function stepBack(): bool {
        if (!stage.setting)
            return false;
        stage.setting = false;
        return true;
    }

    // Two rows that go on to the right.
    GridView {
        id: grid
        property int at: 0
        anchors { left: stage.right; leftMargin: Theme.gap - 6; right: parent.right; top: stage.top; topMargin: -6; bottom: stage.bottom; bottomMargin: -Theme.gap }
        flow: GridView.FlowTopToBottom
        cellHeight: Math.floor(height / 2)
        cellWidth: 208
        leftMargin: 6
        rightMargin: Theme.margin - 14
        clip: true
        keyNavigationEnabled: false
        cacheBuffer: 1200
        boundsBehavior: Flickable.StopAtBounds
        // Counts, so that nothing is built anew when only a time changes.
        model: page.games.length
        delegate: Item {
            id: cell
            required property int index
            width: grid.cellWidth
            height: grid.cellHeight
            readonly property alias tile: tile
            GameTile {
                id: tile
                y: 6
                width: parent.width - Theme.gap
                height: parent.height - Theme.gap
                game: page.games[cell.index] ?? ({})
                selected: page.game.path !== undefined && game.path === page.game.path
                onChosen: {
                    page.chosen = game.path;
                    grid.at = cell.index;
                }
                onStarted: Games.start(game.path)
                onHeld: Games.set(game.path, "favourite", !game.favourite)
            }
        }
    }
    function next(key: string, values: var, now: string): void {
        Games.set(game.path, key, values[(values.indexOf(now) + 1) % values.length]);
    }
    function profileName(id: string): string { return id === "keep" ? qsTr("as it is") : Fmt.profile(id); }
    function padName(id: string): string { return id === "on" ? qsTr("Always") : id === "off" ? qsTr("Never") : qsTr("Without controller"); }

    // Nothing there yet.
    Column {
        anchors { centerIn: parent; verticalCenterOffset: -20 }
        width: 560
        spacing: 14
        visible: Games.list.length === 0 && !Games.looking
        Glyph { anchors.horizontalCenter: parent.horizontalCenter; name: "game"; tone: Theme.accent; size: 54 }
        Heading { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: qsTr("No games yet"); font.pixelSize: 24 }
        DeckText {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            elide: Text.ElideNone
            lineHeight: 1.25
            color: Theme.quiet
            text: qsTr("Put your games into folders named after their console, such as %1. Pictures with the same name next to them become covers, PSP games bring their own.").arg(Games.home + "/PSP")
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 10
            DeckButton { height: 52; primary: true; text: qsTr("Create the folders"); onClicked: Games.makeFolders() }
            DeckButton { height: 52; text: qsTr("Get emulators"); onClicked: page.openRequested("catalog") }
        }
    }
}
