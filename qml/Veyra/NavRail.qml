// The navigation rail down the left edge of the window.
//
//   [logo]
//   Home      (the sources and what is running)
//   Play      (the picture and its effects; a dot while a source runs)
//   Settings
//   ...
//   Controller (when a controller panel can be used)
//
// Empty rail space moves the window, like the top bar.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: rail
    property string currentPage: "home"
    property bool controllerPanelAvailable: false
    property bool controllerPanelOpen: false
    property int cornerRadius: Theme.rWindow
    signal requestPage(string page)
    signal requestControllerPanel()
    signal requestMove()

    implicitWidth: Theme.railWidth
    color: Theme.sidebar
    radius: cornerRadius
    // Only the window-side corners are round; the edge against the pages is square.
    Rectangle {
        anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: parent.bottom
        width: parent.radius; color: parent.color
    }
    Rectangle {
        anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: parent.bottom
        width: 1; color: Theme.stroke
    }

    Item {
        anchors.fill: parent
        DragHandler { target: null; onActiveChanged: if (active) rail.requestMove() }
    }

    component RailButton: Item {
        id: rb
        property string glyph: ""
        property string label: ""
        property bool active: false
        property bool live: false
        signal tapped()
        Layout.fillWidth: true
        implicitWidth: Theme.railWidth
        implicitHeight: 66
        Rectangle {
            anchors.centerIn: parent
            width: 66; height: 58; radius: 16
            color: rb.active ? Theme.accentSoft : rbHover.hovered ? Qt.rgba(1, 1, 1, 0.05) : "transparent"
            Behavior on color { ColorAnimation { duration: Theme.d(Theme.durFast) } }
        }
        Rectangle {
            visible: rb.active
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 3; height: 26; radius: 2
            color: Theme.accent
        }
        Column {
            anchors.centerIn: parent
            spacing: 5
            VIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                name: rb.glyph
                size: 20
                color: rb.active ? Theme.accent : rbHover.hovered ? Theme.t1 : Theme.t2
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: rb.label
                color: rb.active ? Theme.t1 : Theme.t2
                font.family: Theme.fontUi
                font.pixelSize: 11
                font.weight: rb.active ? Font.DemiBold : Font.Medium
            }
        }
        // A running source: a green dot on the Play button.
        Rectangle {
            visible: rb.live
            x: parent.width / 2 + 9; y: 11
            width: 10; height: 10; radius: 5
            color: Theme.ok
            border.width: 2
            border.color: Theme.sidebar
        }
        HoverHandler { id: rbHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { gesturePolicy: TapHandler.WithinBounds; onTapped: rb.tapped() }
        ToolTip.visible: rbHover.hovered && rb.live
        ToolTip.delay: 500
        ToolTip.text: qsTr("A source is running")
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: 14
        anchors.bottomMargin: 12
        spacing: 4

        Image {
            objectName: "rail-logo"
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: 40
            Layout.preferredHeight: 40
            source: Theme.logoImage
            sourceSize: Qt.size(80, 80)
            smooth: true
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: rail.requestPage("home") }
        }
        Item { Layout.preferredHeight: 18 }

        RailButton {
            objectName: "nav-home"
            glyph: "home"
            label: qsTr("Home")
            active: rail.currentPage === "home"
            onTapped: rail.requestPage("home")
        }
        RailButton {
            objectName: "nav-pro"
            glyph: "play"
            label: qsTr("Play")
            active: rail.currentPage === "pro"
            live: veyra.hasSource
            onTapped: rail.requestPage("pro")
        }
        RailButton {
            objectName: "nav-set"
            glyph: "settings"
            label: qsTr("Settings")
            active: rail.currentPage === "set"
            onTapped: rail.requestPage("set")
        }

        Item { Layout.fillHeight: true }

        RailButton {
            objectName: "nav-controller"
            visible: rail.controllerPanelAvailable
            glyph: "gamepad"
            label: qsTr("Controller")
            active: rail.controllerPanelOpen
            onTapped: rail.requestControllerPanel()
        }
    }
}
