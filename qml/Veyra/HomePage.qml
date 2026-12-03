// Home: where the picture comes from, and how PlayLift works.
//
//   Let's play.
//   [ resume / running now ]
//   [ PS5 Remote Play  ]  [ Capture card ]
//   ① Connect   ② Pick your effects   ③ Play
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
            width: Math.min(scroll.width - 64, 980)
            x: Math.max(32, (scroll.width - width) / 2)
            y: 28
            spacing: 24

            // --- greeting -----------------------------------------------------
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8
                Text {
                    objectName: "home-title"
                    text: veyra.hasSource ? qsTr("You're live.") : qsTr("Let's play.")
                    color: Theme.t1
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fsH1
                    font.weight: Font.Bold
                }
                Text {
                    Layout.fillWidth: true
                    text: qsTr("PlayLift upscales, cleans up and smooths your PS5 or capture card picture in real time.")
                    color: Theme.t2
                    font.family: Theme.fontUi
                    font.pixelSize: 14
                    wrapMode: Text.WordWrap
                }
            }

            // --- resume / running now -----------------------------------------
            Rectangle {
                objectName: "home-resume"
                Layout.fillWidth: true
                visible: veyra.hasSource || root.lastUsable
                implicitHeight: 72
                radius: 18
                color: veyra.hasSource ? Qt.rgba(Theme.ok.r, Theme.ok.g, Theme.ok.b, 0.08) : Theme.card
                border.width: 1
                border.color: veyra.hasSource ? Qt.rgba(Theme.ok.r, Theme.ok.g, Theme.ok.b, 0.35) : Theme.stroke
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 18
                    anchors.rightMargin: 14
                    spacing: 14
                    Rectangle {
                        implicitWidth: 42; implicitHeight: 42; radius: 14
                        color: veyra.hasSource ? Qt.rgba(Theme.ok.r, Theme.ok.g, Theme.ok.b, 0.16) : Qt.rgba(1, 1, 1, 0.05)
                        VIcon {
                            anchors.centerIn: parent
                            name: veyra.hasSource ? "activity" : "clock"
                            size: 18
                            color: veyra.hasSource ? Theme.ok : Theme.t2
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Text {
                            text: veyra.hasSource ? qsTr("Running now") : qsTr("Pick up where you left off")
                            color: Theme.t1
                            font.family: Theme.fontUi
                            font.pixelSize: 14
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
                        text: veyra.hasSource ? qsTr("Go to Play") : qsTr("Resume")
                        iconName: veyra.hasSource ? "right" : "play"
                        onClicked: veyra.hasSource ? root.requestPage("pro") : veyra.resumeLastSource()
                    }
                }
            }

            // --- the two inputs -----------------------------------------------
            GridLayout {
                Layout.fillWidth: true
                columns: content.width >= 680 ? 2 : 1
                columnSpacing: 18
                rowSpacing: 18

                SourceCard {
                    objectName: "source-ps5"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredWidth: 1
                    glyph: "gamepad"
                    badge: qsTr("WI-FI / LAN")
                    hue: "#7AA2FF"
                    title: qsTr("PS5 Remote Play")
                    description: qsTr("Stream your PS5 over your home network. No capture hardware needed.")
                    live: root.ps5Live
                    detail: root.ps5Live ? qsTr("Streaming · ") + veyra.sourceFormatText
                          : root.ps5Host.length > 0 ? qsTr("Saved console ") + root.ps5Host
                          : qsTr("No console paired yet")
                    points: [
                        qsTr("Finds your console, or enter its IP"),
                        qsTr("Pair once with your Account ID and PIN"),
                        qsTr("Play with keyboard, mouse or a controller")
                    ]
                    actionText: root.ps5Live ? qsTr("Stream settings") : root.ps5Host.length > 0 ? qsTr("Connect") : qsTr("Pair a PS5")
                    onActivated: veyra.openPs5Dialog()
                }

                SourceCard {
                    objectName: "source-capture"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredWidth: 1
                    glyph: "video"
                    badge: qsTr("HDMI")
                    hue: "#B4F34D"
                    title: qsTr("Capture card")
                    description: qsTr("HDMI capture from a PS5, PS4, Xbox, Switch, camera or second PC.")
                    live: root.captureLive
                    detail: root.captureLive ? qsTr("Live · ") + veyra.sourceFormatText
                          : veyra.hasCaptureSession ? veyra.captureSessionSummary
                          : qsTr("No device chosen yet")
                    points: [
                        qsTr("Pick device, resolution, frame rate and format"),
                        qsTr("Matches HDR (PQ / HLG) and range to the signal"),
                        qsTr("Optional PS5 / Xbox controller passthrough")
                    ]
                    actionText: root.captureLive ? qsTr("Capture settings") : qsTr("Set up capture card")
                    onActivated: veyra.openCaptureDialog()
                }
            }

            // --- how it works -------------------------------------------------
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 12
                Text {
                    text: qsTr("How it works")
                    color: Theme.t1
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fsH3
                    font.weight: Font.DemiBold
                }
                GridLayout {
                    Layout.fillWidth: true
                    columns: content.width >= 680 ? 3 : 1
                    columnSpacing: 12
                    rowSpacing: 12
                    Repeater {
                        model: [
                            { n: "1", icon: "cast", title: qsTr("Connect"),
                              text: qsTr("Pair your PS5 or pick your capture card above.") },
                            { n: "2", icon: "sparkles", title: qsTr("Pick your effects"),
                              text: qsTr("On Play, switch on Upscale, Denoise, HDR or Frame gen in the dock under the picture. Tap a tile for its settings.") },
                            { n: "3", icon: "max", title: qsTr("Play"),
                              text: qsTr("F11 or a double-click goes fullscreen. Press Home there to adjust effects.") }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            Layout.fillHeight: true
                            implicitHeight: stepCol.implicitHeight + 32
                            radius: 16
                            color: Theme.card
                            border.width: 1
                            border.color: Theme.stroke
                            ColumnLayout {
                                id: stepCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 16
                                spacing: 8
                                RowLayout {
                                    spacing: 10
                                    Rectangle {
                                        implicitWidth: 26; implicitHeight: 26; radius: 13
                                        color: Theme.accent
                                        Text {
                                            anchors.centerIn: parent
                                            text: modelData.n
                                            color: Theme.accentInk
                                            font.family: Theme.fontUi
                                            font.pixelSize: 13
                                            font.weight: Font.Bold
                                        }
                                    }
                                    Text {
                                        text: modelData.title
                                        color: Theme.t1
                                        font.family: Theme.fontUi
                                        font.pixelSize: 14
                                        font.weight: Font.DemiBold
                                    }
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.text
                                    color: Theme.t2
                                    font.family: Theme.fontUi
                                    font.pixelSize: 12
                                    wrapMode: Text.WordWrap
                                }
                            }
                        }
                    }
                }
            }

            // --- shortcuts ------------------------------------------------------
            Flow {
                Layout.fillWidth: true
                spacing: 8
                Repeater {
                    model: [
                        { k: "F11", t: qsTr("fullscreen") },
                        { k: "Home", t: qsTr("effects in fullscreen") },
                        { k: "Ctrl+Alt+F1", t: qsTr("controller panel") },
                        { k: veyra.shortcuts.screenshot || "", t: qsTr("screenshot") },
                        { k: veyra.shortcuts.record || "", t: qsTr("record") }
                    ].filter(h => h.k.length > 0)
                    delegate: Rectangle {
                        required property var modelData
                        implicitWidth: hintRow.implicitWidth + 18
                        implicitHeight: 28
                        radius: 14
                        color: "transparent"
                        border.width: 1
                        border.color: Theme.stroke
                        Row {
                            id: hintRow
                            anchors.centerIn: parent
                            spacing: 7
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
