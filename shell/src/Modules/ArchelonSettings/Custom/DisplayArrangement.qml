// Displays: the screens drawn where they are (drag one to move it, click it to set it
// up), a line per screen with its resolution, refresh rate and scale (click for
// resolution, scale, rotation, variable refresh, mirroring, 10-bit colour, a colour
// profile), Apply / Discard for what's changed, then "Keep these settings?" which goes
// back by itself after 15 seconds. Profiles (saved arrangements, picked automatically
// for the screens plugged in) sit behind their own line.
//
// The state, the compositor writes and the profiles are DisplayConfigState, the shell-wide
// singleton the old Settings page used (DMSShell.qml and the control center's display
// profiles use it too, so it is shared, not copied); ICCService for colour profiles.
import QtQuick
import Quickshell
import qs.Common
import qs.Services
import qs.Modals.FileBrowser
import qs.Modules.DisplayConfig
import "parts"

Column {
    id: disp
    property var row: ({})
    property var ui: null
    property var controller: null

    property string selected: ""        // the screen being set up
    property bool confirming: false     // applied, waiting for Keep / Go back
    property int countdown: 0
    property bool profilesOpen: false
    property bool naming: false
    property string armedProfile: ""
    property string iccOutput: ""

    width: parent ? parent.width : 400

    readonly property bool backend: DisplayConfigState.hasOutputBackend
    readonly property var all: DisplayConfigState.allOutputs || ({})
    readonly property var live: DisplayConfigState.outputs || ({})
    readonly property bool hypr: CompositorService.isHyprland
    readonly property var names: Object.keys(all).filter(k => all[k] && (all[k].connected || SettingsData.displayShowDisconnected))
                                              .sort((a, b) => (all[b].connected ? 1 : 0) - (all[a].connected ? 1 : 0))
    readonly property var unplugged: Object.keys(all).filter(k => !(all[k] && all[k].connected))
    readonly property var onCanvas: {
        void (DisplayConfigState.pendingHyprlandChanges);
        return names.filter(k => all[k].connected && !isOff(k));
    }
    readonly property var profiles: DisplayConfigState.validatedProfiles || ({})
    readonly property var profileIds: Object.keys(profiles).filter(id => profiles[id] && profiles[id].name !== "")
    readonly property string profileId: {
        const id = SessionData.activeDisplayProfile[CompositorService.compositor] || "";
        if (!SettingsData.displayProfileAutoSelect && profiles[id] && profiles[id].name === "")
            return "";
        return id;
    }

    // ---- reading a screen ----
    function nameOf(k) { return DisplayConfigState.getOutputDisplayName(all[k], k); }
    function isOff(k) {
        if (!all[k] || !all[k].connected)
            return false;
        if (hypr)
            return DisplayConfigState.getHyprlandSetting(all[k], k, "disabled", false);
        return false;
    }
    function prettyMode(m) {
        if (!m)
            return "";
        const hz = (m.refresh_rate || 0) / 1000;
        const rate = Math.abs(hz - Math.round(hz)) > 0.05 ? hz.toFixed(2) : Math.round(hz);
        return m.width + " × " + m.height + ", " + rate + " Hz";
    }
    function modeOptions(k) {
        const d = live[k];
        const seen = {};
        const out = [];
        for (const m of (d && d.modes) || []) {
            const v = DisplayConfigState.formatMode(m);
            if (!seen[v]) {
                seen[v] = true;
                out.push([v, prettyMode(m)]);
            }
        }
        return out;
    }
    function currentMode(k) {
        void (DisplayConfigState.pendingChanges);
        const pending = DisplayConfigState.getPendingValue(k, "mode");
        if (pending)
            return pending;
        const d = live[k];
        if (!d || !d.modes || d.current_mode === undefined || !d.modes[d.current_mode])
            return "";
        return DisplayConfigState.formatMode(d.modes[d.current_mode]);
    }
    function currentModeLabel(k) {
        const v = currentMode(k);
        const o = modeOptions(k).find(x => x[0] === v);
        return o ? o[1] : v;
    }
    function currentScale(k) {
        void (DisplayConfigState.pendingChanges);
        const pending = DisplayConfigState.getPendingValue(k, "scale");
        return pending !== undefined ? pending : ((all[k] && all[k].logical && all[k].logical.scale) || 1);
    }
    function scaleLabel(k, s) {
        const parts = DisplayConfigState.formatScaleOption(k, all[k], s).split(" · ");
        return Math.round(s * 100) + "%" + (parts[1] ? "  (" + parts[1].replace("x", " × ") + ")" : "");
    }
    // [[label, label], ...] with labelToScale for the choice.
    function scaleChoices(k) {
        void (DisplayConfigState.pendingChanges);
        const values = DisplayConfigState.getScalePresetValues(k, all[k]).concat([currentScale(k)]);
        const map = {};
        for (const v of values) {
            const l = scaleLabel(k, v);
            if (map[l] === undefined)
                map[l] = v;
        }
        return map;
    }
    function transformOf(k) {
        void (DisplayConfigState.pendingChanges);
        return DisplayConfigState.getPendingValue(k, "transform") || (all[k] && all[k].logical && all[k].logical.transform) || "Normal";
    }
    function summary(k) {
        if (!all[k] || !all[k].connected)
            return "Not plugged in";
        if (isOff(k))
            return "Off";
        return [currentModeLabel(k), Math.round(currentScale(k) * 100) + "%"].filter(x => x).join(" · ");
    }
    function setMode(k, v) {
        DisplayConfigState.setPendingChange(k, "mode", v);
        const s = currentScale(k);
        const snapped = DisplayConfigState.snapScale(k, all[k], s);
        if (!isNaN(snapped) && Math.abs(snapped - s) > 0.005)
            DisplayConfigState.setPendingChange(k, "scale", snapped);
    }

    // ---- applying ----
    Connections {
        target: DisplayConfigState
        function onChangesApplied(changeDescriptions) {
            disp.confirming = true;
            disp.countdown = 15;
            tick.restart();
        }
        function onChangesConfirmed() { disp.confirming = false; tick.stop(); }
        function onChangesReverted() { disp.confirming = false; tick.stop(); }
        function onProfileActivated(profileId, profileName) { ToastService.showInfo("Using " + profileName); }
        function onProfileSaved(profileId, profileName) { ToastService.showInfo("Saved " + profileName); }
        function onProfileError(message) { ToastService.showError("Display profile", message); }
    }
    Timer {
        id: tick
        interval: 1000
        repeat: true
        onTriggered: {
            disp.countdown--;
            if (disp.countdown <= 0) {
                stop();
                DisplayConfigState.revertChanges();
            }
        }
    }
    // Leaving while asked: going back is the safe answer.
    Component.onDestruction: if (confirming) DisplayConfigState.revertChanges()

    // ---- nothing to set ----
    Line {
        visible: !disp.backend
        ui: disp.ui
        first: true
        icon: "desktop_access_disabled"
        title: "Screens can't be changed here"
        detail: "The compositor doesn't offer output management"
    }
    Line {
        readonly property var inc: DisplayConfigState.include
        visible: disp.backend && inc.compositorSupported && !inc.checking && (inc.readOnly || !inc.included)
        ui: disp.ui
        first: true
        icon: "warning"
        title: inc.readOnly ? "Screen settings can't be saved" : "Screen settings need a one-time setup"
        detail: inc.readOnly ? "~/.config/hypr/hyprland.lua is missing" : "Adds the screens file to your compositor's config"
        busy: inc.fixing
        buttons: inc.readOnly || inc.fixing ? [] : [{ label: "Set up", key: "fix", primary: true }]
        onPressed: key => DisplayConfigState.fixOutputsInclude()
    }

    // ---- the arrangement ----
    Item {
        id: canvasBox
        visible: disp.backend && disp.onCanvas.length > 0
        width: disp.width
        height: 230

        readonly property var bounds: {
            let minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity;
            for (const k of disp.onCanvas) {
                const o = disp.all[k];
                if (!o || !o.logical)
                    continue;
                const s = DisplayConfigState.getLogicalSize(o);
                minX = Math.min(minX, o.logical.x);
                minY = Math.min(minY, o.logical.y);
                maxX = Math.max(maxX, o.logical.x + (s.w || 1920));
                maxY = Math.max(maxY, o.logical.y + (s.h || 1080));
            }
            return minX === Infinity ? { x: 0, y: 0, w: 1920, h: 1080 } : { x: minX, y: minY, w: maxX - minX, h: maxY - minY };
        }

        Rectangle {
            id: area
            x: 18
            y: 14
            width: parent.width - 36
            height: parent.height - 28
            radius: disp.ui.radius
            color: Qt.rgba(disp.ui.text.r, disp.ui.text.g, disp.ui.text.b, 0.04)

            readonly property real pad: 24
            readonly property real zoom: Math.min((width - pad * 2) / Math.max(1, canvasBox.bounds.w), (height - pad * 2) / Math.max(1, canvasBox.bounds.h))
            readonly property real offX: (width - canvasBox.bounds.w * zoom) / 2 - canvasBox.bounds.x * zoom
            readonly property real offY: (height - canvasBox.bounds.h * zoom) / 2 - canvasBox.bounds.y * zoom

            Repeater {
                model: disp.onCanvas
                Rectangle {
                    id: mon
                    required property string modelData
                    readonly property var od: disp.all[modelData]
                    readonly property var size: DisplayConfigState.getLogicalSize(od)
                    readonly property bool picked: disp.selected === modelData
                    property bool dragging: false
                    property point from: Qt.point(0, 0)
                    property point snapped: Qt.point(0, 0)
                    property bool fits: true

                    x: dragging ? x : ((od && od.logical ? od.logical.x : 0) * area.zoom + area.offX)
                    y: dragging ? y : ((od && od.logical ? od.logical.y : 0) * area.zoom + area.offY)
                    width: Math.max(24, (size.w || 1920) * area.zoom)
                    height: Math.max(16, (size.h || 1080) * area.zoom)
                    z: dragging ? 10 : 1
                    radius: Math.min(6, disp.ui.radius)
                    color: !fits ? Qt.rgba(0.9, 0.2, 0.2, 0.25)
                         : picked || dragging ? Qt.rgba(disp.ui.accent.r, disp.ui.accent.g, disp.ui.accent.b, 0.22)
                         : monMouse.containsMouse ? Qt.rgba(disp.ui.text.r, disp.ui.text.g, disp.ui.text.b, 0.12)
                         : Qt.rgba(disp.ui.text.r, disp.ui.text.g, disp.ui.text.b, 0.08)
                    border.width: picked || dragging ? 2 : 1
                    border.color: !fits ? "#ef4444" : picked || dragging ? disp.ui.accent : Qt.rgba(disp.ui.text.r, disp.ui.text.g, disp.ui.text.b, 0.25)

                    // Where it will land (snapping to the others' edges).
                    Rectangle {
                        visible: mon.dragging && mon.fits && SettingsData.displaySnapToEdge
                        x: mon.snapped.x * area.zoom + area.offX - mon.x
                        y: mon.snapped.y * area.zoom + area.offY - mon.y
                        width: parent.width
                        height: parent.height
                        radius: parent.radius
                        color: "transparent"
                        border.width: 1
                        border.color: disp.ui.accent
                        opacity: 0.6
                    }
                    Column {
                        anchors.centerIn: parent
                        width: parent.width - 8
                        spacing: 1
                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: disp.nameOf(mon.modelData)
                            font.family: disp.ui.font
                            font.pixelSize: Math.max(10, Math.min(13, mon.width * 0.11))
                            font.weight: Font.DemiBold
                            color: disp.ui.text
                            elide: Text.ElideMiddle
                        }
                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            visible: mon.height > 40
                            text: { const p = DisplayConfigState.getPhysicalSize(mon.od); return p.w + " × " + p.h; }
                            font.family: disp.ui.mono
                            font.pixelSize: Math.max(9, Math.min(11, mon.width * 0.08))
                            color: disp.ui.muted
                        }
                    }
                    MouseArea {
                        id: monMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: mon.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                        drag.target: disp.onCanvas.length > 1 ? mon : null
                        drag.axis: Drag.XAndYAxis
                        drag.threshold: 4
                        onPressed: {
                            mon.from = Qt.point(mon.od.logical.x, mon.od.logical.y);
                            mon.snapped = mon.from;
                            mon.fits = true;
                        }
                        onPositionChanged: {
                            if (!drag.active)
                                return;
                            mon.dragging = true;
                            const px = Math.round((mon.x - area.offX) / area.zoom);
                            const py = Math.round((mon.y - area.offY) / area.zoom);
                            const s = DisplayConfigState.getLogicalSize(mon.od);
                            mon.snapped = SettingsData.displaySnapToEdge ? DisplayConfigState.snapToEdges(mon.modelData, px, py, s.w, s.h) : Qt.point(px, py);
                            mon.fits = !SettingsData.displaySnapToEdge || !DisplayConfigState.checkOverlap(mon.modelData, mon.snapped.x, mon.snapped.y, s.w, s.h);
                        }
                        onReleased: {
                            if (!mon.dragging) {
                                disp.selected = disp.selected === mon.modelData ? "" : mon.modelData;
                                return;
                            }
                            mon.dragging = false;
                            const s = DisplayConfigState.getLogicalSize(mon.od);
                            const fx = mon.snapped.x, fy = mon.snapped.y;
                            if (!mon.fits || (fx === mon.from.x && fy === mon.from.y)) {
                                mon.fits = true;
                                return;
                            }
                            DisplayConfigState.initOriginalOutputs();
                            DisplayConfigState.backendUpdateOutputPosition(mon.modelData, fx, fy);
                            DisplayConfigState.setPendingChange(mon.modelData, "position", { x: fx, y: fy });
                            disp.selected = mon.modelData;
                        }
                    }
                }
            }
            Text {
                visible: disp.onCanvas.length > 1
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                anchors.margins: 8
                text: "Drag a screen to move it"
                font.family: disp.ui.font
                font.pixelSize: 11
                color: disp.ui.muted
            }
        }
    }

    // ---- applying (shown when something changed) ----
    Line {
        visible: disp.backend && DisplayConfigState.hasPendingChanges && !disp.confirming
        ui: disp.ui
        icon: DisplayConfigState.validatingConfig ? "hourglass_empty" : "pending"
        title: DisplayConfigState.validatingConfig ? "Checking…" : "Not applied yet"
        detail: DisplayConfigState.validationError || "Apply to see it; you'll be asked to keep it"
        active: true
        busy: DisplayConfigState.validatingConfig
        buttons: DisplayConfigState.validatingConfig ? [] : [{ label: "Discard", key: "discard" }, { label: "Apply", key: "apply", primary: true }]
        onPressed: key => key === "apply" ? DisplayConfigState.applyChanges() : DisplayConfigState.discardChanges()
    }
    Line {
        visible: disp.confirming
        ui: disp.ui
        icon: "help"
        title: "Keep these settings?"
        detail: "Going back in " + disp.countdown + " s"
        active: true
        buttons: [{ label: "Go back", key: "revert" }, { label: "Keep", key: "keep", primary: true }]
        onPressed: key => key === "keep" ? DisplayConfigState.confirmChanges(disp.profileId) : DisplayConfigState.revertChanges()
    }

    // ---- each screen ----
    Repeater {
        model: disp.backend ? disp.names : []
        Column {
            id: scr
            required property string modelData
            readonly property var od: disp.all[modelData]
            readonly property bool plugged: !!(od && od.connected)
            readonly property bool off: {
                void (DisplayConfigState.pendingHyprlandChanges);
                return disp.isOff(modelData);
            }
            readonly property bool open: disp.selected === modelData && plugged
            readonly property bool vrrSupported: !!(disp.live[modelData] && disp.live[modelData].vrr_supported)
            readonly property var caps: {
                void (DisplayConfigState.pendingHyprlandChanges);
                return disp.hypr ? DisplayConfigState.getHyprlandCaps(od, modelData) : null;
            }
            readonly property bool tenBit: {
                void (DisplayConfigState.pendingHyprlandChanges);
                return disp.hypr && DisplayConfigState.getHyprlandSetting(od, modelData, "bitdepth", 8) === 10;
            }
            readonly property bool hasIcc: plugged && !off && ICCService.outputNames.indexOf(modelData) !== -1
            width: disp.width

            Line {
                ui: disp.ui
                icon: !scr.plugged ? "desktop_access_disabled" : scr.off ? "desktop_access_disabled" : "desktop_windows"
                title: disp.nameOf(scr.modelData)
                detail: disp.summary(scr.modelData)
                active: scr.open
                buttons: !scr.plugged ? [{ label: "Forget", key: "forget" }] : [{ icon: scr.open ? "expand_less" : "expand_more", key: "more" }]
                onClicked: if (scr.plugged) disp.selected = scr.open ? "" : scr.modelData
                onPressed: key => {
                    if (key === "forget")
                        DisplayConfigState.deleteDisconnectedOutput(scr.modelData);
                    else
                        disp.selected = scr.open ? "" : scr.modelData;
                }
            }

            Column {
                visible: scr.open
                width: disp.width

                SetToggle {
                    visible: disp.hypr
                    ui: disp.ui
                    label: "Use this screen"
                    hint: !scr.off && !DisplayConfigState.canDisableOutput() ? "One screen has to stay on" : ""
                    checked: !scr.off
                    enabled: scr.off || DisplayConfigState.canDisableOutput()
                    onToggled: on => DisplayConfigState.setHyprlandSetting(scr.od, scr.modelData, "disabled", !on)
                }
                SetChoice {
                    visible: !scr.off
                    ui: disp.ui
                    label: "Resolution"
                    segmentsUpTo: 0
                    options: scr.open ? disp.modeOptions(scr.modelData) : []
                    value: disp.currentMode(scr.modelData)
                    onChosen: v => disp.setMode(scr.modelData, v)
                }
                SetChoice {
                    id: scaleChoice
                    readonly property var map: scr.open ? disp.scaleChoices(scr.modelData) : ({})
                    visible: !scr.off
                    ui: disp.ui
                    label: "Scale"
                    segmentsUpTo: 0
                    hint: "Bigger makes everything larger"
                    options: Object.keys(map).sort((a, b) => map[a] - map[b]).map(l => [l, l])
                    value: disp.scaleLabel(scr.modelData, disp.currentScale(scr.modelData))
                    onChosen: v => { if (map[v] !== undefined) DisplayConfigState.setPendingChange(scr.modelData, "scale", map[v]); }
                }
                SetChoice {
                    visible: !scr.off
                    ui: disp.ui
                    label: "Rotation"
                    options: [["Normal", "None"], ["90", "90°"], ["180", "180°"], ["270", "270°"], ["Flipped", "Mirrored"],
                              ["Flipped90", "Mirrored, 90°"], ["Flipped180", "Mirrored, 180°"], ["Flipped270", "Mirrored, 270°"]]
                    value: disp.transformOf(scr.modelData)
                    onChosen: v => DisplayConfigState.setPendingChange(scr.modelData, "transform", v)
                }
                // Variable refresh rate, the compositor's way.
                SetChoice {
                    readonly property bool capable: !scr.caps || scr.caps.vrr !== false
                    visible: !scr.off && disp.hypr && (scr.caps !== null || scr.vrrSupported)
                    enabled: capable
                    ui: disp.ui
                    label: "Variable refresh rate"
                    hint: capable ? "Smoother games and video" : "This screen doesn't support it"
                    options: [[-1, "Default"], [0, "Off"], [1, "On"], [2, "Fullscreen"]]
                    value: {
                        void (DisplayConfigState.pendingHyprlandChanges);
                        void (DisplayConfigState.savedParsedOutputs);
                        const m = DisplayConfigState.getHyprlandVrrMode(scr.od, scr.modelData);
                        return m === undefined ? -1 : Math.min(m, 2);
                    }
                    onChosen: v => DisplayConfigState.setHyprlandVrrMode(scr.od, scr.modelData, v)
                }
                SetToggle {
                    visible: !scr.off && !disp.hypr && scr.vrrSupported
                    ui: disp.ui
                    label: "Variable refresh rate"
                    checked: {
                        void (DisplayConfigState.pendingChanges);
                        const p = DisplayConfigState.getPendingValue(scr.modelData, "vrr");
                        return p !== undefined ? p : !!(disp.live[scr.modelData] && disp.live[scr.modelData].vrr_enabled);
                    }
                    onToggled: on => DisplayConfigState.setPendingChange(scr.modelData, "vrr", on)
                }
                SetChoice {
                    visible: !scr.off && disp.hypr && Object.keys(disp.live).length > 1
                    ui: disp.ui
                    label: "Mirror"
                    hint: "Show another screen's picture here"
                    options: [["", "Off"]].concat(Object.keys(disp.live).filter(n => n !== scr.modelData).map(n => [n, disp.nameOf(n)]))
                    value: {
                        void (DisplayConfigState.pendingChanges);
                        const p = DisplayConfigState.getPendingValue(scr.modelData, "mirror");
                        return p !== undefined ? p : ((scr.od && scr.od.mirror) || "");
                    }
                    onChosen: v => DisplayConfigState.setPendingChange(scr.modelData, "mirror", v)
                }
                // 10-bit colour and HDR (Hyprland).
                SetToggle {
                    visible: !scr.off && disp.hypr
                    ui: disp.ui
                    label: "10-bit colour"
                    hint: "Needed for wide colour and HDR"
                    checked: scr.tenBit
                    onToggled: on => {
                        if (on) {
                            DisplayConfigState.setHyprlandSetting(scr.od, scr.modelData, "bitdepth", 10);
                            return;
                        }
                        DisplayConfigState.setHyprlandSetting(scr.od, scr.modelData, "bitdepth", null);
                        const cm = DisplayConfigState.getHyprlandSetting(scr.od, scr.modelData, "colorManagement", "auto");
                        if (cm === "hdr" || cm === "hdredid")
                            DisplayConfigState.setHyprlandSetting(scr.od, scr.modelData, "colorManagement", "auto");
                    }
                }
                SetChoice {
                    readonly property string cm: {
                        void (DisplayConfigState.pendingHyprlandChanges);
                        return DisplayConfigState.getHyprlandSetting(scr.od, scr.modelData, "colorManagement", "auto");
                    }
                    visible: !scr.off && scr.tenBit
                    ui: disp.ui
                    label: "Colour range"
                    hint: cm === "hdr" || cm === "hdredid" ? "HDR is experimental" : ""
                    options: [["auto", "Automatic"], ["wide", "Wide (BT.2020)"], ["dcip3", "DCI-P3"], ["dp3", "Apple P3"], ["adobe", "Adobe RGB"],
                              ["edid", "From the screen"], ["hdr", "HDR"], ["hdredid", "HDR from the screen"]]
                             .filter(o => o[0] === cm || DisplayConfigState.hyprlandCmAllowed(o[0], scr.caps))
                    value: cm
                    onChosen: v => DisplayConfigState.setHyprlandSetting(scr.od, scr.modelData, "colorManagement", v)
                }
                // Colour profile and colour temperature (applied at once, not with Apply).
                Line {
                    readonly property var icc: ICCService.status[scr.modelData]
                    visible: scr.hasIcc
                    ui: disp.ui
                    icon: "palette"
                    title: "Colour profile"
                    detail: icc ? (icc.description || disp.fileName(icc.path) || "In use") : "None"
                    buttons: (icc ? [{ label: "Remove", key: "remove" }] : []).concat([{ label: "Choose…", key: "choose" }])
                    onPressed: key => {
                        if (key === "remove") {
                            ICCService.removeICC(scr.modelData);
                            return;
                        }
                        disp.iccOutput = scr.modelData;
                        iccBrowser.active = true;
                        if (iccBrowser.item)
                            iccBrowser.item.open();
                    }
                }
                SetSlider {
                    readonly property int temp: ICCService.outputTemps[scr.modelData] || 0
                    visible: scr.hasIcc
                    ui: disp.ui
                    label: "Colour temperature"
                    hint: "This screen only; 6500 K is neutral"
                    from: 3000
                    to: 10000
                    step: 100
                    value: temp === 0 ? 6500 : temp
                    format: v => Math.round(v) + " K"
                    onCommitted: v => ICCService.setOutputTemp(scr.modelData, Math.round(v) === 6500 ? 0 : Math.round(v))
                }
            }
        }
    }

    SetToggle {
        visible: disp.backend && disp.unplugged.length > 0
        ui: disp.ui
        label: "Show screens that aren't plugged in"
        hint: disp.unplugged.length === 1 ? "1 remembered screen" : disp.unplugged.length + " remembered screens"
        checked: SettingsData.displayShowDisconnected
        onToggled: on => SettingsData.set("displayShowDisconnected", on)
    }

    // ---- profiles ----
    Line {
        visible: disp.backend
        ui: disp.ui
        icon: "view_quilt"
        title: "Profiles"
        detail: {
            const name = disp.profiles[disp.profileId] ? disp.profiles[disp.profileId].name : "";
            if (SettingsData.displayProfileAutoSelect)
                return "Picked automatically" + (name ? " · " + name : "");
            return name || (disp.profileIds.length ? "None in use" : "Save an arrangement to come back to it");
        }
        buttons: [{ icon: disp.profilesOpen ? "expand_less" : "expand_more", key: "more" }]
        onClicked: disp.profilesOpen = !disp.profilesOpen
        onPressed: key => disp.profilesOpen = !disp.profilesOpen
    }
    Column {
        visible: disp.backend && disp.profilesOpen
        width: disp.width

        SetToggle {
            ui: disp.ui
            label: "Pick automatically"
            hint: "Uses the profile that matches the screens plugged in"
            checked: SettingsData.displayProfileAutoSelect
            onToggled: on => {
                SettingsData.set("displayProfileAutoSelect", on);
                if (!on)
                    SessionData.setActiveDisplayProfile(CompositorService.compositor, "");
                else
                    DisplayConfigState.applyAutoConfig();
            }
        }
        Repeater {
            model: disp.profileIds
            Line {
                required property string modelData
                readonly property bool armed: disp.armedProfile === modelData
                ui: disp.ui
                icon: "view_quilt"
                title: disp.profiles[modelData] ? disp.profiles[modelData].name : modelData
                detail: armed ? "Click the bin again to delete" : modelData === disp.profileId ? "In use" : SettingsData.displayProfileAutoSelect ? "" : "Click to use"
                active: modelData === disp.profileId
                buttons: [{ icon: armed ? "delete_forever" : "delete", key: "delete" }]
                onClicked: {
                    disp.armedProfile = "";
                    if (!SettingsData.displayProfileAutoSelect && modelData !== disp.profileId)
                        DisplayConfigState.activateProfile(modelData);
                }
                onPressed: key => {
                    if (!armed) {
                        disp.armedProfile = modelData;
                        return;
                    }
                    disp.armedProfile = "";
                    DisplayConfigState.deleteProfile(modelData);
                }
            }
        }
        Line {
            visible: !disp.naming
            ui: disp.ui
            icon: "add"
            title: "Save this arrangement as a profile…"
            onClicked: {
                disp.naming = true;
                Qt.callLater(() => nameField.focusField());
            }
        }
        SetField {
            id: nameField
            visible: disp.naming
            ui: disp.ui
            label: "Profile name"
            hint: "Enter to save, Esc to cancel"
            placeholder: "Desk, Sofa, Presenting…"
            onCancelled: disp.naming = false
            onCommitted: t => {
                disp.naming = false;
                if (t.trim())
                    DisplayConfigState.createProfile(t.trim());
            }
        }
    }

    function fileName(p) { return String(p || "").split("/").pop(); }

    LazyLoader {
        id: iccBrowser
        active: false
        FileBrowserModal {
            browserTitle: "Colour profile"
            bucket: "icc"
            filters: ["*.icc", "*.icm"]
            onAccepted: paths => { if (disp.iccOutput) ICCService.applyICC(disp.iccOutput, paths[0]); }
            onDialogClosed: Qt.callLater(() => iccBrowser.active = false)
        }
    }
}
