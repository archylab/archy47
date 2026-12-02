pragma Singleton
pragma ComponentBehavior: Bound

// The outputs as Hyprland reports them (`hyprctl monitors all -j`), in the shape the display
// settings and RefreshRateService read (the old wlr-output-management state): name, make,
// model, enabled, x, y, scale, transform, adaptiveSync, currentMode, modes (refresh in mHz).
// Re-read when Hyprland adds, removes or reconfigures a monitor. applyConfiguration sets
// monitors live with `hyprctl eval hl.monitor{...}` (persisting is HyprlandService's
// outputs.lua). Hyprland only: elsewhere wlrOutputAvailable stays false.

import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.Common
import qs.Services
import "../Common/OutputModel.js" as OutputModel

Singleton {
    id: root
    readonly property var log: Log.scoped("WlrOutputService")

    property bool wlrOutputAvailable: false
    property var outputs: []
    property int serial: 0

    signal stateChanged
    signal configurationApplied(bool success, string message)

    readonly property bool _hyprland: CompositorService.isHyprland
    on_HyprlandChanged: {
        if (_hyprland)
            requestState();
    }

    Component.onCompleted: {
        if (_hyprland)
            requestState();
    }

    Connections {
        target: root._hyprland ? Hyprland : null
        function onRawEvent(event) {
            const n = event.name;
            if (n === "monitoradded" || n === "monitoraddedv2" || n === "monitorremoved" || n === "monitorremovedv2" || n === "configreloaded")
                refreshDebounce.restart();
        }
    }

    Timer {
        id: refreshDebounce
        interval: 300
        onTriggered: root.requestState()
    }

    function _modeId(width, height, refreshHz) {
        return width + "x" + height + "@" + Number(refreshHz).toFixed(2);
    }

    // "2560x1600@165.00Hz" -> mode
    function _parseMode(str) {
        const m = /^(\d+)x(\d+)@([\d.]+)Hz$/.exec(String(str).trim());
        if (!m)
            return null;
        return {
            "id": _modeId(m[1], m[2], m[3]),
            "width": Number(m[1]),
            "height": Number(m[2]),
            "refresh": Math.round(Number(m[3]) * 1000),
            "preferred": false
        };
    }

    function fromHyprctl(monitors) {
        return (monitors || []).map(mon => {
            const modes = (mon.availableModes || []).map(_parseMode).filter(m => m !== null);
            if (modes.length > 0)
                modes[0].preferred = true;
            const refreshMhz = Math.round((mon.refreshRate || 0) * 1000);
            let current = null;
            if (!mon.disabled) {
                current = modes.filter(m => m.width === mon.width && m.height === mon.height).sort((a, b) => Math.abs(a.refresh - refreshMhz) - Math.abs(b.refresh - refreshMhz))[0] || null;
                if (!current) {
                    current = {
                        "id": _modeId(mon.width, mon.height, mon.refreshRate || 60),
                        "width": mon.width,
                        "height": mon.height,
                        "refresh": refreshMhz,
                        "preferred": false
                    };
                    modes.push(current);
                }
            }
            return {
                "name": mon.name,
                "description": mon.description || "",
                "make": mon.make || "",
                "model": mon.model || "",
                "serialNumber": mon.serial || "",
                "enabled": !mon.disabled,
                "x": mon.x || 0,
                "y": mon.y || 0,
                "scale": mon.disabled ? 0 : (mon.scale || 1),
                "transform": mon.transform || 0,
                "physicalWidth": mon.physicalWidth || 0,
                "physicalHeight": mon.physicalHeight || 0,
                "adaptiveSyncSupported": mon.hardwareDetails?.vrrCapable === true,
                "adaptiveSync": mon.vrr ? 1 : 0,
                "currentMode": current,
                "modes": modes
            };
        });
    }

    function requestState() {
        if (!_hyprland)
            return;
        Proc.runCommand("wlroutput-hyprctl", ["hyprctl", "monitors", "all", "-j"], (output, exitCode) => {
            if (exitCode !== 0) {
                log.warn("hyprctl monitors failed:", exitCode);
                return;
            }
            try {
                handleStateUpdate({
                    "outputs": fromHyprctl(JSON.parse(output)),
                    "serial": serial + 1
                });
                wlrOutputAvailable = true;
            } catch (e) {
                log.warn("Failed to parse hyprctl monitors:", e);
            }
        }, 0);
    }

    function handleStateUpdate(state) {
        outputs = state.outputs || [];
        serial = state.serial || 0;
        if (outputs.length === 0)
            log.warn("Received empty outputs list");
        stateChanged();
    }

    function getOutput(name) {
        for (const output of outputs) {
            if (output.name === name)
                return output;
        }
        return null;
    }

    function _luaString(s) {
        return JSON.stringify(String(s ?? ""));
    }

    // One head (the old wlr apply format) -> an hl.monitor{...} call.
    function headLua(head) {
        if (!head.enabled)
            return "hl.monitor({ output = " + _luaString(head.name) + ", disabled = true })";
        const out = getOutput(head.name);
        let mode = "preferred";
        if (head.customMode)
            mode = head.customMode.width + "x" + head.customMode.height + "@" + (head.customMode.refresh / 1000).toFixed(3);
        else if (head.modeId !== undefined && head.modeId !== null && head.modeId !== "")
            mode = String(head.modeId);
        else if (out?.currentMode)
            mode = out.currentMode.id;
        const pos = head.position ?? {
            "x": out?.x ?? 0,
            "y": out?.y ?? 0
        };
        const parts = ["output = " + _luaString(head.name), "mode = " + _luaString(mode), "position = " + _luaString(pos.x + "x" + pos.y), "scale = " + Number(head.scale ?? out?.scale ?? 1)];
        const transform = head.transform ?? out?.transform ?? 0;
        if (transform)
            parts.push("transform = " + Number(transform));
        if (head.adaptiveSync !== undefined)
            parts.push("vrr = " + Number(head.adaptiveSync));
        return "hl.monitor({ " + parts.join(", ") + " })";
    }

    function applyConfiguration(heads, callback) {
        if (!_hyprland || !wlrOutputAvailable) {
            if (callback)
                callback(false, I18n.tr("Not connected"));
            return;
        }
        const lua = heads.map(headLua).join("\n");
        log.debug("Applying:", lua);
        Proc.runCommand("wlroutput-apply", ["hyprctl", "eval", lua], (output, exitCode) => {
            const success = exitCode === 0 && !/error/i.test(output);
            const message = success ? "" : (output.trim() || "hyprctl eval failed (exit " + exitCode + ")");
            if (!success)
                log.warn("applyConfiguration error:", message);
            configurationApplied(success, message);
            if (callback)
                callback(success, message);
            refreshDebounce.restart();
        }, 0, 5000);
    }

    // Hyprland has no dry run; a configuration is "tested" by checking it names known
    // outputs and modes.
    function testConfiguration(heads, callback) {
        for (const head of heads) {
            const out = getOutput(head.name);
            if (!out) {
                callback?.(false, I18n.tr("Unknown monitor %1").arg(head.name));
                return;
            }
            if (head.enabled && head.modeId !== undefined && !out.modes.some(m => m.id === head.modeId)) {
                callback?.(false, I18n.tr("Unknown mode %1").arg(head.modeId));
                return;
            }
        }
        callback?.(true, "");
    }

    function applyOutputsConfig(outputsData, connectedOutputs, callback) {
        if (!wlrOutputAvailable) {
            if (callback)
                callback(false, I18n.tr("Not connected"));
            return;
        }
        const heads = outputsConfigHeads(outputsData, connectedOutputs);
        if (heads.length === 0) {
            if (callback)
                callback(false, I18n.tr("No monitors"));
            return;
        }
        applyConfiguration(heads, callback);
    }

    function outputsConfigHeads(outputsData, connectedOutputs) {
        const heads = [];
        for (const name in outputsData) {
            if (!connectedOutputs[name])
                continue;
            const output = outputsData[name];
            const mode = (output.modes && output.current_mode >= 0) ? output.modes[output.current_mode] : null;
            const enabled = !!mode;
            const head = {
                "name": name,
                "enabled": enabled
            };
            if (enabled) {
                if (mode.id !== undefined)
                    head.modeId = mode.id;
                else
                    head.customMode = {
                        "width": mode.width,
                        "height": mode.height,
                        "refresh": mode.refresh_rate
                    };
                if (output.logical) {
                    head.position = {
                        "x": output.logical.x ?? 0,
                        "y": output.logical.y ?? 0
                    };
                    head.scale = output.logical.scale ?? 1.0;
                    head.transform = OutputModel.transformIndex(output.logical.transform);
                }
                if (output.vrr_supported)
                    head.adaptiveSync = output.vrr_enabled ? 1 : 0;
            }
            heads.push(head);
        }
        return heads;
    }

    Connections {
        target: SessionService

        function onSessionResumed() {
            root.requestState();
        }
    }
}
