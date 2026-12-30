import QtQuick
import PiDeck

Column {
    id: pads

    required property var owner

    spacing: 8

    SwitchRow {
        plain: true
        width: parent.width
        label: qsTr("Controller")
        detail: qsTr("Cross and buttons lead through Pi-Deck, the one in the middle opens the quick menu")
        on: Prefs.controller
        onToggled: Prefs.controller = !on
    }
    SwitchRow {
        plain: true
        width: parent.width
        enabled: Prefs.controller
        label: qsTr("The right button confirms")
        detail: qsTr("As on controllers of Nintendo, only in Pi-Deck itself")
        on: Prefs.controllerSwap
        onToggled: Prefs.controllerSwap = !on
    }
    Heading { leftPadding: 14; text: qsTr("Connected"); height: 30 }
    Repeater {
        model: Controllers.devices
        Panel {
            inner: true
            id: pad
            required property var modelData
            width: pads.width
            height: 132
            Item {
                x: 16; y: 12
                width: 178; height: 108
                ControllerPicture { still: true; family: pad.modelData.family; grips: pad.modelData.grips; scale: 0.342; transformOrigin: Item.TopLeft }
            }
            Column {
                anchors { left: parent.left; leftMargin: 216; right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                spacing: 8
                DeckText { width: parent.width; text: pad.modelData.name; font.weight: Font.DemiBold }
                DeckText { width: parent.width; text: qsTr("Layout as on %1").arg(ControllerMaps.makers[pad.modelData.family] ?? "Xbox") + (pad.modelData.family === "steam" && Controllers.charge >= 0 ? ", " + (Controllers.charging ? qsTr("charging, %1") : qsTr("battery %1")).arg(Fmt.percent(Controllers.charge)) : ""); color: Theme.quiet; font.pixelSize: 15 }
                DeckButton { height: 44; text: qsTr("Try it out"); onClicked: pads.owner.controllerRequested("", pad.modelData.name) }
            }
        }
    }
    ActionRow {
        width: parent.width
        visible: Controllers.devices.length === 0 || Session.simulated
        label: Controllers.devices.length === 0 ? qsTr("No controller yet") : qsTr("Another one")
        detail: qsTr("Over USB it is there at once, without a cable it is paired first")
        action: qsTr("Bluetooth")
        onRequested: pads.owner.group = "bluetooth"
    }

    SwitchRow {
        plain: true
        width: parent.width
        visible: Controllers.devices.some(d => d.family === "steam")
        label: qsTr("Pads are a mouse")
        detail: qsTr("The right one moves the pointer, the left one scrolls, pressing them clicks. ••• shows the keyboard.")
        on: Prefs.controllerPads
        onToggled: Prefs.controllerPads = !on
    }

    Heading { leftPadding: 14; visible: Desk.alone || Session.simulated; text: qsTr("In other programs"); height: 30 }
    SwitchRow {
        plain: true
        width: parent.width
        visible: Desk.alone || Session.simulated
        label: qsTr("Mouse in programs")
        detail: ControllerMaps.presetDetails.mouse
        on: Prefs.controllerMouse
        onToggled: Prefs.controllerMouse = !on
    }
    Panel {
        inner: true
        width: parent.width
        height: 58
        visible: Desk.alone || Session.simulated
        SliderRow {
            anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
            room: 170
            label: qsTr("Speed of the pointer")
            from: 0.15
            step: 0.05
            value: Prefs.controllerSpeed / 2
            text: Fmt.percent(Prefs.controllerSpeed * 100)
            onMoved: value => Prefs.controllerSpeed = Math.round(value * 40) / 20
        }
    }
    ActionRow {
        objectName: "gamesMap"
        width: parent.width
        visible: Desk.alone || Session.simulated
        label: qsTr("Games")
        detail: qsTr("For all that have no buttons of their own")
        value: ControllerMaps.presetNames[ControllerMaps.of("games").preset] ?? ""
        onRequested: pads.owner.controllerRequested("games", qsTr("Buttons in games"))
    }
    Repeater {
        model: Desk.alone || Session.simulated ? Object.keys(ControllerMaps.all).filter(k => k !== "games") : []
        ActionRow {
            required property string modelData
            readonly property string name: Programs.list.find(p => p.id === modelData)?.name ?? modelData
            width: pads.width
            label: name
            value: ControllerMaps.presetNames[ControllerMaps.of(modelData).preset] ?? ""
            onRequested: pads.owner.menuRequested(name, "", [
                { id: "change", icon: "edit", label: qsTr("Change the buttons") },
                { id: "drop", icon: "trash", label: qsTr("Like all others") }
            ], id => id === "drop" ? ControllerMaps.set(modelData, null) : pads.owner.controllerRequested(modelData, name), null)
        }
    }
    DeckButton {
        visible: Desk.alone || Session.simulated
        height: 50
        icon: "plus"
        text: qsTr("Buttons for one program")
        onClicked: {
            const names = Programs.list.map(p => p.name);
            pads.owner.pickRequested(qsTr("For which program?"), names, "", name => {
                const one = Programs.list[names.indexOf(name)];
                if (!ControllerMaps.all[one.id])
                    ControllerMaps.set(one.id, one.game ? ControllerMaps.of("games") : ControllerMaps.presets.mouse);
                pads.owner.controllerRequested(one.id, one.name);
            });
        }
    }
}
