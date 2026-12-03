// Shared dialog presentation: a drawer that slides in from the right edge and runs
// the full height of the window, with the title on top and the actions at the foot.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: dlg
    required property Item dialogHost
    property string title: ""
    property string sub: ""
    property string glyph: ""
    property int dialogWidth: 640
    property real minimumBodyWidth: dialogWidth - 40
    readonly property real bodyWidth: Math.max(1, width - 40)
    property var actions: []
    // dialogs.js `foot`: a quiet note at the left of the button row.
    property string foot: ""
    default property alias body: bodyCol.data
    signal actionTriggered(string label)
    readonly property alias bodyViewport: bodyScroll
    readonly property Item primaryAction: {
        for (let i = 0; i < actionButtons.count; ++i) {
            const button = actionButtons.itemAt(i)
            if (button && button.primary) return button
        }
        return null
    }
    property bool instantTransition: false

    // Which dialog key shows this layer.
    property string key: ""
    readonly property bool shown: key.length > 0 && dialogHost.dialog === key
    // M17: .dlg scale .9 -> 1 and translate 0 14px -> 0 over .55s --spring inside the
    // scrim's .2s fade; closing runs the same back while the scrim fades out.
    property real motionS: 0.9
    // Slides in 48px from the right; motionS stays for the host's motionScale.
    property real motionDy: 48
    // Each time the dialog is shown, including when its Loader creates it already shown.
    // The 2.2.3 lazy dialogs are created by the open itself, so a dialogChanged /
    // shownChanged handler never saw that open: device, host and window lists were not
    // refreshed (stabilisation 2026-11-29). Open-time work hooks onOpened instead.
    signal opened()
    Component.onCompleted: {
        if (shown) Qt.callLater(dlg.opened)
        if (shown) {
            if (instantTransition) {
                motionS = 1
                motionDy = 0
                dialogHost.motionScale = 1
            } else {
                motionS = 0.9
                motionDy = 48
                enterAnim.restart()
            }
        }
    }
    onShownChanged: {
        if (shown) opened()
        if (instantTransition) {
            enterAnim.stop()
            exitAnim.stop()
            motionS = 1
            motionDy = 0
            if (shown) dialogHost.motionScale = 1
        } else if (shown) {
            motionS = 0.9
            motionDy = 48
            enterAnim.restart()
        } else {
            exitAnim.restart()
        }
    }
    onMotionSChanged: if (shown) dialogHost.motionScale = motionS
    ParallelAnimation {
        id: enterAnim
        NumberAnimation { target: dlg; property: "motionS"; to: 1; duration: Theme.d(550); easing.bezierCurve: Theme.spring }
        NumberAnimation { target: dlg; property: "motionDy"; to: 0; duration: Theme.d(550); easing.bezierCurve: Theme.spring }
    }
    ParallelAnimation {
        id: exitAnim
        NumberAnimation { target: dlg; property: "motionS"; to: 0.9; duration: Theme.d(300); easing.bezierCurve: Theme.easeOut }
        NumberAnimation { target: dlg; property: "motionDy"; to: 48; duration: Theme.d(300); easing.bezierCurve: Theme.easeOut }
    }
    opacity: shown ? 1 : 0
    visible: opacity > 0
    // A closed dialog leaves the scene. Its live bindings (capture preview, fps text)
    // kept changing while hidden and Qt redrew the window for each change, ~40 times
    // a second during capture; OBS game capture then held the UI instead of the video.
    // Keyed on shown/opacity, never on visible: an item without a parent always
    // reads invisible, so "visible ? host : null" never brought a dialog back.
    parent: (shown || opacity > 0) ? dialogHost : null
    Behavior on opacity {
        enabled: !dlg.instantTransition
        NumberAnimation { duration: Theme.d(200) }
    }
    transform: Translate { x: dlg.motionDy }
    // Cut out of the native video window (main.cpp syncVideoCovers). The flag,
    // not the objectName: each dialog below names itself for tests.
    objectName: "videoCover"
    readonly property bool videoCover: true
    property real coverRadius: 20

    // Placed by position, not anchors: the parent is null while closed.
    // A drawer on the right edge, inset 10px, the full height of the window.
    x: Math.round(dialogHost.width - width - 10)
    y: 10
    width: Math.max(1, Math.min(dialogWidth + 40, dialogHost.width - 20))
    implicitHeight: dialogHost.height - 20
    height: implicitHeight
    // Swallow presses on the panel itself so they never reach the scrim
    // below (a passive tap on a control used to close the whole dialog).
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; z: -1 }
    radius: 20
    color: Theme.dialog
    border.width: 1
    border.color: Theme.stroke2

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        RowLayout {
            id: header
            Layout.fillWidth: true
            Layout.margins: 20
            Layout.bottomMargin: 14
            spacing: 14
            Rectangle {
                implicitWidth: 44; implicitHeight: 44; radius: 14
                color: Theme.accentSoft
                VIcon { anchors.centerIn: parent; name: dlg.glyph; size: 20; color: Theme.accent }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    // Fill: without a subtitle this is the column's only child, and
                    // its natural width would cap the column and pull the close
                    // button in beside the title.
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: dlg.title
                    color: Theme.t1
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fsH2
                    font.weight: Font.DemiBold; font.variableAxes: Theme.axesDemiBold
                }
                Text {
                    Layout.fillWidth: true
                    visible: dlg.sub.length > 0
                    text: dlg.sub
                    color: Theme.t3
                    font.family: Theme.fontUi
                    font.pixelSize: 12
                    wrapMode: Text.WordWrap
                }
            }
            VButton { icon: true; iconName: "x"; ghost: true; onClicked: dialogHost.close() }
        }

        Rectangle { Layout.fillWidth: true; Layout.bottomMargin: 10; implicitHeight: 1; color: Theme.stroke }
        Flickable {
            id: bodyScroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.leftMargin: 20
            Layout.rightMargin: 20
            // Very narrow film windows still need access to fixed-width device
            // address and format controls. Keep the header and actions in view.
            contentWidth: dlg.width < 520 ? Math.max(dlg.bodyWidth, dlg.minimumBodyWidth) : dlg.bodyWidth
            contentHeight: bodyCol.implicitHeight + (contentWidth > dlg.bodyWidth ? 12 : 0)
            flickableDirection: Flickable.AutoFlickIfNeeded
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            ScrollBar.vertical: VScrollBar { }
            ScrollBar.horizontal: VScrollBar { wide: true }
            ColumnLayout {
                id: bodyCol
                // Keep the groups clear of the overlaid scroll bar.
                width: Math.max(1, bodyScroll.contentWidth - 12)
                spacing: 0
            }
        }

        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.stroke }
        RowLayout {
            id: footer
            Layout.fillWidth: true
            Layout.margins: 16
            Layout.leftMargin: 20
            Layout.rightMargin: 20
            spacing: 8
            Text {
                objectName: "dialog-foot"
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                visible: dlg.foot.length > 0
                text: dlg.foot
                color: Theme.t3
                font.family: Theme.fontUi
                font.pixelSize: 11
                elide: Text.ElideRight
            }
            Item { Layout.fillWidth: true; visible: dlg.foot.length === 0 }
            Repeater {
                id: actionButtons
                model: dlg.actions
                delegate: VButton {
                    required property var modelData
                    Layout.maximumWidth: Math.max(0, (dlg.width - 32 - Math.max(0, actionButtons.count - 1) * footer.spacing)
                        / Math.max(1, actionButtons.count))
                    text: modelData.label
                    iconName: modelData.icon || ""
                    primary: modelData.primary === true
                    enabled: modelData.enabled !== false
                    onClicked: dlg.actionTriggered(modelData.label)
                }
            }
        }
    }
}
