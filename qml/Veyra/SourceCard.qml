// One input on the Sources page: an icon, what it is, its current state and one
// clear action. Flat card, hairline border, accent only on hover and the button.
import QtQuick
import QtQuick.Layouts

Rectangle {
    id: card
    property string glyph: "video"
    property string title: ""
    property string description: ""
    property string detail: ""
    property bool live: false          // this input is the one running now
    property string actionText: ""
    property var points: []            // short feature list
    signal activated()

    implicitWidth: 340
    implicitHeight: body.implicitHeight + 40
    radius: Theme.rCard
    color: hover.hovered ? Theme.card2 : Theme.card
    border.width: 1
    border.color: card.live ? Theme.accent : hover.hovered ? Theme.stroke2 : Theme.stroke
    Behavior on color { ColorAnimation { duration: Theme.d(Theme.durFast) } }
    Behavior on border.color { ColorAnimation { duration: Theme.d(Theme.durFast) } }

    HoverHandler { id: hover }

    ColumnLayout {
        id: body
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 20
        spacing: 14

        RowLayout {
            Layout.fillWidth: true
            spacing: 12
            Rectangle {
                implicitWidth: 40; implicitHeight: 40
                radius: 9
                color: Theme.accentSoft
                VIcon { anchors.centerIn: parent; name: card.glyph; size: 20; color: Theme.accent }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    text: card.title
                    color: Theme.t1
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fsH2
                    font.weight: Font.DemiBold
                }
                Text {
                    Layout.fillWidth: true
                    text: card.description
                    color: Theme.t2
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fsBody
                    wrapMode: Text.WordWrap
                }
            }
        }

        // Current state: the saved device / console, or what it needs.
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: detailRow.implicitHeight + 16
            radius: Theme.rCtl
            color: Qt.rgba(1, 1, 1, 0.03)
            border.width: 1
            border.color: Theme.stroke
            RowLayout {
                id: detailRow
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 8
                Rectangle {
                    width: 7; height: 7; radius: 3.5
                    color: card.live ? Theme.ok : Theme.t3
                }
                Text {
                    Layout.fillWidth: true
                    text: card.detail
                    color: card.live ? Theme.t1 : Theme.t2
                    font.family: Theme.fontUi
                    font.pixelSize: 12
                    elide: Text.ElideRight
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 5
            visible: card.points.length > 0
            Repeater {
                model: card.points
                delegate: RowLayout {
                    required property string modelData
                    Layout.fillWidth: true
                    spacing: 8
                    VIcon { name: "check"; size: 13; color: Theme.t3 }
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
            primary: true
            text: card.actionText
            iconName: card.live ? "sliders" : "right"
            onClicked: card.activated()
        }
    }
}
