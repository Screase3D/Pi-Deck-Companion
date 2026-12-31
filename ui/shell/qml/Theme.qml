pragma Singleton
import QtQuick

// The only place with fixed colours and sizes, see docs/design/tokens.json.
QtObject {
    id: theme

    // Set by the window.
    property bool bright: false
    // The background shines through what lies on a page. Set by the window,
    // which knows whether there is one.
    property bool clear: false
    // The picture is bright in the dark look or the other way round. Then less
    // of it may shine through.
    property bool against: false
    // Name of the colour that goes with the background, see Scenes.
    property string pictureAccent: "orange"

    component Palette: QtObject {
        // Below everything, and for whole screens that cover it.
        property color ground
        // Boxes that lie on top of a page.
        property color surface
        // Bars and messages that may lie on anything.
        property color solid
        // What is part of a page, on the background.
        property color pane
        property color dense
        // Lifts something from whatever is below, such as a button.
        property color raised
        property color line
        property color text
        property color quiet
        property color empty
        property color accent
        property color accentText
        property color accentLight
        property color cool
        property color neutral
        property color error
        property color errorText
    }
    readonly property Palette night: Palette {
        ground: "#141413"
        surface: "#201E1C"
        solid: "#2E2C29"
        pane: "#A8141312"
        dense: "#D4141312"
        raised: "#18FAF9F5"
        line: "#22FAF9F5"
        text: "#FAF9F5"
        quiet: "#CDC7BB"
        empty: "#29FAF9F5"
        accent: theme.chosen.color
        accentText: "#1A0E07"
        accentLight: "#F2C29A"
        cool: "#8FB4CE"
        neutral: "#8A8578"
        error: "#E5432D"
        errorText: "#F4A08C"
    }
    // Paper instead of coal. The colours are deeper, so that they stand out as
    // much as at night.
    readonly property Palette day: Palette {
        ground: "#F3EFE7"
        surface: "#FCFAF6"
        solid: "#E9E3D8"
        pane: "#C8FCFAF6"
        dense: "#E4FCFAF6"
        raised: "#161F1C18"
        line: "#261F1C18"
        text: "#1F1C18"
        quiet: "#544E44"
        empty: "#241F1C18"
        accent: theme.chosen.day
        accentText: "#FFFFFF"
        accentLight: "#B8691F"
        cool: "#33708F"
        neutral: "#857E70"
        error: "#C22A16"
        errorText: "#A3230F"
    }
    readonly property Palette now: bright ? day : night

    readonly property color ground: now.ground
    readonly property color surface: now.surface
    readonly property color solid: now.solid
    readonly property color pane: !clear ? now.surface : against ? now.dense : now.pane
    readonly property color raised: now.raised
    readonly property color line: now.line
    readonly property color text: now.text
    readonly property color quiet: now.quiet
    readonly property color empty: now.empty
    readonly property color accent: now.accent
    readonly property color accentText: now.accentText
    readonly property color accentLight: now.accentLight
    readonly property color cool: now.cool
    readonly property color neutral: now.neutral
    readonly property color error: now.error
    readonly property color errorText: now.errorText

    readonly property var colours: [
        { value: "ember", label: qsTr("Ember"), color: "#F2603C", day: "#C93E1E" },
        { value: "orange", label: qsTr("Orange"), color: "#E8703A", day: "#C5500F" },
        { value: "amber", label: qsTr("Amber"), color: "#F0A03C", day: "#96610A" },
        { value: "moss", label: qsTr("Moss"), color: "#8DBB6A", day: "#4A7729" },
        { value: "teal", label: qsTr("Teal"), color: "#4DBDAB", day: "#1C766A" },
        { value: "sky", label: qsTr("Sky"), color: "#6DB1EC", day: "#1D6CAE" },
        { value: "violet", label: qsTr("Violet"), color: "#AE97F5", day: "#6A4DC2" },
        { value: "rose", label: qsTr("Rose"), color: "#EC84AC", day: "#B4366D" }
    ]
    readonly property var chosen: colours.find(a => a.value === (accentName === "picture" ? pictureAccent : accentName)) ?? colours[1]
    // For a choice, in the colours of now.
    readonly property var accents: colours.map(c => ({ value: c.value, label: c.label, color: bright ? c.day : c.color }))

    // A calm colour of its own for every program.
    // They are dark by day as well, with bright letters on them.
    readonly property color onTone: night.text
    readonly property var tones: ["#2F5A73", "#7A4430", "#4E6135", "#6C3F57", "#414F8A", "#7A5A2A"]
    function tone(name: string): color {
        let sum = 7;
        for (let i = 0; i < name.length; ++i)
            sum = (sum * 33 + name.charCodeAt(i)) % 65521;
        return tones[sum % tones.length];
    }

    /// The colour of a program, from its icon if that has one.
    function shade(program: var, name: string): color { return program?.tone ? program.tone : tone(program?.name ?? name); }

    readonly property string display: "JetBrains Mono"
    readonly property string body: "Inter"

    readonly property int radius: 22
    readonly property int buttonRadius: 16
    readonly property int margin: 24
    readonly property int inner: 18
    readonly property int gap: 14
    readonly property int buttonGap: 8
    // The bar with the areas and what is left of it.
    readonly property int rail: 82
    // Where the content of a page begins, the title is above.
    readonly property int top: 68
    // What the search and the clock take at the right end of the title line.
    // Set by the window. A page may use what is left of them.
    property real aside: 250
    // Space below everything.
    readonly property int bottom: 14
    readonly property int touch: 48

    // Durations in milliseconds. Without motion everything happens at once.
    property bool motion: true
    readonly property int quick: motion ? 110 : 0
    readonly property int normal: motion ? 200 : 0
    readonly property int slow: motion ? 340 : 0
    // Things go a little too far and come back, cards arrive one after the
    // other.
    property bool lively: false
    readonly property int spring: lively ? Easing.OutBack : Easing.OutCubic
    readonly property int press: lively ? normal : quick
    // The same for what is bound to a value between 0 and 1.
    function pop(share: real): real {
        const rest = share - 1;
        return lively ? 1 + 2.4 * rest * rest * rest + 1.4 * rest * rest : share;
    }
    // Where the finger was last, in the coordinates of the window.
    property point touched: Qt.point(0, 0)

    // Set by the window. Painted items need the scale to stay sharp when they
    // are enlarged.
    property string accentName
    property real scale: 1
}
