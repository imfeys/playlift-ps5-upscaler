// The window's title bar: always visible outside fullscreen.
//
//   [mark] Veyra Capture   Sources  Live  Settings          [● status] [pad] [— □ ×]
//
// The bar is the window's move handle (drag empty space, double click to maximize).
// It sits above the picture, never over it, so nothing here needs to be cut out of
// the native video window.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: bar
    property string currentPage: "home"
    property bool maximized: false
    property bool controllerPanelAvailable: false
    property bool controllerPanelOpen: false
    signal requestPage(string page)
    signal requestMinimize()
    signal requestMaximize()
    signal requestClose()
    signal requestMove()
    signal requestControllerPanel()

    implicitHeight: Theme.titleBarHeight
    color: Theme.sidebar
    // Top corners follow the window radius; the bottom edge is a hairline.
    radius: Theme.rWindow
    Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: parent.radius; color: parent.color }
    Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: 1; color: Theme.stroke }

    // Empty space moves the window; a double click maximizes.
    Item {
        anchors.fill: parent
        DragHandler {
            target: null
            onActiveChanged: if (active) bar.requestMove()
        }
        TapHandler { onDoubleTapped: bar.requestMaximize() }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 14
        spacing: 0

        // --- brand ---------------------------------------------------------
        Image {
            Layout.preferredWidth: 18
            Layout.preferredHeight: 18
            source: Theme.logoImage
            sourceSize: Qt.size(36, 36)
            smooth: true
        }
        Text {
            Layout.leftMargin: 8
            Layout.rightMargin: 22
            text: "Veyra Capture"
            color: Theme.t1
            font.family: Theme.fontUi
            font.pixelSize: 13
            font.weight: Font.DemiBold
        }

        // --- navigation ----------------------------------------------------
        Repeater {
            model: [
                { id: "home", label: qsTr("Sources"), icon: "video" },
                { id: "pro", label: qsTr("Live"), icon: "sliders" },
                { id: "set", label: qsTr("Settings"), icon: "settings" }
            ]
            delegate: Item {
                id: tab
                required property var modelData
                readonly property bool active: bar.currentPage === modelData.id
                objectName: "nav-" + modelData.id
                Layout.fillHeight: true
                implicitWidth: tabRow.implicitWidth + 24
                Rectangle {
                    anchors.fill: parent
                    anchors.topMargin: 6
                    anchors.bottomMargin: 6
                    radius: Theme.rCtl
                    color: tab.active ? Qt.rgba(1, 1, 1, 0.07) : tabHover.hovered ? Qt.rgba(1, 1, 1, 0.04) : "transparent"
                    Behavior on color { ColorAnimation { duration: Theme.d(Theme.durFast) } }
                }
                Row {
                    id: tabRow
                    anchors.centerIn: parent
                    spacing: 7
                    VIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: tab.modelData.icon
                        size: 14
                        color: tab.active ? Theme.accent : Theme.t3
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: tab.modelData.label
                        color: tab.active ? Theme.t1 : Theme.t2
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fsBody
                        font.weight: tab.active ? Font.DemiBold : Font.Normal
                    }
                }
                // Active marker: a short accent line on the bar's bottom edge.
                Rectangle {
                    visible: tab.active
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    width: tabRow.implicitWidth
                    height: 2
                    radius: 1
                    color: Theme.accent
                }
                HoverHandler { id: tabHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: bar.requestPage(tab.modelData.id) }
            }
        }

        Item { Layout.fillWidth: true }

        // --- live status ---------------------------------------------------
        Rectangle {
            objectName: "titlebar-status"
            visible: veyra.hasSource || veyra.openingSource === true
            Layout.alignment: Qt.AlignVCenter
            Layout.rightMargin: 8
            Layout.maximumWidth: 360
            implicitWidth: statusRow.implicitWidth + 20
            implicitHeight: 24
            radius: 12
            color: Qt.rgba(1, 1, 1, 0.04)
            border.width: 1
            border.color: Theme.stroke
            Row {
                id: statusRow
                anchors.centerIn: parent
                spacing: 7
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 7; height: 7; radius: 3.5
                    color: veyra.failed ? Theme.err : (veyra.captureRecovering || veyra.openingSource === true) ? Theme.warn
                         : veyra.running ? Theme.ok : Theme.t3
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, 300)
                    elide: Text.ElideRight
                    text: (veyra.sourceKind === "ps5" ? "PS5" : qsTr("Capture card"))
                          + (veyra.sourceFormatText.length > 0 ? " · " + veyra.sourceFormatText : "")
                          + (veyra.submitFpsKnown ? " · " + veyra.submitFps.toFixed(0) + " fps" : "")
                    color: Theme.t2
                    font.family: Theme.fontUi
                    font.pixelSize: 11
                }
            }
        }

        // Controller panel (PS5 / Xbox control over a capture card or stream).
        Item {
            objectName: "titlebar-controller"
            visible: bar.controllerPanelAvailable
            Layout.fillHeight: true
            implicitWidth: 40
            Rectangle {
                anchors.centerIn: parent
                width: 30; height: 26; radius: Theme.rCtl
                color: bar.controllerPanelOpen ? Theme.accentSoft : padHover.hovered ? Qt.rgba(1, 1, 1, 0.06) : "transparent"
            }
            VIcon {
                anchors.centerIn: parent
                name: "gamepad"
                color: bar.controllerPanelOpen ? Theme.accent : padHover.hovered ? Theme.t1 : Theme.t2
            }
            HoverHandler { id: padHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: bar.requestControllerPanel() }
        }

        // --- window buttons ------------------------------------------------
        Repeater {
            model: [
                { id: "min", icon: "minus" },
                { id: "max", icon: bar.maximized ? "split" : "max" },
                { id: "close", icon: "x" }
            ]
            delegate: Item {
                id: wbtn
                required property var modelData
                objectName: "window-" + modelData.id
                Layout.fillHeight: true
                implicitWidth: 44
                Rectangle {
                    anchors.fill: parent
                    // The close button's red reaches into the window's corner.
                    anchors.topMargin: 0
                    radius: wbtn.modelData.id === "close" ? Theme.rWindow : 0
                    color: !wHover.hovered ? "transparent"
                         : wbtn.modelData.id === "close" ? "#D93B3B" : Qt.rgba(1, 1, 1, 0.07)
                    Rectangle {
                        visible: wbtn.modelData.id === "close"
                        anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                        width: parent.radius; color: parent.color
                    }
                    Rectangle {
                        visible: wbtn.modelData.id === "close"
                        anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                        height: parent.radius; color: parent.color
                    }
                }
                VIcon {
                    anchors.centerIn: parent
                    name: wbtn.modelData.icon
                    size: 14
                    color: wHover.hovered ? "#FFFFFF" : Theme.t2
                }
                HoverHandler { id: wHover }
                TapHandler {
                    onTapped: {
                        if (wbtn.modelData.id === "min") bar.requestMinimize()
                        else if (wbtn.modelData.id === "max") bar.requestMaximize()
                        else bar.requestClose()
                    }
                }
            }
        }
    }
}
