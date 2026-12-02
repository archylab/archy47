pragma Singleton
pragma ComponentBehavior: Bound

// Hyprland's live shortcuts, read from `hyprctl binds -j` (key, modifiers, description).
// Archelon's shortcuts live in ~/.config/hypr/user/binds.lua; they're shown and edited in
// Settings › Keyboard & Mouse › Shortcuts and the Super + Shift + / cheatsheet
// (KeybindsDialog), which read Hyprland themselves. This service keeps the read side of
// the old DMS keybinds API (`keybinds` / `hypr` IPC, SettingsTabs); editing from here is
// off and points at Settings.

import QtQuick
import Quickshell
import qs.Common
import qs.Services
import "../Common/KeybindActions.js" as Actions

Singleton {
    id: root
    readonly property var log: Log.scoped("KeybindsService")

    property bool available: CompositorService.isHyprland
    property string currentProvider: CompositorService.isHyprland ? "hyprland" : ""

    readonly property string cheatsheetProvider: currentProvider
    property bool cheatsheetAvailable: cheatsheetProvider !== ""
    property bool cheatsheetLoading: false
    property var cheatsheet: ({})

    property bool loading: false
    property bool saving: false
    property bool fixing: false
    property string lastError: ""
    property string modKey: "Super"
    property string modSymbol: ""
    // Archelon's hyprland.lua loads user/binds.lua; there's no separate shell binds file.
    readonly property bool dmsBindsIncluded: true
    readonly property bool readOnly: true
    property var firstLevelKeymap: ({})

    property var keybinds: ({})
    property var _categories: []
    property var _flatCache: []
    property var displayList: []
    property int _dataVersion: 0

    readonly property var categoryOrder: Actions.getCategoryOrder()
    readonly property var actionTypes: Actions.getActionTypes()
    readonly property var dmsActions: getDmsActions()

    signal bindsLoaded
    signal bindSaved(string key)
    signal bindSaveCompleted(bool success)
    signal bindRemoved(string key)
    signal dmsBindsFixed
    signal cheatsheetLoaded

    property int _consumers: 0

    function addRef() {
        _consumers++;
    }

    function removeRef() {
        _consumers = Math.max(0, _consumers - 1);
    }

    readonly property var _mods: [[64, "Super"], [4, "Ctrl"], [8, "Alt"], [1, "Shift"]]

    function keyString(bind) {
        const parts = [];
        for (const [bit, name] of _mods)
            if ((bind.modmask || 0) & bit)
                parts.push(name);
        parts.push(bind.key || (bind.keycode ? "code:" + bind.keycode : ""));
        return parts.join("+");
    }

    function _category(bind) {
        if (bind.mouse)
            return "Mouse";
        if (bind.submap)
            return "Submap: " + bind.submap;
        const desc = (bind.description || "").toLowerCase();
        if (/workspace/.test(desc))
            return "Workspaces";
        if (/window|focus|move|resize|float|fullscreen|close/.test(desc))
            return "Windows";
        if (/volume|brightness|media|play|mute|mic/.test(desc))
            return "Media";
        return "General";
    }

    function _toRaw(list) {
        const binds = {};
        for (const b of list || []) {
            if (b.catch_all)
                continue;
            const cat = _category(b);
            if (!binds[cat])
                binds[cat] = [];
            binds[cat].push({
                "key": keyString(b),
                "desc": b.has_description ? (b.description || "") : "",
                "action": "",
                "source": "config",
                "repeat": b.repeat,
                "allowWhenLocked": b.locked,
                "trigger": b.release ? "release" : ""
            });
        }
        return {
            "title": "Hyprland",
            "provider": "hyprland",
            "binds": binds
        };
    }

    function _readBinds(cb) {
        if (!CompositorService.isHyprland) {
            cb(null);
            return;
        }
        Proc.runCommand("keybinds-hyprctl", ["hyprctl", "binds", "-j"], (output, exitCode) => {
            if (exitCode !== 0) {
                log.warn("hyprctl binds failed:", exitCode);
                cb(null);
                return;
            }
            try {
                cb(_toRaw(JSON.parse(output)));
            } catch (e) {
                log.warn("Failed to parse hyprctl binds:", e);
                cb(null);
            }
        }, 0);
    }

    function forceReload() {
        loadBinds(true);
    }

    function loadCheatsheet(provider, path) {
        if (cheatsheetLoading)
            return;
        cheatsheetLoading = true;
        _readBinds(raw => {
            cheatsheet = raw || {};
            cheatsheetLoading = false;
            cheatsheetLoaded();
        });
    }

    function loadBinds(showLoading) {
        if (!available)
            return;
        loading = showLoading !== false && _flatCache.length === 0;
        _readBinds(raw => {
            loading = false;
            if (raw)
                _processData(raw);
        });
    }

    function loadFirstLevelKeymap() {
    }

    function _processData(raw) {
        keybinds = raw;
        const processed = raw.binds || {};
        const sortedCats = Object.keys(processed).sort((a, b) => {
            const ai = categoryOrder.indexOf(a);
            const bi = categoryOrder.indexOf(b);
            return (ai === -1 ? 999 : ai) - (bi === -1 ? 999 : bi);
        });
        const grouped = [];
        const list = [];
        for (const cat of sortedCats) {
            list.push({
                "id": "cat:" + cat,
                "type": "category",
                "name": cat
            });
            for (const bind of processed[cat]) {
                grouped.push({
                    "category": cat,
                    "action": bind.action,
                    "releaseAction": "",
                    "desc": bind.desc,
                    "keys": [{
                            "key": bind.key,
                            "desc": bind.desc,
                            "source": "config",
                            "isOverride": false,
                            "isDMSManaged": false,
                            "hasDefault": false,
                            "cooldownMs": 0,
                            "flags": "",
                            "allowWhenLocked": bind.allowWhenLocked || false,
                            "repeat": bind.repeat,
                            "trigger": bind.trigger
                        }],
                    "conflict": null
                });
                list.push({
                    "id": "bind:" + bind.key,
                    "type": "bind",
                    "key": bind.key,
                    "desc": bind.desc
                });
            }
        }
        _categories = sortedCats;
        _flatCache = grouped;
        displayList = list;
        _dataVersion++;
        bindsLoaded();
    }

    function getCategories() {
        return _categories;
    }

    function getFlatBinds() {
        return _flatCache;
    }

    function keysForAction(actionId) {
        if (!actionId)
            return [];
        const group = _flatCache.find(g => g.action === actionId);
        return group ? group.keys.map(k => k.key).filter(k => !!k) : [];
    }

    function _editElsewhere() {
        ToastService.showInfo(I18n.tr("Change shortcuts in Settings"), I18n.tr("Settings › Keyboard & Mouse › Shortcuts edits ~/.config/hypr/user/binds.lua."), "", "keybinds");
    }

    function saveBind(originalKey, bindData) {
        _editElsewhere();
        bindSaveCompleted(false);
    }

    function removeBind(key) {
        _editElsewhere();
    }

    function resetBind(key) {
        _editElsewhere();
    }

    function fixDmsBindsInclude() {
    }

    function showHyprlandReadOnlyWarning() {
        _editElsewhere();
    }

    function canExecuteAction(action, luaAction) {
        if (!action)
            return false;
        return action.startsWith("spawn ") || action.startsWith("spawn_shell ") || action.startsWith("spawn-sh ") || action.startsWith("exec ");
    }

    function executeAction(action, luaAction) {
        if (!canExecuteAction(action, luaAction))
            return false;
        let cmd = action;
        if (cmd.startsWith("spawn "))
            cmd = cmd.slice(6).trim();
        else if (cmd.startsWith("spawn_shell "))
            cmd = cmd.slice(12).trim();
        else if (cmd.startsWith("spawn-sh ")) {
            cmd = cmd.slice(9).trim();
            if ((cmd.startsWith('"') && cmd.endsWith('"')) || (cmd.startsWith("'") && cmd.endsWith("'")))
                cmd = cmd.slice(1, -1);
        } else if (cmd.startsWith("exec "))
            cmd = cmd.slice(5).trim();
        log.info("Executing keybind action:", cmd);
        Quickshell.execDetached(["sh", "-c", cmd]);
        return true;
    }

    function getActionLabel(action) {
        return Actions.getActionLabel(action, currentProvider);
    }

    function isKnownCompositorAction(action) {
        return Actions.isKnownCompositorAction(currentProvider, action);
    }

    function getCompositorCategories() {
        return Actions.getCompositorCategories(currentProvider);
    }

    function getCompositorActions(category) {
        return Actions.getCompositorActions(currentProvider, category);
    }

    function getDmsActions() {
        const actions = Actions.getDmsActions(CompositorService.isHyprland);
        if (!AdminPolicy.disableLockIpcUnlock)
            return actions;
        return actions.filter(action => !/ ipc call lock demo$/.test(action.id));
    }
}
