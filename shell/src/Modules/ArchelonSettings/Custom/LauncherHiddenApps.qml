// Beacon › Apps: apps hidden from the launcher, and apps shown under another name.
// Search for an app to hide or rename it. SessionData.hiddenApps / hideApp / showApp,
// SessionData.appOverrides / setAppOverride / clearAppOverride, AppSearchService for the apps.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.Services
import "parts"
import "parts/Memo.js" as Memo

Column {
    id: list
    property var row: ({})
    property var ui: null
    property var controller: null

    width: parent ? parent.width : 400

    property string query: Memo.get("LauncherHiddenApps.query", "")
    property string renaming: ""

    readonly property var apps: AppSearchService.applications || []
    function appId(a) { return a.id || a.execString || a.exec || ""; }
    function find(id) { return apps.find(a => appId(a) === id) || null; }

    readonly property var hidden: (SessionData.hiddenApps || []).map(id => {
        const a = find(id);
        return { id: id, name: a ? a.name : id, comment: a ? (a.comment || "") : "" };
    }).sort((a, b) => a.name.localeCompare(b.name))
    readonly property var renamed: Object.keys(SessionData.appOverrides || {}).map(id => {
        const o = SessionData.appOverrides[id] || {};
        const a = find(id);
        return { id: id, name: o.name || (a ? a.name : id), original: a ? a.name : id };
    }).sort((a, b) => a.name.localeCompare(b.name))
    readonly property var results: {
        const q = query.trim();
        return q ? AppSearchService.searchApplications(q).slice(0, 6) : [];
    }

    Component.onCompleted: if (!apps.length) AppSearchService.refreshApplications()

    function rename(id, name) {
        const a = find(id);
        const o = Object.assign({}, SessionData.getAppOverride(id) || {});
        const n = name.trim();
        if (!n || (a && n === a.name))
            delete o.name;
        else
            o.name = n;
        SessionData.setAppOverride(id, o);
        renaming = "";
    }

    // Hidden ones.
    Repeater {
        model: list.hidden
        Line {
            required property var modelData
            required property int index
            ui: list.ui
            first: index === 0
            icon: "visibility_off"
            title: modelData.name
            detail: "Hidden" + (modelData.comment ? " · " + modelData.comment : "")
            buttons: [{ label: "Show", key: "show" }]
            onPressed: SessionData.showApp(modelData.id)
        }
    }
    // Renamed ones.
    Repeater {
        model: list.renamed
        Line {
            required property var modelData
            required property int index
            ui: list.ui
            first: index === 0 && list.hidden.length === 0
            icon: "edit"
            title: modelData.name
            detail: modelData.name !== modelData.original ? "Shown instead of " + modelData.original : "Changed"
            buttons: [{ label: "Undo", key: "reset" }]
            onPressed: SessionData.clearAppOverride(modelData.id)
        }
    }
    Note {
        visible: list.hidden.length === 0 && list.renamed.length === 0
        ui: list.ui
        text: "Every app shows under its own name. Right-click one in the launcher to hide it, or search below."
    }
    // Find an app to hide or rename.
    Item {
        width: list.width
        height: 56
        Rectangle { x: 16; width: parent.width - 32; height: 1; color: Qt.rgba(list.ui.text.r, list.ui.text.g, list.ui.text.b, 0.07) }
        Text {
            id: glyph
            x: 18
            anchors.verticalCenter: parent.verticalCenter
            text: "search"
            font.family: list.ui.iconFont
            font.pixelSize: 22
            color: list.ui.muted
        }
        Field {
            anchors.left: glyph.right
            anchors.leftMargin: 14
            anchors.right: parent.right
            anchors.rightMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            ui: list.ui
            text: list.query
            placeholder: "Hide or rename an app: type its name"
            onEdited: t => list.query = Memo.put("LauncherHiddenApps.query", t)
        }
    }
    Repeater {
        model: list.results
        Column {
            id: res
            required property var modelData
            readonly property string aid: list.appId(modelData)
            readonly property bool isHidden: (SessionData.hiddenApps || []).includes(aid)
            width: list.width
            Line {
                ui: list.ui
                icon: "apps"
                title: res.modelData.name
                detail: res.isHidden ? "Hidden" : (res.modelData.comment || res.aid)
                buttons: [{ label: res.isHidden ? "Show" : "Hide", key: "hide" }, { label: "Rename", key: "rename" }]
                onPressed: k => {
                    if (k === "hide")
                        res.isHidden ? SessionData.showApp(res.aid) : SessionData.hideApp(res.aid);
                    else
                        list.renaming = list.renaming === res.aid ? "" : res.aid;
                }
            }
            Option {
                visible: list.renaming === res.aid
                ui: list.ui
                indent: 54
                label: "Show it as"
                Field {
                    ui: list.ui
                    width: 220
                    text: res.modelData.name
                    onAccepted: t => list.rename(res.aid, t)
                }
            }
        }
    }
}
