import QtQuick

// The accent fill used by switches, sliders and primary buttons: a flat accent.
// span / spanX are kept for callers written for the old gradient fill; a flat
// colour needs neither.
Rectangle {
    property bool farEnd: false
    property real span: width
    property real spanX: 0
    readonly property bool graded: false
    color: Theme.accent
}
