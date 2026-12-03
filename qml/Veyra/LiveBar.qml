// The fullscreen control pill for a live source (capture card or PS5).
//
//   [● Capture card · 2160p60 HDR]  [pause] [audio] [volume]  [shot] [rec] [adjust] [pad] [lock] [exit]
//
// FullscreenBar.qml hosts it in its own small window above the native video.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: bar
    signal requestDialog(string key)
    signal requestFullscreen()
    signal requestLock()
    signal requestQuickPanel()
    property bool controllerPanelAvailable: false
    property bool controllerPanelOpen: false
    signal requestControllerPanel()
    property real menuBottomLimit: -1

    // The host window's contract.
    readonly property bool menuOpen: audioMenu.visible
    readonly property bool hovered: barHover.hovered
    readonly property bool editing: volumeSlider.editing
    readonly property bool interacting: volumeSlider.pressed || editing
    readonly property bool seekPreviewOpen: false
    function finishEditing() { volumeSlider.closeEditor(true) }

    HoverHandler { id: barHover }
    implicitHeight: 56
    radius: 14
    color: Theme.shade(16, 17, 21, 0.92)
    border.width: 1
    border.color: Theme.stroke2

    component BarIcon: Item {
        id: bi
        property string glyph: ""
        property string tip: ""
        property bool on: false
        property color onColor: Theme.accent
        signal tapped()
        implicitWidth: 34; implicitHeight: 34
        Rectangle {
            anchors.fill: parent
            radius: Theme.rCtl
            color: bi.on ? Qt.rgba(bi.onColor.r, bi.onColor.g, bi.onColor.b, 0.16)
                 : biHover.hovered ? Qt.rgba(1, 1, 1, 0.07) : "transparent"
        }
        VIcon {
            anchors.centerIn: parent
            name: bi.glyph
            color: bi.on ? bi.onColor : biHover.hovered ? Theme.t1 : Theme.t2
        }
        HoverHandler { id: biHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { gesturePolicy: TapHandler.WithinBounds; onTapped: bi.tapped() }
        ToolTip.visible: biHover.hovered && tip.length > 0
        ToolTip.delay: 400
        ToolTip.text: tip
    }
    component Divider: Rectangle { implicitWidth: 1; implicitHeight: 20; color: Theme.stroke2 }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 10
        spacing: 6

        // --- source ---------------------------------------------------------
        Rectangle {
            width: 8; height: 8; radius: 4
            color: veyra.failed ? Theme.err : veyra.captureRecovering ? Theme.warn : veyra.running ? Theme.ok : Theme.t3
        }
        ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 60
            Layout.leftMargin: 4
            spacing: 0
            Text {
                Layout.fillWidth: true
                text: veyra.sourceKind === "ps5" ? qsTr("PS5 Remote Play") : qsTr("Capture card")
                color: Theme.t1
                font.family: Theme.fontUi
                font.pixelSize: 13
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            Text {
                Layout.fillWidth: true
                text: [veyra.sourceFormatText,
                       veyra.submitFpsKnown ? veyra.submitFps.toFixed(0) + " fps" : "",
                       veyra.fgEnabled ? "FG " + veyra.fgMultiplier + "X" : ""].filter(s => s.length > 0).join(" · ")
                color: Theme.t3
                font.family: Theme.fontUi
                font.pixelSize: 11
                elide: Text.ElideRight
            }
        }

        Divider {}

        // --- picture & sound -------------------------------------------------
        BarIcon {
            objectName: "live-pause"
            glyph: veyra.paused ? "play" : "pause"
            tip: veyra.paused ? qsTr("Resume preview") : qsTr("Freeze preview (the session keeps running)")
            onTapped: veyra.togglePlayPause()
        }
        BarIcon {
            id: audioButton
            objectName: "live-audio"
            glyph: "vol"
            tip: audioMenu.buttonLabel
            on: audioMenu.monitorOff
            onColor: Theme.warn
            onTapped: audioMenu.openAt(audioButton, "up")
        }
        VSlider {
            id: volumeSlider
            objectName: "live-volume"
            visible: bar.width >= 720
            Layout.preferredWidth: 72
            from: 0; to: veyra.maximumVolume; value: veyra.volume; inputScale: 100
            defaultValue: 1
            valueFromModel: true
            fullKnobHitArea: true
            onMoved: moved => veyra.volume = moved
        }

        Divider {}

        // --- capture ---------------------------------------------------------
        BarIcon {
            objectName: "live-screenshot"
            glyph: "camera"
            tip: qsTr("Screenshot")
            onTapped: veyra.takeScreenshot()
        }
        BarIcon {
            objectName: "live-record"
            glyph: "activity"
            tip: veyra.recording ? qsTr("Stop recording") : qsTr("Record")
            on: veyra.recording
            onColor: Theme.err
            onTapped: veyra.toggleRecording("fullscreen-bar")
        }
        BarIcon {
            objectName: "live-quick-adjust"
            glyph: "sliders"
            tip: qsTr("Effects panel (Home)")
            onTapped: bar.requestQuickPanel()
        }
        BarIcon {
            objectName: "live-controller"
            visible: bar.controllerPanelAvailable
            glyph: "gamepad"
            tip: qsTr("Controller panel")
            on: bar.controllerPanelOpen
            onTapped: bar.requestControllerPanel()
        }

        Divider {}

        BarIcon {
            objectName: "live-lock"
            glyph: "key"
            tip: qsTr("Lock controls (%1)").arg(veyra.shortcuts.lock || "Ctrl+L")
            onTapped: bar.requestLock()
        }
        BarIcon {
            objectName: "live-exit-fullscreen"
            glyph: "split"
            tip: qsTr("Exit fullscreen (Esc)")
            onTapped: bar.requestFullscreen()
        }
    }

    PlayerAudioMenu {
        id: audioMenu
        objectName: "live-audio-menu"
        backend: veyra
        aboveLimit: bar.menuBottomLimit
        onSettingsRequested: bar.requestDialog("audio")
    }
}
