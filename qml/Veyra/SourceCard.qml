// One input on the Home page: a large picture band with the input's icon and kind,
// then what it is, its current state, what it can do and one clear action.
import QtQuick
import QtQuick.Layouts

Rectangle {
    id: card
    property string glyph: "video"
    property string badge: ""          // short kind label in the band ("HDMI", "Wi-Fi / LAN")
    property color hue: Theme.accent
    property string title: ""
    property string description: ""
    property string detail: ""
    property bool live: false          // this input is the one running now
    property string actionText: ""
    property var points: []            // short feature list
    signal activated()

    implicitWidth: 360
    implicitHeight: band.height + body.implicitHeight + 40
    radius: 20
    color: Theme.card
    border.width: card.live ? 2 : 1
    border.color: card.live ? Theme.accent : hover.hovered ? Theme.stroke2 : Theme.stroke
    clip: true
    Behavior on border.color { ColorAnimation { duration: Theme.d(Theme.durFast) } }

    HoverHandler { id: hover }
    // The whole card is the action, not only its button.
    TapHandler { gesturePolicy: TapHandler.WithinBounds; onTapped: card.activated() }

    // --- picture band -------------------------------------------------------
    Rectangle {
        id: band
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 1
        height: 132
        radius: card.radius - 1
        clip: true
        // Opaque, so the corner filler below does not show as a seam.
        color: Qt.tint(Theme.card, Qt.rgba(card.hue.r, card.hue.g, card.hue.b, hover.hovered ? 0.16 : 0.11))
        Behavior on color { ColorAnimation { duration: Theme.d(Theme.durNormal) } }
        // Square the band's lower corners.
        Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: parent.radius; color: parent.color }
        // Soft rings behind the icon.
        Repeater {
            model: 3
            delegate: Rectangle {
                required property int index
                readonly property real size: 84 + index * 56
                x: band.width - 96 - size / 2
                y: band.height / 2 - size / 2
                width: size; height: size; radius: size / 2
                color: "transparent"
                border.width: 1
                border.color: Qt.rgba(card.hue.r, card.hue.g, card.hue.b, 0.22 - index * 0.06)
            }
        }
        Rectangle {
            x: band.width - 96 - width / 2
            anchors.verticalCenter: parent.verticalCenter
            width: 68; height: 68; radius: 22
            color: Qt.rgba(card.hue.r, card.hue.g, card.hue.b, 0.22)
            scale: hover.hovered ? 1.06 : 1
            Behavior on scale { NumberAnimation { duration: Theme.d(Theme.durNormal); easing.bezierCurve: Theme.easeOut } }
            VIcon { anchors.centerIn: parent; name: card.glyph; size: 32; color: card.hue }
        }
        ColumnLayout {
            anchors.left: parent.left
            anchors.leftMargin: 22
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            Rectangle {
                visible: card.badge.length > 0
                implicitWidth: badgeText.implicitWidth + 16
                implicitHeight: 22
                radius: 11
                color: Qt.rgba(card.hue.r, card.hue.g, card.hue.b, 0.2)
                Text {
                    id: badgeText
                    anchors.centerIn: parent
                    text: card.badge
                    color: card.hue
                    font.family: Theme.fontUi
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.4
                }
            }
            Text {
                text: card.title
                color: Theme.t1
                font.family: Theme.fontUi
                font.pixelSize: 22
                font.weight: Font.DemiBold
            }
        }
    }

    // --- body -----------------------------------------------------------------
    ColumnLayout {
        id: body
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: band.bottom
        anchors.margins: 20
        spacing: 14

        Text {
            Layout.fillWidth: true
            text: card.description
            color: Theme.t2
            font.family: Theme.fontUi
            font.pixelSize: Theme.fsBody
            wrapMode: Text.WordWrap
        }

        // Current state: the saved device / console, or what it needs.
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Rectangle {
                width: 8; height: 8; radius: 4
                color: card.live ? Theme.ok : Theme.t3
            }
            Text {
                Layout.fillWidth: true
                text: card.detail
                color: card.live ? Theme.t1 : Theme.t2
                font.family: Theme.fontUi
                font.pixelSize: 12
                font.weight: Font.Medium
                elide: Text.ElideRight
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6
            visible: card.points.length > 0
            Repeater {
                model: card.points
                delegate: RowLayout {
                    required property string modelData
                    Layout.fillWidth: true
                    spacing: 9
                    Rectangle {
                        implicitWidth: 18; implicitHeight: 18; radius: 9
                        color: Qt.rgba(card.hue.r, card.hue.g, card.hue.b, 0.14)
                        VIcon { anchors.centerIn: parent; name: "check"; size: 11; color: card.hue }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: modelData
                        color: Theme.t2
                        font.family: Theme.fontUi
                        font.pixelSize: 12
                        wrapMode: Text.WordWrap
                    }
                }
            }
        }

        VButton {
            objectName: card.objectName + "-action"
            Layout.fillWidth: true
            Layout.topMargin: 4
            primary: true
            text: card.actionText
            iconName: card.live ? "sliders" : "right"
            onClicked: card.activated()
        }
    }
}
