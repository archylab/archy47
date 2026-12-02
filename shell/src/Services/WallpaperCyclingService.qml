pragma Singleton
pragma ComponentBehavior: Bound

import QtCore
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Common
import qs.Services
import "../Common/WallpaperFormats.js" as WallpaperFormats

Singleton {
    id: root

    readonly property var log: Log.scoped("WallpaperCyclingService")

    property bool cyclingActive: false
    readonly property bool fullscreenShowing: {
        if (!cyclingActive || !ToplevelManager.toplevels?.values)
            return false;
        for (const toplevel of ToplevelManager.toplevels.values) {
            if (toplevel.fullscreen && toplevel.activated)
                return true;
        }
        return false;
    }
    readonly property bool shouldPauseCycling: fullscreenShowing || SessionService.locked
    property real _lastVideoAdvance: 0

    // The schedule runs here: each source ("" = the shared wallpaper, else a monitor name)
    // advances every intervalSec ("interval" mode) or once a day at HH:MM ("time" mode).
    // _lastCycle[source] is when it last changed (ms); _lastDay[source] the day a "time"
    // change last ran.
    property var _lastCycle: ({})
    property var _lastDay: ({})

    Connections {
        target: SessionData

        function onWallpaperCyclingEnabledChanged() {
            updateCyclingState();
        }

        function onPerMonitorWallpaperChanged() {
            updateCyclingState();
        }

        function onMonitorCyclingSettingsChanged() {
            updateCyclingState();
        }
    }

    Component.onCompleted: {
        if (SessionData._hasLoaded)
            updateCyclingState();
    }

    function updateCyclingState() {
        cyclingActive = SessionData.wallpaperCyclingEnabled || SessionData.perMonitorWallpaper;
    }

    function _schedules() {
        const list = [];
        if (SessionData.perMonitorWallpaper) {
            for (const screen of Quickshell.screens) {
                const s = SessionData.getMonitorCyclingSettings(screen.name);
                const wp = SessionData.getMonitorWallpaper(screen.name);
                if (s.enabled && wp && !wp.startsWith("#"))
                    list.push({
                        "source": screen.name,
                        "mode": s.mode || "interval",
                        "intervalSec": s.interval || 300,
                        "time": s.time || "06:00"
                    });
            }
        } else if (SessionData.wallpaperCyclingEnabled && SessionData.wallpaperPath) {
            list.push({
                "source": "",
                "mode": SessionData.wallpaperCyclingMode,
                "intervalSec": SessionData.wallpaperCyclingInterval,
                "time": SessionData.wallpaperCyclingTime
            });
        }
        return list;
    }

    function _tick() {
        if (shouldPauseCycling)
            return;
        const now = new Date();
        const nowMs = now.getTime();
        const today = now.toDateString();
        const hhmm = String(now.getHours()).padStart(2, "0") + ":" + String(now.getMinutes()).padStart(2, "0");
        for (const sched of _schedules()) {
            const key = sched.source;
            if (_lastCycle[key] === undefined) {
                _lastCycle[key] = nowMs;
                continue;
            }
            let due = false;
            if (sched.mode === "time") {
                due = hhmm >= (sched.time || "06:00") && _lastDay[key] !== today;
                if (due)
                    _lastDay[key] = today;
            } else {
                due = nowMs - _lastCycle[key] >= Math.max(10, sched.intervalSec || 300) * 1000;
            }
            if (!due)
                continue;
            _lastCycle[key] = nowMs;
            if (key === "")
                cycleToNextWallpaper();
            else
                cycleNextForMonitor(key);
        }
    }

    Timer {
        interval: 5000
        repeat: true
        running: root.cyclingActive
        onTriggered: root._tick()
        // A "time" schedule shouldn't fire for a time that passed before the shell started.
        onRunningChanged: {
            if (!running)
                return;
            const today = new Date().toDateString();
            for (const sched of root._schedules())
                if (sched.mode === "time" && root._lastDay[sched.source] === undefined) {
                    const now = new Date();
                    const hhmm = String(now.getHours()).padStart(2, "0") + ":" + String(now.getMinutes()).padStart(2, "0");
                    if (hhmm >= (sched.time || "06:00"))
                        root._lastDay[sched.source] = today;
                }
        }
    }

    function listWallpapers(folder, recursive, currentPath, screenName, goToPrevious) {
        const revision = SessionData.wallpaperRequestRevision(screenName);
        const exts = WallpaperFormats.extensions(true);
        const args = ["find", "-L", folder];
        if (!recursive)
            args.push("-maxdepth", "1");
        args.push("-type", "f", "(");
        exts.forEach((ext, i) => {
            if (i > 0)
                args.push("-o");
            args.push("-iname", "*." + ext);
        });
        args.push(")");
        Proc.runCommand(null, args, (output, exitCode) => {
            const paths = output.split("\n").filter(p => p.length > 0 && !p.slice(folder.length).split("/").some(part => part.startsWith("."))).sort((x, y) => x.localeCompare(y));
            if (paths.length === 0) {
                log.warn("No wallpapers in", folder);
                return;
            }
            applyCycledWallpaper(paths.map(p => ({
                        "path": p
                    })), currentPath, screenName, goToPrevious, revision);
        }, 0);
    }

    function cycle(screenName, wallpaperPath, goToPrevious) {
        const currentWallpaper = wallpaperPath || (screenName ? SessionData.getMonitorWallpaper(screenName) : SessionData.wallpaperPath);
        if (!currentWallpaper || currentWallpaper.startsWith("#"))
            return;
        let wallpaperDir;
        let recursive = false;

        if (screenName) {
            const monitorSettings = SessionData.getMonitorCyclingSettings(screenName);
            recursive = !!monitorSettings.recursive;
            if (monitorSettings.folderPath && currentWallpaper.startsWith(monitorSettings.folderPath + "/")) {
                wallpaperDir = monitorSettings.folderPath;
            } else {
                wallpaperDir = currentWallpaper.substring(0, currentWallpaper.lastIndexOf('/'));
                if (recursive && wallpaperDir)
                    SessionData.setMonitorCyclingFolderPath(screenName, wallpaperDir);
            }
        } else {
            recursive = !!SessionData.wallpaperCyclingRecursive;
            if (SessionData.wallpaperCyclingFolderPath && currentWallpaper.startsWith(SessionData.wallpaperCyclingFolderPath + "/")) {
                wallpaperDir = SessionData.wallpaperCyclingFolderPath;
            } else {
                wallpaperDir = currentWallpaper.substring(0, currentWallpaper.lastIndexOf('/'));
                if (recursive && wallpaperDir) {
                    SessionData.wallpaperCyclingFolderPath = wallpaperDir;
                    SessionData.saveSettings();
                }
            }
        }

        listWallpapers(wallpaperDir, recursive, currentWallpaper, screenName || "", goToPrevious);
    }

    function cycleToNextWallpaper(screenName, wallpaperPath) {
        cycle(screenName, wallpaperPath, false);
    }

    function cycleToPrevWallpaper(screenName, wallpaperPath) {
        cycle(screenName, wallpaperPath, true);
    }

    function cycleFromFolder(screenName, folderPath) {
        if (!folderPath)
            return;

        let recursive = false;
        if (screenName) {
            SessionData.setMonitorCyclingFolderPath(screenName, folderPath);
            recursive = !!SessionData.getMonitorCyclingSettings(screenName).recursive;
        } else {
            SessionData.wallpaperCyclingFolderPath = folderPath;
            SessionData.saveSettings();
            recursive = !!SessionData.wallpaperCyclingRecursive;
        }

        listWallpapers(folderPath, recursive, "", screenName || "", false);
    }

    function resetScheduleAfterManual(source) {
        _lastCycle[source || ""] = Date.now();
    }

    // A video set to advance plays once and hands over to the next wallpaper when it ends.
    function advancesOnVideoEnd(screenName) {
        if (SessionData.perMonitorWallpaper) {
            const settings = SessionData.getMonitorCyclingSettings(screenName);
            return !!(settings.enabled && settings.videoEnd);
        }
        return SessionData.wallpaperCyclingEnabled && SessionData.wallpaperCyclingVideoEnd;
    }

    function handleVideoEnded(screenName) {
        if (!advancesOnVideoEnd(screenName) || shouldPauseCycling)
            return;
        if (SessionData.perMonitorWallpaper) {
            cycleNextForMonitor(screenName);
            resetScheduleAfterManual(screenName);
            return;
        }
        // Every output plays the shared video and reports its end; the first one advances.
        if (Date.now() - _lastVideoAdvance < 2000)
            return;
        _lastVideoAdvance = Date.now();
        cycleNextManually();
    }

    function cycleNextManually() {
        if (!SessionData.wallpaperPath)
            return;
        cycleToNextWallpaper();
        resetScheduleAfterManual();
    }

    function cyclePrevManually() {
        if (!SessionData.wallpaperPath)
            return;
        cycleToPrevWallpaper();
        resetScheduleAfterManual();
    }

    function cycleNextForMonitor(screenName) {
        if (!screenName)
            return;
        var currentWallpaper = SessionData.getMonitorWallpaper(screenName);
        if (currentWallpaper) {
            cycleToNextWallpaper(screenName, currentWallpaper);
        }
    }

    function cyclePrevForMonitor(screenName) {
        if (!screenName)
            return;
        var currentWallpaper = SessionData.getMonitorWallpaper(screenName);
        if (currentWallpaper) {
            cycleToPrevWallpaper(screenName, currentWallpaper);
        }
    }

    function variantFor(item, screenName) {
        const screen = SessionData._screenByName(screenName) || Quickshell.screens[0];
        if (!item.variants || !screen)
            return item.path;
        const distance = variant => Math.abs(Math.log(variant.width / variant.height * screen.height / screen.width));
        return item.variants.reduce((best, variant) => distance(variant) < distance(best) ? variant : best).path;
    }

    function applyCycledWallpaper(wallpaperList, currentPath, targetScreenName, goToPrevious, revision) {
        if (revision !== SessionData.wallpaperRequestRevision(targetScreenName))
            return;
        if (wallpaperList.length < 1)
            return;
        const isInitialFolderSelect = currentPath === "";
        let currentIndex = -1;
        if (!isInitialFolderSelect) {
            currentIndex = wallpaperList.findIndex(item => item.path === currentPath || (item.variants || []).some(variant => variant.path === currentPath));
        }

        let isRandom = false;
        if (targetScreenName) {
            isRandom = !!SessionData.getMonitorCyclingSettings(targetScreenName).random;
        } else {
            isRandom = !!SessionData.wallpaperCyclingRandom;
        }

        let targetIndex;
        if (isInitialFolderSelect) {
            targetIndex = 0;
        } else if (isRandom) {
            if (wallpaperList.length > 1) {
                do {
                    targetIndex = Math.floor(Math.random() * wallpaperList.length);
                } while (targetIndex === currentIndex)
            } else {
                targetIndex = 0;
            }
        } else {
            if (goToPrevious) {
                targetIndex = currentIndex <= 0 ? wallpaperList.length - 1 : currentIndex - 1;
            } else {
                targetIndex = (currentIndex + 1) % wallpaperList.length;
            }
        }
        const targetWallpaper = variantFor(wallpaperList[targetIndex], targetScreenName);
        if (targetWallpaper === currentPath)
            return;

        if (targetScreenName) {
            SessionData.setMonitorWallpaper(targetScreenName, targetWallpaper);
        } else {
            SessionData.setWallpaper(targetWallpaper);
        }
        SessionData.followWallpaper(targetWallpaper);
    }

    Connections {
        target: SessionData

        function onLoaded() {
            root.updateCyclingState();
        }
    }

    IpcHandler {
        target: "wallpaper"

        function get(): string {
            if (SessionData.perMonitorWallpaper) {
                return "ERROR: Per-monitor mode enabled. Use getFor(screenName) instead.";
            }
            return SessionData.wallpaperPath || "";
        }

        function set(path: string): string {
            if (SessionData.perMonitorWallpaper) {
                return "ERROR: Per-monitor mode enabled. Use setFor(screenName, path) instead.";
            }

            if (!path) {
                return "ERROR: No path provided";
            }

            var absolutePath = path.startsWith("/") ? path : StandardPaths.writableLocation(StandardPaths.HomeLocation) + "/" + path;

            try {
                SessionData.setWallpaper(absolutePath);
                SessionData.wallpaperCyclingFolderPath = "";
                SessionData.saveSettings();
                return "SUCCESS: Wallpaper set to " + absolutePath;
            } catch (e) {
                return "ERROR: Failed to set wallpaper: " + e.toString();
            }
        }

        function clear(): string {
            SessionData.setWallpaper("");
            SessionData.setPerMonitorWallpaper(false);
            SessionData.monitorWallpapers = {};
            SessionData.wallpaperCyclingFolderPath = "";
            SessionData.saveSettings();
            return "SUCCESS: All wallpapers cleared";
        }

        function next(): string {
            if (SessionData.perMonitorWallpaper) {
                return "ERROR: Per-monitor mode enabled. Use nextFor(screenName) instead.";
            }

            if (!SessionData.wallpaperPath) {
                return "ERROR: No wallpaper set";
            }

            try {
                root.cycleNextManually();
                return "SUCCESS: Cycling to next wallpaper";
            } catch (e) {
                return "ERROR: Failed to cycle wallpaper: " + e.toString();
            }
        }

        function prev(): string {
            if (SessionData.perMonitorWallpaper) {
                return "ERROR: Per-monitor mode enabled. Use prevFor(screenName) instead.";
            }

            if (!SessionData.wallpaperPath) {
                return "ERROR: No wallpaper set";
            }

            try {
                root.cyclePrevManually();
                return "SUCCESS: Cycling to previous wallpaper";
            } catch (e) {
                return "ERROR: Failed to cycle wallpaper: " + e.toString();
            }
        }

        function getFor(screenName: string): string {
            if (!screenName) {
                return "ERROR: No screen name provided";
            }
            return SessionData.getMonitorWallpaper(screenName) || "";
        }

        function setFor(screenName: string, path: string): string {
            if (!screenName) {
                return "ERROR: No screen name provided";
            }

            if (!path) {
                return "ERROR: No path provided";
            }

            var absolutePath = path.startsWith("/") ? path : StandardPaths.writableLocation(StandardPaths.HomeLocation) + "/" + path;

            try {
                if (!SessionData.perMonitorWallpaper) {
                    SessionData.setPerMonitorWallpaper(true);
                }
                SessionData.setMonitorWallpaper(screenName, absolutePath);
                SessionData.setMonitorCyclingFolderPath(screenName, "");
                return "SUCCESS: Wallpaper set for " + screenName + " to " + absolutePath;
            } catch (e) {
                return "ERROR: Failed to set wallpaper for " + screenName + ": " + e.toString();
            }
        }

        function nextFor(screenName: string): string {
            if (!screenName) {
                return "ERROR: No screen name provided";
            }

            var currentWallpaper = SessionData.getMonitorWallpaper(screenName);
            if (!currentWallpaper) {
                return "ERROR: No wallpaper set for " + screenName;
            }

            try {
                root.cycleNextForMonitor(screenName);
                return "SUCCESS: Cycling to next wallpaper for " + screenName;
            } catch (e) {
                return "ERROR: Failed to cycle wallpaper for " + screenName + ": " + e.toString();
            }
        }

        function prevFor(screenName: string): string {
            if (!screenName) {
                return "ERROR: No screen name provided";
            }

            var currentWallpaper = SessionData.getMonitorWallpaper(screenName);
            if (!currentWallpaper) {
                return "ERROR: No wallpaper set for " + screenName;
            }

            try {
                root.cyclePrevForMonitor(screenName);
                return "SUCCESS: Cycling to previous wallpaper for " + screenName;
            } catch (e) {
                return "ERROR: Failed to cycle wallpaper for " + screenName + ": " + e.toString();
            }
        }
    }
}
