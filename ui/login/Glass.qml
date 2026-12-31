import QtQuick 2.15

// A pane that shows the blurred copy of the picture behind it. SDDM has no
// blur to offer, so the copy was made in advance.
Item {
    id: glass

    property string scene
    // Where the picture lies on the screen, and where this pane.
    property rect sight
    property point place
    property real zoom: 1
    onPlaceChanged: canvas.requestPaint()
    onSightChanged: canvas.requestPaint()

    // Dark enough without the picture as well.
    Rectangle { anchors.fill: parent; radius: 32; color: "#B8141312" }
    Image {
        id: calm
        visible: false
        source: glass.scene ? "scenes/" + glass.scene + "-calm.jpg" : ""
    }
    Canvas {
        id: canvas
        anchors.fill: parent
        readonly property string picture: calm.status === Image.Ready ? calm.source : ""
        onPictureChanged: if (picture !== "") loadImage(picture)
        onImageLoaded: requestPaint()
        onVisibleChanged: if (visible) requestPaint()
        onPaint: {
            const c = getContext("2d");
            c.clearRect(0, 0, width, height);
            if (picture === "" || !isImageLoaded(picture))
                return;
            const r = 32;
            c.beginPath();
            c.moveTo(r, 0);
            c.arcTo(width, 0, width, height, r);
            c.arcTo(width, height, 0, height, r);
            c.arcTo(0, height, 0, 0, r);
            c.arcTo(0, 0, width, 0, r);
            c.closePath();
            c.clip();
            const z = glass.zoom;
            c.drawImage(picture, (glass.sight.x - glass.place.x) / z, (glass.sight.y - glass.place.y) / z, glass.sight.width / z, glass.sight.height / z);
        }
    }
    Rectangle {
        anchors.fill: parent
        radius: 32
        gradient: Gradient {
            GradientStop { position: 0; color: "#8C1A1816" }
            GradientStop { position: 1; color: "#B0141312" }
        }
        border { color: "#2EFFFFFF"; width: 1 }
    }
}
