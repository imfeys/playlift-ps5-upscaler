// The fullscreen control pill, in its own small top-level window.
//
// In fullscreen the native D3D12 video window covers the main window's scene, so
// controls drawn there would be hidden. This window is owned by the main window
// (always above it, never above other applications) and is hidden outright when
// the controls hide, so it composes nothing over the video.
//
// The window is taller than the pill so the audio menu can open upwards inside it;
// the pointer only reaches the pill (or the open menu) because the rest is masked.
import QtQuick
import QtQuick.Window

Window {
    id: win
    objectName: "fullscreenBar"
    required property Window owner
    property bool shown: false
    signal requestDialog(string key)
    signal requestFullscreen()
    signal requestLock()
    signal requestQuickPanel()
    property int rightInset: 0
    property bool controllerPanelAvailable: false
    property bool controllerPanelOpen: false
    signal requestControllerPanel()
    signal activity()
    readonly property bool hovered: bar.hovered
    readonly property bool menuOpen: bar.menuOpen
    readonly property bool editing: bar.editing
    readonly property bool interacting: bar.interacting

    transientParent: owner
    flags: Qt.Tool | Qt.FramelessWindowHint
    // Ordinary clicks hand activation back to the owner; typing keeps it here.
    onActiveChanged: {
        if (!active && editing) bar.finishEditing()
        else if (active && !interacting) Qt.callLater(function() {
            if (win.active && !win.interacting) owner.requestActivate()
        })
    }
    onInteractingChanged: if (!interacting && active) Qt.callLater(function() {
        if (win.active && !win.interacting) owner.requestActivate()
    })
    onShownChanged: if (!shown && editing) bar.finishEditing()
    color: "transparent"

    readonly property int menuRoom: 440
    readonly property int pillHeight: 56
    readonly property int workspaceWidth: owner.width - rightInset
    width: Math.min(900, Math.max(560, workspaceWidth - 48))
    height: pillHeight + menuRoom
    x: {
        const cx = owner.x + Math.round((workspaceWidth - width) / 2)
        const s = owner.screen
        return s ? Math.max(s.virtualX, Math.min(cx, s.virtualX + s.width - width)) : cx
    }
    y: owner.y + owner.height - height - 24

    property real fade: shown ? 1 : 0
    Behavior on fade { NumberAnimation { duration: Theme.d(Theme.durNormal) } }
    visible: shown || fade > 0.01
    onVisibleChanged: veyra.logUi("ui-fullscreen", "control window visible=" + visible)

    // Hover tips open above the pill; keep a band above it in the region while hovered.
    readonly property int tipRoom: 56
    readonly property rect hitRect: menuOpen ? Qt.rect(0, 0, width, height)
                                             : bar.hovered ? Qt.rect(0, menuRoom - tipRoom, width, pillHeight + tipRoom)
                                             : Qt.rect(0, menuRoom, width, pillHeight)
    onHitRectChanged: veyra.setWindowMask(win, hitRect)
    Component.onCompleted: veyra.setWindowMask(win, hitRect)

    LiveBar {
        id: bar
        x: 0
        y: win.menuRoom
        width: win.width
        height: win.pillHeight
        menuBottomLimit: win.menuRoom - 16
        opacity: win.fade
        transform: Translate { y: (1 - win.fade) * 16 }
        controllerPanelAvailable: win.controllerPanelAvailable
        controllerPanelOpen: win.controllerPanelOpen
        onRequestDialog: k => win.requestDialog(k)
        onRequestFullscreen: win.requestFullscreen()
        onRequestLock: win.requestLock()
        onRequestQuickPanel: win.requestQuickPanel()
        onRequestControllerPanel: win.requestControllerPanel()
        HoverHandler {
            property point last: Qt.point(-1, -1)
            onPointChanged: {
                const p = point.scenePosition
                if (Math.abs(p.x - last.x) < 1 && Math.abs(p.y - last.y) < 1) return
                last = p
                win.activity()
            }
        }
    }
}
