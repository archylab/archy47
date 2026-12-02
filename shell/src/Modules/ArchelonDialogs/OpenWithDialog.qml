// "Open with…": pick the app for a link or a file. Apps that say they handle it come
// first (`gio mime`, through DesktopService.appsForMime), then the ones you pick most. Replaces
// Modals/BrowserPickerModal (openUrl: a link the daemon was asked to open) and
// Modals/AppPickerModal (openFile: `dms open` with a file and its type).
import QtQuick
import Quickshell
import qs.Common
import qs.Services
import "views"

Scope {
    id: root
    readonly property var log: Log.scoped("OpenWith")
    readonly property bool shouldBeVisible: win.shown

    property string target: ""
    property bool isUrl: false
    property string mimeType: ""
    property var rememberMimeTypes: []
    property var categoryFilter: []
    property string usageHistoryKey: ""
    property var mimeIds: []      // desktop ids from the daemon, normalised
    property var mimeRaw: []
    property string query: ""
    property bool remember: false
    property var apps: []

    function norm(id) {
        return (id || "").replace(/\.desktop$/, "").toLowerCase();
    }

    function openUrl(url) {
        target = url;
        isUrl = true;
        mimeType = url.startsWith("https://") ? "x-scheme-handler/https" : url.startsWith("http://") ? "x-scheme-handler/http" : "";
        rememberMimeTypes = ["x-scheme-handler/http", "x-scheme-handler/https", "text/html", "application/xhtml+xml"];
        categoryFilter = ["WebBrowser", "X-WebBrowser"];
        usageHistoryKey = "browserUsageHistory";
        start();
    }
    function openFile(data) {
        target = data.target;
        isUrl = false;
        mimeType = data.mimeType || "";
        rememberMimeTypes = [];
        categoryFilter = data.categories && data.categories.length > 0 ? data.categories : [];
        usageHistoryKey = "filePickerUsageHistory";
        start();
    }
    function start() {
        query = "";
        remember = false;
        mimeIds = [];
        mimeRaw = [];
        rebuild();
        win.open();
        view.query = "";
        view.selected = 0;
        Qt.callLater(view.focusInput);
        const asked = mimeType;
        if (!asked)
            return;
        DesktopService.appsForMime(asked, ids => {
            if (asked !== root.mimeType)
                return;
            root.mimeRaw = ids;
            root.mimeIds = root.mimeRaw.map(root.norm);
            root.rebuild();
        });
    }
    function close() {
        win.close();
    }

    function rebuild() {
        const usage = usageHistoryKey && CacheData[usageHistoryKey] ? CacheData[usageHistoryKey] : {};
        const q = query.toLowerCase();
        const out = [];
        const listed = new Set();
        for (const app of AppSearchService.applications || []) {
            if (!app)
                continue;
            const id = norm(app.id || app.execString || app.exec || "");
            listed.add(id);
            const list = app.mimeTypes || app.mimeType;
            const mimeMatch = (mimeIds.length && mimeIds.includes(id)) || (!!mimeType && !!list && !!list.includes && list.includes(mimeType));
            let catMatch = false;
            for (const c of app.categories || [])
                if (categoryFilter.includes(c))
                    catMatch = true;
            if (!((!categoryFilter.length && !mimeType) || mimeMatch || catMatch))
                continue;
            if (q && !(app.name || "").toLowerCase().includes(q))
                continue;
            out.push({ app: app, name: app.name || "", icon: app.icon || "", exec: app.exec || app.execString || "",
                       appId: app.id || app.execString || app.exec || "", mimeMatch: mimeMatch });
        }
        // Handlers hidden from the launcher stay hidden, except the shell's own (its notepad).
        for (const raw of mimeRaw) {
            const id = norm(raw);
            if (!(id.startsWith("archelon.shell.") || id.startsWith("dev.duxlabs.shell.")) || listed.has(id))
                continue;
            const d = raw.replace(/\.desktop$/, "");
            const e = DesktopEntries.byId(d) || DesktopEntries.heuristicLookup(d);
            if (!e || (q && !(e.name || "").toLowerCase().includes(q)))
                continue;
            out.push({ app: e, name: e.name || "", icon: e.icon || "", exec: e.execString || "", appId: e.id || d, mimeMatch: true });
        }
        out.sort((a, b) => {
            if (a.mimeMatch !== b.mimeMatch)
                return a.mimeMatch ? -1 : 1;
            const ua = usage[a.appId] ? usage[a.appId].count : 0;
            const ub = usage[b.appId] ? usage[b.appId].count : 0;
            return ua !== ub ? ub - ua : a.name.localeCompare(b.name);
        });
        apps = out;
    }

    function quote(s) {
        return "'" + s.replace(/'/g, "'\\''") + "'";
    }
    function launch(i) {
        const a = apps[i];
        if (!a)
            return;
        if (remember && a.appId) {
            const mimes = rememberMimeTypes.length ? rememberMimeTypes : (mimeType ? [mimeType] : []);
            if (mimes.length)
                DesktopService.setDefaultAppForMimes(mimes, a.appId);
        }
        const entry = !isUrl ? SessionService.resolveDesktopId(a.appId) : null;
        if (entry) {
            SessionService.launchDesktopEntry(entry, false, [target]);
        } else {
            // Put the file or link where the app's Exec line wants it (%u %f ...), else at the end.
            let cmd = a.exec || "";
            const arg = quote(target);
            const uri = isUrl ? arg : quote("file://" + target);
            const order = isUrl ? ["%u", "%U", "%f", "%F"] : ["%f", "%F", "%u", "%U"];
            let placed = false;
            for (const f of order) {
                if (cmd.includes(f)) {
                    cmd = cmd.replace(f, f.toLowerCase() === "%u" ? uri : arg);
                    placed = true;
                    break;
                }
            }
            cmd = cmd.replace(/%[ikc]/g, "");
            if (!placed)
                cmd += " " + arg;
            Quickshell.execDetached({ command: ["sh", "-c", cmd] });
        }
        if (usageHistoryKey && a.appId) {
            const usage = CacheData[usageHistoryKey] || {};
            usage[a.appId] = { count: (usage[a.appId] ? usage[a.appId].count : 0) + 1, lastUsed: Date.now(), name: a.name };
            CacheData.set(usageHistoryKey, usage);
        }
        close();
    }

    DialogWindow {
        id: win
        layer: "archelon:open-with"
        cardWidth: 480
        onDismissed: root.close()
        PickView {
            id: view
            ui: win.ui
            focus: true
            icon: root.isUrl ? "link" : "file_open"
            title: "Open with…"
            target: root.target
            placeholder: "Search apps"
            rows: root.apps.map(a => ({ title: a.name, iconSource: a.icon ? (a.icon.startsWith("/") ? Paths.toFileUrl(a.icon) : Paths.themedIconPath(a.icon)) : "", icon: "apps" }))
            rememberable: root.mimeType !== ""
            remember: root.remember
            rememberLabel: root.isUrl ? "Always open links with this app" : "Always open this kind of file with this app"
            buttons: [{ label: "Copy " + (root.isUrl ? "link" : "path"), key: "copy" }, { label: "Cancel", key: "close" }]
            onSearched: t => { root.query = t; root.rebuild(); }
            onPicked: i => root.launch(i)
            onRememberToggled: on => root.remember = on
            onPressed: key => {
                if (key === "copy") {
                    Quickshell.execDetached(["wl-copy", root.target]);
                    ToastService.showInfo("Copied");
                }
                root.close();
            }
        }
    }
}
