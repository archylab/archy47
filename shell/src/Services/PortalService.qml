pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Services
import "../Common/GSettings.js" as GSettings

Singleton {
    id: root
    readonly property var log: Log.scoped("PortalService")

    property bool accountsServiceAvailable: false
    property string systemProfileImage: ""
    property string profileImage: ""
    readonly property string profileImageUrl: {
        if (!profileImage.startsWith("/"))
            return profileImage;
        return "file://" + profileImage.split("/").map(part => encodeURIComponent(part)).join("/");
    }
    property bool settingsPortalAvailable: false
    property int systemColorScheme: 0
    property bool colorSchemeInitialized: false

    // AccountsService and the settings portal over D-Bus with busctl/gdbus (no daemon).
    property bool freedeskAvailable: true
    property string pendingProfileImage: ""
    property string accountPath: ""

    function init() {
    }

    function _busData(output) {
        try {
            return JSON.parse(output.trim().split("\n").pop()).data;
        } catch (e) {
            return undefined;
        }
    }

    function _validIcon(icon) {
        return !!icon && icon !== "/var/lib/AccountsService/icons/";
    }

    // The user's AccountsService icon: FindUserByName, then its IconFile.
    function _readIconFile(username, callback) {
        Proc.runCommand(null, ["sh", "-c", 'p=$(busctl --json=short call org.freedesktop.Accounts /org/freedesktop/Accounts org.freedesktop.Accounts FindUserByName s "$1" 2>/dev/null | sed -n \'s/.*"data":\\["\\([^"]*\\)".*/\\1/p\') && [ -n "$p" ] || exit 1; echo "$p"; busctl --json=short get-property org.freedesktop.Accounts "$p" org.freedesktop.Accounts.User IconFile', "sh", username], (output, exitCode) => {
            if (exitCode !== 0) {
                callback(null, "");
                return;
            }
            const lines = output.trim().split("\n");
            callback(root._busData(lines[1] || ""), lines[0] || "");
        }, 0);
    }

    function getSystemProfileImage() {
        const username = Quickshell.env("USER");
        if (!username)
            return;
        _readIconFile(username, (iconFile, path) => {
            if (path) {
                accountsServiceAvailable = true;
                accountPath = path;
            }
            if (typeof iconFile === "string" && _validIcon(iconFile)) {
                systemProfileImage = iconFile;
                if (!profileImage || profileImage === "")
                    profileImage = iconFile;
            }
        });
    }

    function getUserProfileImage(username) {
        if (!username) {
            profileImage = "";
            return;
        }
        _readIconFile(username, iconFile => {
            profileImage = (typeof iconFile === "string" && _validIcon(iconFile)) ? iconFile : "";
        });
    }

    function setProfileImage(imagePath) {
        if (accountsServiceAvailable) {
            pendingProfileImage = imagePath;
            setSystemProfileImage(imagePath || "");
        } else {
            profileImage = imagePath;
        }
    }

    function canSyncColorScheme() {
        if (typeof SettingsData === "undefined" || !SettingsData.syncModeWithPortal)
            return false;
        if (!settingsPortalAvailable)
            return false;
        if (typeof SessionData !== "undefined" && SessionData.themeModeAutoEnabled)
            return false;
        if (SettingsData.matugenSmartMode && typeof Theme !== "undefined" && Theme.currentTheme === Theme.dynamic)
            return false;
        return typeof Theme !== "undefined";
    }

    // Follow only genuine portal transitions, debounced by the settle window — the
    // opt-in GTK4-refresh toggle reverts within ~400ms, and a stale portal value
    // (broken gsettings→portal bridge) must never revert a DMS-initiated change.
    function handlePortalColorScheme(scheme) {
        const isTransition = colorSchemeInitialized && scheme !== systemColorScheme;
        colorSchemeInitialized = true;
        systemColorScheme = scheme;

        if (!canSyncColorScheme())
            return;

        const shouldBeLight = scheme !== 1;
        if (Theme.isLightMode === shouldBeLight) {
            colorSchemeSettleTimer.stop();
            return;
        }
        if (!isTransition)
            return;
        colorSchemeSettleTimer.restart();
    }

    Timer {
        id: colorSchemeSettleTimer
        interval: 750
        onTriggered: {
            if (!root.canSyncColorScheme())
                return;
            const shouldBeLight = root.systemColorScheme !== 1;
            if (Theme.isLightMode === shouldBeLight)
                return;
            if (Theme.workerRunning) {
                restart();
                return;
            }
            Theme.setLightMode(shouldBeLight, true, false);
        }
    }

    function setSystemColorScheme(isLightMode) {
        const preferLight = isLightMode && systemColorScheme === 2;
        const targetScheme = isLightMode ? (preferLight ? "prefer-light" : "default") : "prefer-dark";

        Quickshell.execDetached(["sh", "-c", GSettings.setCmd("org.gnome.desktop.interface", "color-scheme", targetScheme)]);
    }

    function setSystemIconTheme(themeName) {
        if (!themeName)
            return;
        Quickshell.execDetached(["sh", "-c", GSettings.setCmd("org.gnome.desktop.interface", "icon-theme", themeName)]);
    }

    function setSystemProfileImage(imagePath) {
        if (!accountsServiceAvailable || !accountPath)
            return;
        Proc.runCommand(null, ["sh", "-c", 'busctl call org.freedesktop.Accounts "$1" org.freedesktop.Accounts.User SetIconFile s "$2" 2>&1', "sh", accountPath, imagePath || ""], (output, exitCode) => {
            if (exitCode !== 0) {
                const errorMsg = output.trim();
                log.warn("Failed to set icon file:", errorMsg);
                let userMessage;
                if (errorMsg.includes("too large"))
                    userMessage = I18n.tr("Profile image is too large. Please use a smaller image.");
                else if (errorMsg.toLowerCase().includes("permission") || errorMsg.includes("not authorized") || errorMsg.includes("Access denied"))
                    userMessage = I18n.tr("Permission denied to set profile image.");
                else if (errorMsg.includes("not found") || errorMsg.includes("does not exist"))
                    userMessage = I18n.tr("Selected image file not found.");
                else
                    userMessage = I18n.tr("Failed to set profile image: %1", "error message, %1 is the error detail").arg(errorMsg.split(":").pop().trim());
                Quickshell.execDetached(["notify-send", "-u", "normal", "-a", "Archelon", "-i", "error", I18n.tr("Profile Image Error"), userMessage]);
                pendingProfileImage = "";
                return;
            }
            profileImage = pendingProfileImage;
            pendingProfileImage = "";
            Qt.callLater(() => getSystemProfileImage());
        }, 0);
    }

    Component.onCompleted: {
        getSystemProfileImage();
        readPortalColorScheme();
    }

    // The settings portal's org.freedesktop.appearance color-scheme (0 none, 1 dark, 2 light).
    function readPortalColorScheme() {
        Proc.runCommand("portal-color-scheme", ["busctl", "--user", "--json=short", "call", "org.freedesktop.portal.Desktop", "/org/freedesktop/portal/desktop", "org.freedesktop.portal.Settings", "ReadOne", "ss", "org.freedesktop.appearance", "color-scheme"], (output, exitCode) => {
            if (exitCode !== 0) {
                settingsPortalAvailable = false;
                return;
            }
            const v = _busData(output);
            const scheme = Array.isArray(v) ? v[0]?.data : undefined;
            settingsPortalAvailable = typeof scheme === "number";
            if (settingsPortalAvailable)
                handlePortalColorScheme(scheme);
        }, 0);
    }

    //   /org/freedesktop/portal/desktop: org.freedesktop.portal.Settings.SettingChanged ('org.freedesktop.appearance', 'color-scheme', <uint32 1>)
    Process {
        id: portalMonitor
        running: root.settingsPortalAvailable
        command: ["gdbus", "monitor", "--session", "--dest", "org.freedesktop.portal.Desktop", "--object-path", "/org/freedesktop/portal/desktop"]
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: line => {
                if (line.indexOf("SettingChanged ('org.freedesktop.appearance', 'color-scheme'") < 0)
                    return;
                const m = line.match(/<uint32 (\d+)>/);
                if (m)
                    root.handlePortalColorScheme(parseInt(m[1]));
            }
        }
    }

    Connections {
        target: Theme
        enabled: SettingsData.syncModeWithPortal

        // The matugen worker writes color-scheme after the new GTK css lands;
        // writing it here first makes GTK4 apps re-read the previous mode's colors.
        function onIsLightModeChanged() {
            if (Theme.matugenAvailable)
                return;
            root.setSystemColorScheme(Theme.isLightMode);
        }

        function onMatugenCompleted(mode, result) {
            if (result === "error")
                root.setSystemColorScheme(Theme.isLightMode);
        }
    }

    Connections {
        target: typeof SettingsData !== "undefined" ? SettingsData : null

        function onSyncModeWithPortalChanged() {
            if (!SettingsData.syncModeWithPortal)
                return;
            if (typeof Theme === "undefined")
                return;
            root.setSystemColorScheme(Theme.isLightMode);
        }
    }

    IpcHandler {
        target: "profile"

        function getImage(): string {
            return root.profileImage;
        }

        function setImage(path: string): string {
            if (!path) {
                return "ERROR: No path provided";
            }

            const absolutePath = path.startsWith("/") ? path : `${StandardPaths.writableLocation(StandardPaths.HomeLocation)}/${path}`;

            try {
                root.setProfileImage(absolutePath);
                return "SUCCESS: Profile image set to " + absolutePath;
            } catch (e) {
                return "ERROR: Failed to set profile image: " + e.toString();
            }
        }

        function clearImage(): string {
            root.setProfileImage("");
            return "SUCCESS: Profile image cleared";
        }
    }
}
