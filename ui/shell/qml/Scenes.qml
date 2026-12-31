pragma Singleton
import QtQuick

// Backgrounds of the start page. They are drawn for 1024 × 410, see
// docs/design/hintergruende. Parts in front move when the choice changes:
// `dx` and `dy` say how far, `tilt` by how many degrees. What stands on a
// `bright` one is written in dark letters. A screen shows only a part of the
// width, `focus` says where its middle lies. `accent` is the colour from
// `Theme.colours` that goes with it. Every one has a blurred copy for the
// other pages.
QtObject {
    id: scenes

    readonly property var all: [
        { id: "sea", label: qsTr("Sea"), focus: 0.47, accent: "orange", parts: [
            { name: "boat", x: 464, y: 60.7, width: 189.3, height: 204, dx: 0, dy: 5, tilt: 2.2 },
            { name: "waves", x: -40, y: 277.3, width: 1104, height: 132.7, dx: 14, dy: 0, tilt: 0 }] },
        { id: "mountains", label: qsTr("Mountains"), focus: 0.455, accent: "amber", parts: [
            { name: "trees", x: -40, y: 262, width: 1104, height: 160, dx: 18, dy: 0, tilt: 0 }] },
        { id: "city", label: qsTr("City"), focus: 0.45, accent: "ember", parts: [
            { name: "houses", x: -40, y: 250, width: 1104, height: 170, dx: 18, dy: 0, tilt: 0 }] },
        { id: "desert", label: qsTr("Desert"), focus: 0.5, accent: "amber", parts: [
            { name: "sand", x: -40, y: 246, width: 1104, height: 176, dx: 18, dy: 0, tilt: 0 }] },
        { id: "space", label: qsTr("Space"), focus: 0.5, accent: "orange", parts: [
            { name: "ground", x: -40, y: 292, width: 1104, height: 130, dx: 14, dy: 0, tilt: 0 },
            { name: "rocket", x: 432, y: 150, width: 130, height: 150, dx: 16, dy: -13, tilt: 3 }] },
        { id: "aurora", label: qsTr("Northern lights"), focus: 0.5, accent: "teal", parts: [
            { name: "shore", x: -40, y: 250, width: 1104, height: 172, dx: 18, dy: 0, tilt: 0 }] },
        { id: "board", label: qsTr("Circuit board"), focus: 0.485, accent: "orange", parts: [
            { name: "lit", x: 0, y: 0, width: 1024, height: 410, dx: 0, dy: 0, tilt: 0, glow: true }] },
        { id: "slashes", label: qsTr("Monument"), focus: 0.5, accent: "orange", parts: [
            { name: "dune", x: -40, y: 272, width: 1104, height: 150, dx: 18, dy: 0, tilt: 0 }] },
        { id: "grid", label: qsTr("Grid"), focus: 0.45, accent: "rose", parts: [
            { name: "lines", x: 0, y: 0, width: 1024, height: 410, dx: 0, dy: 0, tilt: 0, glow: true }] },
        { id: "desk", label: qsTr("Night shift"), focus: 0.5, accent: "amber", parts: [
            { name: "cup", x: 292, y: 292, width: 84, height: 82, dx: 0, dy: 0, tilt: 0 },
            { name: "steam", x: 296, y: 246, width: 56, height: 66, dx: 0, dy: -4, tilt: 9 }] },
        { id: "lighthouse", label: qsTr("Lighthouse"), focus: 0.5, accent: "sky", bright: true, parts: [
            { name: "boat", x: 356, y: 214, width: 100, height: 100, dx: 6, dy: 4, tilt: 3 },
            { name: "waves", x: -40, y: 292, width: 1104, height: 130, dx: 14, dy: 0, tilt: 0 }] },
        { id: "balloons", label: qsTr("Balloons"), focus: 0.5, accent: "ember", bright: true, parts: [
            { name: "big", x: 520, y: 66, width: 120, height: 164, dx: 6, dy: -10, tilt: 2 },
            { name: "meadow", x: -40, y: 292, width: 1104, height: 140, dx: 14, dy: 0, tilt: 0 }] },
        { id: "plan", label: qsTr("Blueprint"), focus: 0.5, accent: "orange", bright: true, parts: [
            { name: "pencil", x: 146, y: 96, width: 220, height: 110, dx: 5, dy: 3, tilt: 4 }] },
        { id: "antenna", label: qsTr("Antenna"), focus: 0.5, accent: "teal", bright: true, parts: [
            { name: "waves", x: 430, y: -44, width: 260, height: 248, dx: 0, dy: 0, tilt: 0, glow: true },
            { name: "trees", x: -40, y: 272, width: 1104, height: 150, dx: 18, dy: 0, tilt: 0 }] }
    ]
    // Another one every day, that goes with the look.
    readonly property string daily: "daily"
    readonly property string plain: "plain"

    function calm(picture: var): url {
        return picture.id ? source(picture.id + "-calm.jpg") : "";
    }
    // How far a picture that is too wide moves to the left.
    function shift(picture: var, whole: real, room: real): real {
        return Math.max(0, Math.min(whole - room, whole * (picture.focus ?? 0.5) - room / 2));
    }
    function source(name: string): string { return "qrc:/images/" + name; }
    // Entry for what was chosen. Own pictures have `own`, no picture is empty.
    function fitting(bright: bool): var { return all.filter(s => !!s.bright === bright); }
    function find(choice: string, day: int, bright: bool): var {
        if (choice === plain)
            return {};
        if (choice.startsWith("own:"))
            return { own: choice.slice(4) };
        const today = fitting(bright);
        return all.find(s => s.id === choice) ?? (choice === daily ? today[day % today.length] : all[0]);
    }
}
