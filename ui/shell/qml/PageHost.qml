import QtQuick
import PiDeck

// Holds the pages. Each one is built once and stays, so coming back is
// instant and nothing the user had started gets lost.
Item {
    id: host

    // Name of a page and its file.
    property var sources: ({})
    // Decides in which direction a change moves.
    property var order: []
    property string route
    // Space above and left of every page but the start page, which reaches
    // behind everything.
    property real headerHeight: 0
    property real side: 0
    // Something else needs every frame right now.
    property bool still: false

    property Item front: null
    readonly property Item page: front?.item ?? null
    // One page still goes and the next one comes.
    readonly property bool moving: change.running || grow.running
    signal arrived

    function loaderOf(name: string): Item {
        for (let i = 0; i < loaders.count; ++i) {
            if (loaders.itemAt(i).modelData === name)
                return loaders.itemAt(i);
        }
        return null;
    }
    // The tile a page grows out of and shrinks back into, in the coordinates of
    // the host. Set right before the route changes.
    property rect origin
    // Pages that came out of a tile, and where it was.
    property var origins: ({})

    function show(name: string): void {
        const next = loaderOf(name);
        if (!next || next === front)
            return;
        change.complete();
        grow.complete();
        const last = front;
        // A copy, the property itself is a reference.
        const tile = origin.width > 0 ? Qt.rect(origin.x, origin.y, origin.width, origin.height) : null;
        origin = Qt.rect(0, 0, 0, 0);
        // On the way back it is the page that is left which has a tile.
        const home = !tile && last ? origins[last.modelData] : undefined;
        const back = home !== undefined && home.from === name;
        if (tile && last)
            origins[name] = { from: last.modelData, tile: tile };
        next.asynchronous = false;
        next.wanted = true;
        front = next;
        if (last && Theme.lively && (tile || back)) {
            const inner = back ? last : next, outer = back ? next : last;
            outer.x = outer.rest;
            inner.x = inner.rest;
            outer.scale = 1;
            // Only visible items can take the focus.
            next.opacity = 0.01;
            grow.begin(back ? home.tile : tile, inner, outer, back);
        } else if (last && Theme.motion) {
            const way = order.indexOf(next.modelData) > order.indexOf(last.modelData) ? 1 : -1;
            leaveFade.target = leaveMove.target = last;
            enterFade.target = enterMove.target = next;
            // The picture of the start page does not move.
            enterMove.to = next.rest;
            enterMove.from = next.whole ? next.rest : next.rest + way * 44;
            leaveMove.to = last.whole ? last.rest : last.rest - way * 30;
            next.x = enterMove.from;
            // Only visible items can take the focus.
            next.opacity = 0.01;
            change.start();
            if (Theme.lively)
                raise(next.item);
        } else {
            if (last)
                last.opacity = 0;
            next.x = next.rest;
            next.opacity = 1;
        }
        arrived();
    }

    // The cards of a page come up one after the other, in the order somebody
    // reads them.
    Component {
        id: lift
        Translate {
            id: rise
            property int delay: 0
            property Item card
            y: 34
            readonly property var way: SequentialAnimation {
                running: true
                PauseAnimation { duration: rise.delay }
                NumberAnimation { target: rise; property: "y"; to: 0; duration: 1.4 * Theme.slow; easing.type: Easing.OutBack; easing.overshoot: 1.1 }
                ScriptAction {
                    script: {
                        if (rise.card)
                            Navigator.dress(rise.card, null);
                        rise.destroy();
                    }
                }
            }
        }
    }
    function raise(page: Item): void {
        const cards = [];
        // Columns and rows are not cards, but what is in them.
        const look = (item, x, y, depth) => {
            for (let i = 0; i < item.children.length; ++i) {
                const child = item.children[i];
                // A picture behind everything stays where it is.
                if (child.ground || !child.visible || child.opacity === 0 || child.width < 40 || child.height < 24)
                    continue;
                const whole = child.width > page.width * 0.98 && child.height > page.height * 0.6;
                if (depth > 0 && (whole || child instanceof Row || child instanceof Column || child instanceof Grid || child instanceof Flow))
                    look(child, x + child.x, y + child.y, depth - 1);
                else if (!whole && child.transform.length === 0)
                    cards.push({ item: child, x: x + child.x, y: y + child.y });
            }
        };
        look(page, 0, 0, 3);
        cards.sort((a, b) => Math.round((a.y - b.y) / 40) || a.x - b.x);
        cards.slice(0, 16).forEach((card, i) => {
            const rise = lift.createObject(host, { delay: 28 * i, card: card.item });
            Navigator.dress(card.item, rise);
        });
    }

    onRouteChanged: show(route)
    Component.onCompleted: show(route)

    Repeater {
        id: loaders
        model: Object.keys(host.sources)
        Loader {
            id: loader
            required property string modelData
            property bool wanted: false
            active: wanted
            source: host.sources[modelData]
            readonly property bool whole: modelData === "start"
            readonly property real rest: whole ? 0 : host.side
            x: rest
            y: whole ? 0 : host.headerHeight
            width: host.width - rest
            height: host.height - y
            opacity: 0
            visible: opacity > 0
            enabled: host.front === loader
            onLoaded: item.shown = Qt.binding(() => host.front === loader)
        }
    }

    // A pane that is a tile at one end and as large as a page at the other.
    Rectangle {
        id: pane
        property rect tile
        property real grown: 0
        readonly property rect page: Qt.rect(host.side + Theme.margin, host.headerHeight + Theme.top, host.width - host.side - 2 * Theme.margin, host.height - host.headerHeight - Theme.top - Theme.bottom)
        x: tile.x + (page.x - tile.x) * grown
        y: tile.y + (page.y - tile.y) * grown
        width: tile.width + (page.width - tile.width) * grown
        height: tile.height + (page.height - tile.height) * grown
        radius: Theme.radius
        color: Theme.pane
        visible: grow.running
        // Dissolves in the page, and on the way back in the tile.
        opacity: (1 - Math.max(0, (grown - 0.55) / 0.45)) * (grow.back ? Math.min(1, grown / 0.3) : 1)
    }
    SequentialAnimation {
        id: grow
        property Item inner
        property Item outer
        property bool back: false
        function begin(tile: rect, inner: Item, outer: Item, back: bool): void {
            grow.inner = inner;
            grow.outer = outer;
            grow.back = back;
            pane.tile = tile;
            pane.grown = back ? 1 : 0;
            inner.transformOrigin = Item.TopLeft;
            start();
        }
        ParallelAnimation {
            NumberAnimation { target: pane; property: "grown"; to: grow.back ? 0 : 1; duration: Theme.slow * 0.9; easing.type: Easing.OutCubic }
            NumberAnimation { target: grow.outer; property: "opacity"; to: grow.back ? 1 : 0; duration: Theme.normal; easing.type: Easing.OutQuad }
            SequentialAnimation {
                PauseAnimation { duration: grow.back ? 0 : Theme.quick * 0.7 }
                NumberAnimation { target: grow.inner; property: "opacity"; to: grow.back ? 0 : 1; duration: grow.back ? Theme.quick : Theme.normal; easing.type: Easing.OutQuad }
            }
        }
    }

    ParallelAnimation {
        id: change
        NumberAnimation { id: leaveFade; property: "opacity"; to: 0; duration: Theme.quick; easing.type: Easing.OutQuad }
        NumberAnimation { id: leaveMove; property: "x"; duration: Theme.normal; easing.type: Easing.OutCubic }
        SequentialAnimation {
            PauseAnimation { duration: Theme.quick / 3 }
            ParallelAnimation {
                NumberAnimation { id: enterFade; property: "opacity"; to: 1; duration: Theme.normal; easing.type: Easing.OutQuad }
                NumberAnimation { id: enterMove; property: "x"; duration: Theme.normal * 1.3; easing.type: Easing.OutCubic }
            }
        }
    }

    // Builds the other pages while nothing else happens, a bit per frame.
    Timer {
        id: builder
        property bool done: false
        interval: 700
        running: !done && !host.still
        repeat: true
        onTriggered: {
            for (let i = 0; i < loaders.count; ++i) {
                const loader = loaders.itemAt(i);
                if (!loader.wanted) {
                    loader.asynchronous = true;
                    loader.wanted = true;
                    return;
                }
            }
            builder.done = true;
        }
    }
}
