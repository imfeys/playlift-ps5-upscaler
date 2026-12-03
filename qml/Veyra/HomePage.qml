// Sources: the two inputs this build supports, side by side.
//
// Capture card and PS5 Remote Play both feed the same enhancement chain, so the
// page only has to answer "where does the picture come from". The last session can
// be resumed in one click.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

VPage {
    id: root
    signal requestPage(string page)
    dragStripHeight: 0

    readonly property var last: veyra.lastSource || ({})
    readonly property bool lastUsable: last.kind === "capture" || last.kind === "ps5"
    readonly property bool captureLive: veyra.hasSource && veyra.sourceKind === "capture"
    readonly property bool ps5Live: veyra.hasSource && veyra.sourceKind === "ps5"
    // The paired console lives in the PS5 profile store, not the general settings.
    readonly property string ps5Host: (veyra.ps5 && veyra.ps5.host) || veyra.remotePlayHost || ""
    Component.onCompleted: if (!veyra.hasSource && typeof veyra.ps5Load === "function") veyra.ps5Load()

    Flickable {
        id: scroll
        anchors.fill: parent
        contentHeight: content.implicitHeight + 64
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: VScrollBar { }

        ColumnLayout {
            id: content
            width: Math.min(scroll.width - 64, 860)
            x: Math.max(32, (scroll.width - width) / 2)
            y: 40
            spacing: 22

            // --- heading ----------------------------------------------------
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6
                Text {
                    text: qsTr("Choose a source")
                    color: Theme.t1
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fsH1
                    font.weight: Font.DemiBold
                }
                Text {
                    Layout.fillWidth: true
                    text: qsTr("Both inputs run through the same real-time pipeline: super resolution, NR, anti-aliasing, HDR, colour and frame generation.")
                    color: Theme.t2
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fsBody
                    wrapMode: Text.WordWrap
                }
            }

            // --- resume / now playing ---------------------------------------
            Rectangle {
                objectName: "home-resume"
                Layout.fillWidth: true
                visible: veyra.hasSource || root.lastUsable
                implicitHeight: 56
                radius: Theme.rCard
                color: Theme.card
                border.width: 1
                border.color: Theme.stroke
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 12
                    spacing: 12
                    VIcon {
                        name: veyra.hasSource ? "activity" : "clock"
                        color: veyra.hasSource ? Theme.ok : Theme.t2
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        Text {
                            text: veyra.hasSource ? qsTr("Running now") : qsTr("Pick up where you left off")
                            color: Theme.t1
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fsBody
                            font.weight: Font.DemiBold
                        }
                        Text {
                            Layout.fillWidth: true
                            text: veyra.hasSource
                                  ? (veyra.sourceTitle.length > 0 ? veyra.sourceTitle : veyra.sourceSummary)
                                  : (root.last.summary || "")
                            color: Theme.t2
                            font.family: Theme.fontUi
                            font.pixelSize: 12
                            elide: Text.ElideRight
                        }
                    }
                    VButton {
                        visible: veyra.hasSource
                        text: qsTr("Stop")
                        iconName: "power"
                        onClicked: veyra.stopPlayback()
                    }
                    VButton {
                        primary: true
                        text: veyra.hasSource ? qsTr("Open Live view") : qsTr("Resume")
                        iconName: veyra.hasSource ? "sliders" : "play"
                        onClicked: veyra.hasSource ? root.requestPage("pro") : veyra.resumeLastSource()
                    }
                }
            }

            // --- the two inputs ---------------------------------------------
            GridLayout {
                Layout.fillWidth: true
                columns: content.width >= 640 ? 2 : 1
                columnSpacing: 16
                rowSpacing: 16

                SourceCard {
                    objectName: "source-capture"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredWidth: 1
                    glyph: "video"
                    title: qsTr("Capture card")
                    description: qsTr("HDMI capture from a console, camera or second PC.")
                    live: root.captureLive
                    detail: root.captureLive ? qsTr("Live · ") + veyra.sourceFormatText
                          : veyra.hasCaptureSession ? veyra.captureSessionSummary
                          : qsTr("No device chosen yet")
                    points: [
                        qsTr("Pick device, resolution, frame rate and pixel format"),
                        qsTr("Match HDR (PQ / HLG) and range to the signal"),
                        qsTr("Optional PS5 / Xbox controller passthrough")
                    ]
                    actionText: root.captureLive ? qsTr("Capture settings") : qsTr("Set up capture card")
                    onActivated: veyra.openCaptureDialog()
                }

                SourceCard {
                    objectName: "source-ps5"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredWidth: 1
                    glyph: "gamepad"
                    title: qsTr("PS5 Remote Play")
                    description: qsTr("Stream a PS5 over your local network, no capture hardware needed.")
                    live: root.ps5Live
                    detail: root.ps5Live ? qsTr("Streaming · ") + veyra.sourceFormatText
                          : root.ps5Host.length > 0 ? qsTr("Saved console ") + root.ps5Host
                          : qsTr("No console paired yet")
                    points: [
                        qsTr("Discover the console or enter its IP"),
                        qsTr("Pair once with your Account ID and PIN"),
                        qsTr("Keyboard, mouse or controller input")
                    ]
                    actionText: root.ps5Live ? qsTr("Stream settings") : root.ps5Host.length > 0 ? qsTr("Connect") : qsTr("Pair a PS5")
                    onActivated: veyra.openPs5Dialog()
                }
            }

            // --- hints ------------------------------------------------------
            Flow {
                Layout.fillWidth: true
                spacing: 8
                Repeater {
                    model: [
                        { k: "F11", t: qsTr("fullscreen") },
                        { k: "Home", t: qsTr("quick adjust in fullscreen") },
                        { k: "Ctrl+Alt+F1", t: qsTr("controller panel") },
                        { k: veyra.shortcuts.screenshot || "", t: qsTr("screenshot") },
                        { k: veyra.shortcuts.record || "", t: qsTr("record") }
                    ].filter(h => h.k.length > 0)
                    delegate: Rectangle {
                        required property var modelData
                        implicitWidth: hintRow.implicitWidth + 16
                        implicitHeight: 26
                        radius: 13
                        color: "transparent"
                        border.width: 1
                        border.color: Theme.stroke
                        Row {
                            id: hintRow
                            anchors.centerIn: parent
                            spacing: 6
                            Text {
                                text: modelData.k
                                color: Theme.t1
                                font.family: Theme.fontMono
                                font.pixelSize: 11
                            }
                            Text {
                                text: modelData.t
                                color: Theme.t3
                                font.family: Theme.fontUi
                                font.pixelSize: 11
                            }
                        }
                    }
                }
            }
        }
    }
}
