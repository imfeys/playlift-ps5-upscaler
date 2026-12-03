// PlayLift: the application shell.
//
//   * a frameless window with a permanent title bar (TitleBar.qml);
//   * three pages: Sources ("home"), Live ("pro") and Settings ("set");
//   * fullscreen shows the picture alone, with a control pill in its own window
//     (FullscreenBar.qml) and the effects panel on Home.
//
// The video is not in this scene graph. It is the native D3D12 child window that
// apps/veyra-qml/main.cpp places over the item named "videoHost"; Qt never
// composites it. Anything drawn over the picture must be cut out of that window
// (objectName "videoCover").
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Window {
    id: root
    width: 1280
    height: 800
    minimumWidth: 880
    minimumHeight: 540
    visible: !test.portableUpdateProbe
    // The software scene graph cannot draw a transparent frameless window well;
    // keep it opaque there.
    color: typeof vySoftwareUi !== "undefined" && vySoftwareUi ? Theme.bgOuter : "transparent"
    flags: Qt.Window | Qt.FramelessWindowHint
    title: "PlayLift"

    // --- pages --------------------------------------------------------------
    property string page: "home"
    // Bridge and old settings can still name pages this build no longer has.
    function goPageTarget(p) {
        if (p === "min" || p === "node" || p === "exp" || p === "pro") return "pro"
        if (p === "set") return "set"
        return "home"
    }
    function goPage(p) { page = goPageTarget(p) }

    readonly property var test: typeof vyTest !== "undefined" ? vyTest : ({})
    readonly property bool maximized: visibility === Window.Maximized
    readonly property bool fullscreen: visibility === Window.FullScreen
    readonly property int controllerInset: controllerPanel.rightInset
    readonly property int videoAreaWidth: Math.max(0, width - controllerInset)
    readonly property int pagesTop: fullscreen ? 0 : Theme.titleBarHeight
    // The navigation rail takes the left edge outside fullscreen.
    readonly property int pagesLeft: fullscreen ? 0 : Theme.railWidth
    onPagesLeftChanged: Qt.callLater(videoHost.syncRect)
    onControllerInsetChanged: Qt.callLater(videoHost.syncRect)

    function toggleMaximized() {
        if (fullRestorePending) return
        if (fullscreen) { toggleFullscreen(); return }
        visibility = maximized ? Window.Windowed : Window.Maximized
        veyra.logUi("ui-window", "maximized=" + (visibility === Window.Maximized))
    }

    Binding { target: Theme; property: "reduced"; value: veyra.reducedMotion || root.test.reducedMotion === true }
    // Accent: the saved choice; an older runtime only stores orange / white, so a newer
    // colour picked there lives for the session (SettingsPage sets Theme.accentName).
    Binding {
        target: Theme; property: "accentName"
        value: veyra.preferences.accent === "orange" ? "amber" : (veyra.preferences.accent || "lime")
        when: !Theme.accentSession
    }

    onWidthChanged: videoHost.syncRect()
    onHeightChanged: videoHost.syncRect()
    onMaximizedChanged: videoHost.syncRect()
    onPageChanged: {
        if (veyra.currentPage !== page) veyra.currentPage = page
        if (quickPanel && !instantPage) {
            quickReturnPage = ""
            if (page !== "pro") quickPanel = false
        }
        const prev = shownPage
        if (prev === page) return
        leavingPage = Theme.reduced || prev === "" || instantPage ? "" : prev
        if (leavingPage !== "") { leaveAnim.restart(); showTimer.restart() }
        else showPage(false)
    }
    // The page on screen and the one fading out.
    property string shownPage: "home"
    readonly property var pageItems: [homePage, proPage, settingsPage]
    property string leavingPage: ""
    function showPage(animated) {
        shownPage = page
        if (animated) for (const p of root.pageItems) if (p.pageId === page) p.enter()
        // The video rect follows the page and must be settled before the engine
        // opens anything (it samples the client size once).
        videoHost.syncRect()
    }
    Timer { id: showTimer; interval: 90; onTriggered: root.showPage(true) }
    property real leaveT: 0
    NumberAnimation {
        id: leaveAnim
        target: root; property: "leaveT"; from: 0; to: 1
        duration: 140; easing.bezierCurve: Theme.easeOut
        onFinished: root.leavingPage = ""
    }

    // --- background and title bar -------------------------------------------
    VBackdrop {
        anchors.fill: parent
        visible: !root.fullscreen
        radius: root.maximized ? 0 : Theme.rWindow
    }
    Rectangle {
        anchors.fill: parent
        visible: root.fullscreen
        color: Theme.videoBlack
    }

    NavRail {
        id: navRail
        visible: !root.fullscreen
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: Theme.railWidth
        cornerRadius: root.maximized ? 0 : Theme.rWindow
        z: 40
        currentPage: root.page
        controllerPanelAvailable: root.controllerEntryAvailable
        controllerPanelOpen: controllerPanel.opened
        onRequestPage: p => root.goPage(p)
        onRequestMove: if (!root.fullscreen) root.startSystemMove()
        onRequestControllerPanel: root.toggleControllerPanel()
    }
    TitleBar {
        id: titleBar
        visible: !root.fullscreen
        x: Theme.railWidth
        anchors.top: parent.top
        width: parent.width - Theme.railWidth
        height: Theme.titleBarHeight
        cornerRadius: root.maximized ? 0 : Theme.rWindow
        z: 40
        currentPage: root.page
        maximized: root.maximized
        onRequestMinimize: root.showMinimized()
        onRequestMaximize: root.toggleMaximized()
        onRequestClose: root.close()
        onRequestMove: if (!root.fullscreen) root.startSystemMove()
    }

    // The one host item for the native video window; main.cpp finds it by name.
    Item {
        id: videoHost
        objectName: "videoHost"
        visible: false
        function syncRect() {
            const r = root.videoRect()
            x = r.x; y = r.y; width = r.width; height = r.height
        }
    }
    // Where the picture sits, computed from the layout's own numbers rather than a
    // laid-out child (a child reports 0x0 on the frame a source opens).
    function videoRect() {
        if (fullscreen && page !== "home" && page !== "set")
            return { x: 0, y: 0, width: videoAreaWidth, height: height }
        if (page === "pro") {
            const v = proPage.videoViewport
            return { x: v.x + pagesLeft, y: v.y + pagesTop, width: v.width, height: v.height }
        }
        return { x: 0, y: 0, width: 0, height: 0 }
    }

    // Pages live for the whole session; only the visible one owns the picture.
    Item {
        id: pages
        x: root.pagesLeft
        y: root.pagesTop
        width: parent.width - root.pagesLeft - root.controllerInset
        height: parent.height - root.pagesTop
        // In fullscreen the picture covers the page; only the quick panel shows.
        visible: !root.fullscreen || root.page === "home" || root.page === "set" || root.quickPanelShown
        HomePage {
            id: homePage
            pageId: "home"
            home: pages
            onRequestPage: p => root.goPage(p)
        }
        ProPage {
            id: proPage
            pageId: "pro"
            dragStripHeight: 0
            home: pages
            overlay: root.quickPanelShown && root.page === "pro"
            onVideoViewportChanged: if (root.page === "pro" && !root.fullscreen) videoHost.syncRect()
            onRequestFullscreen: root.toggleFullscreen()
            onRequestPage: p => root.goPage(p)
            onRequestDialog: key => dialogs.open(key)
            controllerPanelAvailable: root.controllerEntryAvailable
            controllerPanelOpen: controllerPanel.opened
            onRequestControllerPanel: root.toggleControllerPanel()
            onRequestGuide: dialogs.openCaptureGuide()
            onRequestDiagnostics: perfDialog.open()
            onRequestNrTuning: (idx, tab) => nrTuningWindow.openLayer(idx, tab)
            onRequestSettingsSection: sec => {
                settingsPage.section = sec
                root.goPage("set")
            }
        }
        SettingsPage {
            id: settingsPage
            pageId: "set"
            dragStripHeight: 0
            home: pages
            fullscreenDisplays: root.fullscreenDisplays
            onRequestPage: p => {
                if (p === "perf-diagnostics") perfDialog.open()
                else if (p === "update" || p === "xbox") dialogs.open(p)
                else root.goPage(p)
            }
        }
    }

    // Dialogs sit above the pages.
    DialogHost {
        id: dialogs
        anchors.fill: parent
        anchors.rightMargin: root.controllerInset
        controllerPanel: controllerPanel
        // A source started from a dialog: show the picture.
        onStartPs5: if (root.page === "home") root.goPage("pro")
        onStartXbox: if (root.page !== "pro") root.goPage("pro")
    }

    // Frameless window: the system resizes from 6px borders and 12px corners.
    Repeater {
        model: [
            { e: Qt.LeftEdge, c: Qt.SizeHorCursor }, { e: Qt.RightEdge, c: Qt.SizeHorCursor },
            { e: Qt.TopEdge, c: Qt.SizeVerCursor }, { e: Qt.BottomEdge, c: Qt.SizeVerCursor },
            { e: Qt.LeftEdge | Qt.TopEdge, c: Qt.SizeFDiagCursor }, { e: Qt.RightEdge | Qt.BottomEdge, c: Qt.SizeFDiagCursor },
            { e: Qt.RightEdge | Qt.TopEdge, c: Qt.SizeBDiagCursor }, { e: Qt.LeftEdge | Qt.BottomEdge, c: Qt.SizeBDiagCursor }
        ]
        delegate: MouseArea {
            required property var modelData
            readonly property bool l: (modelData.e & Qt.LeftEdge) !== 0
            readonly property bool r: (modelData.e & Qt.RightEdge) !== 0
            readonly property bool t: (modelData.e & Qt.TopEdge) !== 0
            readonly property bool b: (modelData.e & Qt.BottomEdge) !== 0
            readonly property bool corner: (l || r) && (t || b)
            objectName: "window-resize-" + modelData.e
            z: 130
            enabled: !root.fullscreen && !root.maximized
            visible: enabled
            width: corner ? 12 : (l || r) ? 6 : root.width - 24
            height: corner ? 12 : (t || b) ? 6 : root.height - 24
            x: l ? 0 : r ? root.width - width : 12
            y: t ? 0 : b ? root.height - height : 12
            cursorShape: modelData.c
            onPressed: root.startSystemResize(modelData.e)
        }
    }

    // --- fullscreen -----------------------------------------------------------
    property bool fullTarget: false
    property int fullRestoreVisibility: Window.Windowed
    property bool fullRestorePending: false
    property var fullscreenPlacement: null
    readonly property var fullscreenDisplays: Qt.application.screens.length > 0 ? veyra.fullscreenDisplays() : []
    onFullscreenDisplaysChanged: Qt.callLater(checkFullscreenDisplay)
    function checkFullscreenDisplay() {
        const placement = fullscreenPlacement
        if (placement && !fullscreenDisplays.some(display => display.id === placement.target)) {
            restoreFullscreenWindow(true)
            toast.show(qsTr("全屏显示器已断开，已恢复窗口。"), true)
        }
    }
    property bool fullLocked: false
    // Fullscreen quick-adjust: the Live page's effects panel over the left of the picture.
    property bool quickPanel: false
    property string quickReturnPage: ""
    property bool instantPage: false
    readonly property bool quickPanelShown: fullscreen && quickPanel && page === "pro" && !fullLocked
    function switchPageInstantly(p) { instantPage = true; page = p; instantPage = false }
    function toggleQuickPanel() {
        if (quickPanel) { closeQuickPanel(); return }
        if (page !== "pro") { quickReturnPage = page; switchPageInstantly("pro") }
        quickPanel = true
    }
    function closeQuickPanel() {
        quickPanel = false
        if (quickReturnPage !== "") { const p = quickReturnPage; quickReturnPage = ""; switchPageInstantly(p) }
    }
    onQuickPanelShownChanged: veyra.logUi("ui-fullscreen", "quick panel shown=" + quickPanelShown)
    FullscreenTimingPanel {
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 16
        width: Math.min(330, Math.max(180, parent.width - 424))
        maximumHeight: Math.max(120, root.height - 90)
        visible: root.quickPanelShown && veyra.hasSource
        onCloseRequested: root.closeQuickPanel()
        z: 75
    }
    onFullscreenChanged: {
        veyra.setPresentationFullscreen(fullscreen)
        fullTarget = fullscreen
        if (!fullscreen) {
            fullLocked = false
            closeQuickPanel()
        }
        fullControls = true
        fullHide.restart()
        videoHost.syncRect()
    }
    function restoreFullscreenWindow(disconnected) {
        const previous = fullscreenPlacement
        const reposition = previous !== null && (previous.moved || disconnected)
        fullscreenPlacement = null
        fullRestorePending = reposition || fullRestoreVisibility === Window.Maximized
        fullTarget = false
        visibility = reposition ? Window.Windowed : fullRestoreVisibility
        Qt.callLater(function() {
            if (reposition) {
                veyra.placeFullscreenWindow(root, previous.origin, previous.rect)
                root.visibility = root.fullRestoreVisibility
                videoHost.syncRect()
            }
            root.fullRestorePending = false
        })
        veyra.logUi("ui-fullscreen", "enabled=" + fullscreen)
    }
    function enterFullscreenOnDisplay(origin, target) {
        fullscreenPlacement = null
        let moved = false
        if (target) {
            const rect = Qt.rect(x, y, width, height)
            moved = origin !== target && veyra.placeFullscreenWindow(root, target, Qt.rect(0, 0, 0, 0))
            if (origin === target || moved)
                fullscreenPlacement = {origin: origin, target: target, rect: rect, moved: moved}
        }
        visibility = Window.FullScreen
        fullRestorePending = false
        if (moved) Qt.callLater(videoHost.syncRect)
        veyra.logUi("ui-fullscreen", "enabled=" + fullscreen)
    }
    function toggleFullscreen() {
        if (fullRestorePending) return
        if (!fullscreen && veyra.fullscreenMemorySafe === false) {
            toast.show(qsTr("本次播放检测到全屏显存持续增长，请使用窗口播放；重新打开片源后可再次测试全屏。"), true)
            veyra.logUi("ui-fullscreen", "blocked after sustained video-memory growth")
            return
        }
        fullLocked = false
        if (fullscreen) { restoreFullscreenWindow(false); return }
        // Fullscreen always shows the Live picture.
        if (page !== "pro") page = "pro"
        fullRestoreVisibility = maximized ? Window.Maximized : Window.Windowed
        fullTarget = true
        const preference = veyra.preferences.fullscreenDisplay || ""
        const target = fullscreenDisplays.some(display => display.id === preference) ? preference : ""
        const origin = target ? veyra.fullscreenDisplayId(root) : ""
        if (target && origin !== target && maximized) {
            fullRestorePending = true
            visibility = Window.Windowed
            Qt.callLater(function() { root.enterFullscreenOnDisplay(origin, target) })
        } else {
            enterFullscreenOnDisplay(origin, target)
        }
    }

    // Fullscreen controls: any pointer movement shows the pill; 1.6 s without
    // movement hides it and the cursor, unless the pointer rests on it or a menu is
    // open. Ctrl+L locks it away.
    property bool fullControls: true
    readonly property bool fullscreenCursorHidden: fullscreen && (!fullControls || fullLocked)
        && !quickPanelShown && dialogs.dialog === ""
    function pointerActivity() {
        if (!fullscreen || fullLocked || root.test.fullBar === "hidden") return
        if (!fullControls) { fullControls = true; veyra.logUi("ui-fullscreen", "controls shown by pointer") }
        fullHide.restart()
    }
    Timer {
        id: fullHide
        interval: 1600
        onTriggered: {
            if (!root.fullscreen || !root.fullControls) return
            if (fullBar.hovered || fullBar.menuOpen || fullBar.interacting || root.test.fullBar === "shown") { restart(); return }
            root.fullControls = false
            veyra.logUi("ui-fullscreen", "controls hidden; video only")
        }
    }
    HoverHandler {
        cursorShape: root.fullscreenCursorHidden ? Qt.BlankCursor : Qt.ArrowCursor
        property point last: Qt.point(-1, -1)
        onPointChanged: {
            const p = point.scenePosition
            if (Math.abs(p.x - last.x) < 1 && Math.abs(p.y - last.y) < 1) return
            last = p
            root.pointerActivity()
        }
    }

    // NR protection regions and effect-exclusion masks are drawn on the picture.
    MouseArea {
        id: maskInput
        objectName: "mask-edit-input"
        x: videoHost.x; y: videoHost.y; width: videoHost.width; height: videoHost.height
        z: 80
        visible: veyra.hasSource && videoHost.width > 0 && videoHost.height > 0
                 && (veyra.protectionDrawShape.length > 0 || veyra.exclusionOverlayVisible)
        enabled: visible && dialogs.dialog === ""
        preventStealing: true
        cursorShape: veyra.protectionDrawShape.length > 0 ? Qt.CrossCursor : pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        property point start
        property bool drawing: false
        property bool moving: false
        onPressed: mouse => {
            const p = mapToItem(null, mouse.x, mouse.y)
            if (root.overVideoCover(p) || (root.quickPanelShown && proPage.overlayContains(p.x - root.pagesLeft, p.y - root.pagesTop))) { mouse.accepted = false; return }
            start = Qt.point(mouse.x / width, mouse.y / height)
            drawing = veyra.protectionDrawShape.length > 0
            moving = !drawing && veyra.beginExclusionMove(start.x, start.y)
            if (!drawing && !moving) mouse.accepted = false
        }
        onPositionChanged: mouse => {
            if (!pressed) return
            if (drawing) veyra.updateProtectionDraw(start.x, start.y, mouse.x / width, mouse.y / height)
            else if (moving) veyra.updateExclusionMove(mouse.x / width, mouse.y / height)
        }
        onReleased: mouse => {
            if (drawing) veyra.commitProtectionDraw(start.x, start.y, mouse.x / width, mouse.y / height)
            else if (moving) { veyra.updateExclusionMove(mouse.x / width, mouse.y / height); veyra.endExclusionMove(true) }
            drawing = false; moving = false
        }
        onCanceled: { veyra.endExclusionMove(false); if (drawing) veyra.beginProtectionDraw(""); drawing = false; moving = false }
        Shortcut {
            sequence: "Escape"
            enabled: maskInput.moving
            onActivated: { veyra.endExclusionMove(false); maskInput.moving = false }
        }
    }

    // Windowed: a left-button drag on the picture moves the window (Veyra 2.2.3).
    Item {
        id: pictureMoveZone
        x: videoHost.x
        y: videoHost.y
        width: videoHost.width
        height: videoHost.height
        visible: width > 0 && height > 0
        DragHandler {
            objectName: "picture-move-drag"
            target: null
            enabled: !root.fullscreen && !root.maximized && !root.fullLocked
                     && dialogs.dialog === "" && !root.ps5InputLocked
                     && root.page === "pro"
                     && veyra.protectionDrawShape.length === 0 && !veyra.exclusionOverlayVisible
                     && veyra.compareMode !== 2 && Math.abs((veyra.viewZoom || 1.0) - 1.0) < 0.005
            acceptedButtons: Qt.LeftButton
            dragThreshold: 6
            grabPermissions: PointerHandler.TakeOverForbidden
            onActiveChanged: {
                if (!active || root.fullscreen || root.maximized) return
                const pressPt = pictureMoveZone.mapToItem(null, centroid.pressPosition.x, centroid.pressPosition.y)
                if (root.overVideoCover(pressPt) || !root.pictureContains(pressPt)) return
                pictureTap.pressOnPicture = false
                root.startSystemMove()
            }
        }
    }

    function pictureContains(p) {
        return p.x >= videoHost.x && p.y >= videoHost.y && p.x <= videoHost.x + videoHost.width
            && p.y <= videoHost.y + videoHost.height
    }
    // Anything floating over the picture is cut out of the video window; a click on
    // it belongs to it, never to the picture.
    function overVideoCover(scenePoint) {
        const visit = item => {
            if (!item || !item.visible || item.opacity <= 0) return false
            if (!item.passiveVideoCover && (item.objectName === "videoCover" || item.videoCover === true)) {
                const q = item.mapFromItem(null, scenePoint.x, scenePoint.y)
                if (q.x >= 0 && q.y >= 0 && q.x <= item.width && q.y <= item.height) return true
            }
            for (let i = 0; i < item.children.length; ++i) if (visit(item.children[i])) return true
            return false
        }
        return visit(root.contentItem.parent ? root.contentItem.parent : root.contentItem)
    }
    // A double click on the picture toggles fullscreen (live sources ignore single
    // clicks: a click to focus the window mid-game must not freeze the preview).
    TapHandler {
        id: pictureTap
        enabled: !root.fullLocked
        property bool pressOnCover: false
        property bool pressOnPicture: false
        onPressedChanged: if (pressed) {
            pressOnCover = root.overVideoCover(point.scenePosition)
            pressOnPicture = root.pictureContains(point.scenePosition)
        }
        onDoubleTapped: (eventPoint, button) => {
            const p = eventPoint.position
            if (pressOnCover || !pressOnPicture) return
            if (root.fullscreen) {
                if (root.quickPanelShown && proPage.overlayContains(p.x, p.y)) return
                root.toggleFullscreen()
                return
            }
            if (root.page !== "pro") return
            if (dialogs.dialog !== "" || !veyra.hasSource) return
            if (veyra.protectionDrawShape.length > 0 || veyra.exclusionOverlayVisible || veyra.compareMode === 2) return
            root.toggleFullscreen()
        }
    }

    // --- console input (PS5 stream, or a console behind the capture card) --------
    readonly property bool ps5InputLocked: !!veyra.ps5Input &&
        (veyra.ps5Input.ps5Captured || veyra.ps5Input.xboxCaptured || veyra.ps5Input.previewing)
    readonly property bool ps5KeyboardReady: !!veyra.ps5Input && veyra.ps5Input.ps5KeyboardEnabled &&
        ((veyra.ps5.active === true && veyra.ps5.viewOnly !== true) ||
         (veyra.ps5Control.state === "connected" && veyra.isCapture))
    readonly property bool xboxMappingSource: veyra.sourceKind === "xbox" ||
        (veyra.sourceKind === "capture" && veyra.xboxControl?.state === "connected")
    readonly property bool xboxKeyboardReady: xboxMappingSource && veyra.ps5Input?.xboxKeyboardEnabled === true &&
        (veyra.sourceKind === "xbox" ? veyra.xbox?.state?.stream?.state === "streaming" && veyra.xbox.state.gamepad !== false
            : veyra.xboxControl?.state === "connected")
    readonly property bool controllerEntryAvailable: !!veyra.ps5Input
        && (veyra.ps5Control?.available === true || veyra.xboxControl?.available === true)
        && ["ps5", "xbox", "capture"].indexOf(veyra.sourceKind) >= 0
        && !root.ps5InputLocked
    function controllerOptions() {
        if (dialogs.dialog === "ps5") return {platform: "ps5", captureOnly: false}
        if (dialogs.dialog === "xbox") return {platform: "xbox", captureOnly: dialogs.xboxHostPicker}
        const xbox = veyra.sourceKind === "xbox" || veyra.xboxControl?.state === "connected"
            || (veyra.xboxControl?.enabled === true && veyra.ps5Control?.enabled !== true)
        return {platform: xbox ? "xbox" : "ps5",
            captureOnly: veyra.sourceKind !== "ps5" && veyra.sourceKind !== "xbox"}
    }
    function toggleControllerPanel() { controllerPanel.toggle(root.controllerOptions()) }
    onXboxMappingSourceChanged: if (dialogs.dialog === "" && !controllerPanel.opened)
        veyra.ps5Input?.selectPlatform(xboxMappingSource)
    readonly property bool consoleKeymapOnVideo: veyra.hasSource && root.page === "pro" &&
        (root.ps5KeyboardReady || root.xboxKeyboardReady || root.ps5InputLocked)
    Binding {
        target: veyra.ps5Input
        property: "quickReferenceEnabled"
        value: root.consoleKeymapOnVideo && dialogs.dialog === ""
        when: !!veyra.ps5Input
    }
    Binding {
        target: veyra.ps5Input
        property: "quickReferenceOpen"
        value: consoleKeymap.referenceOpen && !consoleKeymap.suppressed
        when: !!veyra.ps5Input
    }
    // A click on the picture hands keyboard and mouse to the console.
    TapHandler {
        enabled: (root.ps5KeyboardReady || root.xboxKeyboardReady) && !root.ps5InputLocked && dialogs.dialog === ""
        onTapped: eventPoint => {
            if (root.page !== "pro") return
            if (root.overVideoCover(eventPoint.scenePosition) || !root.pictureContains(eventPoint.scenePosition)) return
            if (veyra.protectionDrawShape.length > 0 || veyra.exclusionOverlayVisible) return
            if (root.xboxKeyboardReady) veyra.xboxCaptureKeyboard()
            else veyra.ps5CaptureKeyboard()
        }
    }
    ConsoleKeymapOverlay {
        id: consoleKeymap
        x: root.pagesLeft
        y: root.pagesTop
        width: parent.width - root.pagesLeft - root.controllerInset
        height: parent.height - root.pagesTop
        z: 92
        input: veyra.ps5Input
        xbox: root.xboxMappingSource
        active: root.consoleKeymapOnVideo
        locked: root.ps5InputLocked
        suppressed: dialogs.dialog !== ""
        onEditRequested: dialogs.openPs5Mapping(root.xboxMappingSource, "bindings", consoleKeymap.showDriving)
    }
    Connections {
        target: veyra.ps5Input
        function onApplicationHotkeyRequested(chord) {
            if (chord === "Ctrl+Alt+M" && veyra.perfDiagnostics && veyra.perfDiagnostics.state === "recording") veyra.perfDiagnostics.mark()
            if (chord === veyra.shortcuts.screenshot) veyra.takeScreenshot()
            if (chord === veyra.shortcuts.record) veyra.toggleRecording("shortcut")
            if (chord === veyra.shortcuts.replay) veyra.saveReplay("shortcut")
            if (chord === veyra.shortcuts.fullscreenStats && root.fullscreen && dialogs.dialog === "")
                veyra.setPreference("fullscreenFrameStats", !veyra.preferences.fullscreenFrameStats)
        }
    }
    // Stream statistics on and off.
    Shortcut {
        sequence: "Ctrl+Alt+Shift+S"
        enabled: veyra.ps5VideoActive || (veyra.xbox && veyra.xbox.state.streaming === true)
        onActivated: veyra.moonlightStatsVisible = !veyra.moonlightStatsVisible
    }
    Shortcut {
        sequence: "Ctrl+Alt+F1"
        enabled: !!veyra.ps5Input && !root.ps5InputLocked
        onActivated: root.toggleControllerPanel()
    }

    ControllerPanelWindow {
        id: controllerPanel
        owner: root
        bridge: veyra
        onCaptureSettingsRequested: dialogs.open("capture")
        onCaptureFocusRequested: {
            if (dialogs.dialog !== "") dialogs.close()
            root.requestActivate()
        }
        onStreamStarted: {
            if (dialogs.dialog === "ps5" || dialogs.dialog === "xbox") dialogs.close()
            if (root.page !== "pro") root.goPage("pro")
        }
        onStartKeyboardRequested: xbox => {
            consoleCaptureStart.xbox = xbox
            consoleCaptureStart.attempts = 0
            consoleCaptureStart.restart()
        }
        onOpenedChanged: if (!opened && !root.ps5InputLocked)
            veyra.ps5Input?.selectPlatform(root.xboxMappingSource)
    }
    // Windows hands focus back to the player after a click in a native tool window;
    // the bridge still verifies foreground ownership before capturing input.
    Timer {
        id: consoleCaptureStart
        interval: 20
        repeat: true
        property bool xbox: false
        property int attempts: 0
        onTriggered: {
            if (!controllerPanel.opened || !controllerPanel.connected || controllerPanel.xbox !== xbox) {
                stop()
                return
            }
            const grabbed = xbox ? veyra.xboxCaptureKeyboard() : veyra.ps5CaptureKeyboard()
            if (grabbed) stop()
            else if (++attempts >= 10) {
                stop()
                toast.show(qsTr("点击画面开始键鼠控制"), false)
            }
        }
    }

    StreamHud {
        id: streamHud
        x: root.pagesLeft + 16
        y: root.fullscreen ? 16 : root.pagesTop + 60
        z: 90
    }

    NrTuningWindow {
        id: nrTuningWindow
        owner: root
        pinned: veyra.preferences.nrStudioPinned === true
        savedWidth: Number(veyra.preferences.nrStudioWidth || 1060)
        savedHeight: Number(veyra.preferences.nrStudioHeight || 740)
        onPinnedToggled: on => veyra.setPreference("nrStudioPinned", on)
        onSizeSaved: (w, h) => {
            veyra.setPreference("nrStudioWidth", w)
            veyra.setPreference("nrStudioHeight", h)
        }
    }
    FullscreenBar {
        id: fullBar
        owner: root
        rightInset: root.controllerInset
        controllerPanelAvailable: root.controllerEntryAvailable
        controllerPanelOpen: controllerPanel.opened
        onRequestControllerPanel: Qt.callLater(root.toggleControllerPanel)
        shown: root.fullscreen && !root.ps5InputLocked && veyra.hasSource && root.fullControls && !root.fullLocked
        onRequestDialog: k => dialogs.open(k)
        onRequestFullscreen: root.toggleFullscreen()
        onRequestLock: root.toggleLock()
        onRequestQuickPanel: root.toggleQuickPanel()
        onActivity: root.pointerActivity()
    }
    function toggleLock() {
        fullLocked = !fullLocked
        if (!fullLocked) { fullControls = true; fullHide.restart() }
        toast.show(fullLocked ? qsTr("Controls locked · %1 to unlock, Esc to leave fullscreen").arg(veyra.shortcuts.lock || "Ctrl+L")
                              : qsTr("Controls unlocked"), false)
        veyra.logUi("ui-fullscreen", "locked=" + fullLocked)
    }

    // --- keyboard -------------------------------------------------------------
    // Text fields keep their own keys. The hold-to-compare key is handled by the
    // bridge's event filter because it needs the release too.
    Shortcut { sequence: veyra.shortcuts.playPause; onActivated: veyra.togglePlayPause() }
    Shortcut { sequence: veyra.shortcuts.fullscreen; onActivated: root.toggleFullscreen() }
    Shortcut {
        sequence: veyra.shortcuts.fullscreenStats
        enabled: root.fullscreen && dialogs.dialog === ""
        onActivated: veyra.setPreference("fullscreenFrameStats", !veyra.preferences.fullscreenFrameStats)
    }
    Shortcut { sequence: veyra.shortcuts.screenshot; onActivated: veyra.takeScreenshot() }
    Shortcut { sequence: veyra.shortcuts.record; autoRepeat: false; onActivated: veyra.toggleRecording("shortcut") }
    Shortcut { sequence: veyra.shortcuts.replay; autoRepeat: false; onActivated: veyra.saveReplay("shortcut") }
    // The old "switch mode" key now toggles the Live view's focus mode.
    Shortcut {
        sequence: veyra.shortcuts.toggleMode
        enabled: dialogs.dialog === "" && !root.fullscreen
        onActivated: {
            if (root.page !== "pro") root.goPage("pro")
            else proPage.setFocusMode(!proPage.focusMode)
        }
    }
    Shortcut { sequences: ["F11", "Alt+Return", "Alt+Enter"]; onActivated: root.toggleFullscreen() }
    Shortcut {
        sequence: "Esc"
        enabled: root.fullscreen && !maskInput.moving && !dialogs.captureGuideOpen
        onActivated: {
            if (root.quickPanelShown && veyra.protectionDrawShape.length > 0) veyra.beginProtectionDraw("")
            else root.toggleFullscreen()
        }
    }
    Shortcut {
        sequence: "Home"
        enabled: root.fullscreen && !root.fullLocked && dialogs.dialog === ""
        onActivated: root.toggleQuickPanel()
    }
    Shortcut { sequence: veyra.shortcuts.volumeUp || ""; enabled: !dialogs.captureGuideOpen && dialogs.dialog === ""; onActivated: veyra.volume = Math.min(veyra.maximumVolume, veyra.volume + 0.05) }
    Shortcut { sequence: veyra.shortcuts.volumeDown || ""; enabled: !dialogs.captureGuideOpen && dialogs.dialog === ""; onActivated: veyra.volume = Math.max(0, veyra.volume - 0.05) }
    Shortcut { sequence: veyra.shortcuts.mute || ""; enabled: dialogs.dialog === ""; onActivated: veyra.muted = !veyra.muted }
    Shortcut { sequence: veyra.shortcuts.rotateVideo || ""; autoRepeat: false; enabled: dialogs.dialog === ""; onActivated: veyra.rotatePictureClockwise() }
    Shortcut { sequence: veyra.shortcuts.seekBack || ""; enabled: dialogs.dialog === ""; onActivated: veyra.seekBy(-5) }
    Shortcut { sequence: veyra.shortcuts.seekForward || ""; enabled: dialogs.dialog === ""; onActivated: veyra.seekBy(5) }
    Shortcut { sequence: veyra.shortcuts.lock; enabled: root.fullscreen; onActivated: root.toggleLock() }
    Shortcut { sequence: "Ctrl+1"; onActivated: root.goPage("home") }
    Shortcut { sequence: "Ctrl+2"; onActivated: root.goPage("pro") }
    Shortcut { sequence: "Ctrl+,"; onActivated: root.goPage("set") }

    // --- notices ----------------------------------------------------------------
    UpdateBanner {
        id: updateBanner
        z: 35
        anchors.top: parent.top
        anchors.topMargin: root.pagesTop + 12
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(500, root.width - 32)
        onOpenRequested: {
            settingsPage.section = "about"
            root.goPage("set")
        }
    }
    Connections {
        target: veyra.updates
        function onUpdateAvailable(version) { updateBanner.show(version) }
    }
    // Toasts: a refused edit, a saved screenshot, a failed open. Over the picture,
    // so cut out of the video window.
    Rectangle {
        id: toast
        z: 30
        property string message: ""
        property bool isError: false
        property bool isWarning: false
        property bool on: false
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: root.pagesTop + 12
        objectName: "videoCover"
        property real coverRadius: 8
        width: Math.min(toastRow.implicitWidth + 28, root.width - 48)
        height: toastText.implicitHeight + 16
        radius: 8
        color: Theme.popover
        border.width: 1
        border.color: toast.isError ? Qt.rgba(1, 0.365, 0.365, 0.5) : toast.isWarning ? Qt.rgba(0.961, 0.784, 0.294, 0.5) : Theme.stroke2
        opacity: on ? 1 : 0
        visible: opacity > 0.01
        transform: Translate { y: toast.on ? 0 : -6
            Behavior on y { NumberAnimation { duration: Theme.d(Theme.durNormal); easing.bezierCurve: Theme.easeOut } } }
        Behavior on opacity { NumberAnimation { duration: Theme.d(Theme.durFast) } }
        function show(message, error, warning = false) {
            toast.message = message
            toast.isError = error
            toast.isWarning = warning
            toast.on = true
            toastTimer.restart()
        }
        Timer { id: toastTimer; interval: toast.isWarning ? 6500 : 2600; onTriggered: toast.on = false }
        Row {
            id: toastRow
            anchors.centerIn: parent
            spacing: 8
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 7; height: 7; radius: 3.5
                color: toast.isError ? Theme.err : toast.isWarning ? Theme.warn : Theme.ok
            }
            Text {
                id: toastText
                width: Math.min(implicitWidth, root.width - 90)
                text: toast.message
                color: Theme.t1
                font.family: Theme.fontUi
                font.pixelSize: 12
                wrapMode: Text.WordWrap
            }
        }
    }

    // Performance diagnostics (Settings -> About): a timer pill while it records.
    PerfDiagnosticsDialog { id: perfDialog }
    Rectangle {
        id: perfPill
        objectName: "videoCover"
        property real coverRadius: 8
        readonly property var diag: veyra.perfDiagnostics
        readonly property bool recording: diag && diag.state === "recording"
        readonly property bool finished: diag && (diag.state === "analyzing" || diag.state === "done")
        z: 31
        visible: recording || finished
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: root.pagesTop + 12
        anchors.rightMargin: 16
        width: perfPillRow.implicitWidth + 20
        height: perfPillRow.implicitHeight + 12
        radius: 8
        color: Theme.popover
        border.width: 1
        border.color: recording ? Qt.rgba(1, 0.365, 0.42, 0.55) : Theme.stroke2
        function clock(seconds) {
            const s = Math.max(0, Math.floor(seconds))
            return String(Math.floor(s / 60)).padStart(2, "0") + ":" + String(s % 60).padStart(2, "0")
        }
        Row {
            id: perfPillRow
            anchors.centerIn: parent
            spacing: 8
            Rectangle { width: 8; height: 8; radius: 4; anchors.verticalCenter: parent.verticalCenter
                        color: perfPill.recording ? Theme.err : Theme.ok; visible: perfPill.recording || perfPill.diag.state === "done" }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.t1; font.family: Theme.fontUi; font.pixelSize: 12
                text: !perfPill.diag ? ""
                      : perfPill.recording ? qsTr("诊断记录中 %1 / %2 · Ctrl+Alt+M 标记").arg(perfPill.clock(perfPill.diag.elapsedSeconds)).arg(perfPill.clock(perfPill.diag.durationSeconds))
                      : perfPill.diag.state === "analyzing" ? qsTr("诊断：正在分析…")
                      : qsTr("诊断完成 · 查看结果")
            }
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: perfDialog.open()
        }
    }
    Shortcut {
        sequence: "Ctrl+Alt+M"
        context: Qt.ApplicationShortcut
        enabled: veyra.perfDiagnostics && veyra.perfDiagnostics.state === "recording"
        onActivated: veyra.perfDiagnostics.mark()
    }
    Connections {
        target: veyra.perfDiagnostics
        function onMarked(number) { if (!veyra.perfDiagnostics.quiet) toast.show(qsTr("已标记 #%1").arg(number), false) }
        function onFinished(ok) {
            if (veyra.perfDiagnostics.quiet) return
            toast.show(ok ? qsTr("性能诊断完成，点右上角查看结果") : qsTr("性能诊断已结束，分析没有完成，原始数据已保存"), !ok, ok)
        }
    }

    // RivaTuner, NVIDIA's overlay or GamePP started after Veyra: offer the restart
    // that keeps their OSD on the video only.
    VConfirm {
        id: overlayRestart
        objectName: "overlay-restart-confirm"
        property string kind: "rtss"
        readonly property string product: kind === "nvidia" ? qsTr("NVIDIA 信息浮窗") : qsTr("游戏加加（GamePP）")
        title: kind === "rtss" ? qsTr("检测到 RTSS 屏显服务") : qsTr("检测到 %1").arg(product)
        text: kind === "rtss"
              ? qsTr("检测到 RTSS 屏显服务正在运行。开启兼容绘制需重启 Veyra，重启后 OSD 仅显示在视频上。现在重启吗？当前播放或串流将停止。")
              : qsTr("%1 正在运行。它会同时挂接界面和视频两个画面，可能让 Veyra 卡死；开启兼容绘制需重启 Veyra，重启后界面改用软件绘制，它只作用在视频上。现在重启吗？当前播放或串流将停止。").arg(product)
        acceptText: qsTr("重启")
        rejectText: qsTr("稍后")
        onAccepted: veyra.restartForOverlayCompatibility()
    }

    Connections {
        target: veyra
        function onNotice(text, isError) { toast.show(text, isError) }
        function onWarningNotice(text) { toast.show(text, false, true) }
        function onOverlayRestartSuggested(kind) { overlayRestart.kind = kind; overlayRestart.open() }
        function onStartupFullscreenRequested() {
            if (root.page === "pro" && !root.fullscreen && root.visibility !== Window.Minimized &&
                dialogs.dialog === "" && !overlayRestart.shown)
                root.toggleFullscreen()
        }
        function onNavigate(p) {
            // Dialog keys this build keeps open the dialog; the others are ignored.
            if (p === "capture" || p === "ps5" || p === "xbox" || p === "audio" || p === "save" || p === "manage" || p === "update") {
                dialogs.open(p)
                return
            }
            if (p === "network" || p === "moonlight" || p === "screen" || p === "subtitle" || p === "translation") return
            root.goPage(p)
        }
        function onSnapshotChanged() {
            if (root.fullscreen && veyra.fullscreenMemorySafe === false) root.toggleFullscreen()
        }
    }

    // Settings -> Startup: a fixed window size or the last one, clamped and centred
    // on the monitor the pointer is on.
    function applyStartupSize() {
        const choice = veyra.preferences.windowSize || "1280x800"
        const text = choice === "last" ? (veyra.preferences.lastWindow || "1280x800") : choice
        const wh = text.split("x").map(Number)
        if (wh.length !== 2 || !(wh[0] > 0) || !(wh[1] > 0)) return
        const a = veyra.launchScreenAvailable()
        root.width = Math.max(root.minimumWidth, Math.min(wh[0], a.width - 40))
        root.height = Math.max(root.minimumHeight, Math.min(wh[1], a.height - 40))
        root.x = a.x + Math.round((a.width - root.width) / 2)
        root.y = a.y + Math.round((a.height - root.height) / 2)
    }
    onClosing: function(event) {
        if (veyra.updates.portable.installing) {
            event.accepted = false
            dialogs.open("update")
            return
        }
        if (!root.fullscreen && !root.maximized)
            veyra.rememberWindowSize(root.width, root.height)
    }
    Component.onCompleted: {
        // This build has no node editor: always run the list chain.
        if (veyra.nodeMode === 1) veyra.nodeMode = 0
        veyra.updates.startAutomaticCheck()
        applyStartupSize()
        if (veyra.initialPage.length > 0) root.page = goPageTarget(veyra.initialPage)
        if (root.test.tab !== undefined) proPage.tab = root.test.tab
        if (root.test.dialog !== undefined) dialogs.open(root.test.dialog)
        if (root.test.page !== undefined) root.page = goPageTarget(root.test.page)
        videoHost.syncRect()
    }
}
