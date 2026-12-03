// Play: the picture, the effects dock under it, and one effect's panel at a time.
//
//   [source ▾] [● LIVE]                          [fps] [sound] [shot] [rec] [share] [focus] [full]
//   ┌──────────────────────────── picture ─────────────────────────┐ ┌─ panel ─┐
//   └──────────────────────────────────────────────────────────────┘ │ effect  │
//   [Look ▾] [Upscale] [Denoise] [Edges] [AI detail] [HDR] [Motion] …   └─────────┘
//
// Every effect keeps its full set of controls; they live in the panel a tile opens.
// The processing order is fixed (SR → NR layers → protect → HDR → frame generation).
import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Basic as Basic
import QtQuick.Layouts
import "EffectSupport.js" as Support
import QtQuick.Shapes
import QtQuick.Effects

VPage {
    id: root
    property alias videoBackgroundHost: videoArea
    signal requestPage(string page)
    signal requestDialog(string key)
    signal requestFullscreen()
    signal requestGuide()
    signal requestDiagnostics()
    signal requestSettingsSection(string sec)
    signal requestNrTuning(int nodeIndex, string initialTab)
    property bool controllerPanelAvailable: false
    property bool controllerPanelOpen: false
    signal requestControllerPanel()
    // Fullscreen quick-adjust (Home, Main.qml): only the inspector is shown, moved
    // to the left of the picture, cut out of the native video window.
    property bool overlay: false
    property bool onboardingActive: false
    readonly property bool hdrMeterObserved: visible && tab === "display" && displayCol.hdrMeterObserved
    onHdrMeterObservedChanged: veyra.observeHdrCoverage(hdrMeterObserved)
    function overlayContains(x, y) {
        const hit = item => x >= item.x && x <= item.x + item.width && y >= item.y && y <= item.y + item.height
        return overlay && hit(insp)
    }
    // Leaving the page (or switching to the node editor) disarms region drawing;
    // showing it replays the GPU bars' staggered entrance (M27).
    onVisibleChanged: {
        if (!visible && !onboardingActive && veyra.protectionDrawShape.length > 0) veyra.beginProtectionDraw("")
        if (visible) armBars()
    }

    // M27 .bar u: width 0 -> value over .8s --spring-soft, bar i starting at
    // 120 + i*60 ms after the page shows; later readings move without the delay.
    property bool barsArmed: false
    property bool barsSettled: false
    function armBars() { barsSettled = false; barsArmed = false; barsArmTimer.restart() }
    Timer { id: barsArmTimer; interval: 16; onTriggered: { root.barsArmed = true; barsSettleTimer.restart() } }
    Timer { id: barsSettleTimer; interval: 1600; onTriggered: root.barsSettled = true }
    Component.onCompleted: armBars()

    // M31: switching tabs redraws the tab's cards one after another
    // (pages-pro.js render(true): 460 ms, i*30 ms, y 10).
    Component { id: staggerComp; VRise.Stagger {} }
    function stagger(col, step, span, dy) {
        if (Theme.reduced || onboardingActive || !col) return
        let i = 0
        for (let k = 0; k < col.children.length; ++k) {
            const c = col.children[k]
            if (!c.visible || c.motionDy === undefined) continue
            staggerComp.createObject(root, { target: c, delay: i * step, span: span, dy: dy }).start()
            ++i
        }
    }
    onTabChanged: Qt.callLater(() => stagger(tab === "fg" ? fgCol : tab === "color" ? colourPanel.sectionColumn
                                           : tab === "audio" ? audioCol : tab === "display" ? displayCol
                                           : tab === "stats" ? statsCol : null, 30, 460, 10))

    // M30: the NR layer card that was just added pops in; the number is reset
    // shortly after so a later rebuild of the list does not pop it again.
    property int popLayer: -1
    property int popBeauty: -1
    Timer { id: popReset; interval: 900; onTriggered: { root.popLayer = -1; root.popBeauty = -1 } }
    function markPop(number) { popLayer = number; popReset.restart() }
    function markBeautyPop(number) { popBeauty = number; popReset.restart() }

    // The open panel: one of the sections' keys below, or "" for none.
    property string tab: ""
    // The fullscreen quick panel always shows a panel.
    onOverlayChanged: if (overlay && tab === "") tab = "upscale"
    property int selectedEffect: -1
    // The list cards in processing order. Smart SR runs anti-aliasing behind the
    // SR / NR / beauty group instead of in front of SR (compileChainExecutionPlan).
    readonly property bool smartSrOrder: veyra.smartSrRunning === true && veyra.nodeMode !== 1
    function processingOrder(chain, smartSr) {
        if (!smartSr) return chain
        const last = ["video-hdr", "exclusion", "frame-generation"]
        const rest = chain.filter(n => n.type !== "aa")
        let at = rest.findIndex(n => last.indexOf(n.type) >= 0)
        if (at < 0) at = rest.length
        return rest.slice(0, at).concat(chain.filter(n => n.type === "aa"), rest.slice(at))
    }
    // A processing-order chip (Stats): open that effect's panel at its card.
    function locateNode(chip) {
        selectedEffect = chip.index
        const keys = { "frame-generation": "fg", "color": "color", "sr": "upscale", "aa": "edges",
                       "video-denoise": "denoise", "video-hdr": "hdr", "protection": "enhance",
                       "nr": "enhance", "beauty": "face" }
        tab = keys[chip.type] || "upscale"
        let target = ""
        if (chip.type === "protection") { nrStage.open = true; target = "list-global-protection" }
        else if (chip.type === "beauty") {
            beautyStage.open = true
            let ordinal = 0
            for (const n of veyra.chain) { if (n.type === "beauty") ++ordinal; if (n.index === chip.index) break }
            target = "beauty-card-" + ordinal
        }
        else if (chip.type === "nr") {
            nrStage.open = true
            let ordinal = 0
            for (const n of veyra.chain) { if (n.type === "nr") ++ordinal; if (n.index === chip.index) break }
            target = "nr-card-" + ordinal
        }
        Qt.callLater(() => {
            const find = item => {
                if (!item) return null
                if (target.length > 0 && item.objectName === target) return item
                for (let i = 0; i < item.children.length; ++i) { const r = find(item.children[i]); if (r) return r }
                return null
            }
            const card = target.length > 0 ? find(body) : null
            if (card && card.open !== undefined) card.open = true
            if (card && card.flash !== undefined) card.flash()
            const y = card ? card.mapToItem(body, 0, 0).y - 4 : 0
            inspFlick.contentY = Math.max(0, Math.min(y, Math.max(0, inspFlick.contentHeight - inspFlick.height)))
        })
    }
    onSelectedEffectChanged: {
        veyra.selectedNrLayer = selectedEffect
        veyra.selectedColourLayer = selectedEffect
    }

    // The NR layer card wraps the shared editor (NrLayerEditor.qml).
    // 显示同步 and 输出上限 (1.4.4 PresentationSettings), shared by the list 补帧
    // page and the node editor's output box (ProPage.PresentationRows).
    component PresentationRows: ProPresentationRows {}    // A performance orb: a ring filled to `fraction` (green under 70 %, amber
    // under 100 %, red above), the value in the middle, the label under it.
    // Shared with the node page as ProPage.PerfOrb.
    component PerfOrb: ProPerfOrb {}
    // The three orbs every performance readout shows: total processing time
    // against the source frame budget, GPU utilization, and whether the output
    // keeps up with its target rate.
    component PerfOrbs: ProPerfOrbs {}
    // The status light: 1.4.4's 当前状态 (正常 / 补帧调度降档 / 输出未达标 /
    // 输入帧率不足 …) as a glowing strip with the detail beside it.
    component StatusLight: ProStatusLight {}

    component StatusSummary: ProStatusSummary {}

    component NrLayerCard: VAccordion {
        id: card
        required property var layerData
        property int layerNumber: 1
        property int layerCount: 1
        property bool nrFirst: false
        signal edited(int nodeIndex, string key, double amount)
        signal enabledEdited(int nodeIndex, bool enabled)
        signal duplicateRequested(int nodeIndex)
        signal removeRequested(int nodeIndex)
        signal orderEdited(bool enabled)
        objectName: "nr-card-" + layerNumber
        Layout.fillWidth: true
        glyph: "wand"; hue: Theme.accent
        compactHeader: true
        popIn: layerNumber === root.popLayer
        title: (layerData.residualStack ? qsTr("NR 残差层 ") : qsTr("NR 层 ")) + layerNumber
        // .lnum: the layer number where a stage card has its icon.
        headerLeadingActions: Rectangle {
            implicitWidth: 22; implicitHeight: 22; radius: 7
            color: Qt.rgba(1, 138 / 255, 61 / 255, 0.16)
            Text {
                anchors.centerIn: parent
                text: card.layerNumber
                color: Theme.accent
                font.family: Theme.fontMono; font.pixelSize: 11
                font.weight: Font.DemiBold; font.variableAxes: Theme.axesDemiBold
            }
        }
        headerActions: VButton {
            objectName: "nr-card-more-" + card.layerNumber
            icon: true; ghost: true; iconName: "dup"
            implicitWidth: 26; implicitHeight: 26
            tip: qsTr("复制 · 恢复默认 · 删除")
            onClicked: { nrLayerMenu.layer = card; nrLayerMenu.openAt(this, "down") }
        }
        readonly property var timing: veyra.nodeTimings[String(layerData.id)] || ({})
        readonly property string timingText: timing.state === "measured" ? timing.ms.toFixed(2) + " ms"
                                           : timing.state === "pending" ? qsTr("等待样本")
                                           : timing.state === "failed" ? qsTr("启用失败") : ""
        summary: (layerData.residualStack ? qsTr("叠加强度 ") + layerData.stackStrength.toFixed(2)
                                        : nrEditor.sizeLabel + qsTr(" · 强度 ") + layerData.intensity.toFixed(2))
                 + (layerData.enabled && (!layerData.residualStack || layerData.stackHasBase)
                    ? (timingText.length > 0 ? " · " + timingText : "") : qsTr(" · 已旁路"))
        on: layerData.enabled
        onToggled: on => enabledEdited(layerData.index, on)
        NrLayerEditor {
            id: nrEditor
            Layout.fillWidth: true
            layerData: card.layerData
            layerCount: card.layerCount
            nrFirst: card.nrFirst
            onEdited: (i, k, v) => card.edited(i, k, v)
            onDuplicateRequested: i => card.duplicateRequested(i)
            onRemoveRequested: i => card.removeRequested(i)
            onOrderEdited: e => card.orderEdited(e)
            onOpenTuningRequested: (i, tab) => root.requestNrTuning(i, tab)
        }
    }

    // A beauty layer: the shared editor (BeautyEditor.qml) under a numbered header.
    component BeautyLayerCard: VAccordion {
        id: card
        required property var layerData
        property int layerNumber: 1
        objectName: "beauty-card-" + layerNumber
        Layout.fillWidth: true
        glyph: "heart"; hue: "#FF8FBF"
        compactHeader: true
        popIn: layerNumber === root.popBeauty
        title: qsTr("美颜层 ") + layerNumber
        headerLeadingActions: Rectangle {
            implicitWidth: 22; implicitHeight: 22; radius: 7
            color: Qt.rgba(1, 143 / 255, 191 / 255, 0.16)
            Text {
                anchors.centerIn: parent
                text: card.layerNumber
                color: "#FF8FBF"
                font.family: Theme.fontMono; font.pixelSize: 11
                font.weight: Font.DemiBold; font.variableAxes: Theme.axesDemiBold
            }
        }
        headerActions: RowLayout {
            spacing: 2
            VButton {
                objectName: "beauty-card-more-" + card.layerNumber
                icon: true; ghost: true; iconName: "dup"
                implicitWidth: 26; implicitHeight: 26
                tip: qsTr("复制 · 移动 · 恢复默认 · 删除")
                onClicked: { beautyLayerMenu.layer = card; beautyLayerMenu.openAt(this, "down") }
            }
            VButton {
                objectName: "beauty-card-delete-" + card.layerNumber
                icon: true; ghost: true; iconName: "trash"
                implicitWidth: 26; implicitHeight: 26
                tip: qsTr("删除这一层")
                onClicked: veyra.removeEffect(card.layerData.index)
            }
        }
        readonly property var timing: veyra.nodeTimings[String(layerData.index + 2)] || ({})
        readonly property string timingText: timing.state === "measured" ? timing.ms.toFixed(2) + " ms"
                                           : timing.state === "pending" ? qsTr("等待样本") : ""
        summary: layerData.summary + (layerData.enabled && timingText.length > 0 ? " · " + timingText : "")
        on: layerData.enabled
        onToggled: on => veyra.setBeautyParameterAt(layerData.index, "enabled", on ? 1 : 0)
        BeautyEditor {
            Layout.fillWidth: true
            namePrefix: "list-beauty-" + card.layerNumber
            params: card.layerData
            showDetection: false
            onEdited: (key, amount) => veyra.setBeautyParameterAt(card.layerData.index, key, amount)
            onPresetPicked: preset => veyra.applyBeautyPreset(card.layerData.index, preset)
        }
    }

    // .addlayer: the dashed button at the bottom of a layered stage (NR, beauty).
    component AddLayerButton: ProAddLayerButton {}

    // --- layout ------------------------------------------------------------------
    // The picture is the page. Under it sits the effects dock, one tile per effect; a
    // tile opens that effect's panel on the right, which pushes the picture over rather
    // than covering it (the picture is a native window). Focus hides dock and panel.
    // One geometry contract for this layout and Main's native video window, computed
    // from numbers rather than laid-out children so it holds on the first frame.
    readonly property real pad: 16
    // Saved as the "liveFocus" preference where the runtime knows it; an older runtime
    // refuses the key, and the choice then lasts for this session only.
    property bool focusChoice: veyra.preferences.liveFocus === true
    function setFocusMode(on) { focusChoice = on; veyra.setPreference("liveFocus", on) }
    readonly property bool focusMode: focusChoice && !root.overlay
    readonly property bool sheetShown: !root.focusMode && root.tab !== ""
    readonly property real sheetWidth: Math.round(Math.max(360, Math.min(440, root.width * 0.33)))
    readonly property real dockHeight: 96
    readonly property bool dockShown: !root.focusMode
    readonly property real videoColumnWidth: Math.max(1, root.width - root.pad * 2 - (root.sheetShown ? root.sheetWidth + 14 : 0))
    readonly property real videoTop: root.pad + head.height + 12
    readonly property real videoCardHeight: Math.max(1, root.height - root.videoTop - root.pad - (root.dockShown ? root.dockHeight + 14 : 0))
    readonly property rect videoViewport: Qt.rect(root.pad, root.videoTop, root.videoColumnWidth, root.videoCardHeight)

    // The effects, in dock order. key is also the panel (tab) id.
    readonly property var sections: [
        { key: "upscale", name: qsTr("Upscale"), icon: "sparkles", hue: "#7AA2FF",
          about: qsTr("Rebuilds the picture at a higher resolution with AI super resolution.") },
        { key: "denoise", name: qsTr("Denoise"), icon: "eye", hue: "#5FD3BC",
          about: qsTr("Removes compression noise and grain from the stream or capture.") },
        { key: "edges", name: qsTr("Anti-alias"), icon: "type", hue: "#7FD4FF",
          about: qsTr("Anti-aliasing at source size, before upscaling, so jagged edges are not enlarged.") },
        { key: "enhance", name: qsTr("AI detail"), icon: "wand", hue: "#B4F34D",
          about: qsTr("NR restoration layers for clearer detail. Experimental; each layer has its own settings.") },
        { key: "hdr", name: qsTr("HDR"), icon: "sun", hue: "#F3A6E8",
          about: qsTr("Turns an SDR picture into HDR on an HDR display (RTX Video HDR).") },
        { key: "fg", name: qsTr("Frame gen"), icon: "layers", hue: "#4FE39A",
          about: qsTr("Frame generation adds frames between the real ones. It always runs after the other effects.") },
        { key: "color", name: qsTr("Color"), icon: "palette", hue: "#FFC46B",
          about: qsTr("Color correction: wheels, curves, LUTs and looks.") },
        { key: "face", name: qsTr("Face"), icon: "heart", hue: "#FF8FBF",
          about: qsTr("Face restore and skin smoothing, mainly for camera sources. Experimental.") },
        { key: "audio", name: qsTr("Sound"), icon: "vol", hue: "#9DB4FF", tool: true,
          about: qsTr("Volume, monitoring on this PC, audio sync and tracks.") },
        { key: "display", name: qsTr("Display"), icon: "monitor", hue: "#9DB4FF", tool: true,
          about: qsTr("Before / after compare, aspect and ultrawide scaling, HDR output and the HDR brightness curve.") },
        { key: "stats", name: qsTr("Stats"), icon: "gauge", hue: "#9DB4FF", tool: true,
          about: qsTr("Signal, processing order, GPU time per stage and frame pacing.") }
    ]
    readonly property var effectSections: sections.filter(s => !s.tool)
    readonly property var toolSections: sections.filter(s => s.tool)
    function section(key) { return sections.find(s => s.key === key) || sections[0] }
    readonly property bool qualityTab: ["upscale", "denoise", "edges", "enhance", "hdr", "face"].indexOf(tab) >= 0
    function toggleSheet(key) { tab = tab === key ? "" : key }

    // A tile's switch and status line, read from the values the panels edit.
    function tileSwitchable(key) { return ["upscale", "denoise", "edges", "enhance", "hdr", "fg", "color", "face"].indexOf(key) >= 0 }
    function tileOn(key) {
        switch (key) {
        case "upscale": return !!veyra.srEnabled
        case "denoise": return !!veyra.videoDenoiseEnabled
        case "edges": return !!veyra.antiAliasEnabled
        case "enhance": return !!veyra.nrAnyEnabled
        case "hdr": return !!veyra.videoHdr
        case "fg": return !!veyra.fgEnabled
        case "color": return !!veyra.colorEnabled
        case "face": return !!veyra.beautyAnyEnabled
        }
        return false
    }
    function tileAvailable(key) {
        switch (key) {
        case "upscale": return Support.available(veyra, "sr")
        case "hdr": return Support.available(veyra, "video-hdr")
        case "fg": return Support.available(veyra, "frame-generation")
        case "enhance": return veyra.nrLayers.length > 0 && Support.available(veyra, "nr")
        case "face": return veyra.beautyLayers.length > 0
        }
        return true
    }
    function setTile(key, on) {
        switch (key) {
        case "upscale": veyra.srEnabled = on; break
        case "denoise": veyra.videoDenoiseEnabled = on; break
        case "edges": veyra.antiAliasEnabled = on; break
        case "enhance": veyra.setAllNrEnabled(on); break
        case "hdr": veyra.videoHdr = on; break
        case "fg": veyra.fgEnabled = on; break
        case "color": veyra.colorEnabled = on; break
        case "face": veyra.setAllBeautyEnabled(on); break
        }
    }
    function tileStatus(key) {
        switch (key) {
        case "upscale":
            if (!Support.available(veyra, "sr")) return Support.reason(veyra, "sr")
            return veyra.srEnabled ? qsTr("To %1").arg(veyra.srTargetLabel) : qsTr("Off")
        case "denoise": return veyra.videoDenoiseEnabled ? qsTr("On") : qsTr("Off")
        case "edges": return veyra.antiAliasEnabled ? (veyra.antiAliasParams.summary || qsTr("On")) : qsTr("Off")
        case "enhance":
            if (veyra.nrLayers.length === 0) return qsTr("Add a layer")
            return veyra.nrAnyEnabled ? qsTr("%n layer(s)", "", veyra.nrLayers.length) : qsTr("Off")
        case "hdr":
            if (!Support.available(veyra, "video-hdr")) return Support.reason(veyra, "video-hdr")
            return veyra.videoHdr ? qsTr("On") : qsTr("Off")
        case "fg":
            if (!Support.available(veyra, "frame-generation")) return Support.reason(veyra, "frame-generation")
            return veyra.fgEnabled ? veyra.fgMultiplier + "X" : qsTr("Off")
        case "color": return veyra.colorEnabled ? qsTr("On") : qsTr("Off")
        case "face":
            if (veyra.beautyLayers.length === 0) return qsTr("Add a layer")
            return veyra.beautyAnyEnabled ? qsTr("On") : qsTr("Off")
        case "audio": return Math.round(veyra.volume * 100) + "%"
        case "display": return veyra.outputSummary.length > 0 ? veyra.outputSummary.replace("x", "×") : qsTr("Picture & HDR")
        case "stats": return veyra.hasSource && veyra.submitFpsKnown ? veyra.submitFps.toFixed(0) + " fps" : qsTr("No signal")
        }
        return ""
    }

    // A square tool button in the top row.
    component HeadIcon: Item {
        id: hi
        property string glyph: ""
        property string tip: ""
        property bool on: false
        property color onColor: Theme.accent
        signal tapped()
        implicitWidth: 38; implicitHeight: 38
        opacity: enabled ? 1 : 0.4
        Rectangle {
            anchors.fill: parent
            radius: 12
            color: hi.on ? Qt.rgba(hi.onColor.r, hi.onColor.g, hi.onColor.b, 0.16)
                 : hiHover.hovered ? Theme.card3 : Theme.card2
            border.width: 1
            border.color: hi.on ? Qt.rgba(hi.onColor.r, hi.onColor.g, hi.onColor.b, 0.5) : Theme.stroke
            Behavior on color { ColorAnimation { duration: Theme.d(Theme.durFast) } }
        }
        VIcon {
            anchors.centerIn: parent
            name: hi.glyph
            size: 17
            color: hi.on ? hi.onColor : hiHover.hovered ? Theme.t1 : Theme.t2
        }
        HoverHandler { id: hiHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { gesturePolicy: TapHandler.WithinBounds; onTapped: hi.tapped() }
        ToolTip.visible: hiHover.hovered && tip.length > 0
        ToolTip.delay: 400
        ToolTip.text: tip
    }

    // One effect in the dock: icon, switch, name and what it is doing now.
    // A tap opens (or closes) its panel; the switch turns the effect on and off.
    component EffectTile: Rectangle {
        id: tile
        required property var modelData
        readonly property string key: modelData.key
        readonly property bool current: root.tab === key
        readonly property bool switchable: root.tileSwitchable(key)
        readonly property bool on: root.tileOn(key)
        readonly property color hue: modelData.hue
        objectName: "tile-" + key
        width: tileScroll.tileWidth
        // Room for the scroll bar when the dock has to scroll.
        height: tileScroll.height - (tileScroll.interactive ? 10 : 0)
        radius: 16
        color: current ? Theme.card3 : tileHover.hovered ? Theme.card2 : Theme.card
        border.width: current ? 2 : 1
        border.color: current ? Theme.accent : on ? Qt.rgba(hue.r, hue.g, hue.b, 0.4) : Theme.stroke
        Behavior on color { ColorAnimation { duration: Theme.d(Theme.durFast) } }
        HoverHandler { id: tileHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { gesturePolicy: TapHandler.WithinBounds; onTapped: root.toggleSheet(tile.key) }
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 12
            spacing: 1
            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Rectangle {
                    implicitWidth: 30; implicitHeight: 30; radius: 10
                    color: tile.on || !tile.switchable ? Qt.rgba(tile.hue.r, tile.hue.g, tile.hue.b, 0.16) : Qt.rgba(1, 1, 1, 0.05)
                    VIcon {
                        anchors.centerIn: parent
                        name: tile.modelData.icon
                        size: 16
                        color: tile.on || !tile.switchable ? tile.hue : Theme.t3
                    }
                }
                Item { Layout.fillWidth: true }
                VSwitch {
                    objectName: "tile-switch-" + tile.key
                    visible: tile.switchable
                    checked: tile.on
                    enabled: root.tileAvailable(tile.key)
                    opacity: enabled ? 1 : 0.35
                    onToggled: on => root.setTile(tile.key, on)
                }
            }
            Item { Layout.fillHeight: true }
            Text {
                Layout.fillWidth: true
                text: tile.modelData.name
                color: Theme.t1
                font.family: Theme.fontUi
                font.pixelSize: 13
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            Text {
                Layout.fillWidth: true
                text: root.tileStatus(tile.key)
                color: tile.on ? Theme.t2 : Theme.t3
                font.family: Theme.fontUi
                font.pixelSize: 11
                elide: Text.ElideRight
            }
        }
        ToolTip.visible: tileHover.hovered
        ToolTip.delay: 700
        ToolTip.text: tile.modelData.about
    }

    // --- top row: the source, live state and the tools -------------------------------
    Item {
        id: head
        objectName: "pro-header"
        visible: !root.overlay
        x: root.pad
        y: root.pad
        width: root.width - root.pad * 2
        height: 44
        readonly property bool compactActions: width < 1000

        RowLayout {
            id: sourceInfo
            objectName: "pro-source-info"
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, head.width - actionRow.implicitWidth - 16)
            spacing: 10

            Rectangle {
                id: sourceBtn
                objectName: "pro-source-button"
                Layout.preferredWidth: srcRow.implicitWidth + 20
                Layout.maximumWidth: Math.max(150, sourceInfo.width - (liveChip.visible ? liveChip.implicitWidth + 10 : 0)
                                                   - (sourceLoading.visible ? sourceLoading.implicitWidth + 10 : 0))
                implicitHeight: 44
                radius: 22
                color: srcHover.hovered ? Theme.card3 : Theme.card2
                border.width: 1
                border.color: Theme.stroke
                Behavior on color { ColorAnimation { duration: Theme.d(Theme.durFast) } }
                RowLayout {
                    id: srcRow
                    anchors.fill: parent
                    anchors.leftMargin: 6
                    anchors.rightMargin: 14
                    spacing: 10
                    Rectangle {
                        implicitWidth: 32; implicitHeight: 32; radius: 16
                        color: Theme.accentSoft
                        VIcon {
                            anchors.centerIn: parent
                            name: veyra.sourceKind === "ps5" ? "gamepad" : "video"
                            size: 16
                            color: Theme.accent
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: 0
                        Text {
                            Layout.fillWidth: true
                            text: veyra.hasSource
                                  ? (veyra.sourceTitle.length > 0 ? veyra.sourceTitle
                                     : veyra.sourceKind === "ps5" ? qsTr("PS5 Remote Play") : qsTr("Capture card"))
                                  : qsTr("No source")
                            color: Theme.t1
                            font.family: Theme.fontUi
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        Text {
                            id: formatTag
                            objectName: "pro-format-tag"
                            Layout.fillWidth: true
                            text: veyra.sourceFormatText.length > 0 ? veyra.sourceFormatText
                                  : veyra.hasSource ? "" : qsTr("Pick capture card or PS5")
                            visible: text.length > 0
                            color: Theme.t3
                            font.family: Theme.fontUi
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                    }
                    VIcon { name: "down"; size: 13; color: Theme.t3 }
                }
                HoverHandler { id: srcHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { gesturePolicy: TapHandler.WithinBounds; onTapped: sourceMenu.openAt(sourceBtn, "down") }
                ToolTip.visible: srcHover.hovered
                ToolTip.delay: 600
                ToolTip.text: qsTr("Switch source")
            }

            // LIVE / FROZEN: a tap freezes the preview (the session keeps running).
            Rectangle {
                id: liveChip
                objectName: "pro-pause"
                visible: veyra.hasSource
                implicitWidth: liveRow.implicitWidth + 24
                implicitHeight: 30
                radius: 15
                color: veyra.paused ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(Theme.err.r, Theme.err.g, Theme.err.b, 0.16)
                Row {
                    id: liveRow
                    anchors.centerIn: parent
                    spacing: 7
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 7; height: 7; radius: 3.5
                        color: veyra.paused ? Theme.t3 : Theme.err
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: veyra.paused ? qsTr("FROZEN") : qsTr("LIVE")
                        color: veyra.paused ? Theme.t2 : "#FFB4B4"
                        font.family: Theme.fontUi
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        font.letterSpacing: 0.8
                    }
                    VIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: veyra.paused ? "play" : "pause"
                        size: 12
                        color: veyra.paused ? Theme.t2 : "#FFB4B4"
                    }
                }
                HoverHandler { id: liveHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { gesturePolicy: TapHandler.WithinBounds; onTapped: veyra.togglePlayPause() }
                ToolTip.visible: liveHover.hovered
                ToolTip.delay: 400
                ToolTip.text: veyra.paused ? qsTr("Resume preview") : qsTr("Freeze preview (the session keeps running)")
            }

            Row {
                id: sourceLoading
                objectName: "pro-source-loading"
                visible: veyra.openingSource === true || veyra.captureEnhancementLoading === true
                spacing: 8
                VSpinner { anchors.verticalCenter: parent.verticalCenter; color: Theme.accent }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: veyra.captureEnhancementLoading === true ? qsTr("正在准备增强") : qsTr("正在打开")
                    color: Theme.t2
                    font.family: Theme.fontUi
                    font.pixelSize: 12
                }
            }
            Item { Layout.fillWidth: true }
        }

        RowLayout {
            id: actionRow
            objectName: "pro-header-actions"
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            // The submit rate; a tap opens Stats.
            Rectangle {
                objectName: "pro-fps-chip"
                visible: veyra.hasSource && !head.compactActions
                implicitWidth: fpsRow.implicitWidth + 22
                implicitHeight: 38
                radius: 12
                color: fpsHover.hovered ? Theme.card3 : Theme.card2
                border.width: 1
                border.color: root.tab === "stats" ? Theme.accent : Theme.stroke
                Row {
                    id: fpsRow
                    anchors.centerIn: parent
                    spacing: 5
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: veyra.submitFpsKnown ? veyra.submitFps.toFixed(0) : "—"
                        color: veyra.submitFpsKnown ? Theme.ok : Theme.t3
                        font.family: Theme.fontMono
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "fps"
                        color: Theme.t3
                        font.family: Theme.fontUi
                        font.pixelSize: 11
                    }
                }
                HoverHandler { id: fpsHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { gesturePolicy: TapHandler.WithinBounds; onTapped: root.toggleSheet("stats") }
                ToolTip.visible: fpsHover.hovered
                ToolTip.delay: 400
                ToolTip.text: qsTr("Frames per second · open Stats")
            }
            VButton {
                objectName: "pro-return-live"
                visible: veyra.liveTimeshift.available
                text: qsTr("Back to live")
                onClicked: veyra.returnToLive()
            }
            RotateButton { objectName: "pro-rotate" }
            HeadIcon {
                id: proAudioButton
                objectName: "pro-audio-tracks"
                glyph: "vol"
                tip: proAudioMenu.buttonLabel
                on: proAudioMenu.monitorOff
                onColor: Theme.warn
                enabled: veyra.hasSource
                onTapped: proAudioMenu.openAt(proAudioButton, "down")
            }
            HeadIcon {
                id: screenshotButton
                objectName: "pro-screenshot"
                glyph: "camera"
                tip: qsTr("截图") + (veyra.shortcuts.screenshot ? " (" + veyra.shortcuts.screenshot + ")" : "")
                onTapped: veyra.takeScreenshot()
            }
            Rectangle {
                id: recordControl
                objectName: "pro-record-control"
                Layout.alignment: Qt.AlignVCenter
                Layout.preferredWidth: recordRow.implicitWidth + 24
                Layout.preferredHeight: 38
                implicitWidth: recordRow.implicitWidth + 24
                implicitHeight: 38
                radius: 12
                color: recordMouse.containsMouse ? Theme.card3 : Theme.card2
                border.width: 1
                border.color: (veyra.recording || recordControl.countdown > 0) ? Theme.err : Theme.stroke2
                property int countdown: 0
                // Elapsed recording time, m:ss (h:mm:ss after an hour).
                readonly property string elapsed: {
                    const total = Math.max(0, Math.floor((veyra.recordingState && veyra.recordingState.seconds) || 0))
                    const h = Math.floor(total / 3600), m = Math.floor(total / 60) % 60, s = total % 60
                    const two = n => (n < 10 ? "0" : "") + n
                    return h > 0 ? h + ":" + two(m) + ":" + two(s) : two(m) + ":" + two(s)
                }
                readonly property bool saving: !veyra.recording && !!(veyra.recordingState && veyra.recordingState.finishing)
                Behavior on color { ColorAnimation { duration: Theme.d(Theme.durFast) } }
                Behavior on border.color { ColorAnimation { duration: Theme.d(Theme.durFast) } }

                Row {
                    id: recordRow
                    anchors.centerIn: parent
                    spacing: 7
                    Rectangle {
                        id: recordDot
                        width: 9; height: 9; radius: 4.5
                        anchors.verticalCenter: parent.verticalCenter
                        color: Theme.err
                        SequentialAnimation on opacity {
                            running: recordDot.visible && !Theme.reduced && (veyra.recording || recordControl.countdown > 0)
                            loops: Animation.Infinite
                            NumberAnimation { to: 0.25; duration: veyra.recording ? 700 : 380; easing.type: Easing.InOutQuad }
                            NumberAnimation { to: 1.0; duration: veyra.recording ? 700 : 380; easing.type: Easing.InOutQuad }
                        }
                    }
                    Text {
                        id: recordLabel
                        width: head.compactActions ? Math.min(96, implicitWidth) : implicitWidth
                        elide: Text.ElideRight
                        anchors.verticalCenter: parent.verticalCenter
                        text: recordControl.countdown > 0 ? qsTr("录制 %1 秒").arg(recordControl.countdown)
                              : veyra.recording ? qsTr("停止 %1").arg(recordControl.elapsed)
                              : recordControl.saving ? qsTr("保存中…") : qsTr("录制")
                        color: Theme.t1
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fsBody
                        font.weight: Font.Medium
                    }
                }
                ToolTip.visible: recordMouse.containsMouse && recordLabel.truncated
                ToolTip.text: recordLabel.text
                MouseArea {
                    id: recordMouse
                    objectName: "pro-record-mouse"
                    anchors.fill: parent
                    enabled: veyra.hasSource && !recordControl.saving
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (veyra.recording) { veyra.stopRecording("pro-button"); recordControl.countdown = 0; recordTick.stop(); return }
                        if (recordControl.countdown > 0) { recordControl.countdown = 0; recordTick.stop(); return }
                        recordControl.countdown = 3
                        recordTick.restart()
                    }
                }
                // The countdown number pops on every tick.
                NumberAnimation {
                    id: recordPop
                    target: recordLabel
                    property: "scale"
                    from: 1.18
                    to: 1.0
                    duration: Theme.d(Theme.durFast)
                    easing: Theme.spring
                }
                Timer {
                    id: recordTick
                    interval: 1000
                    repeat: true
                    onTriggered: {
                        if (!veyra.hasSource) { recordControl.countdown = 0; stop(); return }
                        recordControl.countdown -= 1
                        recordPop.restart()
                        if (recordControl.countdown <= 0) {
                            recordControl.countdown = 0
                            recordTick.stop()
                            veyra.startRecording("pro-button")
                        }
                    }
                }
            }
            // Instant replay (#103): while the buffer is on, the time it holds;
            // a click saves it, as the replay shortcut does.
            VButton {
                id: replayBtn
                objectName: "pro-replay-save"
                visible: veyra.replayEnabled
                readonly property var replay: veyra.replayState || ({})
                readonly property int held: Math.max(0, replay.seconds || 0)
                iconName: "clock"
                text: replay.saving ? qsTr("保存中…")
                      : qsTr("回放 %1").arg(Math.floor(held / 60) + ":" + (held % 60 < 10 ? "0" : "") + held % 60)
                tip: qsTr("保存最近的画面和声音（%1）").arg(veyra.shortcuts.replay || qsTr("未设置快捷键"))
                maxTextWidth: head.compactActions ? 84 : 0
                enabled: !replay.saving && held > 0
                onClicked: veyra.saveReplay("pro-button")
            }
            // Auto-tune: runs a few frame generation setups and recommends one.
            VButton {
                objectName: "pro-autotune"
                iconName: "sparkles"
                text: head.compactActions ? "" : qsTr("自动配置")
                icon: head.compactActions
                tip: qsTr("自动配置：实际跑几套补帧方案，按结果推荐")
                onClicked: root.requestDialog("autotune")
            }
            HeadIcon {
                objectName: "pro-guide"
                glyph: "info"
                tip: qsTr("画质与采集速查指南")
                onTapped: root.requestGuide()
            }
            HeadIcon {
                id: shareButton
                objectName: "pro-share"
                glyph: "cast"
                tip: qsTr("Virtual camera and instant replay")
                on: veyra.virtualCameraEnabled || veyra.replayEnabled
                onTapped: shareMenu.openAt(shareButton, "down")
            }
            HeadIcon {
                objectName: "pro-focus"
                glyph: root.focusMode ? "sliders" : "fit"
                tip: root.focusMode ? qsTr("Show the effects dock") : qsTr("Focus: picture only")
                on: root.focusMode
                onTapped: root.setFocusMode(!root.focusMode)
            }
            HeadIcon {
                objectName: "pro-fullscreen"
                glyph: "max"
                tip: qsTr("Fullscreen (F11 or double-click the picture) · Home shows the effects there")
                onTapped: root.requestFullscreen()
            }
        }
    }

    // --- the picture -------------------------------------------------------------
    Rectangle {
        id: vwrap
        objectName: "pro-video"
        visible: !root.overlay
        x: root.pad
        y: root.videoTop
        width: root.videoColumnWidth
        height: root.videoCardHeight
        radius: Theme.rCard
        color: "#05070D"
        border.width: 1
        border.color: Theme.stroke
        clip: true

        // The native video window sits over this.
        Item {
            id: videoArea
            objectName: "videoArea"
            anchors.fill: parent
            // Drawing an NR protection region: the native video window lets the
            // pointer through, so this catches the drag; the outline itself is
            // drawn by the bridge on a layered child of the video window.
            MouseArea {
                id: protectionDraw
                objectName: "pro-protection-draw"
                anchors.fill: parent
                enabled: false // Main.qml owns mask input on every page and in fullscreen.
                visible: enabled
                cursorShape: Qt.CrossCursor
                preventStealing: true
                property point start
                // Fractions of the video host, whatever the page layout is.
                function hostFraction(x, y) {
                    const content = protectionDraw.Window.contentItem
                    let host = null
                    for (let i = 0; content && i < content.children.length; ++i)
                        if (content.children[i].objectName === "videoHost") host = content.children[i]
                    const p = protectionDraw.mapToItem(content, x, y)
                    if (!host || host.width <= 0 || host.height <= 0) return Qt.point(x / width, y / height)
                    return Qt.point((p.x - host.x) / host.width, (p.y - host.y) / host.height)
                }
                onPressed: mouse => { start = hostFraction(mouse.x, mouse.y) }
                onPositionChanged: mouse => {
                    const p = hostFraction(mouse.x, mouse.y)
                    veyra.updateProtectionDraw(start.x, start.y, p.x, p.y)
                }
                onReleased: mouse => {
                    const p = hostFraction(mouse.x, mouse.y)
                    veyra.commitProtectionDraw(start.x, start.y, p.x, p.y)
                }
            }
            // 分屏对比: drag the divider (the presenter draws it) across the picture.
            MouseArea {
                objectName: "pro-compare-drag"
                anchors.fill: parent
                enabled: veyra.compareMode === 2 && veyra.protectionDrawShape.length === 0
                visible: enabled
                cursorShape: Qt.SplitHCursor
                preventStealing: true
                function drag(mouse) { veyra.setCompareSplitAt(protectionDraw.hostFraction(mouse.x, mouse.y).x) }
                onPressed: mouse => drag(mouse)
                onPositionChanged: mouse => { if (pressed) drag(mouse) }
            }
            Shortcut {
                sequence: "Escape"
                enabled: root.visible && !root.onboardingActive && (!root.shell || !root.shell.fullscreen) &&
                         veyra.protectionDrawShape.length > 0
                onActivated: veyra.beginProtectionDraw("")
            }
            // Nothing running: a start panel with the two ways in.
            ColumnLayout {
                objectName: "pro-empty"
                anchors.centerIn: parent
                width: Math.min(parent.width - 48, 520)
                visible: !veyra.hasSource
                spacing: 12
                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    visible: veyra.openingSource !== true
                    implicitWidth: 72; implicitHeight: 72; radius: 24
                    color: Theme.accentSoft
                    VIcon { anchors.centerIn: parent; name: "play"; size: 30; color: Theme.accent }
                }
                VSpinner {
                    Layout.alignment: Qt.AlignHCenter
                    visible: veyra.openingSource === true
                    size: 28
                    color: Theme.accent
                }
                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: veyra.openingSource === true ? veyra.statusText : qsTr("Nothing on screen yet")
                    color: Theme.t1
                    font.family: Theme.fontUi
                    font.pixelSize: 22
                    font.weight: Font.DemiBold
                    wrapMode: Text.WordWrap
                }
                Text {
                    Layout.fillWidth: true
                    visible: veyra.openingSource !== true
                    horizontalAlignment: Text.AlignHCenter
                    text: qsTr("Connect a capture card or start PS5 Remote Play. The effects below apply as soon as the picture arrives.")
                    color: Theme.t2
                    font.family: Theme.fontUi
                    font.pixelSize: 13
                    wrapMode: Text.WordWrap
                }
                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 6
                    visible: veyra.openingSource !== true
                    spacing: 10
                    VButton { objectName: "pro-empty-capture"; primary: true; iconName: "video"; text: qsTr("Capture card"); onClicked: veyra.openCaptureDialog() }
                    VButton { objectName: "pro-empty-ps5"; primary: true; iconName: "gamepad"; text: qsTr("PS5 Remote Play"); onClicked: veyra.openPs5Dialog() }
                }
            }
        }
    }

    // --- the effects dock -----------------------------------------------------------
    Item {
        id: dock
        objectName: "pro-dock"
        visible: !root.overlay && root.dockShown
        x: root.pad
        y: vwrap.y + vwrap.height + 14
        width: root.width - root.pad * 2
        height: root.dockHeight

        // The look (preset): pick, save or manage.
        Rectangle {
            id: presetBtn
            objectName: "pro-preset"
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: 140
            radius: 16
            color: presetHover.hovered ? Theme.card2 : Theme.card
            border.width: 1
            border.color: Theme.stroke
            Behavior on color { ColorAnimation { duration: Theme.d(Theme.durFast) } }
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 1
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Rectangle {
                        implicitWidth: 30; implicitHeight: 30; radius: 10
                        color: Theme.accentSoft
                        VIcon { anchors.centerIn: parent; name: "layers"; size: 16; color: Theme.accent }
                    }
                    Item { Layout.fillWidth: true }
                    VIcon { name: "down"; size: 13; color: Theme.t3 }
                }
                Item { Layout.fillHeight: true }
                Text {
                    Layout.fillWidth: true
                    text: veyra.currentPresetName
                    color: Theme.t1
                    font.family: Theme.fontUi
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                Text {
                    text: qsTr("Look · presets")
                    color: Theme.t3
                    font.family: Theme.fontUi
                    font.pixelSize: 11
                }
            }
            HoverHandler { id: presetHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { gesturePolicy: TapHandler.WithinBounds; onTapped: presetMenu.openAt(presetBtn, "up") }
        }

        // Sound, Display and Stats: smaller, stacked at the end of the dock.
        Column {
            id: toolStack
            objectName: "pro-tools"
            anchors.right: parent.right
            anchors.top: parent.top
            width: 122
            spacing: 4
            Repeater {
                model: root.toolSections
                delegate: Rectangle {
                    id: toolBtn
                    required property var modelData
                    readonly property bool current: root.tab === modelData.key
                    objectName: "tile-" + modelData.key
                    width: toolStack.width
                    height: (root.dockHeight - 8) / 3
                    radius: 10
                    color: current ? Theme.card3 : toolHover.hovered ? Theme.card2 : Theme.card
                    border.width: current ? 2 : 1
                    border.color: current ? Theme.accent : Theme.stroke
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 8
                        spacing: 7
                        VIcon { name: toolBtn.modelData.icon; size: 14; color: toolBtn.current ? Theme.accent : Theme.t2 }
                        Text {
                            text: toolBtn.modelData.name
                            color: Theme.t1
                            font.family: Theme.fontUi
                            font.pixelSize: 12
                            font.weight: Font.Medium
                        }
                        Text {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignRight
                            text: toolBtn.modelData.key === "audio" || toolBtn.modelData.key === "stats" ? root.tileStatus(toolBtn.modelData.key) : ""
                            color: Theme.t3
                            font.family: Theme.fontUi
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                    }
                    HoverHandler { id: toolHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { gesturePolicy: TapHandler.WithinBounds; onTapped: root.toggleSheet(toolBtn.modelData.key) }
                    ToolTip.visible: toolHover.hovered
                    ToolTip.delay: 700
                    ToolTip.text: toolBtn.modelData.about
                }
            }
        }

        Flickable {
            id: tileScroll
            objectName: "pro-tiles"
            anchors.left: presetBtn.right
            anchors.leftMargin: 10
            anchors.right: toolStack.left
            anchors.rightMargin: 10
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            readonly property int count: root.effectSections.length
            readonly property real tileWidth: Math.max(100, (width - 8 * (count - 1)) / count)
            contentWidth: count * tileWidth + 8 * (count - 1)
            contentHeight: height
            flickableDirection: Flickable.HorizontalFlick
            interactive: contentWidth > width + 1
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            ScrollBar.horizontal: VScrollBar { }
            Row {
                spacing: 8
                Repeater {
                    model: root.effectSections
                    delegate: EffectTile {}
                }
            }
        }
    }

    // --- the effect panel -----------------------------------------------------------
    // Beside the picture, or (fullscreen quick panel, Home) on its left edge, cut out
    // of the native video window.
    Rectangle {
        id: insp
        objectName: "pro-inspector"
        visible: root.sheetShown || root.overlay
        readonly property bool videoCover: root.overlay
        property real coverRadius: radius
        readonly property var current: root.section(root.tab)
        readonly property color hue: current.hue
        x: root.overlay ? 16 : root.width - root.pad - width
        y: root.overlay ? 16 : root.videoTop
        width: root.overlay ? 400 : root.sheetWidth
        height: root.overlay ? root.height - 32 : root.videoCardHeight
        radius: 18
        color: Theme.card
        border.width: 1
        border.color: Theme.stroke2
        clip: true
        // A click on the panel's own background is not a click on the picture.
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onWheel: wheel => wheel.accepted = true }

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // Every effect as an icon, so the panel can switch without the dock
            // (the dock is hidden in fullscreen). A dot marks the ones switched on.
            RowLayout {
                objectName: "pro-panel-switcher"
                Layout.fillWidth: true
                Layout.leftMargin: 10
                Layout.rightMargin: 10
                Layout.topMargin: 10
                Layout.bottomMargin: 8
                spacing: 2
                Repeater {
                    model: root.sections
                    delegate: Item {
                        id: chip
                        required property var modelData
                        readonly property bool current: root.tab === modelData.key
                        objectName: "pro-tab-" + modelData.key
                        Layout.fillWidth: true
                        implicitHeight: 36
                        Rectangle {
                            anchors.centerIn: parent
                            width: Math.min(parent.width, 36); height: 36; radius: 11
                            color: chip.current ? Theme.accentSoft : chipHover.hovered ? Qt.rgba(1, 1, 1, 0.05) : "transparent"
                        }
                        VIcon {
                            anchors.centerIn: parent
                            name: chip.modelData.icon
                            size: 16
                            color: chip.current ? Theme.accent : chipHover.hovered ? Theme.t1 : Theme.t3
                        }
                        Rectangle {
                            visible: root.tileSwitchable(chip.modelData.key) && root.tileOn(chip.modelData.key)
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            width: 5; height: 5; radius: 2.5
                            color: Theme.ok
                        }
                        HoverHandler { id: chipHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { gesturePolicy: TapHandler.WithinBounds; onTapped: root.tab = chip.modelData.key }
                        ToolTip.visible: chipHover.hovered
                        ToolTip.delay: 300
                        ToolTip.text: chip.modelData.name
                    }
                }
            }
            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.stroke }

            // What this panel is, in one sentence.
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 16
                Layout.rightMargin: 12
                Layout.topMargin: 14
                Layout.bottomMargin: 6
                spacing: 12
                Rectangle {
                    Layout.alignment: Qt.AlignTop
                    implicitWidth: 42; implicitHeight: 42; radius: 13
                    color: Qt.rgba(insp.hue.r, insp.hue.g, insp.hue.b, 0.16)
                    VIcon { anchors.centerIn: parent; name: insp.current.icon; size: 20; color: insp.hue }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        objectName: "pro-panel-title"
                        Layout.fillWidth: true
                        text: insp.current.name
                        color: Theme.t1
                        font.family: Theme.fontUi
                        font.pixelSize: 18
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    Text {
                        Layout.fillWidth: true
                        text: insp.current.about
                        color: Theme.t2
                        font.family: Theme.fontUi
                        font.pixelSize: 12
                        wrapMode: Text.WordWrap
                    }
                }
                VButton {
                    objectName: "pro-panel-close"
                    Layout.alignment: Qt.AlignTop
                    visible: !root.overlay
                    icon: true
                    ghost: true
                    iconName: "x"
                    tip: qsTr("Close")
                    onClicked: root.tab = ""
                }
            }

            Flickable {
                id: inspFlick
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.topMargin: 6
                contentHeight: body.implicitHeight
                clip: true
                ScrollBar.vertical: VScrollBar {
                    id: inspectorScroll
                    objectName: "pro-inspector-scrollbar"
                    wide: root.tab === "color" || root.qualityTab
                }

                ColumnLayout {
                    id: body
                    width: parent.width - 24 - ((root.qualityTab || root.tab === "stats" || (root.tab === "color" && inspectorScroll.size < 1)) ? inspectorScroll.implicitWidth : 0)
                    x: 12
                    spacing: 6

                    // --- Stats: signal, processing order, GPU stages, frame pacing ---
                    ColumnLayout {
                        id: statsCol
                        objectName: "pro-stats"
                        Layout.fillWidth: true
                        spacing: 10
                        visible: root.tab === "stats"
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.leftMargin: 10
                            Layout.rightMargin: 10
                            implicitHeight: chainCol.implicitHeight + 20
                            objectName: "pro-processing-order"
                            // The design draws the chain bar on the 画质 tab only.
                            // Leave the controls a usable scroll area in short windows.
                            visible: true
                            radius: 12
                            color: Theme.tint(0.03)
                            border.width: 1
                            border.color: Theme.stroke
                            ColumnLayout {
                                id: chainCol
                                anchors.fill: parent
                                anchors.margins: 10
                                spacing: 7
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    VEyebrow { text: qsTr("实时画质管线"); Layout.fillWidth: true; Layout.minimumWidth: 0; wrapMode: Text.Wrap }
                                    Text {
                                        readonly property bool hasBudget: veyra.chainTotalMsKnown === true && veyra.stageBudgetMs > 0
                                        readonly property real headroom: hasBudget ? (veyra.stageBudgetMs - veyra.chainTotalMs) : 0
                                        visible: hasBudget
                                        text: headroom >= 0 ? qsTr("余量 %1 ms").arg(headroom.toFixed(1)) : qsTr("超预算 %1 ms").arg(Math.abs(headroom).toFixed(1))
                                        color: headroom < 0 ? Theme.err : headroom < 2.0 ? Theme.warn : Theme.ok
                                        font.family: Theme.fontMono; font.pixelSize: 11; font.weight: Font.Medium
                                    }
                                    Text { visible: !(veyra.chainTotalMsKnown === true && veyra.stageBudgetMs > 0); text: qsTr("点击定位"); color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 11 }
                                }
                                Flow {
                                    Layout.fillWidth: true
                                    spacing: 2
                                    // .c.io: the chain starts at the input, which is not a node.
                                    Rectangle {
                                        width: inChip.implicitWidth + 18
                                        height: 24
                                        radius: 99
                                        color: "transparent"
                                        border.width: 1
                                        border.color: Theme.stroke
                                        Text {
                                            id: inChip
                                            anchors.centerIn: parent
                                            text: veyra.sourceSummary && veyra.sourceSummary.length > 0 ? veyra.sourceSummary : qsTr("输入")
                                            color: Theme.t3
                                            font.family: Theme.fontUi
                                            font.pixelSize: 11
                                        }
                                    }
                                    Repeater {
                                        model: root.processingOrder(veyra.chain, root.smartSrOrder)
                                        delegate: Row {
                                            required property var modelData
                                            readonly property var nodeTiming: (veyra.nodeTimings || ({}))[String(modelData.id)] || ({})
                                            readonly property string msBadge: nodeTiming.state === "measured" ? (" " + Number(nodeTiming.ms).toFixed(1) + "ms") : ""
                                            spacing: 2
                                            Text { text: "→"; color: Theme.t3; font.pixelSize: 10; anchors.verticalCenter: parent.verticalCenter }
                                            Rectangle {
                                                width: chipLabel.implicitWidth + 18
                                                height: 24
                                                radius: 99
                                                color: Theme.card3
                                                border.width: 1
                                                border.color: nodeTiming.state === "failed" ? Theme.err : Theme.stroke
                                                opacity: modelData.enabled ? 1.0 : 0.4
                                                Text {
                                                    id: chipLabel
                                                    anchors.centerIn: parent
                                                    text: modelData.label + parent.parent.msBadge
                                                    color: Theme.t1
                                                    font.family: Theme.fontUi
                                                    font.pixelSize: 11
                                                    font.strikeout: !modelData.enabled
                                                }
                                                HoverHandler { cursorShape: Qt.PointingHandCursor }
                                                TapHandler { gesturePolicy: TapHandler.WithinBounds; onTapped: root.locateNode(modelData) }
                                            }
                                        }
                                    }
                                }
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    visible: (veyra.flowBackend || "").length > 0 || (veyra.fgDowngradeLabel || "").length > 0
                                    Text {
                                        visible: (veyra.flowBackend || "").length > 0
                                        text: qsTr("光流：") + (veyra.flowBackend || "")
                                        color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 11
                                        Layout.fillWidth: true; elide: Text.ElideRight
                                    }
                                    VButton {
                                        objectName: "pipeline-fg-downgrade"
                                        visible: (veyra.fgDowngradeLabel || "").length > 0
                                        primary: true
                                        text: veyra.fgDowngradeLabel || ""
                                        onClicked: veyra.applyFgDowngrade()
                                    }
                                }
                            }
                        }
                        // Card 1: signal chain. Reported values only.
                        // A narrow picture column (wide inspector, small window) drops this card
                        // first, so the stage timings beside it keep room to read.
                        Rectangle {
                            id: meter1
                            Layout.fillWidth: true
                            Layout.minimumWidth: 192
                            // Use pixel widths in the same range as the minimum. A ratio
                            // below the minimum is clamped and would squeeze the other cards.
                            Layout.preferredWidth: 210
                            radius: Theme.rCard
                            implicitHeight: children[0].implicitHeight + 28
                            color: Theme.card
                            border.width: 1
                            border.color: Theme.stroke
                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 14
                                spacing: 6
                                RowLayout {
                                    Layout.fillWidth: true
                                    VEyebrow { Layout.fillWidth: true; text: qsTr("信号") }
                                    // 刷新显示器状态: Windows HDR, refresh rate and variable refresh are
                                    // read on events only (startup, a display or monitor change, the
                                    // 可变刷新 switch turned on); this asks the driver again.
                                    Item {
                                        implicitWidth: 22; implicitHeight: 22
                                        VButton {
                                            objectName: "pro-display-refresh"
                                            anchors.fill: parent
                                            visible: !veyra.displayChecking
                                            icon: true; ghost: true; iconName: "refresh"; tip: qsTr("刷新显示器状态")
                                            onClicked: veyra.recheckDisplay()
                                        }
                                        VSpinner { anchors.centerIn: parent; visible: veyra.displayChecking }
                                    }
                                }
                                GridLayout {
                                    Layout.fillWidth: true
                                    columns: 2
                                    columnSpacing: 14
                                    rowSpacing: 4
                                    Text { text: qsTr("输入"); color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 12 }
                                    Text {
                                        Layout.fillWidth: true
                                        text: veyra.sourceSummary.length > 0
                                              ? veyra.sourceSummary + " · " + veyra.sourceFps.toFixed(2)
                                              : "—"
                                        color: Theme.t1; font.family: Theme.fontMono; font.pixelSize: 12
                                        horizontalAlignment: Text.AlignRight
                                    }
                                    Text { text: qsTr("输出"); color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 12 }
                                    Text {
                                        Layout.fillWidth: true
                                        text: veyra.outputSummary.length > 0 ? veyra.outputSummary : "—"
                                        color: Theme.t1; font.family: Theme.fontMono; font.pixelSize: 12
                                        horizontalAlignment: Text.AlignRight
                                    }
                                    Text { text: qsTr("光流"); color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 12 }
                                    Text {
                                        Layout.fillWidth: true
                                        text: veyra.flowBackend.length > 0 ? veyra.flowBackend : qsTr("未执行")
                                        color: Theme.t1; font.family: Theme.fontMono; font.pixelSize: 12
                                        horizontalAlignment: Text.AlignRight
                                    }
                                    Text { text: qsTr("色彩"); color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 12 }
                                    Text {
                                        Layout.fillWidth: true
                                        text: veyra.colorStatus.length > 0 ? veyra.colorStatus : "—"
                                        color: Theme.t1; font.family: Theme.fontMono; font.pixelSize: 12
                                        horizontalAlignment: Text.AlignRight
                                        elide: Text.ElideRight
                                    }
                                    // The shown monitor: the video's while playing, otherwise the window's.
                                    Text { text: qsTr("系统 HDR"); color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 12 }
                                    Text {
                                        objectName: "pro-display-hdr"
                                        Layout.fillWidth: true
                                        text: veyra.displayHdr > 0 ? qsTr("开") : veyra.displayHdr === 0 ? qsTr("关") : qsTr("未知")
                                        color: Theme.t1; font.family: Theme.fontMono; font.pixelSize: 12
                                        horizontalAlignment: Text.AlignRight
                                    }
                                    Text { text: qsTr("可变刷新"); color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 12 }
                                    Text {
                                        objectName: "pro-display-vrr"
                                        Layout.fillWidth: true
                                        text: veyra.vrrSummary + (veyra.displayRefreshHz > 0 ? " · " + veyra.displayRefreshHz.toFixed(0) + " Hz" : "")
                                        color: veyra.vrrState >= 4 ? Theme.ok : Theme.t1; font.family: Theme.fontMono; font.pixelSize: 12
                                        horizontalAlignment: Text.AlignRight
                                        elide: Text.ElideRight
                                    }
                                    // Network / server playback (#48): buffer, download speed, reconnects.
                                    Text { visible: veyra.networkActive; text: qsTr("网络"); color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 12 }
                                    Text {
                                        objectName: "pro-network-summary"
                                        visible: veyra.networkActive
                                        Layout.fillWidth: true
                                        text: veyra.networkSummary
                                        color: veyra.networkHolding ? Theme.warn : Theme.t1; font.family: Theme.fontMono; font.pixelSize: 12
                                        horizontalAlignment: Text.AlignRight
                                        // The card is narrow: the three figures wrap instead of losing the last one.
                                        wrapMode: Text.WordWrap
                                        maximumLineCount: 3
                                        elide: Text.ElideRight
                                    }
                                }
                                Item { Layout.fillHeight: true }
                            }
                        }

                        // Card 2: per-stage GPU cost. Only stages the engine actually timed are
                        // listed; a stage with no measurement is drawn as unmeasured.
                        Rectangle {
                            id: meter2
                            objectName: "pro-meter-stages"
                            readonly property var stageRows: veyra.stageTimings
                            // Too narrow for label, bar and value side by side in two columns: the
                            // bars and the budget note go, the values stay.
                            readonly property bool narrow: width < 380
                            clip: true
                            Layout.fillWidth: true
                            Layout.preferredWidth: 300
                            radius: Theme.rCard
                            implicitHeight: children[0].implicitHeight + 28
                            color: Theme.card
                            border.width: 1
                            border.color: Theme.stroke
                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 14
                                spacing: 5
                                RowLayout {
                                    Layout.fillWidth: true
                                    VEyebrow { text: qsTr("GPU 阶段耗时 · 最近一秒平均"); Layout.fillWidth: true }
                                    Text {
                                        visible: !meter2.narrow
                                        text: qsTr("预算 ") + veyra.stageBudgetMs.toFixed(1) + qsTr(" ms / 源帧")
                                        color: Theme.t3
                                        font.family: Theme.fontMono
                                        font.pixelSize: 11
                                    }
                                }
                                // Compact 1-line signal fallback when narrow window hides the left Signal card.
                                RowLayout {
                                    visible: !meter1.visible
                                    Layout.fillWidth: true
                                    spacing: 6
                                    Text {
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        color: Theme.t3
                                        font.family: Theme.fontMono
                                        font.pixelSize: 10
                                        text: (veyra.sourceSummary.length > 0 ? veyra.sourceSummary + " · " + veyra.sourceFps.toFixed(0) + "p" : "—")
                                              + (veyra.colorStatus.length > 0 ? " · " + veyra.colorStatus : "")
                                              + (veyra.displayRefreshHz > 0 ? " · " + Math.round(veyra.displayRefreshHz) + "Hz" : "")
                                    }
                                }
                                // Switch to one column when two complete translated readings do not fit.
                                GridLayout {
                                    id: stageGrid
                                    objectName: "pro-stage-grid"
                                    // The label column fits the longest stage name in the interface
                                    // language (52px held two Chinese characters; translations run longer).
                                    FontMetrics { id: stageLabelMetrics; font.family: Theme.fontUi; font.pixelSize: Theme.fsSmall }
                                    readonly property real stageLabelWidth: {
                                        let w = 52
                                        for (const r of meter2.stageRows) w = Math.max(w, Math.ceil(stageLabelMetrics.advanceWidth(r.label || "")) + 6)
                                        return w
                                    }
                                    // The value column fits "000.0 ms" and the unmeasured word in the interface
                                    // language (a fixed 48px let the English "Not measured" run out of the card).
                                    FontMetrics { id: stageValueMetrics; font.family: Theme.fontMono; font.pixelSize: 11 }
                                    readonly property real stageValueWidth: Math.min(120, Math.ceil(Math.max(stageValueMetrics.advanceWidth("000.0 ms"), stageValueMetrics.advanceWidth(qsTr("未测量")))) + 2)
                                    Layout.fillWidth: true
                                    columns: meter2.width - 28 >= 2 * (stageLabelWidth + stageValueWidth + 16) + 16 ? 2 : 1
                                    columnSpacing: 16
                                    rowSpacing: 6
                                    flow: GridLayout.TopToBottom
                                    rows: Math.max(1, Math.ceil(meter2.stageRows.length / columns))
                                // The model is the row count, not the list: the list is a new array on
                                // every snapshot, and a list model rebuilt the rows each time, so every
                                // bar restarted from 0 (the 0 / 5.8 / 0 / 5.8 flicker in the field).
                                Repeater {
                                    model: meter2.stageRows.length
                                    delegate: RowLayout {
                                        id: stageRow
                                        required property int index
                                        readonly property var modelData: meter2.stageRows[index] || ({ label: "", ms: 0, fraction: 0, measured: false, color: "transparent" })
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: 1
                                        spacing: 8
                                        Text {
                                            Layout.preferredWidth: stageGrid.stageLabelWidth
                                            Layout.minimumWidth: Math.min(stageGrid.stageLabelWidth, Math.max(0, stageRow.width - stageGrid.stageValueWidth - 16))
                                            text: modelData.label
                                            color: Theme.t2
                                            font.family: Theme.fontUi
                                            font.pixelSize: Theme.fsSmall
                                            elide: Text.ElideRight
                                        }
                                        Item {
                                            Layout.fillWidth: true
                                            visible: !meter2.narrow
                                            implicitHeight: 5
                                            Rectangle {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: parent.width
                                                height: 5
                                                radius: 9
                                                color: Theme.tint(0.09)
                                                Rectangle {
                                                    objectName: "stage-bar-fill"
                                                    width: root.barsArmed ? Math.round(parent.width * (root.barsSettled ? liveFraction.value : Math.max(0, Math.min(1, modelData.fraction)))) : 0
                                                    height: parent.height
                                                    radius: 9
                                                    color: modelData.color
                                                    VTelemetryValue {
                                                        id: liveFraction
                                                        targetValue: Math.max(0, Math.min(1, modelData.fraction))
                                                        animate: root.barsSettled && stageRow.visible && !Theme.reduced
                                                        duration: 800
                                                    }
                                                    Behavior on width { enabled: stageRow.visible && !root.barsSettled; SequentialAnimation {
                                                        PauseAnimation { duration: root.barsSettled ? 0 : Theme.d(120 + stageRow.index * 60) }
                                                        NumberAnimation { duration: Theme.d(800); easing.bezierCurve: Theme.springSoft } } }
                                                }
                                            }
                                        }
                                        Text {
                                            Layout.preferredWidth: stageRow.parent ? stageRow.parent.stageValueWidth : 48
                                            Layout.minimumWidth: Math.min(stageGrid.stageValueWidth, stageRow.width * 0.54)
                                            elide: Text.ElideRight
                                            text: modelData.measured ? modelData.ms.toFixed(1) + " ms" : qsTr("未测量")
                                            HoverHandler { id: stageValueHover }
                                            ToolTip.visible: stageValueHover.hovered && modelData.measured
                                            ToolTip.text: modelData.label + " · " + qsTr("平均 ") + modelData.ms.toFixed(2) + " ms · P95 " + (modelData.p95 || 0).toFixed(2) + qsTr(" ms（最近一秒）")
                                            color: modelData.measured ? Theme.t1 : Theme.t3
                                            font.family: Theme.fontMono
                                            font.pixelSize: 11
                                            horizontalAlignment: Text.AlignRight
                                        }
                                    }
                                }
                                }
                                Item { Layout.fillHeight: true }
                            }
                        }

                        // Card 3: frame rate and cadence.
                        Rectangle {
                            id: meter3
                            readonly property bool wide: width >= 380
                            Layout.fillWidth: true
                            Layout.preferredWidth: 230
                            radius: Theme.rCard
                            implicitHeight: children[0].implicitHeight + 28
                            color: Theme.card
                            border.width: 1
                            border.color: Theme.stroke
                            ColumnLayout {
                                id: meter3Content
                                anchors.fill: parent
                                anchors.margins: 14
                                spacing: 6
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 12
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        Layout.alignment: Qt.AlignTop
                                        spacing: 6
                                        VEyebrow { text: qsTr("帧率与节奏") }

                                        // The submit rate is the headline, as an overlay such as RTSS shows
                                        // it: both count Present calls. Panel scanout is not measured, so
                                        // there is no separate display rate (it only ever said 未测). The
                                        // 1% low is the 99th-percentile present interval of the last 10 s.
                                        RowLayout {
                                            spacing: 6
                                            Text {
                                                objectName: "fps-submit"
                                                text: veyra.submitFpsKnown ? veyra.submitFps.toFixed(1) : qsTr("未测")
                                                color: veyra.submitFpsKnown ? Theme.ok : Theme.t3
                                                font.family: Theme.fontMono
                                                font.pixelSize: 22
                                                font.weight: Font.DemiBold; font.variableAxes: Theme.axesDemiBold
                                            }
                                            Text { text: veyra.submitFpsLabel + " fps"; color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 11 }
                                            Rectangle { implicitWidth: 1; implicitHeight: 12; color: Theme.stroke2 }
                                            Text {
                                                objectName: "fps-low1"
                                                text: veyra.submitLowFpsKnown ? veyra.submitLowFps.toFixed(1) : "—"
                                                color: Theme.t1
                                                font.family: Theme.fontMono
                                                font.pixelSize: 13
                                                font.weight: Font.DemiBold; font.variableAxes: Theme.axesDemiBold
                                            }
                                            Text { text: qsTr("1% low"); color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 11 }
                                        }
                                        // Frame-time line (design .spark): submit interval over the last
                                        // 12 s, the dashed line is the source frame budget.
                                        Canvas {
                                            id: spark
                                            objectName: "fps-sparkline"
                                            visible: meter3.wide
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 24
                                            readonly property var points: veyra.frameTimes
                                            onPointsChanged: requestPaint()
                                            onWidthChanged: requestPaint()
                                            Connections { target: Theme; function onPaletteNameChanged() { spark.requestPaint() } }
                                            onPaint: {
                                                const g = getContext("2d"); g.reset()
                                                const pts = points || []
                                                const budget = veyra.stageBudgetMs
                                                if (pts.length < 2) return
                                                let lo = budget > 0 ? budget : pts[0], hi = lo
                                                for (const v of pts) { lo = Math.min(lo, v); hi = Math.max(hi, v) }
                                                const pad = Math.max(0.5, (hi - lo) * 0.2); lo -= pad; hi += pad
                                                const y = v => height - 2 - (v - lo) / (hi - lo) * (height - 4)
                                                if (budget > 0) {
                                                    g.strokeStyle = Theme.tint(0.14); g.lineWidth = 1; g.setLineDash([3, 3])
                                                    g.beginPath(); g.moveTo(0, y(budget)); g.lineTo(width, y(budget)); g.stroke(); g.setLineDash([])
                                                }
                                                const x = i => i / 47 * width + (48 - pts.length) / 47 * width
                                                const grad = g.createLinearGradient(0, 0, 0, height)
                                                grad.addColorStop(0, Qt.rgba(61 / 255, 220 / 255, 132 / 255, 0.25)); grad.addColorStop(1, Qt.rgba(61 / 255, 220 / 255, 132 / 255, 0))
                                                g.beginPath(); pts.forEach((v, i) => i ? g.lineTo(x(i), y(v)) : g.moveTo(x(i), y(v)))
                                                g.lineTo(x(pts.length - 1), height); g.lineTo(x(0), height); g.closePath(); g.fillStyle = grad; g.fill()
                                                g.beginPath(); pts.forEach((v, i) => i ? g.lineTo(x(i), y(v)) : g.moveTo(x(i), y(v)))
                                                g.strokeStyle = Theme.ok; g.lineWidth = 1.5; g.stroke()
                                            }
                                        }
                                        GridLayout {
                                            visible: meter3.wide
                                            Layout.fillWidth: true
                                            columns: 2
                                            columnSpacing: 14
                                            rowSpacing: 3
                                            Text { text: qsTr("进程内待呈现"); color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 12 }
                                            Text {
                                                Layout.fillWidth: true
                                                text: veyra.queuedFramesKnown ? veyra.queuedFrames.toFixed(0) + qsTr(" 帧") : qsTr("未测")
                                                color: Theme.t1; font.family: Theme.fontMono; font.pixelSize: 12
                                                horizontalAlignment: Text.AlignRight
                                            }
                                            Text { text: qsTr("跳过源帧"); color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 12 }
                                            Text {
                                                Layout.fillWidth: true
                                                text: String(veyra.skippedFrames)
                                                color: Theme.t1; font.family: Theme.fontMono; font.pixelSize: 12
                                                horizontalAlignment: Text.AlignRight
                                            }
                                        }
                                        PerfOrbs { visible: !meter3.wide; size: 44; spacing: 8; onDiagnosticsRequested: root.requestDiagnostics() }
                                    }
                                    PerfOrbs { visible: meter3.wide; size: 50; Layout.alignment: Qt.AlignVCenter; onDiagnosticsRequested: root.requestDiagnostics() }
                                }
                                StatusSummary { Layout.fillWidth: true }
                            }
                        }
                    }

                    // --- 画质 -------------------------------------------------
                    ColumnLayout {
                        id: qualityCol
                        Layout.fillWidth: true
                        spacing: 6
                        visible: root.qualityTab

                        // The design builds the inspector from accordion cards, not
                        // flat rows: an icon, a title, a live summary line, a switch
                        // and a chevron, with nested groups inside.
                        VAccordion {
                            objectName: "list-video-denoise"
                            id: denoiseCard
                            visible: root.tab === "denoise"
                            open: true
                            Layout.fillWidth: true
                            glyph: "sparkles"
                            hue: "#62CDB7"
                            title: qsTr("视频降噪")
                            summary: veyra.videoDenoiseEnabled ? qsTr("已开启") : qsTr("已关闭")
                            on: !!veyra.videoDenoiseEnabled
                            onToggled: checked => veyra.videoDenoiseEnabled = checked

                            VideoDenoiseEditor {
                                Layout.fillWidth: true
                                namePrefix: "list-denoise"
                                params: veyra.videoDenoiseParams || ({})
                                enabled: !!veyra.videoDenoiseEnabled
                                onEdited: (channel, amount) => veyra.setVideoDenoiseStrength(channel, amount)
                            }
                        }
                        // Spatial anti-aliasing (#53) runs at source size right after the
                        // input conversion, in front of SR, so jaggies are never enlarged.
                        VAccordion {
                            objectName: "list-anti-alias"
                            id: aaCard
                            visible: root.tab === "edges"
                            open: true
                            Layout.fillWidth: true
                            glyph: "type"
                            hue: "#7FD4FF"
                            title: qsTr("抗锯齿")
                            summary: veyra.antiAliasEnabled ? veyra.antiAliasParams.summary : qsTr("已关闭")
                            on: veyra.antiAliasEnabled
                            onToggled: on => veyra.antiAliasEnabled = on
                            AntiAliasEditor {
                                Layout.fillWidth: true
                                namePrefix: "list-aa"
                                params: veyra.antiAliasParams
                                onEdited: (key, amount) => veyra.setAntiAliasParameter(key, amount)
                            }
                        }

                        VAccordion {
                            id: srCard
                            objectName: "list-sr"
                            visible: root.tab === "upscale"
                            Layout.fillWidth: true
                            glyph: "sparkles"
                            hue: "#4F7BFF"
                            title: qsTr("AI 超分辨率")
                            switchAvailable: Support.available(veyra, "sr")
                            headerActions: VTag {
                                visible: veyra.running === true && veyra.applying !== true && veyra.srEnabled === true && veyra.srActive === false
                                text: veyra.srUnscaled4kNotice === true ? qsTr("当前源已是 4K，未放大") : qsTr("直通未生效")
                                kind: "warn"
                            }
                            summary: !switchAvailable ? Support.reason(veyra, "sr") : (veyra.srEnabled ? (veyra.srBackendChoices?.find(o => o.id === veyra.srAlgorithmOf(veyra.videoSrQuality))?.label || qsTr("RTX 视频超分")) : qsTr("已关闭"))
                                     + " · " + veyra.srTargetLabel
                                     + (supersampleShown ? "→" + (veyra.srOutput === 1 ? qsTr("片源尺寸") : ["", "", "2K", "4K", "5K", "6K", "7K"][veyra.srOutput]) : "")
                                     + (dualShown ? "→" + (veyra.srPrescale >= 150 ? (veyra.srPrescale - 100) + "%" : ["", "720p", "900p", "1080p", "1440p"][veyra.srPrescale]) + "→" + ["", "2K", "4K", "8K", "5K", "6K", "7K"][veyra.dualSrTargetIndex] : "")
                                     + (rtxVideoSr ? " · " + veyra.srQualityLabel(veyra.videoSrQuality, false) + (dualShown ? " / " + secondLabel : "")
                                        : dualShown ? " · " + qsTr("第二次 %1").arg(secondLabel) : "")
                            // Base target, then the supersample shrink (RTX Video SR), or the double SR
                            // reduction and second target while double SR is on (any algorithm), then the
                            // tier and the second algorithm. Each kept value is hidden while its mode is off.
                            readonly property bool rtxVideoSr: veyra.srAlgorithmOf(veyra.videoSrQuality).startsWith("rtx")
                            readonly property bool deblur: veyra.srAlgorithmOf(veyra.videoSrQuality) === "rtx-db"
                            readonly property bool supersampleShown: !deblur && !veyra.dualSrEnabled && veyra.srOutput > 0 && rtxVideoSr
                            readonly property bool dualShown: !deblur && veyra.dualSrEnabled && veyra.srPrescale > 0
                                && veyra.srAlgorithmOf(veyra.dualSrQuality) !== "rtx-db"
                            // "高码率 超高" for an RTX family, the algorithm name for DLSS SR / FSR.
                            readonly property string secondLabel: veyra.srQualityLabel(veyra.dualSrQuality, true)
                                || veyra.srBackendChoices?.find(o => o.id === veyra.srAlgorithmOf(veyra.dualSrQuality))?.label || ""
                            on: veyra.srEnabled
                            open: true
                            onToggled: on => veyra.srEnabled = on

                            VRow {
                                label: qsTr("超分算法")
                                VSelect {
                                    objectName: "list-sr-backend"
                                    implicitWidth: 210 // the RTX Video SR family names need more than the default 150
                                    options: veyra.srBackendChoices || []
                                    value: options.find(o => o.id === veyra.srAlgorithmOf(veyra.videoSrQuality))?.label || ""
                                    // Switching between RTX families keeps the tier.
                                    onPicked: id => veyra.videoSrQuality = veyra.srQualityFor(id, veyra.srTierOf(veyra.videoSrQuality))
                                }
                            }
                            VRow {
                                label: qsTr("DLSS 模型")
                                hint: qsTr("K 保留原有模型；M、L 为 DLSS 4.5。L 针对较低输入分辨率，实际画质与耗时取决于片源。")
                                // Also the model of a DLSS SR second pass under double SR.
                                visible: veyra.videoSrQuality === 0 || (srCard.dualShown && veyra.dualSrQuality === 0)
                                enabled: Support.available(veyra, "sr0")
                                VSelect {
                                    objectName: "list-dlss-sr-model"
                                    options: veyra.dlssSrModelChoices || []
                                    value: options.find(o => o.id === String(veyra.dlssSrModel))?.label || ""
                                    onPicked: id => veyra.dlssSrModel = Number(id)
                                }
                            }
                            SrStageEditor { Layout.fillWidth: true; namePrefix: "list" }


                        }

                        // RTX Video HDR: SDR -> HDR before frame generation. Runs
                        // only on an HDR display path; the status says why not.
                        VAccordion {
                            id: hdrCard
                            objectName: "list-video-hdr"
                            visible: root.tab === "hdr"
                            open: true
                            Layout.fillWidth: true
                            glyph: "sun"
                            hue: "#E58BD9"
                            title: "RTX Video HDR"
                            switchAvailable: Support.available(veyra, "video-hdr")
                            summary: !switchAvailable ? Support.reason(veyra, "video-hdr") : veyra.videoHdr ? (veyra.videoHdrStatus.length > 0 ? veyra.videoHdrStatus : qsTr("已开启")) : qsTr("已关闭")
                            on: veyra.videoHdr
                            onToggled: on => veyra.videoHdr = on
                            // RTX Video HDR is an SDR -> HDR stage: an HDR source
                            // keeps the native HDR path (and the HDR brightness
                            // management), so there is no "convert HDR sources" switch.
                            Repeater {
                                model: [{key:"contrast",label:qsTr("对比度"),from:0,to:200,def:125},
                                        {key:"saturation",label:qsTr("饱和度"),from:0,to:200,def:75},
                                        {key:"middleGray",label:qsTr("中灰"),from:10,to:100,def:44},
                                        {key:"peakNits",label:qsTr("峰值亮度 (nit)"),from:400,to:2000,def:1000}]
                                delegate: VRow {
                                    required property var modelData
                                    enabled: Support.available(veyra, "video-hdr")
                                    opacity: enabled ? 1 : 0.4
                                    label: modelData.label
                                    // modelData.scale turns an integer parameter into a
                                    // readable number (exposure is 1/100 EV); the unit
                                    // lives in the label, so every value stays short
                                    // enough for the rows to line up.
                                    value: modelData.scale
                                        ? (Number(veyra.videoHdrParams[modelData.key] ?? modelData.def) / modelData.scale).toFixed(2)
                                        : String(veyra.videoHdrParams[modelData.key] ?? "—")
                                    VSlider {
                                        objectName: "list-hdr-" + modelData.key
                                        implicitWidth: 120
                                        valueFromModel: true
                                        resettable: true; defaultValue: modelData.def
                                        from: modelData.from; to: modelData.to
                                        value: veyra.videoHdrParams[modelData.key] ?? modelData.def
                                        onMoved: value => veyra.setVideoHdrParameter(modelData.key, Math.round(value))
                                    }
                                }
                            }
                        }

                        // .stage: one NR card, its layers inside (pages-pro.js nrStage):
                        // "N 层依次处理 · 每层参数独立", a bar per layer lit when it
                        // runs, the add button at the bottom of the stage.
                        VAccordion {
                            id: nrStage
                            objectName: "list-nr-stage"
                            visible: root.tab === "enhance"
                            Layout.fillWidth: true
                            glyph: "wand"
                            hue: Theme.accent
                            title: qsTr("AI 画质增强（NR）")
                            summary: veyra.nrLayers.length > 0 ? veyra.nrLayers.length + qsTr(" 层依次处理 · 每层参数独立") : qsTr("未添加 NR 层")
                            // Master switch (field request 2026-10-02): every layer off
                            // at once; on again brings back the layers that were on.
                            enabledSwitch: veyra.nrLayers.length > 0
                            switchAvailable: Support.available(veyra, "nr")
                            switchObjectName: "list-nr-master"
                            on: veyra.nrAnyEnabled
                            bypassed: veyra.nrLayers.length > 0 && !veyra.nrAnyEnabled
                            onToggled: on => veyra.setAllNrEnabled(on)
                            open: true
                            headerActions: [
                                VTag {
                                    visible: veyra.running === true && veyra.applying !== true && veyra.nrAnyEnabled === true && veyra.nrActive === false
                                    text: qsTr("未生效")
                                    kind: "warn"
                                },
                                VTag { text: qsTr("实验"); kind: "exp" },
                                Row {
                                    objectName: "list-nr-count"
                                    spacing: 3
                                    Repeater {
                                        model: veyra.nrLayers
                                        delegate: Rectangle {
                                            required property var modelData
                                            width: 14; height: 4; radius: 3
                                            color: modelData.enabled ? Theme.accent : Theme.tint(0.18)
                                            Behavior on color { ColorAnimation { duration: Theme.d(200) } }
                                        }
                                    }
                                }
                            ]
                            Repeater {
                                // Numeric count preserves delegates during slider edits.
                                model: veyra.nrLayers.length
                                delegate: NrLayerCard {
                                    id: layerCard
                                    required property int index
                                    Layout.topMargin: 4
                                    layerData: veyra.nrLayers[index]
                                    layerNumber: index + 1
                                    layerCount: veyra.nrLayers.length
                                    nrFirst: veyra.lowLatency
                                    onEdited: (nodeIndex,key,amount) => veyra.setNrLayerParameter(nodeIndex,key,amount)
                                    onEnabledEdited: (nodeIndex,enabled) => veyra.setEffectEnabled(nodeIndex,enabled)
                                    onDuplicateRequested: nodeIndex => { root.markPop(layerNumber + 1); root.selectedEffect = veyra.duplicateNrLayer(nodeIndex) }
                                    onRemoveRequested: nodeIndex => {
                                        if (layerCard.layerData.stackRequired) veyra.removeEffect(nodeIndex)
                                        else layerCard.bye(() => veyra.removeEffect(nodeIndex))
                                    }
                                    onOrderEdited: enabled => veyra.lowLatency = enabled
                                }
                            }

                            // .addlayer: dashed, inside the stage; list mode adds and
                            // toggles layers, never reorders them.
                            AddLayerButton {
                                objectName: "list-nr-add"
                                full: veyra.nrLayers.length >= 4
                                label: qsTr("+  添加 NR 层")
                                note: full ? qsTr("（最多 4 层）") : qsTr("（加在 NR ") + veyra.nrLayers.length + qsTr(" 之后 · 最多 4 层）")
                                onAdd: { root.markPop(veyra.nrLayers.length + 1); root.selectedEffect = veyra.addEffect("nr") }
                            }
                            AddLayerButton {
                                objectName: "list-nr-stack-add"
                                readonly property bool hasBase: veyra.nrLayers.some(layer => layer.enabled && !layer.residualStack)
                                full: veyra.nrLayers.length >= 4 || !hasBase
                                label: qsTr("+  添加 NR 残差层")
                                note: veyra.nrLayers.length >= 4 ? qsTr("（最多 4 层）")
                                      : !hasBase ? "（" + qsTr("请先启用上方的原 NR 层") + "）"
                                      : qsTr("（加在 NR ") + veyra.nrLayers.length + qsTr(" 之后 · 最多 4 层）")
                                onAdd: { root.markPop(veyra.nrLayers.length + 1); root.selectedEffect = veyra.addEffect("nr", true) }
                            }

                            // Global NR options sit inside the NR stage, beside its layers
                            // (field request 2026-11-07): each runs once over the whole stack.
                            // Stage-5 output stabiliser. Global, not per-layer: it
                            // runs once after the whole NR stack. Default off, and
                            // off means the pass is never even dispatched.
                            VAccordion {
                                objectName: "list-output-stabiliser"
                                Layout.fillWidth: true
                                Layout.topMargin: 4
                                visible: veyra.nodeMode === 0
                                title: qsTr("输出稳定器 · 抗闪烁")
                                glyph: "shield"; hue: Theme.accent
                                summary: veyra.nrHoldStrength > 0
                                         ? qsTr("已开启 · 强度 ") + Math.round(veyra.nrHoldStrength * 100) + "%"
                                         : qsTr("默认关闭 · 只稳住没变化的画面，动的地方不拖影")
                                on: veyra.nrHoldStrength > 0
                                onToggled: on => veyra.nrHoldStrength = on ? 0.8 : 0
                                Text {
                                    Layout.fillWidth: true
                                    text: qsTr("比较源画面与上一帧：没有明显变化的像素沿用上一帧输出，明显变化的位置直接用新结果。") +
                                          qsTr("不重投影、不用光流，所以运动区域不会拖影。放在最后一层 NR 之后、超分与补帧之前。")
                                    wrapMode: Text.WordWrap
                                    color: Theme.t3
                                    font.family: Theme.fontUi; font.pixelSize: 11
                                }
                                VRow {
                                    label: qsTr("稳定强度")
                                    hint: qsTr("越高越稳，过高会显得发闷")
                                    visible: veyra.nrHoldStrength > 0
                                    value: Math.round(veyra.nrHoldStrength * 100) + "%"
                                    VSlider {
                                        objectName: "list-hold-strength"
                                        valueFromModel: true // the model keeps its binding after user input
                                        implicitWidth: 110
                                        from: 0.1; to: 1.0; inputScale: 100
                                        value: veyra.nrHoldStrength
                                        onMoved: value => veyra.nrHoldStrength = value
                                    }
                                }
                                VRow {
                                    label: qsTr("变化容差")
                                    hint: qsTr("越小越敏感，越大稳得越多")
                                    visible: veyra.nrHoldStrength > 0
                                    value: Number(veyra.nrHoldTolerance).toFixed(3)
                                    VSlider {
                                        objectName: "list-hold-tolerance"
                                        valueFromModel: true // the model keeps its binding after user input
                                        implicitWidth: 110
                                        inputDecimals: 3
                                        from: 0.005; to: 0.10
                                        value: veyra.nrHoldTolerance
                                        onMoved: value => veyra.nrHoldTolerance = value
                                    }
                                }
                            }

                            // NR inference reuse (src/pipeline/NrReuse.h). Global like the
                            // stabiliser and realtime preview only; default off, and off
                            // builds no reuse pass at all.
                            VAccordion {
                                objectName: "list-nr-reuse"
                                Layout.fillWidth: true
                                Layout.topMargin: 4
                                visible: veyra.nodeMode === 0
                                title: qsTr("AI 增强省性能模式（隔帧复用）")
                                glyph: "zap"; hue: Theme.accent
                                summary: veyra.nrReuseMode === 0
                                         ? qsTr("默认关闭 · 画面变化小时借用上一帧结果，最高省 30–50% 耗时")
                                         : veyra.nrReuseStatus.length > 0 ? veyra.nrReuseStatus
                                         : veyra.nrReuseMode === 1 ? qsTr("已开启 · 自动")
                                         : qsTr("已开启 · 每 ") + veyra.nrReuseMode + qsTr(" 帧复用 1 帧")
                                on: veyra.nrReuseMode !== 0
                                onToggled: on => veyra.nrReuseMode = on ? 1 : 0
                                Text {
                                    Layout.fillWidth: true
                                    text: qsTr("画面变化不大时借用上一帧 AI 增强结果并按运动对齐叠加，大幅降低显卡压力。60fps 以上或 4K 掉帧时推荐开启；高速甩镜头若觉有残影可关闭。导出和暂停单帧始终逐帧完整处理。")
                                    wrapMode: Text.WordWrap
                                    color: Theme.t3
                                    font.family: Theme.fontUi; font.pixelSize: 11
                                }
                                VRow {
                                    label: qsTr("复用方式")
                                    hint: qsTr("自动：只在显卡跟不上时启用；手动：按固定比例省性能")
                                    visible: veyra.nrReuseMode !== 0
                                    VSelect {
                                        objectName: "list-nr-reuse-mode"
                                        implicitWidth: 210
                                        options: [
                                            { id: "1", label: qsTr("自动（推荐）") },
                                            { id: "2", label: qsTr("手动 1/2 · 每 2 帧复用 1 帧") },
                                            { id: "3", label: qsTr("手动 1/3 · 每 3 帧复用 1 帧") },
                                            { id: "4", label: qsTr("手动 1/4 · 每 4 帧复用 1 帧") }
                                        ]
                                        value: (options.find(o => o.id === String(veyra.nrReuseMode)) || options[0]).label
                                        onPicked: id => veyra.nrReuseMode = Number(id)
                                    }
                                }
                            }

                            VRow {
                                visible: veyra.nodeMode === 0 && veyra.opticalFlowChoice === 1
                                label: qsTr("AMD 光流省性能档")
                                hint: qsTr("纯开画质增强时可减半光流分辨率、明显降低 4K 掉帧（与补帧页同步）")
                                VSwitch {
                                    objectName: "list-nr-amd-half-shortcut"
                                    checked: veyra.amdFlowHalf
                                    onToggled: checked => veyra.amdFlowHalf = checked
                                }
                            }

                            VAccordion {
                                objectName: "list-global-protection"
                                Layout.fillWidth: true
                                Layout.topMargin: 4
                                visible: veyra.nodeMode===0
                                title: qsTr("NR 全局保护区域")
                                glyph: "shield"; hue: Theme.accent
                                summary: qsTr("区域内排除所有 NR 层")
                                on: veyra.protectionEnabled
                                onToggled: on=>veyra.protectionEnabled=on
                                MaskEditor { namePrefix: "list-protection" }
                            }
                        }

                        // Beauty: face restore and skin smoothing, after the whole NR group
                        // (and its protection). Layers run in order; one face detection
                        // serves all of them.
                        VAccordion {
                            id: beautyStage
                            objectName: "list-beauty-stage"
                            visible: root.tab === "face"
                            open: true
                            Layout.fillWidth: true
                            glyph: "heart"
                            hue: "#FF8FBF"
                            title: qsTr("美颜")
                            summary: veyra.beautyLayers.length === 0 ? qsTr("未添加美颜层 · 人脸原画保护与磨皮")
                                     : !veyra.beautyAnyEnabled ? qsTr("已关闭")
                                     : veyra.beautyStatus.length > 0 ? veyra.beautyStatus
                                     : veyra.beautyLayers.length + qsTr(" 层依次处理")
                            enabledSwitch: veyra.beautyLayers.length > 0
                            switchObjectName: "list-beauty-master"
                            on: veyra.beautyAnyEnabled
                            bypassed: veyra.beautyLayers.length > 0 && !veyra.beautyAnyEnabled
                            onToggled: on => veyra.setAllBeautyEnabled(on)
                            headerActions: VTag { text: qsTr("实验"); kind: "exp" }
                            Repeater {
                                model: veyra.beautyLayers.length
                                delegate: BeautyLayerCard {
                                    id: beautyCard
                                    required property int index
                                    Layout.topMargin: 4
                                    layerData: veyra.beautyLayers[index]
                                    layerNumber: index + 1
                                }
                            }
                            AddLayerButton {
                                objectName: "list-beauty-add"
                                full: veyra.beautyLayers.length >= 6
                                label: qsTr("+  添加美颜层")
                                note: full ? qsTr("（最多 6 层）") : qsTr("（新层默认关闭 · 最多 6 层）")
                                onAdd: { root.markBeautyPop(veyra.beautyLayers.length + 1); root.selectedEffect = veyra.addEffect("beauty") }
                            }
                            // The detection every layer shares, drawn once for the group.
                            BeautyEditor {
                                id: beautyDetectionPanel
                                Layout.fillWidth: true
                                Layout.topMargin: 4
                                visible: veyra.beautyLayers.length > 0
                                namePrefix: "list-beauty-detection"
                                // Only the detection rows: no layer's values here.
                                params: ({})
                                detection: veyra.beautyDetection
                                status: veyra.beautyStatus
                                detectionOnly: true
                                onDetectionEdited: (key, amount) => veyra.setBeautyDetection(key, amount)
                            }
                        }

                        // A refused edit explains itself here rather than in a modal.
                        Text {
                            Layout.fillWidth: true
                            visible: !veyra.chainValid
                            text: veyra.chainError
                            color: Theme.err
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fsSmall
                            wrapMode: Text.WordWrap
                        }
                    }

                    // --- 补帧 -------------------------------------------------
                    // pages-pro.js fg tab: one 补帧 card with its switch ("始终在所有
                    // 画质效果之后"), the optical-flow and presentation groups nested
                    // as sub-panels. Backend choices share the node editor's
                    // bridge contract; FSR 4 requests never silently become 3.1.
                    ColumnLayout {
                        id: fgCol
                        Layout.fillWidth: true
                        spacing: 6
                        visible: root.tab === "fg"
                        objectName: "list-fg-group"

                        VAccordion {
                            id: fgCard
                            objectName: "list-fg-card"
                            readonly property var backendOption: veyra.fgBackendChoices.find(o => o.id === veyra.fgBackendName)
                            instantExpansion: root.onboardingActive
                            Layout.fillWidth: true
                            glyph: "layers"
                            hue: "#3DDC84"
                            title: qsTr("AI 补帧")
                            summary: !switchAvailable ? Support.reason(veyra, "frame-generation") :
                                     qsTr("始终在所有画质效果之后") + (veyra.fgEnabled
                                     ? " · " + veyra.fgMultiplier + "X " + Support.fgBackendShortLabel(backendOption)
                                     : qsTr(" · 已关闭"))
                            switchObjectName: "list-fg-enabled"
                            switchAvailable: veyra.fgEnabled || Support.available(veyra, "frame-generation")
                            headerActions: Row {
                                spacing: 4
                                VTag {
                                    visible: (veyra.fgEffectiveBadge || "").length > 0
                                    text: veyra.fgEffectiveBadge || ""
                                    kind: "warn"
                                }
                                VTag {
                                    visible: veyra.running === true && veyra.applying !== true && veyra.fgEnabled === true && veyra.fgActive === false
                                    text: qsTr("未生效")
                                    kind: "warn"
                                }
                            }
                            on: veyra.fgEnabled
                            onToggled: on => veyra.fgEnabled = on
                            open: true

                            VRow {
                                label: qsTr("补帧方式")
                                hint: veyra.fgProviderText
                                VSelect {
                                    id: fgBackendSelect
                                    objectName: "list-fg-backend"
                                    options: veyra.fgBackendChoices
                                    value: (fgCard.backendOption || options[0] || {}).label || ""
                                    displayValue: Support.fgBackendShortLabel(selectedOption) || value
                                    onPicked: id => veyra.fgBackendName = id
                                }
                            }
                            AnrDownloadRow {}
                            VRow {
                                label: qsTr("补帧运动来源")
                                visible: veyra.fgBackendName !== "vfg" && veyra.fgBackendName !== "amdvfg"
                                hint: veyra.amdFlowObjectForcesMotion ? qsTr("AMD 前景稳流已选用光流") :
                                    qsTr("XeSS 默认零运动；FSR 仍有自身的光流计算")
                                VSeg {
                                    objectName: "list-fg-motion"
                                    enabled: !veyra.amdFlowObjectForcesMotion
                                    options: [{id:"0",label:qsTr("零运动")},{id:"1",label:qsTr("光流")}]
                                    current: String(veyra.fgMotionSource)
                                    onPicked: id => veyra.fgMotionSource = Number(id)
                                }
                            }
                            VRow {
                                label: qsTr("倍率")
                                // 档位与作者原版一致（只有数字档）；自动选择由下方独立开关控制。
                                hint: veyra.fgDisplayHint.length > 0 ? veyra.fgDisplayHint : veyra.fgMaxMultiplier + qsTr("X 为上限")
                                hintColor: veyra.fgDisplayHint.length > 0 ? Theme.warn : Theme.t3
                                VSeg {
                                    visible: veyra.fgBackendName !== "vfg" && veyra.fgBackendName !== "amdvfg"
                                    options: veyra.fgMultiplierChoices
                                    current: String(veyra.fgMultiplier)
                                    onPicked: id => veyra.fgMultiplier = parseInt(id)
                                }
                                VSelect {
                                    objectName: "list-vfg-multiplier"
                                    visible: veyra.fgBackendName === "vfg" || veyra.fgBackendName === "amdvfg"
                                    options: veyra.fgMultiplierChoices
                                    value: String(veyra.fgMultiplier) + "X"
                                    onPicked: id => veyra.fgMultiplier = Number(id)
                                }
                            }
                            VRow {
                                label: qsTr("DLSS 性能模式")
                                visible: veyra.fgBackendName === "dlss"
                                enabled: veyra.dlssgLiteAvailable
                                opacity: enabled ? 1 : 0.5
                                hint: veyra.dlssgLiteHint
                                VSwitch {
                                    objectName: "list-dlssg-lite"
                                    checked: veyra.dlssgLite
                                    onToggled: checked => veyra.dlssgLite = checked
                                }
                            }
                            VRow {
                                label: qsTr("VFG 补帧画质")
                                visible: veyra.fgBackendName === "vfg"
                                hint: qsTr("高：边缘最稳（30→60 推荐）· 混合：关键帧高画质、过渡帧省性能（3X/4X 推荐）· 中 / 低：显卡吃紧时用")
                                VSelect {
                                    objectName: "list-vfg-quality"
                                    options: [{id:"0",label:qsTr("低")},{id:"1",label:qsTr("中")},{id:"2",label:qsTr("高")},{id:"3",label:qsTr("高+中")},{id:"4",label:qsTr("高+低")},{id:"5",label:qsTr("中+低")}]
                                    value: options[veyra.vfgQuality].label
                                    onPicked: id => veyra.vfgQuality = Number(id)
                                }
                            }
                            Rectangle {
                                objectName: "list-fg-effective-banner"
                                visible: (veyra.fgEffectiveBadge || "").length > 0
                                Layout.fillWidth: true
                                Layout.topMargin: 4
                                Layout.bottomMargin: 4
                                implicitHeight: fgEffCol.implicitHeight + 16
                                radius: Theme.rCtl
                                color: Qt.rgba(Theme.warn.r, Theme.warn.g, Theme.warn.b, Theme.light ? 0.13 : 0.14)
                                border.width: 1
                                border.color: Qt.rgba(Theme.warn.r, Theme.warn.g, Theme.warn.b, Theme.light ? 0.40 : 0.42)
                                ColumnLayout {
                                    id: fgEffCol
                                    anchors.fill: parent
                                    anchors.margins: 8
                                    spacing: 3
                                    RowLayout {
                                        spacing: 6
                                        VIcon { name: "alert"; size: 13; color: Theme.warn }
                                        Text {
                                            text: veyra.fgEffectiveBadge || ""
                                            color: Theme.warn
                                            font.family: Theme.fontUi
                                            font.pixelSize: Theme.fsBody
                                            font.weight: Font.DemiBold
                                        }
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        wrapMode: Text.WordWrap
                                        text: veyra.fgEffectiveDetail || ""
                                        color: Theme.t2
                                        font.family: Theme.fontUi
                                        font.pixelSize: Theme.fsSmall
                                    }
                                }
                            }
                            VRow {
                                label: qsTr("VFG 渲染分辨率")
                                visible: veyra.fgBackendName === "vfg" && (veyra.vfgQuality === 1 || veyra.vfgQuality === 3 || veyra.vfgQuality === 5)
                                hint: qsTr("提高「中」档内部运动计算分辨率（默认 540p）：720p/864p 可显著消除树叶与文字模糊且低占用；1080p 适合慢镜头，极快镜头下可能缩小运动捕捉范围（支持 RTX 30 / 40 / 50）")
                                VSelect {
                                    objectName: "list-vfg-flow-resolution"
                                    options: [
                                        {id:"540", label:qsTr("540p（默认）")},
                                        {id:"720", label:qsTr("720p（高清节能）")},
                                        {id:"864", label:qsTr("864p（推荐甜点）")},
                                        {id:"1080", label:qsTr("1080p（极致清晰）")}
                                    ]
                                    value: {
                                        const cur = String(veyra.vfgFlowResolution)
                                        const hit = options.find(o => o.id === cur)
                                        return hit ? hit.label : options[0].label
                                    }
                                    onPicked: id => veyra.vfgFlowResolution = Number(id)
                                }
                            }
                            VRow {
                                label: qsTr("VFG 渲染分辨率")
                                visible: veyra.fgBackendName === "vfg" && veyra.vfgQuality === 2
                                hint: qsTr("实验选项：降低「高」档内部光流短边以节省显卡占用（默认 540p 原画质；如发现果冻或鬼影请切回 540p 默认）")
                                VSelect {
                                    objectName: "list-vfg-high-flow-resolution"
                                    options: [
                                        {id:"540", label:qsTr("540p（默认）")},
                                        {id:"480", label:qsTr("480p（节能 · 实验）")},
                                        {id:"448", label:qsTr("448p（省显卡 · 实验）")}
                                    ]
                                    value: {
                                        const cur = String(veyra.vfgHighFlowResolution)
                                        const hit = options.find(o => o.id === cur)
                                        return hit ? hit.label : options[0].label
                                    }
                                    onPicked: id => veyra.vfgHighFlowResolution = Number(id)
                                }
                            }
                            VRow {
                                label: qsTr("AMD VFG 渲染分辨率")
                                visible: veyra.fgBackendName === "amdvfg"
                                hint: qsTr("调节 DirectML 内部光流短边（原生支持，无需修改二进制）：540p 为原画质默认；480p/384p 可显著降低显卡负载")
                                VSelect {
                                    objectName: "list-amd-vfg-flow-resolution"
                                    options: [
                                        {id:"540", label:qsTr("540p（默认）")},
                                        {id:"480", label:qsTr("480p（节能推荐）")},
                                        {id:"448", label:qsTr("448p（省显卡）")},
                                        {id:"416", label:qsTr("416p（轻载）")},
                                        {id:"384", label:qsTr("384p（极速）")}
                                    ]
                                    value: {
                                        const cur = String(veyra.vfgHighFlowResolution)
                                        const hit = options.find(o => o.id === cur)
                                        return hit ? hit.label : options[0].label
                                    }
                                    onPicked: id => veyra.vfgHighFlowResolution = Number(id)
                                }
                            }
                            VRow {
                                label: qsTr("VFG 自动调控")
                                visible: veyra.fgBackendName === "vfg"
                                enabled: veyra.vfgQuality !== 0 && veyra.fgMultiplier === 2
                                opacity: enabled ? 1 : 0.5
                                hint: qsTr("实时采集 2X 时，当前档来不及赶上屏幕刷新，这一对帧就改用下一档，不丢帧也不加延迟。多占约 2 GB 显存，显存不够时不生效")
                                VSwitch {
                                    objectName: "list-vfg-auto-regulate"
                                    checked: veyra.vfgAutoRegulate
                                    onToggled: checked => veyra.vfgAutoRegulate = checked
                                }
                            }
                            VRow {
                                label: qsTr("文件播放：严格补帧节奏")
                                visible: veyra.sourceKind === "file"
                                hint: qsTr("首张生成帧赶不上显示时间时跳过本组，减少晚帧，可能降低输出帧率。")
                                VSwitch {
                                    checked: veyra.fgStrict
                                    onToggled: checked => veyra.fgStrict = checked
                                }
                            }
                            VRow {
                                objectName: "list-fg-adaptive"
                                label: qsTr("自适应倍率")
                                visible: veyra.fgMultiplier > 2 && (veyra.fgBackendName === "dlss" || veyra.fgBackendName === "anr" || veyra.fgBackendName === "vfg" || veyra.fgBackendName === "amdvfg")
                                hint: qsTr("把所选倍率当上限，按游戏实时帧率逐对选用最接近目标帧率（输出上限或屏幕刷新率）的倍率，游戏掉帧时输出仍保持平稳；不重建补帧 · 默认关闭")
                                VSwitch {
                                    objectName: "list-fg-adaptive-switch"
                                    checked: veyra.fgAdaptive
                                    onToggled: checked => veyra.fgAdaptive = checked
                                }
                            }
                            VRow {
                                objectName: "list-pacing-repair"
                                label: qsTr("修复主机游戏卡顿（帧节奏整理）")
                                visible: veyra.fgBackendName !== "xess"
                                hint: qsTr("专治部分 30 帧主机游戏出帧不均导致的“一顿一顿”；开了补帧仍规律小卡时开启，正常流畅时保持关闭（关了延迟更低）")
                                VSwitch {
                                    objectName: "list-pacing-repair-switch"
                                    checked: veyra.pacingRepair
                                    onToggled: checked => veyra.pacingRepair = checked
                                }
                            }
                            VRow {
                                visible: veyra.fgEnabled
                                enabled: veyra.fgBackendName !== "xess"
                                opacity: enabled ? 1 : 0.45
                                label: qsTr("画面边缘修补")
                                hint: qsTr("默认关闭 · 高速移动时修补画面四周刚进出画面的内容（重影、错位块），纯 VFG 下采用超轻边缘算法不占光流引擎。XeSS 补帧不支持。")
                                VSwitch {
                                    objectName: "list-fg-border-guard"
                                    checked: veyra.edgeRepair
                                    onToggled: checked => veyra.edgeRepair = checked
                                }
                            }
                            VSubGroup {
                                id: fgFlowGroup
                                objectName: "list-fg-flow-group"
                                instantExpansion: root.onboardingActive
                                Layout.fillWidth: true
                                Layout.topMargin: 6
                                label: qsTr("运动追踪（光流）与边缘保护")
                                count: veyra.opticalFlowChoice === 1 ? 7 : 4
                                expanded: true
                                VRow {
                                    label: qsTr("光流算法")
                                    hint: qsTr("补帧与画质增强共用 · 每帧只算一次")
                                    VSelect {
                                        objectName: "list-flow-choice"
                                        options: [Support.option(veyra,"0","NVIDIA NVOF","flow0"),Support.option(veyra,"1","AMD FidelityFX","flow1")]
                                        value: options[veyra.opticalFlowChoice]?.label ?? (veyra.opticalFlowChoice === 2 ? qsTr("GPU DIS 已移除，请重选") : qsTr("未知配置"))
                                        onPicked: id => veyra.setOpticalFlowChoice(Number(id))
                                    }
                                }
                                VRow {
                                    label: qsTr("人物边缘防重影（边缘神盾）")
                                    hint: qsTr("减少 DLSS / FSR / ANR 及光流模式 XeSS 补帧时的人物边缘撕裂与果冻感（VFG 无需开启）")
                                    VSwitch {
                                        objectName: "list-edge-aegis"
                                        checked: veyra.edgeAegis
                                        onToggled: checked => veyra.edgeAegis = checked
                                    }
                                }
                                VRow {
                                    label: qsTr("AMD 光流省性能档")
                                    hint: qsTr("降低动态计算分辨率（约省 50% 光流耗时），4K 仅开画质增强或显卡吃紧时开可明显减掉帧")
                                    visible: veyra.opticalFlowChoice === 1
                                    VSwitch {
                                        objectName: "list-amd-half"
                                        checked: veyra.amdFlowHalf
                                        onToggled: checked => veyra.amdFlowHalf = checked
                                    }
                                }
                                VRow {
                                    label: qsTr("建筑/周期纹理稳流")
                                    hint: qsTr("多尺度相位相关光流与仿射平面稳流，抑制玻璃幕墙、围栏等重复纹理补帧跳变（额外占用约 2–4 ms）")
                                    visible: veyra.opticalFlowChoice === 1
                                    VSwitch {
                                        objectName: "list-amd-flow-pyramid"
                                        checked: veyra.amdFlowPyramid
                                        onToggled: checked => veyra.amdFlowPyramid = checked
                                    }
                                }
                                VRow {
                                    label: qsTr("AMD 前景稳流")
                                    hint: qsTr("追踪人物、载具等前景并平滑背景，减少补帧时的轮廓闪烁。仅在支持外部光流的补帧模式下生效，增加 GPU 开销。")
                                    visible: veyra.opticalFlowChoice === 1
                                    VSwitch {
                                        objectName: "list-amd-flow-object"
                                        checked: veyra.amdFlowObject
                                        onToggled: checked => veyra.amdFlowObject = checked
                                    }
                                }
                                VRow {
                                    label: qsTr("运动估算质量")
                                    VSeg {
                                        objectName: "list-flow-quality"
                                        options: [{ id: "0", label: qsTr("性能") }, { id: "1", label: qsTr("平衡") }, { id: "2", label: qsTr("质量") }]
                                        current: String(veyra.flowQuality)
                                        onPicked: id => veyra.flowQuality = Number(id)
                                    }
                                }
                                DedupModeRow { id: dedupRow; backend: veyra; namePrefix: "list" }
                            }
                            NvidiaLowLatencyEditor { namePrefix: "list" }
                            VRow {
                                visible: !veyra.nvidiaLowLatencyAvailable
                                label: qsTr("低延迟队列")
                                hint: qsTr("减少处理排队")
                                VSwitch {
                                    objectName: "list-low-queue"
                                    checked: veyra.fgLowQueue
                                    onToggled: checked => veyra.fgLowQueue = checked
                                }
                            }
                        }

                        HudProtectControl {
                            objectName: "list-hud-protect"
                            namePrefix: "list"
                            expanded: veyra.hudAllEffects || veyra.hudLock || veyra.hudProtect > 0
                                      || veyra.subtitleHold === true || veyra.fgAntiFlicker === true
                        }
                    }

                    // --- 色彩 -------------------------------------------------
                    // The same real-instance editor is used by the node inspector.
                    ColourPanel {
                        id: colourPanel
                        Layout.fillWidth: true
                        visible: root.tab === "color"
                        api: veyra
                    }

                    // --- 声音 -------------------------------------------------
                    ProAudioPanel {
                        id: audioCol
                        Layout.fillWidth: true
                        visible: root.tab === "audio"
                    }

                    // --- 显示 -------------------------------------------------
                    ProDisplayPanel {
                        id: displayCol
                        Layout.fillWidth: true
                        visible: root.tab === "display"
                    }

                    Item { Layout.preferredHeight: 12 }
                }
            }

            RowLayout {
                objectName: "pro-inspector-footer"
                Layout.fillWidth: true
                Layout.margins: insp.height < 240 ? 6 : 10
                spacing: 8
                VDot { Layout.alignment: Qt.AlignTop; Layout.topMargin: 5; off: !veyra.running; warn: veyra.captureRecovering; err: veyra.failed }
                Text {
                    id: inspectorStatus
                    objectName: "pro-inspector-status"
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    // The engine's idle status asks for a video file; PlayLift has none.
                    text: veyra.hasSource || veyra.failed || veyra.openingSource === true
                          ? veyra.statusText : qsTr("Start a capture card or PS5 stream")
                    color: Theme.t2
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fsSmall
                    wrapMode: Text.Wrap
                    maximumLineCount: insp.height < 240 ? 1 : 4
                    elide: Text.ElideRight
                    HoverHandler { id: inspectorStatusHover }
                    ToolTip.visible: inspectorStatusHover.hovered && inspectorStatus.truncated
                    ToolTip.text: inspectorStatus.text
                }
                VButton {
                    objectName: "pro-reset-current-page"
                    Layout.alignment: Qt.AlignTop
                    ghost: true
                    text: qsTr("Reset all effects")
                    tip: qsTr("Turns every effect off and back to its defaults")
                    onClicked: resetConfirm.open()
                }
            }
        }
    }

    // Test hook (--menu, motion probe "menu"): open a header menu from its button.
    function openTestMenu(name) {
        if (name === "source") sourceMenu.openAt(sourceBtn, "down")
        else if (name === "preset") presetMenu.openAt(presetBtn, "up")
    }
    readonly property real testMenuScale: sourceMenu.motionScale

    PlayerAudioMenu {
        id: proAudioMenu
        objectName: "pro-audio-menu"
        backend: veyra
        onSettingsRequested: root.requestDialog("audio")
    }
    // pages-pro.js data-srcbtn: the open source first (checked), then the ways in.
    VMenu {
        id: sourceMenu
        title: qsTr("片源")
        items: (veyra.sourceName.length > 0
                ? [{ label: (veyra.isCapture ? qsTr("采集卡 · ") : "") + veyra.sourceName, note: veyra.sourceSummary,
                     checked: true, icon: "video", act: "" }] : [])
            .concat([{ label: qsTr("Capture card…"), icon: "video", act: "capture" },
                     { label: qsTr("PS5 Remote Play…"), icon: "gamepad", act: "ps5" },
                     { sep: true },
                     { label: qsTr("Back to sources"), icon: "home", act: "home" }])
        onPicked: (i, o) => {
            if (o.act === "ps5") veyra.openPs5Dialog()
            else if (o.act === "capture") veyra.openCaptureDialog()
            else if (o.act === "home") root.requestPage("home")
        }
    }
    // The design puts 另存为 / 管理 in the professional page's preset menu.
    // presets.js VY.presetMenu(app, anchor, 'list').
    VMenu {
        id: presetMenu
        title: veyra.nodeMode === 1 ? qsTr("节点预设") : qsTr("预设与场景方案")
        readonly property var scenarios: veyra.nodeMode === 0
            ? (veyra.scenarioPresets || []).map(s => ({ label: s.label, note: s.note, tag: qsTr("方案"), scenario: s.id }))
            : []
        items: (scenarios.length > 0 ? [{ head: qsTr("推荐场景方案（按显卡自动适配）") }].concat(scenarios).concat([{ head: qsTr("已保存与内置预设") }]) : [])
            .concat(veyra.presets.filter(p => p.nodeMode === (veyra.nodeMode === 1))
                .map(p => ({ label: p.name, note: p.note, checked: p.name === veyra.currentPresetName,
                             tag: p.builtin ? qsTr("内置") : "", preset: p.index })))
            .concat([{ sep: true },
                     { label: qsTr("把当前设置另存为预设…"), icon: "plus", act: "save" },
                     { label: qsTr("管理预设…"), note: qsTr("重命名 · 复制 · 删除"), icon: "settings", act: "manage" }])
        onPicked: (i, o) => {
            if (o.act) root.requestDialog(o.act)
            else if (o.scenario) veyra.applyScenarioPreset(o.scenario)
            else veyra.applyPresetIndex(o.preset)
        }
    }

    // pages-pro.js layer "更多": copy as a new layer, back to defaults, remove.
    VMenu {
        id: nrLayerMenu
        objectName: "nr-layer-menu"
        property Item layer: null
        title: layer ? layer.title : ""
        items: layer ? [
            { label: qsTr("复制为新层"), icon: "dup", act: "dup", disabled: veyra.nrLayers.length >= 4 },
            { label: qsTr("恢复默认"), icon: "reset", act: "reset" },
            { label: qsTr("删除这一层"), icon: "trash", act: "del", disabled: veyra.nrLayers.length <= 1 || layer.layerData.stackRequired }
        ] : []
        onPicked: (i, o) => {
            const card = layer
            if (!card) return
            const nodeIndex = card.layerData.index
            if (o.act === "dup") { root.markPop(card.layerNumber + 1); root.selectedEffect = veyra.duplicateNrLayer(nodeIndex) }
            else if (o.act === "reset") veyra.resetNrLayer(nodeIndex)
            else if (o.act === "del") card.bye(() => veyra.removeEffect(nodeIndex))
        }
    }

    // A beauty layer's "更多": copy, move within the group, back to defaults, remove.
    VMenu {
        id: beautyLayerMenu
        objectName: "beauty-layer-menu"
        property Item layer: null
        title: layer ? qsTr("美颜层 ") + layer.layerNumber : ""
        items: layer ? [
            { label: qsTr("复制为新层"), icon: "dup", act: "dup", disabled: veyra.beautyLayers.length >= 6 },
            { label: qsTr("上移"), icon: "left", act: "up", disabled: layer.layerNumber <= 1 },
            { label: qsTr("下移"), icon: "right", act: "down", disabled: layer.layerNumber >= veyra.beautyLayers.length },
            { label: qsTr("恢复默认"), icon: "reset", act: "reset" },
            { label: qsTr("删除这一层"), icon: "trash", act: "del" }
        ] : []
        onPicked: (i, o) => {
            const card = layer
            if (!card) return
            const nodeIndex = card.layerData.index
            if (o.act === "dup") { root.markBeautyPop(card.layerNumber + 1); root.selectedEffect = veyra.duplicateBeautyLayer(nodeIndex) }
            else if (o.act === "up") veyra.moveBeautyLayer(nodeIndex, -1)
            else if (o.act === "down") veyra.moveBeautyLayer(nodeIndex, 1)
            else if (o.act === "reset") veyra.resetBeautyLayer(nodeIndex)
            // Let the model remove the card only after acceptance; a fade also
            // hides a retained layer when the engine refuses deletion.
            else if (o.act === "del") veyra.removeEffect(nodeIndex)
        }
    }



    // Virtual camera and instant replay, switched from the top row.
    VMenu {
        id: shareMenu
        objectName: "pro-share-menu"
        title: qsTr("Share")
        items: [
            { label: qsTr("虚拟摄像机"), note: qsTr("Use the enhanced picture in OBS and other apps"),
              icon: "video", checked: veyra.virtualCameraEnabled, act: "camera" },
            { label: qsTr("即时回放"), note: qsTr("Keep the last moments in memory to save on demand"),
              icon: "clock", checked: veyra.replayEnabled, act: "replay" },
            { sep: true },
            { label: qsTr("Recording & output settings…"), icon: "settings", act: "settings" }
        ]
        onPicked: (i, o) => {
            if (o.act === "camera") veyra.setVirtualCameraEnabled(!veyra.virtualCameraEnabled)
            else if (o.act === "replay") veyra.setPreference("replayEnabled", !veyra.replayEnabled)
            else if (o.act === "settings") root.requestSettingsSection("record")
        }
    }

    VConfirm {
        id: resetConfirm
        objectName: "pro-reset-confirm"
        title: qsTr("Reset all effects?")
        text: qsTr("Every effect is switched off and returns to its default settings. Saved presets are not changed.")
        acceptText: qsTr("Reset")
        rejectText: qsTr("Cancel")
        onAccepted: veyra.resetCurrentPage()
    }

    // Entrance order.
    VRise { id: headRise; target: head; d: 0 }
    readonly property alias probeRise: headRise
    VRise { target: vwrap; d: 1 }
    VRise { target: dock; d: 2 }
}
