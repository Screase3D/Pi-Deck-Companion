import QtQuick
import PiDeck

// A controller with the shape and the letters of its kind, drawn by us. It
// shows what is held.
Item {
    id: picture

    // `xbox`, `playstation`, `nintendo` or `steam`.
    property string family: "xbox"
    property string selected
    // Places with something else on them.
    property var changed: []
    // It has buttons on its back.
    property bool grips: false
    // Only to look at.
    property bool still: false
    readonly property var nothing: ({ buttons: [], left: { x: 0, y: 0 }, right: { x: 0, y: 0 }, pull: [0, 0] })
    readonly property var hands: still ? nothing : Controllers.hands
    signal picked(string place)

    implicitWidth: 520
    implicitHeight: 316
    function held(place: string): bool { return hands.buttons.includes(place); }

    // Centres of the parts, and the outline as in an SVG.
    readonly property var shapes: ({
        xbox: {
            cross: [204, 214], left: [134, 146], right: [316, 214], face: [388, 146], select: [226, 142], start: [294, 142], guide: [260, 104], pads: [],
            body: "M128 82 C160 76 184 86 206 88 L314 88 C336 86 360 76 392 82 C446 92 476 150 494 222 C508 280 488 310 458 306 C428 302 412 268 382 258 L138 258 C108 268 92 302 62 306 C32 310 12 280 26 222 C44 150 74 92 128 82 Z"
        },
        playstation: {
            cross: [118, 146], left: [192, 218], right: [328, 218], face: [402, 146], select: [172, 100], start: [348, 100], guide: [260, 232], pads: [],
            plate: [192, 88, 136, 72],
            body: "M112 80 C140 74 160 84 180 84 L340 84 C360 84 380 74 408 80 C452 90 474 140 494 212 C512 276 500 312 472 312 C446 312 430 278 402 264 L118 264 C90 278 74 312 48 312 C20 312 8 276 26 212 C46 140 68 90 112 80 Z"
        },
        nintendo: {
            cross: [204, 214], left: [132, 144], right: [316, 214], face: [390, 144], select: [214, 108], start: [306, 108], guide: [294, 154], pads: [],
            body: "M124 80 C170 72 200 78 260 78 C320 78 350 72 396 80 C444 90 470 146 486 212 C500 272 486 306 458 306 C430 306 414 274 388 262 C350 248 170 248 132 262 C106 274 90 306 62 306 C34 306 20 272 34 212 C50 146 76 90 124 80 Z"
        },
        steam: {
            cross: [98, 142], left: [190, 142], right: [330, 142], face: [422, 142], select: [236, 100], start: [284, 100], guide: [260, 140], quick: [260, 176], pads: [[156, 196], [288, 196]],
            body: "M104 80 C140 76 170 82 200 82 L320 82 C350 82 380 76 416 80 C460 88 482 136 500 206 C516 272 504 308 476 308 C448 308 432 288 404 286 L116 286 C88 288 72 308 44 308 C16 308 4 272 20 206 C38 136 60 88 104 80 Z"
        }
    })
    readonly property var shape: shapes[family] ?? shapes.xbox
    readonly property bool bright: Theme.ground.hslLightness > 0.5
    readonly property var inks: ({
        xbox: { south: ["#58b368", "#2c7a3c"], east: ["#e2665c", "#b13a31"], west: ["#5b9be0", "#2a68ae"], north: ["#e0b64a", "#8a6500"] },
        playstation: { south: ["#7ea6e8", "#3560a8"], east: ["#e2706a", "#b13a31"], west: ["#dc8fc0", "#a0457f"], north: ["#63bfa8", "#1f7a65"] }
    })
    function ink(place: string): color { return inks[family]?.[place]?.[bright ? 1 : 0] ?? Theme.text; }

    component Part: Rectangle {
        id: part
        property string place
        property string label: ControllerMaps.button(place, picture.family)
        property real fontSize: 15
        readonly property bool down: picture.held(place)
        readonly property bool chosen: picture.selected === place
        radius: height / 2
        color: down ? Theme.accent : Theme.raised
        border.width: chosen ? 3 : picture.changed.includes(place) ? 2 : 1
        border.color: chosen || picture.changed.includes(place) ? Theme.accent : Theme.line
        Accessible.role: Accessible.Button
        Accessible.name: ControllerMaps.button(place, picture.family)
        DeckText { anchors.centerIn: parent; text: part.label; color: part.down ? Theme.accentText : picture.ink(part.place); font.weight: Font.Bold; font.pixelSize: part.fontSize }
        Tap { enabled: !picture.still; margin: 4; onHit: picture.picked(part.place) }
    }
    component Trigger: Rectangle {
        id: trigger
        property string place
        property int at: 0
        readonly property bool chosen: picture.selected === place
        width: 116; height: 34
        radius: 12
        clip: true
        color: Theme.raised
        border.width: chosen ? 3 : picture.changed.includes(place) ? 2 : 1
        border.color: chosen || picture.changed.includes(place) ? Theme.accent : Theme.line
        Accessible.role: Accessible.Button
        Accessible.name: label.text
        Rectangle { x: 3; y: 3; height: parent.height - 6; width: (parent.width - 6) * Math.max(picture.hands.pull[trigger.at], picture.held(trigger.place) ? 0.4 : 0); radius: 9; color: Theme.accent }
        DeckText { id: label; anchors.centerIn: parent; text: ControllerMaps.button(trigger.place, picture.family); font.weight: Font.Bold; font.pixelSize: 15 }
        Tap { enabled: !picture.still; margin: 4; onHit: picture.picked(trigger.place) }
    }
    component Stick: Rectangle {
        id: stick
        property string place
        property string pressed
        property var at: ({ x: 0, y: 0 })
        readonly property bool chosen: picture.selected === place || picture.selected === pressed
        width: 78; height: 78
        radius: 39
        color: Theme.ground
        border.width: chosen ? 3 : picture.changed.includes(place) || picture.changed.includes(pressed) ? 2 : 1
        border.color: chosen || picture.changed.includes(place) || picture.changed.includes(pressed) ? Theme.accent : Theme.line
        Accessible.role: Accessible.Button
        Accessible.name: ControllerMaps.button(place, picture.family)
        Rectangle {
            width: 48; height: 48
            radius: 24
            x: 15 + 14 * stick.at.x
            y: 15 + 14 * stick.at.y
            color: picture.held(stick.pressed) || Math.hypot(stick.at.x, stick.at.y) > 0.14 ? Theme.accent : Theme.raised
            border.color: Theme.line
        }
        Tap { enabled: !picture.still; onHit: picture.picked(stick.place) }
    }

    Trigger { x: 62; y: 0; place: "l2"; at: 0 }
    Trigger { x: 342; y: 0; place: "r2"; at: 1 }
    Part { x: 62; y: 40; width: 116; height: 30; radius: 10; place: "l1" }
    Part { x: 342; y: 40; width: 116; height: 30; radius: 10; place: "r1" }

    Canvas {
        id: body
        readonly property string outline: picture.shape.body
        readonly property color inside: Theme.surface
        // Small pictures need a stronger line.
        readonly property color edge: picture.still ? Theme.quiet : Theme.line
        anchors.fill: parent
        onOutlineChanged: requestPaint()
        onInsideChanged: requestPaint()
        onEdgeChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            ctx.path = outline;
            ctx.fillStyle = inside;
            ctx.fill();
            ctx.lineWidth = picture.still ? 4 : 2;
            ctx.strokeStyle = edge;
            ctx.stroke();
        }
    }
    Rectangle {
        readonly property var plate: picture.shape.plate ?? null
        visible: plate !== null
        x: plate?.[0] ?? 0; y: plate?.[1] ?? 0
        width: plate?.[2] ?? 0; height: plate?.[3] ?? 0
        radius: 12
        color: Theme.raised
        border.color: Theme.line
    }
    Repeater {
        model: picture.shape.pads
        Rectangle {
            required property var modelData
            x: modelData[0]; y: modelData[1]
            width: 76; height: 76
            radius: 14
            color: Theme.raised
            border.color: Theme.line
        }
    }

    Stick { x: picture.shape.left[0] - width / 2; y: picture.shape.left[1] - height / 2; place: "stick-left"; pressed: "l3"; at: picture.hands.left }
    Stick { x: picture.shape.right[0] - width / 2; y: picture.shape.right[1] - height / 2; place: "stick-right"; pressed: "r3"; at: picture.hands.right }

    Repeater {
        model: [["up", 0, -1], ["left", -1, 0], ["right", 1, 0], ["down", 0, 1]]
        Part {
            required property var modelData
            x: picture.shape.cross[0] + modelData[1] * 26 - width / 2
            y: picture.shape.cross[1] + modelData[2] * 26 - height / 2
            width: 27; height: 27
            fontSize: 13
            radius: 6
            place: modelData[0]
        }
    }
    Repeater {
        model: [["north", 0, -1], ["west", -1, 0], ["east", 1, 0], ["south", 0, 1]]
        Part {
            required property var modelData
            x: picture.shape.face[0] + modelData[1] * 31 - width / 2
            y: picture.shape.face[1] + modelData[2] * 31 - height / 2
            width: 36; height: 36
            fontSize: 16
            place: modelData[0]
        }
    }
    // Those on the back, as if one could look through.
    Repeater {
        model: picture.grips ? [["l4", 134], ["l5", 184], ["r5", 296], ["r4", 346]] : []
        Part {
            required property var modelData
            x: modelData[1]; y: 291
            width: 40; height: 24
            radius: 8
            fontSize: 12
            place: modelData[0]
        }
    }
    Repeater {
        model: picture.shape.quick ? [picture.shape.quick] : []
        Small { required property var modelData; at: modelData; place: "quick" }
    }
    component Small: Part {
        property var at
        readonly property bool wide: label.length > 1
        x: at[0] - width / 2; y: at[1] - height / 2
        width: wide ? 56 : 30; height: wide ? 24 : 30
        fontSize: wide ? 11 : 17
    }
    Small { at: picture.shape.select; place: "select" }
    Small { at: picture.shape.start; place: "start" }
    Rectangle {
        x: picture.shape.guide[0] - 16; y: picture.shape.guide[1] - 16
        width: 32; height: 32
        radius: 16
        color: picture.held("guide") ? Theme.accent : Theme.ground
        border.color: Theme.line
        Glyph { anchors.centerIn: parent; name: "home"; size: 17; tone: picture.held("guide") ? Theme.accentText : Theme.quiet }
    }
}
