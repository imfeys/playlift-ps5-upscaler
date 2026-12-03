import QtQuick

// The window background: one flat graphite surface with the window's small radius
// and a hairline border. No images, no gradients.
Rectangle {
    id: backdrop
    property color strokeColor: Theme.stroke
    radius: Theme.rWindow
    color: Theme.bgOuter
    border.width: 1
    border.color: strokeColor
}
