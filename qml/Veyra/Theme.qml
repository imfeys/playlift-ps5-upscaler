// Design tokens for PlayLift.
//
// PlayLift "midnight": deep navy surfaces, soft rounded cards, one bright accent
// (lime by default) and no gradients, glows or backdrop art. Everything else in the interface
// reads its colours, radii, type and motion from here, so this file is the design.
//
// Compatibility: older components still ask for paletteName / dusk / shade() /
// accentGradient / backdropImage. Those names stay, but always resolve to the flat
// graphite values, so no component can bring the old sunset look back.
pragma Singleton
import QtQuick

QtObject {
    // --- palette (kept for old bindings; there is only one) --------------------
    property string paletteName: "midnight"
    readonly property bool dusk: false
    // Veyra 2.2.3 components also ask for a light palette and a neutral tint.
    readonly property bool light: false
    function tint(a) { return Qt.rgba(1, 1, 1, a) }

    // --- surfaces ---------------------------------------------------------------
    readonly property color bgOuter: "#0B0F19"     // window
    readonly property color bgMid: "#0E1320"
    readonly property color bgInner: "#111726"
    readonly property color sidebar: "#080B13"     // navigation rail / top bar
    readonly property color card: "#121A2A"
    readonly property color card2: "#182236"
    readonly property color card3: "#212D45"
    readonly property color popover: "#1A2438"
    readonly property color dialog: "#101727"
    readonly property color stroke: Qt.rgba(0.6, 0.72, 1, 0.08)
    readonly property color stroke2: Qt.rgba(0.6, 0.72, 1, 0.14)
    readonly property color videoBlack: "#000000"
    // Old components spell out dark neutrals; they come back unchanged.
    function shade(r, g, b, a) {
        return Qt.rgba(r / 255, g / 255, b / 255, a === undefined ? 1 : a)
    }

    // --- text -------------------------------------------------------------------
    readonly property color t1: "#EEF2FA"
    readonly property color t2: Qt.rgba(0.88, 0.91, 0.97, 0.70)
    readonly property color t3: Qt.rgba(0.80, 0.85, 0.95, 0.46)

    // --- accent -------------------------------------------------------------------
    // Settings -> Appearance -> Accent. "orange" is the old default key and maps to amber.
    property string accentName: "lime"
    // True when the accent was picked but the runtime could not save it.
    property bool accentSession: false
    readonly property var accents: ({
        "lime":   { c: "#B4F34D", ink: "#0E1A00" },
        "blue":   { c: "#4C8DFF", ink: "#FFFFFF" },
        "teal":   { c: "#2EC4A6", ink: "#03201B" },
        "violet": { c: "#8E7CFF", ink: "#FFFFFF" },
        "amber":  { c: "#F2A93B", ink: "#1E1302" },
        "orange": { c: "#F2A93B", ink: "#1E1302" },
        "white":  { c: "#ECEDF0", ink: "#0D0E11" }
    })
    readonly property var accentSpec: accents[accentName] || accents["lime"]
    readonly property bool accentWhite: accentName === "white"
    readonly property color accent: accentSpec.c
    readonly property color accentInk: accentSpec.ink
    readonly property color accentSoft: Qt.rgba(accent.r, accent.g, accent.b, 0.14)
    readonly property color accentGlow: Qt.rgba(accent.r, accent.g, accent.b, 0.30)
    // Flat accent everywhere: no gradient fills.
    readonly property bool accentGradient: false
    readonly property color accentFrom: accent
    readonly property color accentTo: accent
    readonly property color accentFar: accent

    // --- backdrop / logo (flat; no artwork) -------------------------------------
    property int backdropLevel: 0
    readonly property string backdropImage: ""
    readonly property string logoImage: "logo-mark.svg"

    // --- state ----------------------------------------------------------------
    readonly property color ok: "#3FCF8E"
    readonly property color okGlow: Qt.rgba(0.247, 0.812, 0.557, 0.16)
    readonly property color warn: "#F5C84B"
    readonly property color warnGlow: Qt.rgba(0.961, 0.784, 0.294, 0.16)
    readonly property color err: "#FF5D5D"
    readonly property color errGlow: Qt.rgba(1, 0.365, 0.365, 0.16)
    readonly property color exp: "#A99BFF"
    readonly property color expSoft: Qt.rgba(0.663, 0.608, 1.0, 0.14)

    // Controller face-button colours (diagram and key reference).
    readonly property color padCross: "#6F9BE8"
    readonly property color padCircle: "#E86A6F"
    readonly property color padTriangle: "#4CC6A0"
    readonly property color padSquare: "#D58BD1"
    readonly property color padA: "#5CBF6A"
    readonly property color padB: "#E35B50"
    readonly property color padX: "#4C8DE6"
    readonly property color padY: "#E9C341"

    // --- geometry ---------------------------------------------------------------
    // The video surface is never rounded: rounding would crop the picture.
    readonly property int rWindow: 12
    readonly property int rCard: 16
    readonly property int rCtl: 10
    readonly property int titleBarHeight: 48
    readonly property int railWidth: 84

    // --- motion -----------------------------------------------------------------
    // Short and calm. easing.bezierCurve takes whole cubic segments of six numbers
    // ending at (1, 1); keep every curve at 10 segments or fewer (Qt 6.8.3 crashes
    // destroying an 11+ segment spline).
    property bool reduced: false
    function d(ms) { return reduced ? 0 : ms }
    readonly property int durFast: 120
    readonly property int durNormal: 200
    readonly property int durSlow: 320
    // A gentle ease-out used where the old design had springs (no overshoot).
    readonly property var spring: [0.2, 0.9, 0.25, 1.0, 1.0, 1.0]
    readonly property var springSoft: [0.25, 0.8, 0.3, 1.0, 1.0, 1.0]
    readonly property var easeOut: [0.2, 0.8, 0.2, 1.0, 1.0, 1.0]

    // --- type -------------------------------------------------------------------
    // Segoe UI for Latin scripts; each CJK language gets its Windows UI font.
    readonly property string fontUi: Qt.uiLanguage === "ja" ? "Yu Gothic UI"
                                   : Qt.uiLanguage === "ko" ? "Malgun Gothic"
                                   : Qt.uiLanguage === "zh-TW" ? "Microsoft JhengHei UI"
                                   : (Qt.uiLanguage === "zh" || Qt.uiLanguage === "zh-CN") ? "Microsoft YaHei UI"
                                   : "Segoe UI"
    readonly property var axesDemiBold: ({ "wght": 600 })
    readonly property var axesMedium: ({ "wght": 500 })
    readonly property string fontMono: "Consolas"
    readonly property real fsEyebrow: 11
    readonly property real fsSmall: 12
    readonly property real fsBody: 13
    readonly property real fsH3: 15
    readonly property real fsH2: 18
    readonly property real fsH1: 30

    // --- component metrics --------------------------------------------------------
    readonly property int ctlHeight: 34
    readonly property int rowMinHeight: 40
    readonly property int switchWidth: 38
    readonly property int switchHeight: 22
    readonly property int switchKnob: 16
    readonly property int sliderKnob: 12
    readonly property int tagHeight: 20
    readonly property int dialogWidth: 640
    readonly property int popoverMinWidth: 220
}
