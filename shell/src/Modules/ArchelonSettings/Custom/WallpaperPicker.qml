// Appearance › Wallpaper (and Lock screen, with row.target "lock"): the picture in use,
// Archelon's wallpapers to click, and "Choose…" for any picture or video of your own.
// With a wallpaper per screen, pick the screen first. Desktop: SessionData.setWallpaper /
// setMonitorWallpaper; the folder automatic changes use: WallpaperCyclingService.
// Lock screen: SettingsData.lockScreenWallpaperPath ("" = the desktop's).
import QtQuick
import Quickshell
import Qt.labs.folderlistmodel
import qs.Common
import qs.Services
import qs.Modals.FileBrowser
import "parts"

Column {
    id: picker
    property var row: ({})
    property var ui: null
    property var controller: null

    property bool showAll: false
    property string screen: ""          // per-screen wallpapers: the screen being set

    width: parent ? parent.width : 400

    readonly property bool lock: row && row.target === "lock"
    readonly property string folder: "/usr/share/backgrounds/archelon"
    readonly property bool perScreen: !lock && SessionData.perMonitorWallpaper && Quickshell.screens.length > 1
    readonly property string screenName: perScreen ? (screen || (Quickshell.screens[0] ? Quickshell.screens[0].name : "")) : ""
    readonly property string current: lock ? (SettingsData.lockScreenWallpaperPath || "")
                                    : perScreen ? (SessionData.getMonitorWallpaper(screenName) || "") : (SessionData.wallpaperPath || "")
    readonly property string shownPath: lock && !current ? (SessionData.wallpaperPath || "") : current
    readonly property int columns: Math.max(3, Math.floor((width - 36) / 170))

    function fileName(p) { return String(p).split("/").pop(); }
    function prettyName(p) {
        return fileName(p).replace(/\.[^.]+$/, "").replace(/^archelon-/, "").replace(/[-_]+/g, " ").replace(/^./, c => c.toUpperCase());
    }
    function set(path) {
        if (lock)
            SettingsData.set("lockScreenWallpaperPath", path);
        else if (perScreen)
            SessionData.setMonitorWallpaper(screenName, path);
        else
            SessionData.setWallpaper(path);
        if (!lock)
            SessionData.followWallpaper(path);
    }
    function previewSource(p) {
        if (!p || p.startsWith("#"))
            return "";
        const img = VideoWallpaperService.imageFor(p);
        return img ? "file://" + img : "";
    }

    FolderListModel {
        id: archelonWalls
        folder: "file://" + picker.folder
        nameFilters: ["*.png", "*.jpg", "*.jpeg", "*.webp", "*.jxl", "*.avif"]
        showDirs: false
        sortField: FolderListModel.Name
    }

    // Which screen (with a wallpaper per screen).
    SetChoice {
        visible: picker.perScreen
        first: true
        ui: picker.ui
        label: "Screen"
        options: Quickshell.screens.map(s => [s.name, s.name])
        value: picker.screenName
        onChosen: v => picker.screen = v
    }

    // The one in use.
    Item {
        width: picker.width
        height: 88
        Rectangle {
            visible: picker.perScreen
            x: 16
            width: parent.width - 32
            height: 1
            color: Qt.rgba(picker.ui.text.r, picker.ui.text.g, picker.ui.text.b, 0.07)
        }
        Rectangle {
            id: thumb
            x: 18
            anchors.verticalCenter: parent.verticalCenter
            width: 112
            height: 63
            radius: picker.ui.radius
            clip: true
            color: picker.shownPath.startsWith("#") ? picker.shownPath : Qt.rgba(picker.ui.text.r, picker.ui.text.g, picker.ui.text.b, 0.08)
            Image {
                anchors.fill: parent
                source: picker.previewSource(picker.shownPath)
                sourceSize.width: 224
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }
            Text {
                anchors.centerIn: parent
                visible: !picker.shownPath
                text: "hide_image"
                font.family: picker.ui.iconFont
                font.pixelSize: 22
                color: picker.ui.muted
            }
        }
        Column {
            anchors.left: thumb.right
            anchors.leftMargin: 14
            anchors.right: chooseButton.left
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Text {
                width: parent.width
                text: picker.lock && !picker.current ? "Same as the desktop"
                    : !picker.shownPath ? "No wallpaper"
                    : picker.shownPath.startsWith("#") ? "Plain colour " + picker.shownPath
                    : picker.prettyName(picker.shownPath)
                font.family: picker.ui.font
                font.pixelSize: 14
                font.weight: Font.DemiBold
                color: picker.ui.text
                elide: Text.ElideRight
            }
            Text {
                width: parent.width
                visible: !!picker.current && !picker.current.startsWith("#")
                text: picker.current
                font.family: picker.ui.font
                font.pixelSize: 12
                color: picker.ui.muted
                elide: Text.ElideMiddle
            }
        }
        Row {
            id: chooseButton
            anchors.right: parent.right
            anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            Repeater {
                model: [{ label: "Choose…", key: "choose" }]
                    .concat(picker.lock && picker.current ? [{ label: "Use the desktop's", key: "inherit" }] : [])
                    .concat(picker.perScreen && picker.current !== (SessionData.wallpaperPath || "") ? [{ label: "Same as the others", key: "inherit" }] : [])
                Rectangle {
                    id: btn
                    required property var modelData
                    height: 30
                    width: btnText.implicitWidth + 24
                    radius: picker.ui.radius
                    color: btnMouse.containsMouse ? Qt.rgba(picker.ui.text.r, picker.ui.text.g, picker.ui.text.b, 0.12)
                                                  : Qt.rgba(picker.ui.text.r, picker.ui.text.g, picker.ui.text.b, 0.06)
                    Text {
                        id: btnText
                        anchors.centerIn: parent
                        text: btn.modelData.label
                        font.family: picker.ui.font
                        font.pixelSize: 12
                        color: picker.ui.text
                    }
                    MouseArea {
                        id: btnMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (btn.modelData.key === "inherit") {
                                picker.set("");
                                return;
                            }
                            fileBrowser.active = true;
                            if (fileBrowser.item)
                                fileBrowser.item.open();
                        }
                    }
                }
            }
        }
    }

    // Archelon's wallpapers.
    Grid {
        id: grid
        x: 18
        width: picker.width - 36
        columns: picker.columns
        spacing: 8
        bottomPadding: 8
        readonly property real tileW: (width - spacing * (columns - 1)) / columns
        Repeater {
            model: archelonWalls
            Rectangle {
                id: tile
                required property string filePath
                required property int index
                readonly property bool on: picker.current === filePath
                visible: picker.showAll || index < picker.columns * 2
                width: grid.tileW
                height: Math.round(grid.tileW * 9 / 16)
                radius: picker.ui.radius
                color: Qt.rgba(picker.ui.text.r, picker.ui.text.g, picker.ui.text.b, 0.08)
                Image {
                    anchors.fill: parent
                    anchors.margins: tile.on ? 3 : 0
                    source: tile.visible ? "file://" + tile.filePath : ""
                    sourceSize.width: 320
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: true
                }
                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    color: "transparent"
                    border.width: tile.on ? 2 : tileMouse.containsMouse ? 2 : 0
                    border.color: tile.on ? picker.ui.accent : Qt.rgba(picker.ui.text.r, picker.ui.text.g, picker.ui.text.b, 0.4)
                }
                Rectangle {
                    visible: tile.on
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 6
                    width: 20
                    height: 20
                    radius: 10
                    color: picker.ui.accent
                    Text {
                        anchors.centerIn: parent
                        text: "check"
                        font.family: picker.ui.iconFont
                        font.pixelSize: 14
                        color: "white"
                    }
                }
                MouseArea {
                    id: tileMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: picker.set(tile.filePath)
                }
            }
        }
    }
    Line {
        visible: archelonWalls.count > picker.columns * 2
        ui: picker.ui
        icon: picker.showAll ? "expand_less" : "apps"
        title: picker.showAll ? "Show fewer" : "Show all " + archelonWalls.count + " wallpapers"
        onClicked: picker.showAll = !picker.showAll
    }
    // The folder automatic changes come from (desktop, when they're on).
    Line {
        visible: !picker.lock && SessionData.wallpaperCyclingEnabled
        ui: picker.ui
        icon: "folder"
        title: "Change from a folder…"
        detail: SessionData.wallpaperCyclingFolderPath || "The current wallpaper's folder"
        onClicked: {
            folderBrowser.active = true;
            if (folderBrowser.item)
                folderBrowser.item.open();
        }
    }

    LazyLoader {
        id: fileBrowser
        active: false
        FileBrowserModal {
            browserTitle: picker.lock ? "Lock screen picture" : "Wallpaper"
            bucket: "wallpaper"
            showHiddenFiles: true
            startPath: picker.current && !picker.current.startsWith("#") ? picker.current : picker.folder
            filters: picker.lock ? ["*.jpg", "*.jpeg", "*.png", "*.bmp", "*.gif", "*.webp", "*.jxl", "*.avif", "*.heif", "*.svg"]
                                 : ["*.jpg", "*.jpeg", "*.png", "*.bmp", "*.gif", "*.webp", "*.jxl", "*.avif", "*.heif", "*.exr", "*.svg",
                                    "*.mp4", "*.webm", "*.mkv", "*.mov", "*.m4v", "*.avi"]
            onAccepted: paths => {
                picker.set(paths[0]);
                if (!picker.lock && !picker.perScreen && SessionData.wallpaperCyclingFolderPath) {
                    SessionData.wallpaperCyclingFolderPath = "";
                    SessionData.saveSettings();
                }
            }
            onDialogClosed: Qt.callLater(() => fileBrowser.active = false)
        }
    }
    LazyLoader {
        id: folderBrowser
        active: false
        FileBrowserModal {
            browserTitle: "Folder of wallpapers"
            bucket: "wallpaper"
            folderMode: true
            startPath: SessionData.wallpaperCyclingFolderPath || picker.folder
            onAccepted: paths => WallpaperCyclingService.cycleFromFolder(picker.perScreen ? picker.screenName : "", paths[0])
            onDialogClosed: Qt.callLater(() => folderBrowser.active = false)
        }
    }
}
