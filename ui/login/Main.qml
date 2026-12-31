import QtQuick 2.15

// Login screen for SDDM. It only knows QtQuick and what SDDM hands over:
// sddm, userModel, sessionModel, keyboard and config. If something in here
// does not load, SDDM falls back to its own plain screen.
Rectangle {
    id: root

    width: 1024
    height: 600
    color: "#141413"

    readonly property bool german: Qt.locale().name.indexOf("de") === 0
    function say(english, deutsch) { return german ? deutsch : english; }

    property int user: Math.max(0, userModel.lastIndex)
    property int session: Math.max(0, sessionModel.lastIndex)
    property bool busy: false
    // The password was right, the session is on its way.
    property bool opened: false
    // Our keyboard is there. Asking the keyboard itself would show it for a
    // moment at the start.
    property bool keys: false
    property string message

    function login() {
        if (busy || !users.itemAt(user))
            return;
        busy = true;
        message = "";
        sddm.login(users.itemAt(user).login, password.text, session);
    }

    Connections {
        target: sddm
        function onLoginFailed() {
            root.busy = false;
            root.message = root.say("That was not the right password", "Das war nicht das richtige Passwort");
            password.text = "";
            password.forceActiveFocus();
            shake.restart();
            gate.wrong = true;
            calm.restart();
        }
        function onLoginSucceeded() { root.opened = true; }
        function onInformationMessage(message) { root.message = message; }
    }

    // The models of SDDM only give their names to a view.
    Repeater {
        id: users
        model: userModel
        Item {
            readonly property string login: model.name
            readonly property string title: model.realName || model.name
        }
    }
    Repeater {
        id: sessions
        model: sessionModel
        Item { readonly property string title: model.name }
    }

    FontLoader { source: "fonts/Inter-Medium.ttf" }
    FontLoader { source: "fonts/Inter-SemiBold.ttf" }
    FontLoader { source: "fonts/JetBrainsMono-Bold.ttf" }
    FontLoader { source: "fonts/JetBrainsMono-ExtraBold.ttf" }

    // The look comes from the interface: the picture and the colour that are
    // chosen there. See `LoginLook` in the daemon.
    readonly property color accent: /^#[0-9a-fA-F]{6}$/.test(config.accent || "") ? config.accent : "#E8703A"
    readonly property string wanted: /^[a-z]{2,20}$/.test(config.scene || "") ? config.scene : "sea"
    // A picture from a newer version may be missing.
    property bool missing: false
    readonly property string scene: {
        if (missing)
            return "sea";
        if (wanted !== "daily")
            return wanted === "plain" ? "" : wanted;
        const days = (config.days || "sea").split(" ");
        return days[Math.floor((Date.now() - new Date().getTimezoneOffset() * 60000) / 86400000) % days.length];
    }

    // As far to the left as it can, so that what is in the middle of the
    // picture stands beside the pane.
    readonly property rect sight: {
        const fit = Math.max(width / 1536, height / 615);
        const w = 1536 * fit, h = 615 * fit;
        return Qt.rect(Math.min(0, Math.max(width - w, width * 0.31 - w / 2)), (height - h) / 2, w, h);
    }
    Image {
        id: backdrop
        x: root.sight.x; y: root.sight.y
        width: root.sight.width; height: root.sight.height
        source: root.scene ? "scenes/" + root.scene + ".jpg" : ""
        onStatusChanged: if (status === Image.Error) root.missing = true
    }
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: "#66141413" }
            GradientStop { position: 0.35; color: "#1A141413" }
            GradientStop { position: 1; color: "#C0141413" }
        }
    }
    MouseArea { anchors.fill: parent; onClicked: choices.visible = false }

    // Laid out for the screen of the deck, larger on others.
    Item {
        id: stage
        width: 1024
        height: 600
        anchors.centerIn: parent
        scale: Math.min(root.width / width, root.height / height)

        Text {
            x: 44; y: 30
            visible: !root.keys
            text: "PI<font color=\"" + root.accent + "\">//</font>DECK"
            textFormat: Text.StyledText
            color: "#FAF9F5"
            font { family: "JetBrains Mono"; pixelSize: 24; weight: Font.ExtraBold }
        }

        // The time, large enough for the other end of the room.
        Column {
            x: 40
            anchors { bottom: parent.bottom; bottomMargin: 36 }
            visible: !root.keys
            Text {
                id: clock
                color: "#FAF9F5"
                height: 142
                font { family: "JetBrains Mono"; pixelSize: 150; weight: Font.ExtraBold; letterSpacing: -10 }
                verticalAlignment: Text.AlignVCenter
            }
            Text {
                id: date
                x: 6
                color: "#FAF9F5"
                font { family: "Inter"; pixelSize: 21; weight: Font.Medium }
            }
        }
        Timer {
            interval: 1000
            running: true
            repeat: true
            triggeredOnStart: true
            onTriggered: {
                const now = new Date();
                clock.text = Qt.formatTime(now, "hh:mm");
                date.text = now.toLocaleDateString(Qt.locale(), root.say("dddd, d MMMM", "dddd, d. MMMM"));
                const hour = now.getHours();
                greeting.text = hour < 5 ? root.say("Still awake?", "Noch wach?") : hour < 11 ? root.say("Good morning", "Guten Morgen")
                    : hour < 18 ? root.say("Hello", "Hallo") : root.say("Good evening", "Guten Abend");
            }
        }

        // Like the panes of the interface: what is behind it, blurred.
        // One for each place, because a canvas does not like to change.
        readonly property point corner: Qt.point((root.width - width * scale) / 2, (root.height - height * scale) / 2)
        Glass {
            visible: !root.keys
            x: 618; y: 14
            width: 392; height: 572
            scene: root.scene
            sight: root.sight
            place: Qt.point(stage.corner.x + x * zoom, stage.corner.y + y * zoom)
            zoom: stage.scale
        }
        Glass {
            visible: root.keys
            x: 252; y: 14
            width: 520; height: 304
            scene: root.scene
            sight: root.sight
            place: Qt.point(stage.corner.x + x * zoom, stage.corner.y + y * zoom)
            zoom: stage.scale
        }
        Item {
            id: pane
            x: root.keys ? 252 : 618
            y: 14
            width: root.keys ? 520 : 392
            height: root.keys ? 304 : 572
        }

        Row {
            id: machine
            visible: !root.keys
            anchors { right: pane.right; rightMargin: 18; top: pane.top; topMargin: 18 }
            spacing: 8
            Key { visible: sddm.canSuspend; round: true; icon: "moon"; label: root.say("Sleep", "Schlafen"); onUsed: sddm.suspend() }
            Key { objectName: "restart"; visible: sddm.canReboot; round: true; icon: "restart"; label: root.say("Restart", "Neu starten"); onUsed: sddm.reboot() }
            Key { objectName: "off"; visible: sddm.canPowerOff; round: true; icon: "power"; label: root.say("Switch off", "Ausschalten"); onUsed: sddm.powerOff() }
        }

        Column {
            id: form
            objectName: "form"
            anchors.horizontalCenter: pane.horizontalCenter
            y: root.keys ? 34 : 104
            width: 336
            spacing: 14

            // The two strokes of the logo. They answer to every letter, run
            // while somebody is logged in, and open when it has worked.
            Item {
                id: gate
                anchors.horizontalCenter: parent.horizontalCenter
                visible: !root.keys
                width: 150; height: 112
                property real wide: root.opened ? 1 : 0
                property bool wrong: false
                Behavior on wide { NumberAnimation { duration: 420; easing.type: Easing.InOutCubic } }
                Timer { id: calm; interval: 1400; onTriggered: gate.wrong = false }
                Repeater {
                    model: 2
                    Rectangle {
                        id: stroke
                        required property int index
                        property real beat: 1
                        x: 34 + index * 46 + (index ? 1 : -1) * gate.wide * 46
                        width: 32; height: gate.height
                        radius: 9
                        gradient: Gradient {
                            GradientStop { position: 0; color: Qt.lighter(gate.wrong ? "#E5432D" : root.accent, 1.28) }
                            GradientStop { position: 1; color: Qt.darker(gate.wrong ? "#E5432D" : root.accent, 1.35) }
                        }
                        border { color: "#66FFFFFF"; width: 1 }
                        opacity: beat
                        antialiasing: true
                        // Leaning to the right by twenty degrees.
                        transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.364, 0, 0.182 * stroke.height, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
                        SequentialAnimation {
                            running: root.busy
                            loops: Animation.Infinite
                            onStopped: stroke.beat = 1
                            PauseAnimation { duration: stroke.index * 180 }
                            NumberAnimation { target: stroke; property: "beat"; to: 0.35; duration: 260 }
                            NumberAnimation { target: stroke; property: "beat"; to: 1; duration: 260 }
                            PauseAnimation { duration: (1 - stroke.index) * 180 }
                        }
                        SequentialAnimation {
                            id: nod
                            NumberAnimation { target: stroke; property: "scale"; to: 1.07; duration: 60 }
                            NumberAnimation { target: stroke; property: "scale"; to: 1; duration: 220; easing.type: Easing.OutBack }
                        }
                        Connections {
                            target: password
                            // One after the other, like steps.
                            function onTextChanged() { if (password.length > 0 && password.length % 2 === stroke.index) nod.restart(); }
                        }
                    }
                }
            }
            Column {
                width: parent.width
                spacing: 2
                Text {
                    id: greeting
                    width: parent.width
                    visible: !root.keys
                    horizontalAlignment: Text.AlignHCenter
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 20
                    color: "#FAF9F5"
                    font { family: "JetBrains Mono"; pixelSize: 30; weight: Font.ExtraBold; letterSpacing: -1 }
                }
                // Only if there is more than one.
                Text {
                    id: person
                    objectName: "person"
                    width: parent.width
                    visible: users.count > 1
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    text: users.count > 0 && users.itemAt(root.user) ? users.itemAt(root.user).title : ""
                    color: "#CDC7BB"
                    font { family: "Inter"; pixelSize: 17; weight: Font.Medium }
                }
            }
            Rectangle {
                id: field
                width: parent.width
                height: 58
                radius: 20
                color: "#66000000"
                border.color: password.activeFocus ? root.accent : "#26FFFFFF"
                border.width: password.activeFocus ? 2 : 1
                transform: Translate { id: move }
                SequentialAnimation {
                    id: shake
                    loops: 2
                    NumberAnimation { target: move; property: "x"; to: 9; duration: 50 }
                    NumberAnimation { target: move; property: "x"; to: -9; duration: 80 }
                    NumberAnimation { target: move; property: "x"; to: 0; duration: 50 }
                }
                TextInput {
                    id: password
                    objectName: "password"
                    anchors { left: parent.left; right: show.left; leftMargin: 20; verticalCenter: parent.verticalCenter }
                    // Otherwise SDDM brings up the keyboard of Qt right
                    // away. There is one of our own, for who wants it.
                    activeFocusOnPress: false
                    echoMode: show.on ? TextInput.Normal : TextInput.Password
                    passwordCharacter: "•"
                    clip: true
                    focus: true
                    enabled: !root.busy
                    color: "#FAF9F5"
                    selectionColor: root.accent
                    font { family: "Inter"; pixelSize: 20; weight: Font.Medium }
                    Accessible.name: placeholder.text
                    KeyNavigation.tab: enter
                    Keys.onReturnPressed: root.login()
                    Keys.onEnterPressed: root.login()
                }
                MouseArea { anchors.fill: password; anchors.margins: -18; onClicked: password.forceActiveFocus() }
                Text {
                    id: placeholder
                    anchors { left: password.left; verticalCenter: parent.verticalCenter }
                    visible: password.text === ""
                    text: root.say("Password", "Passwort")
                    color: "#CDC7BB"
                    font { family: "Inter"; pixelSize: 17; weight: Font.Medium }
                }
                Item {
                    id: show
                    property bool on: false
                    anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
                    width: 50; height: 50
                    Image { anchors.centerIn: parent; source: show.on ? "icons/eye-off.svg" : "icons/eye.svg"; sourceSize: Qt.size(22, 22); opacity: 0.7 }
                    MouseArea { anchors.fill: parent; onClicked: { show.on = !show.on; password.forceActiveFocus(); } }
                }
            }
            Row {
                spacing: 10
                Key {
                    id: enter
                    objectName: "enter"
                    width: form.width - 68; height: 58
                    text: root.busy ? root.say("One moment …", "Moment …") : root.say("Log in", "Anmelden")
                    strong: true
                    enabled: !root.busy
                    KeyNavigation.tab: other
                    onUsed: root.login()
                }
                Key {
                    objectName: "keys"
                    width: 58; height: 58
                    icon: "keyboard"
                    label: root.say("Keyboard on the screen", "Bildschirmtastatur")
                    on: root.keys
                    onUsed: { root.keys = !root.keys; password.forceActiveFocus(); }
                }
            }
            Text {
                objectName: "message"
                width: parent.width
                height: Math.max(20, implicitHeight)
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: root.message !== "" && !root.busy ? root.message : keyboard.capsLock ? root.say("Caps lock is on", "Feststelltaste ist an") : ""
                color: root.message !== "" ? "#F4A08C" : "#CDC7BB"
                font { family: "Inter"; pixelSize: 15; weight: Font.Medium }
            }
        }

        // What starts after the password, and for whom.
        Row {
            visible: !root.keys
            anchors { horizontalCenter: pane.horizontalCenter; bottom: pane.bottom; bottomMargin: 22 }
            spacing: 8
            Key {
                id: other
                objectName: "session"
                width: next.visible ? 164 : 220
                height: 46
                small: true
                text: sessions.count > 0 && sessions.itemAt(root.session) ? sessions.itemAt(root.session).title : ""
                label: root.say("Interface: ", "Oberfläche: ") + text
                KeyNavigation.tab: password
                onUsed: choices.visible = !choices.visible
            }
            Key {
                id: next
                objectName: "nextUser"
                visible: users.count > 1
                width: 164
                height: 46
                small: true
                text: root.say("Somebody else", "Jemand anders")
                onUsed: { root.user = (root.user + 1) % users.count; password.text = ""; password.forceActiveFocus(); }
            }
        }
        Rectangle {
            id: choices
            visible: false
            anchors { bottom: pane.bottom; bottomMargin: 78; horizontalCenter: pane.horizontalCenter }
            width: 336
            height: Math.min(300, list.contentHeight + 16)
            radius: 24
            color: "#201E1C"
            border { color: "#26FFFFFF"; width: 1 }
            ListView {
                id: list
                anchors { fill: parent; margins: 8 }
                clip: true
                spacing: 4
                boundsBehavior: Flickable.StopAtBounds
                model: sessionModel
                delegate: Key {
                    width: list.width
                    text: model.name
                    on: index === root.session
                    onUsed: {
                        root.session = index;
                        choices.visible = false;
                        password.forceActiveFocus();
                    }
                }
            }
        }

        KeyPad {
            id: pad
            objectName: "pad"
            visible: root.keys
            width: parent.width
            anchors.bottom: parent.bottom
            german: root.german
            onTyped: function(text) { password.insert(password.cursorPosition, text); }
            onErased: password.remove(password.cursorPosition - 1, password.cursorPosition)
            onFinished: root.login()
        }
    }

    Component.onCompleted: password.forceActiveFocus()
}
