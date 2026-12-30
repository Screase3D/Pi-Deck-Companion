import QtQuick
import PiDeck

// Slides in from the edge over every page: what is open and what was said on one
// side, the switches on the other.
Item {
    id: menu

    signal closed
    signal homeRequested
    // Name of a group on the settings page.
    signal settingsRequested(string group)
    signal launchRequested(string id)
    signal talkRequested
    signal pictureRequested
    signal filmRequested
    signal powerRequested
    signal openRequested(string id)
    // With the window the user came from.
    signal clipsRequested(int window)
    signal todayRequested(int window)
    signal spacesRequested(int window)
    // `lock`, `screen`, `later` or `terminal`.
    signal actionRequested(string id)

    property bool shown: false
    // 0 is out of sight, 1 completely open. Follows the finger while pulling.
    property real progress: 0
    property bool held: false
    // The window the user came from. Closing the menu leads back there.
    property int origin: 0
    readonly property bool leftSide: Prefs.edgeSide === "left"
    // Distances away from the edge count.
    readonly property int inwards: leftSide ? 1 : -1

    function open(): void {
        if (!shown) {
            Audio.refresh();
            Backlight.refresh();
            Network.refresh();
            Player.refresh();
            Weather.refresh();
        }
        shown = true;
        progress = 1;
        lists.contentY = 0;
        Desk.readNotices();
        profile.focusCurrent();
    }
    // Away from the menu, but not back to where the user came from.
    function leave(): void {
        origin = 0;
        close();
    }
    function show(window: int): void {
        leave();
        Desk.activate(window);
    }
    function toggle(id: string): void {
        const on = kinds.on(id);
        switch (id) {
        case "wifi": Network.wifiOn = !on; break;
        case "bluetooth": Bluetooth.on = !on; break;
        case "mute": Audio.muted = !on; break;
        case "cooling": Daemon.change("fan", on ? { mode: "follow-profile" } : { mode: "custom", curve: kinds.cool }); break;
        case "values": Prefs.overlay = !on; break;
        case "bar": Prefs.bar = !on; break;
        case "night": Prefs.nightLight = on ? "off" : "evening"; break;
        case "quiet": Prefs.quiet = !on; break;
        case "look": Prefs.look = on ? "dark" : "bright"; break;
        case "tunnel": Tunnels.set(Tunnels.list.find(t => t.on)?.id ?? Tunnels.list[0].id, !on); break;
        case "keyboard":
            Desk.keyboard = !on;
            close();
            break;
        case "picture":
            if (on) {
                Recorder.toggle();
                break;
            }
            close();
            pictureRequested();
            break;
        case "talk":
            // Back to the program, the answer comes there.
            close();
            talkRequested();
            break;
        case "remote":
            Prefs.remote = !on;
            if (!on) {
                // The code is there.
                leave();
                openRequested("remote");
            }
            break;
        case "today": {
            const window = origin;
            leave();
            todayRequested(window);
            break;
        }
        case "lock": case "screen":
            close();
            actionRequested(id);
            break;
        case "later":
            leave();
            actionRequested(id);
            break;
        case "files": case "terminal": case "send":
            leave();
            id === "terminal" ? actionRequested(id) : openRequested(id === "send" ? "transfer" : id);
            break;
        }
    }
    // Held with the finger, mostly the settings that belong to it.
    function more(id: string): void {
        const pages = { wifi: "network", tunnel: "tunnel", cooling: "fan", remote: "remote" };
        const groups = { bluetooth: "bluetooth", mute: "sound", values: "display", bar: "display", night: "display", look: "look", quiet: "messages", keyboard: "input" };
        if (id === "picture") {
            // Holding films instead.
            close();
            filmRequested();
        } else if (pages[id]) {
            leave();
            openRequested(pages[id]);
        } else if (groups[id]) {
            leave();
            settingsRequested(groups[id]);
        }
    }
    TileList { id: kinds }

    // Next to the one that was used last.
    function beside(window: int): void {
        const space = Desk.windows.find(w => w.id === window)?.space;
        const other = Desk.windows.find(w => w.id !== window && w.space === space) ?? Desk.windows.find(w => w.id !== window);
        if (!other)
            return;
        leave();
        Desk.split(other.id, window, window);
    }
    function fill(window: int): void {
        leave();
        Desk.fill(window);
    }
    function shrink(window: int): void {
        leave();
        Desk.makeSmall(window);
    }
    function close(): void {
        if (!shown && progress === 0)
            return;
        shown = false;
        progress = 0;
        const back = origin;
        origin = 0;
        closed();
        if (back)
            Desk.activate(back);
    }
    function grab(): void { held = true; }
    function pull(distance: real): void { progress = Math.max(0, Math.min(1, distance / sheet.width)); }
    // Decides by speed first, then by how far the sheet has come.
    function release(speed: real): void {
        held = false;
        if (speed > 250 || (progress > 0.4 && speed > -250))
            open();
        else
            close();
    }

    visible: progress > 0
    Behavior on progress {
        enabled: !menu.held
        NumberAnimation { duration: Theme.normal * 1.2; easing.type: Easing.OutCubic }
    }

    // Over another program there is nothing else to see, so the background of the
    // pages takes its place.
    Ground {
        anchors.fill: parent
        opacity: (Desk.alone ? 1 : 0.86) * Math.min(1, 1.4 * menu.progress)
    }
    MouseArea { anchors.fill: parent; enabled: menu.shown; onClicked: menu.close() }

    Item {
        id: top
        anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 26; rightMargin: 20; topMargin: 14 }
        height: 48
        opacity: menu.progress
        // Leads to the day, the weather and the timers.
        Row {
            id: watch
            objectName: "menuClock"
            spacing: 14
            activeFocusOnTab: true
            readonly property int focusMargin: 8
            readonly property int radius: 14
            property date now: new Date()
            function lead(): void {
                const window = menu.origin;
                menu.leave();
                menu.todayRequested(window);
            }
            Accessible.role: Accessible.Button
            Accessible.name: hour.text
            Accessible.description: qsTr("Day, weather and timers")
            Keys.onReturnPressed: lead()
            Keys.onEnterPressed: lead()
            Timer { interval: 1000; repeat: true; running: menu.shown; triggeredOnStart: true; onTriggered: watch.now = new Date() }
            DeckText {
                id: hour
                height: 48
                verticalAlignment: Text.AlignVCenter
                text: Qt.formatTime(watch.now, "hh:mm")
                font.family: Theme.display
                font.weight: Font.ExtraBold
                font.pixelSize: 36
                font.letterSpacing: -1
            }
            DeckText {
                anchors.baseline: hour.baseline
                text: watch.now.toLocaleDateString(Qt.locale(), Qt.locale().name.startsWith("de") ? "dddd, d. MMMM" : "dddd, d MMMM")
                font.pixelSize: 17
            }
            WeatherIcon { anchors.verticalCenter: parent.verticalCenter; visible: Weather.now.temp !== undefined; code: Weather.now.code ?? 0; day: Weather.now.day ?? true; size: 26; tone: Theme.accent }
            DeckText { anchors.baseline: hour.baseline; visible: Weather.now.temp !== undefined; text: Math.round(Weather.now.temp ?? 0) + "°"; font.pixelSize: 17; font.weight: Font.DemiBold }
            // Not also the ground below, which closes the menu.
            Tap { margin: 6; onHit: watch.lead() }
        }
        MouseArea { anchors.fill: watch; anchors.margins: -6; z: -1 }
        Row {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 10
            DeckButton {
                visible: Desk.alone
                width: 48
                radius: 24
                padding: 0
                floating: true
                icon: "paste"
                Accessible.name: qsTr("Clipboard")
                onClicked: {
                    const window = menu.origin;
                    menu.leave();
                    menu.clipsRequested(window);
                }
            }
            DeckButton {
                width: 48
                radius: 24
                padding: 0
                floating: true
                icon: "close"
                Accessible.name: qsTr("Close menu")
                onClicked: menu.close()
            }
        }
    }

    // What is open and what programs have said. Only known when there is no
    // desktop below.
    Panel {
        id: aside
        x: menu.leftSide ? sheet.width + 34 : 20
        width: parent.width - sheet.width - 54
        anchors { top: top.bottom; topMargin: 14; bottom: parent.bottom; bottomMargin: Theme.bottom }
        radius: 28
        visible: Desk.alone
        opacity: menu.progress
        transform: Translate { x: (1 - menu.progress) * 40 * menu.inwards }
        MouseArea { anchors.fill: parent }
        Flickable {
            id: lists
            anchors { left: parent.left; right: parent.right; leftMargin: 10; rightMargin: 10; top: parent.top; topMargin: 10; bottom: playing.visible ? playing.top : home.top; bottomMargin: 10 }
            contentWidth: width
            contentHeight: both.height + 12
            interactive: contentHeight > height
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: both
                x: 6
                width: parent.width - 12
                spacing: 10
                Item {
                    width: parent.width
                    height: 44
                    Heading { id: opened; text: qsTr("Open"); font.pixelSize: 20; height: 44; verticalAlignment: Text.AlignVCenter }
                    DeckButton {
                        objectName: "allSpaces"
                        anchors { right: parent.right; top: parent.top }
                        height: 44
                        visible: Desk.windows.length > 0
                        padding: 14
                        fontSize: 15
                        icon: "grid"
                        text: Desk.spaces > 1 ? qsTr("Workspace %1 of %2").arg(Desk.space).arg(Desk.spaces) : qsTr("Workspaces")
                        onClicked: menu.spacesRequested(menu.origin)
                    }
                }
                DeckText {
                    visible: Desk.windows.length === 0
                    text: qsTr("No other program is open.")
                    color: Theme.quiet
                }
                Grid {
                    id: windows
                    objectName: "windows"
                    width: parent.width
                    columns: 2
                    spacing: 10
                    visible: Desk.windows.length > 0
                    Repeater {
                        model: Desk.windows
                        WindowCard {
                            required property var modelData
                            width: (windows.width - windows.spacing) / 2
                            window: modelData
                            current: menu.origin === modelData.id
                            company: Desk.windows.length > 1
                            game: Games.running.entry && modelData.program === Games.running.entry ? Games.running : null
                            paused: game !== null && Games.paused
                            onChosen: menu.show(modelData.id)
                            onBesideRequested: menu.beside(modelData.id)
                            onFillRequested: menu.fill(modelData.id)
                            onSmallRequested: menu.shrink(modelData.id)
                            onCloseRequested: {
                                if (menu.origin === modelData.id)
                                    menu.origin = 0;
                                Desk.close(modelData.id);
                            }
                        }
                    }
                }
                // Who gets how much of the screen.
                Item {
                    width: parent.width
                    height: 48
                    visible: Desk.pair.length === 2
                    DeckText {
                        anchors { left: parent.left; right: shares.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                        text: {
                            Programs.list;
                            return Desk.pair.map(id => {
                                const w = Desk.windows.find(w => w.id === id);
                                return w ? Programs.of(w.program, w.app).name ?? w.app : "";
                            }).join("  |  ");
                        }
                        color: Theme.quiet
                        font.pixelSize: 15
                    }
                    Segmented {
                        id: shares
                        objectName: "shares"
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        padding: 14
                        options: [
                            { value: 40, label: "40 : 60" },
                            { value: 50, label: "50 : 50" },
                            { value: 60, label: "60 : 40" }
                        ]
                        current: Desk.share
                        onPicked: value => {
                            const [left, right] = Desk.pair;
                            // The last used one of them.
                            const focus = Desk.windows.find(w => w.id === left || w.id === right)?.id ?? left;
                            menu.leave();
                            Desk.split(left, right, focus, value);
                        }
                    }
                }
                Item {
                    width: parent.width
                    height: 52
                    visible: Desk.notices.length > 0
                    Heading { anchors { left: parent.left; bottom: parent.bottom; bottomMargin: 6 } text: qsTr("Messages"); font.pixelSize: 22 }
                    DeckButton {
                        anchors { right: parent.right; bottom: parent.bottom }
                        height: 44
                        text: qsTr("Clear")
                        onClicked: Desk.clearNotices()
                    }
                }
                Repeater {
                    model: Desk.notices
                    NoticeRow {
                        required property var modelData
                        width: both.width
                        notice: modelData
                        onDropped: Desk.dropNotice(modelData.id)
                        onChosen: {
                            const id = program.id ?? "";
                            Desk.dropNotice(modelData.id);
                            if (id) {
                                menu.leave();
                                menu.launchRequested(id);
                            }
                        }
                    }
                }
            }
        }
        // What plays, whoever plays it.
        Rectangle {
            id: playing
            anchors { left: parent.left; right: parent.right; bottom: home.top; margins: 16; bottomMargin: 10 }
            height: 68
            radius: 20
            color: Theme.raised
            visible: Player.available
            Column {
                anchors { left: parent.left; leftMargin: 18; right: controls.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                spacing: 2
                DeckText { width: parent.width; text: Player.title; font.weight: Font.DemiBold }
                DeckText { width: parent.width; visible: text !== ""; text: Player.artist; color: Theme.quiet; font.pixelSize: 15 }
            }
            PlayerButtons { id: controls; anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } }
        }
        DeckButton {
            id: home
            anchors { left: parent.left; bottom: parent.bottom; margins: 16 }
            width: Desk.windows.length > 1 ? (parent.width - 42) / 2 : parent.width - 32
            height: 52
            icon: "home"
            text: qsTr("To the start page")
            onClicked: {
                menu.leave();
                menu.homeRequested();
            }
        }
        DeckButton {
            anchors { right: parent.right; bottom: parent.bottom; margins: 16 }
            width: home.width
            height: 52
            visible: Desk.windows.length > 1
            icon: "close"
            text: qsTr("Close all")
            onClicked: {
                menu.origin = 0;
                // Those with unsaved work ask themselves.
                for (const id of Desk.windows.map(w => w.id))
                    Desk.close(id);
            }
        }
    }
    component PlayerButtons: Row {
        spacing: 6
        DeckButton { width: 48; radius: 24; padding: 0; icon: "previous"; Accessible.name: qsTr("Previous title"); onClicked: Player.previous() }
        DeckButton { width: 48; radius: 24; padding: 0; icon: Player.playing ? "pause" : "play"; color: Theme.text; tone: Theme.ground; Accessible.name: Player.playing ? qsTr("Pause") : qsTr("Play"); onClicked: Player.playPause() }
        DeckButton { width: 48; radius: 24; padding: 0; icon: "next"; Accessible.name: qsTr("Next title"); onClicked: Player.next() }
    }

    Panel {
        id: sheet
        anchors { top: top.bottom; topMargin: 14; bottom: parent.bottom; bottomMargin: Theme.bottom }
        x: menu.leftSide ? (width + 20) * menu.progress - width : parent.width - (width + 20) * menu.progress
        width: 500
        radius: 28
        MouseArea { anchors.fill: parent }
        DragHandler {
            target: null
            yAxis.enabled: false
            enabled: menu.shown
            property real begun: 1
            onActiveChanged: {
                if (active) {
                    begun = menu.progress;
                    menu.held = true;
                } else {
                    menu.release(centroid.velocity.x * menu.inwards);
                }
            }
            onActiveTranslationChanged: if (active) menu.progress = Math.max(0, Math.min(1, begun + activeTranslation.x * menu.inwards / sheet.width))
        }

        Column {
            id: switches
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 18 }
            spacing: 11

            WideSlider {
                width: parent.width
                icon: "brightness"
                label: qsTr("Brightness")
                visible: Backlight.available
                from: 0.05
                value: Backlight.level
                text: Fmt.percent(Backlight.level * 100)
                onMoved: value => Backlight.level = value
            }
            WideSlider {
                width: parent.width
                icon: Audio.muted ? "sound-off" : "sound"
                label: qsTr("Volume")
                enabled: Audio.available
                value: Audio.volume
                text: Audio.available ? Fmt.percent(Audio.volume * 100) : Fmt.none
                onMoved: value => Audio.volume = value
            }
            ProfilePicker { id: profile; width: parent.width; padding: 0 }
            Grid {
                id: tiles
                readonly property real third: (width - 2 * spacing) / 3
                width: parent.width
                columns: 3
                spacing: 10
                Repeater {
                    model: kinds.chosen.filter(id => kinds.there(id))
                    QuickTile {
                        id: tile
                        required property int index
                        required property string modelData
                        // They come in one after the other, also under a finger
                        // that pulls slowly.
                        readonly property real wave: Theme.lively ? Math.max(0, Math.min(1, 2 * menu.progress - 0.11 * index)) : 1
                        transform: Scale { origin.x: tile.width / 2; origin.y: tile.height / 2; xScale: 0.6 + 0.4 * Theme.pop(tile.wave); yScale: xScale }
                        width: tiles.third
                        icon: kinds.icon(modelData)
                        label: kinds.names[modelData].label
                        stateText: kinds.news(modelData)
                        enabled: kinds.usable(modelData)
                        on: kinds.on(modelData)
                        onToggled: menu.toggle(modelData)
                        onHeld: menu.more(modelData)
                    }
                }
            }
        }
        // On top of a desktop there is no other side for it.
        Item {
            anchors { left: parent.left; right: parent.right; bottom: last.top; margins: 18; bottomMargin: 10 }
            height: 48
            visible: Player.available && !Desk.alone && last.y - switches.y - switches.height > 66
            Column {
                anchors { left: parent.left; right: buttons.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                DeckText { width: parent.width; text: Player.title; font.pixelSize: 15; font.weight: Font.DemiBold }
                DeckText { width: parent.width; visible: text !== ""; text: Player.artist; color: Theme.quiet; font.pixelSize: 14 }
            }
            PlayerButtons { id: buttons; anchors { right: parent.right; verticalCenter: parent.verticalCenter } }
        }
        Row {
            id: last
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 18 }
            spacing: 10
            readonly property real part: (width - (Desk.alone ? 1 : 2) * spacing) / (Desk.alone ? 2 : 3)
            DeckButton {
                width: last.part
                height: 52
                icon: "settings"
                text: qsTr("Settings")
                onClicked: {
                    menu.leave();
                    menu.openRequested("settings");
                }
            }
            DeckButton {
                width: last.part
                height: 52
                visible: !Desk.alone
                icon: "display"
                text: qsTr("Desktop")
                Accessible.name: qsTr("To the desktop")
                onClicked: Session.quit()
            }
            DeckButton {
                objectName: "powerButton"
                width: last.part
                height: 52
                icon: "power"
                text: qsTr("Power")
                onClicked: {
                    menu.leave();
                    menu.powerRequested();
                }
            }
        }
    }
}
