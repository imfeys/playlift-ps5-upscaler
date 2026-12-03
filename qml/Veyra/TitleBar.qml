// The top bar, right of the navigation rail: the page's name, what is running, and
// the window buttons.
//
//   Play   [● PS5 · 1080p60 HDR · 120 fps]                       [— □ ×]
//
// The bar is the window's move handle (drag empty space, double click to maximize).
// It sits above the picture, never over it, so nothing here needs to be cut out of
// the native video window.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: bar
    property string currentPage: "home"
    property bool maximized: false
    property int cornerRadius: Theme.rWindow
    // Kept for callers that still pass them; the rail owns navigation now.
    property bool controllerPanelAvailable: false
    property bool controllerPanelOpen: false
    signal requestPage(string page)
    signal requestMinimize()
    signal requestMaximize()
    signal requestClose()
    signal requestMove()
    signal requestControllerPanel()

    implicitHeight: Theme.titleBarHeight

    readonly property var pageNames: ({ home: qsTr("Home"), pro: qsTr("Play"), set: qsTr("Settings") })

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
        anchors.leftMargin: 22
        spacing: 14

        Text {
            objectName: "topbar-title"
            text: bar.pageNames[bar.currentPage] || ""
            color: Theme.t1
            font.family: Theme.fontUi
            font.pixelSize: 18
            font.weight: Font.DemiBold
        }

        // --- live status -----------------------------------------------------
        Rectangle {
            objectName: "titlebar-status"
            visible: veyra.hasSource || veyra.openingSource === true
            Layout.alignment: Qt.AlignVCenter
            Layout.maximumWidth: 420
            implicitWidth: statusRow.implicitWidth + 22
            implicitHeight: 28
            radius: 14
            color: Qt.rgba(1, 1, 1, 0.04)
            border.width: 1
            border.color: Theme.stroke
            Row {
                id: statusRow
                anchors.centerIn: parent
                spacing: 8
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 8; height: 8; radius: 4
                    color: veyra.failed ? Theme.err : (veyra.captureRecovering || veyra.openingSource === true) ? Theme.warn
                         : veyra.running ? Theme.ok : Theme.t3
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, 360)
                    elide: Text.ElideRight
                    text: (veyra.sourceKind === "ps5" ? "PS5" : qsTr("Capture card"))
                          + (veyra.sourceFormatText.length > 0 ? " · " + veyra.sourceFormatText : "")
                          + (veyra.submitFpsKnown ? " · " + veyra.submitFps.toFixed(0) + " fps" : "")
                    color: Theme.t2
                    font.family: Theme.fontUi
                    font.pixelSize: 12
                }
            }
        }

        Item { Layout.fillWidth: true }

        // --- window buttons ------------------------------------------------
        Row {
            Layout.fillHeight: true
            Layout.alignment: Qt.AlignTop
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
                    width: 48
                    height: bar.height
                    Rectangle {
                        anchors.fill: parent
                        // The close button's red reaches into the window's corner.
                        radius: wbtn.modelData.id === "close" ? bar.cornerRadius : 0
                        color: !wHover.hovered ? "transparent"
                             : wbtn.modelData.id === "close" ? "#E5484D" : Qt.rgba(1, 1, 1, 0.07)
                        Rectangle {
                            visible: wbtn.modelData.id === "close" && parent.radius > 0
                            anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                            width: parent.radius; color: parent.color
                        }
                        Rectangle {
                            visible: wbtn.modelData.id === "close" && parent.radius > 0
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
}
