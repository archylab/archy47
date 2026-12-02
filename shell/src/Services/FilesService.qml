pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.Common
import qs.Services

// The file browser's backend (DCommon FileBrowser through Host.files): it was the dms
// daemon's files service. Now each listing is one `find` run, sorted, filtered and paged
// here. There is no inotify watch: a listing is re-read when the browser regains focus
// (pollOnFocus) or pages. Images are their own thumbnails.
Singleton {
    id: root
    readonly property var log: Log.scoped("FilesService")

    readonly property bool connected: true
    readonly property var capabilities: ({
            "mkdir": true,
            "rename": true,
            "trash": true
        })
    property var userDirs: [
        {
            "key": "home",
            "name": "Home",
            "path": Quickshell.env("HOME") || "/",
            "iconName": "user-home"
        }
    ]
    property int refCount: 0
    property var _watches: ({})
    property int _nextWatch: 1

    signal watchEvent(var data)

    function addRef() {
        refCount++;
    }

    function removeRef() {
        refCount = Math.max(0, refCount - 1);
    }

    Component.onCompleted: refreshUserDirs()

    // find's line per entry: type, target type, size, mtime, ctime, mode, owner, name.
    readonly property string _format: "%y\\t%Y\\t%s\\t%T@\\t%C@\\t%m\\t%u\\t%f\\n"

    function _errorFor(output) {
        const m = /^@@(E[A-Z]+)/.exec(output || "");
        return m ? m[1] : "";
    }

    function _fail(code) {
        const messages = {
            "ENOENT": "No such file or directory",
            "EACCES": "Permission denied",
            "EEXIST": "File exists",
            "ENOTDIR": "Not a directory",
            "EIO": "Input/output error"
        };
        return {
            "error": messages[code] || code,
            "code": code
        };
    }

    function refreshUserDirs() {
        const script = 'c="${XDG_CONFIG_HOME:-$HOME/.config}/user-dirs.dirs"; [ -r "$c" ] && . "$c"; printf "home\\t%s\\n" "$HOME";' + ' for k in DESKTOP DOCUMENTS DOWNLOAD MUSIC PICTURES VIDEOS; do eval "d=\\${XDG_${k}_DIR:-}"; [ -n "$d" ] && [ -d "$d" ] && [ "$d" != "$HOME" ] && printf "%s\\t%s\\n" "$k" "$d"; done';
        Proc.runCommand("files-userdirs", ["sh", "-c", script], (output, exitCode) => {
            const icons = {
                "home": "user-home",
                "DESKTOP": "user-desktop",
                "DOCUMENTS": "folder-documents",
                "DOWNLOAD": "folder-download",
                "MUSIC": "folder-music",
                "PICTURES": "folder-pictures",
                "VIDEOS": "folder-videos"
            };
            const dirs = [];
            for (const line of (output || "").split("\n")) {
                const i = line.indexOf("\t");
                if (i < 0)
                    continue;
                const key = line.substring(0, i);
                const path = line.substring(i + 1);
                dirs.push({
                    "key": key === "home" ? "home" : key.toLowerCase(),
                    "name": key === "home" ? "Home" : path.split("/").pop(),
                    "path": path,
                    "iconName": icons[key] || "folder"
                });
            }
            if (dirs.length > 0)
                root.userDirs = dirs;
        });
    }

    readonly property var _mimeByExt: ({
            "png": "image/png",
            "jpg": "image/jpeg",
            "jpeg": "image/jpeg",
            "gif": "image/gif",
            "webp": "image/webp",
            "bmp": "image/bmp",
            "svg": "image/svg+xml",
            "avif": "image/avif",
            "jxl": "image/jxl",
            "heif": "image/heif",
            "heic": "image/heic",
            "tif": "image/tiff",
            "tiff": "image/tiff",
            "ico": "image/x-icon",
            "mp4": "video/mp4",
            "mkv": "video/x-matroska",
            "webm": "video/webm",
            "mov": "video/quicktime",
            "avi": "video/x-msvideo",
            "mp3": "audio/mpeg",
            "flac": "audio/flac",
            "ogg": "audio/ogg",
            "opus": "audio/opus",
            "wav": "audio/x-wav",
            "m4a": "audio/mp4",
            "pdf": "application/pdf",
            "zip": "application/zip",
            "tar": "application/x-tar",
            "gz": "application/gzip",
            "xz": "application/x-xz",
            "zst": "application/zstd",
            "7z": "application/x-7z-compressed",
            "json": "application/json",
            "xml": "application/xml",
            "html": "text/html",
            "htm": "text/html",
            "css": "text/css",
            "js": "text/javascript",
            "md": "text/markdown",
            "txt": "text/plain",
            "log": "text/plain",
            "conf": "text/plain",
            "ini": "text/plain",
            "toml": "text/plain",
            "yaml": "text/plain",
            "yml": "text/plain",
            "sh": "application/x-shellscript",
            "py": "text/x-python",
            "lua": "text/x-lua",
            "qml": "text/x-qml",
            "c": "text/x-c",
            "h": "text/x-c",
            "cpp": "text/x-c++",
            "rs": "text/x-rust",
            "go": "text/x-go",
            "ovpn": "application/x-openvpn-profile",
            "icc": "application/vnd.iccprofile",
            "icm": "application/vnd.iccprofile",
            "desktop": "application/x-desktop",
            "iso": "application/x-cd-image",
            "deb": "application/vnd.debian.binary-package",
            "doc": "application/msword",
            "docx": "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
            "odt": "application/vnd.oasis.opendocument.text",
            "ods": "application/vnd.oasis.opendocument.spreadsheet",
            "xlsx": "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
            "ttf": "font/ttf",
            "otf": "font/otf"
        })

    function _entry(line, dir) {
        const f = line.split("\t");
        if (f.length < 8)
            return null;
        const name = f.slice(7).join("\t");
        if (name === "" || name === "." || name === "..")
            return null;
        const isSymlink = f[0] === "l";
        const type = isSymlink ? f[1] : f[0];
        const isDir = type === "d";
        const dot = name.lastIndexOf(".");
        const extension = !isDir && dot > 0 ? name.substring(dot + 1).toLowerCase() : "";
        const mime = isDir ? "inode/directory" : (_mimeByExt[extension] || (type === "f" ? "application/octet-stream" : "inode/" + type));
        const base = dir === "/" ? "" : dir.replace(/\/+$/, "");
        return {
            "name": name,
            "displayName": name,
            "path": dir === "" ? name : base + "/" + name,
            "isDir": isDir,
            "isSymlink": isSymlink,
            "symlinkBroken": isSymlink && (f[1] === "N" || f[1] === "L"),
            "size": isDir ? -1 : Number(f[2]) || 0,
            "mtimeMs": Math.round(Number(f[3]) * 1000) || 0,
            "ctimeMs": Math.round(Number(f[4]) * 1000) || 0,
            "mode": f[5] || "",
            "owner": f[6] || "",
            "extension": extension,
            "mime": mime,
            "iconName": isDir ? "inode-directory" : mime.replace("/", "-"),
            "hidden": name.startsWith("."),
            "untrusted": false,
            "unreadable": false,
            "thumbnailable": mime.startsWith("image/"),
            "thumbnail": "",
            "childCount": -1
        };
    }

    function _globRegex(pattern) {
        const re = String(pattern).replace(/[.+^${}()|[\]\\]/g, "\\$&").replace(/\*/g, ".*").replace(/\?/g, ".");
        return new RegExp("^" + re + "$", "i");
    }

    function _list(path, callback) {
        const script = 'cd -- "$1" 2>/dev/null || { if [ -e "$1" ]; then [ -d "$1" ] && echo @@EACCES || echo @@ENOTDIR; else echo @@ENOENT; fi; exit 0; }; find . -mindepth 1 -maxdepth 1 -printf "$2" 2>/dev/null; exit 0';
        Proc.runCommand(null, ["sh", "-c", script, "files", path, _format], (output, exitCode) => {
            const code = _errorFor(output);
            if (code) {
                callback(null, code);
                return;
            }
            const entries = [];
            for (const line of (output || "").split("\n")) {
                const e = line ? _entry(line, path) : null;
                if (e)
                    entries.push(e);
            }
            callback(entries, "");
        }, 0, 30000);
    }

    function _view(all, options) {
        const opts = options || {};
        const includeHidden = opts.includeHidden === true;
        const filters = (opts.filters || []).filter(p => p && p !== "*");
        const regexes = filters.map(_globRegex);
        let hidden = 0;
        const shown = [];
        for (const e of all) {
            if (e.hidden && !includeHidden) {
                hidden++;
                continue;
            }
            if (!e.isDir && regexes.length > 0 && !regexes.some(r => r.test(e.name)))
                continue;
            shown.push(e);
        }
        const key = opts.sortKey || "name";
        const desc = opts.sortDesc === true;
        const dirsFirst = opts.dirsFirst !== false;
        const byName = (a, b) => a.name.localeCompare(b.name, undefined, {
                numeric: true,
                sensitivity: "base"
            });
        shown.sort((a, b) => {
            if (dirsFirst && a.isDir !== b.isDir)
                return a.isDir ? -1 : 1;
            if (opts.hiddenLast && a.hidden !== b.hidden)
                return a.hidden ? 1 : -1;
            let c = 0;
            if (key === "size")
                c = a.size - b.size;
            else if (key === "mtime")
                c = a.mtimeMs - b.mtimeMs;
            else if (key === "type")
                c = a.extension.localeCompare(b.extension);
            if (c === 0)
                c = byName(a, b);
            return desc ? -c : c;
        });
        return {
            "shown": shown,
            "hidden": hidden
        };
    }

    function _page(all, options) {
        const v = _view(all, options);
        const start = parseInt((options && options.cursor) || "0", 10) || 0;
        const limit = (options && options.limit) || v.shown.length;
        const end = Math.min(v.shown.length, start + limit);
        return {
            "entries": v.shown.slice(start, end),
            "total": v.shown.length,
            "hidden": v.hidden,
            "cursor": end < v.shown.length ? String(end) : "",
            "seq": 0
        };
    }

    function watch(path, options, callback) {
        _list(path, (entries, code) => {
            if (!callback)
                return;
            if (code) {
                callback(_fail(code));
                return;
            }
            const id = "w" + (_nextWatch++);
            _watches[id] = {
                "path": path,
                "entries": entries
            };
            callback(Object.assign({
                "watchId": id,
                "watching": false,
                "pollOnFocus": true
            }, _page(entries, options)));
        });
    }

    // A first page re-reads the folder; later pages page the listing already read.
    function page(watchId, options, callback) {
        const w = _watches[watchId];
        if (!w) {
            if (callback)
                callback(_fail("ENOENT"));
            return;
        }
        const fresh = !(options && options.cursor);
        if (!fresh) {
            if (callback)
                callback(_page(w.entries, options));
            return;
        }
        _list(w.path, (entries, code) => {
            if (code) {
                root.watchEvent({
                    "watchId": watchId,
                    "kind": "gone",
                    "seq": 1
                });
                if (callback)
                    callback(_fail(code));
                return;
            }
            if (_watches[watchId])
                _watches[watchId].entries = entries;
            if (callback)
                callback(_page(entries, options));
        });
    }

    function unwatch(watchId) {
        if (watchId)
            delete _watches[watchId];
    }

    function stat(path, callback) {
        const script = '[ -e "$1" ] || [ -L "$1" ] || { echo @@ENOENT; exit 0; }; find "$1" -maxdepth 0 -printf "$2" 2>/dev/null || echo @@EACCES';
        Proc.runCommand(null, ["sh", "-c", script, "files", path, _format], (output, exitCode) => {
            const code = _errorFor(output);
            if (code) {
                callback(_fail(code));
                return;
            }
            const line = (output || "").split("\n")[0] || "";
            const slash = path.replace(/\/+$/, "").lastIndexOf("/");
            const dir = slash > 0 ? path.substring(0, slash) : "/";
            const e = _entry(line, dir);
            if (!e) {
                callback(_fail("EIO"));
                return;
            }
            e.path = path;
            callback({
                "entry": e
            });
        });
    }

    function count(paths, includeHidden, callback) {
        const script = 'h=$1; shift; for p; do if [ -d "$p" ] && [ -r "$p" ] && [ -x "$p" ]; then if [ "$h" = 1 ]; then n=$(find "$p" -mindepth 1 -maxdepth 1 2>/dev/null | wc -l); else n=$(find "$p" -mindepth 1 -maxdepth 1 ! -name ".*" 2>/dev/null | wc -l); fi; printf "%s\\t%s\\n" "$n" "$p"; else printf "E\\t%s\\n" "$p"; fi; done';
        Proc.runCommand(null, ["sh", "-c", script, "files", includeHidden ? "1" : "0"].concat(paths), (output, exitCode) => {
            const counts = {};
            for (const line of (output || "").split("\n")) {
                const i = line.indexOf("\t");
                if (i < 0)
                    continue;
                const n = line.substring(0, i);
                counts[line.substring(i + 1)] = n === "E" ? {
                    "code": "EACCES"
                } : {
                    "count": Number(n) || 0
                };
            }
            callback({
                "counts": counts
            });
        });
    }

    function thumbnails(paths, size, watchId, callback) {
        const results = [];
        for (const path of paths || []) {
            const dot = path.lastIndexOf(".");
            const ext = dot > 0 ? path.substring(dot + 1).toLowerCase() : "";
            if ((_mimeByExt[ext] || "").startsWith("image/"))
                results.push({
                    "path": path,
                    "thumbnail": path
                });
        }
        callback({
            "results": results
        });
    }

    function mkdir(path, callback) {
        Proc.runCommand(null, ["sh", "-c", '[ -e "$1" ] && exit 3; mkdir -- "$1" 2>/dev/null || exit 4', "files", path], (output, exitCode) => {
            if (!callback)
                return;
            callback(exitCode === 0 ? {
                "path": path
            } : _fail(exitCode === 3 ? "EEXIST" : "EACCES"));
        });
    }

    function rename(path, name, callback) {
        const slash = path.replace(/\/+$/, "").lastIndexOf("/");
        const target = (slash > 0 ? path.substring(0, slash) : "") + "/" + name;
        Proc.runCommand(null, ["sh", "-c", '[ -e "$2" ] && exit 3; mv -n -- "$1" "$2" 2>/dev/null || exit 4', "files", path, target], (output, exitCode) => {
            if (!callback)
                return;
            callback(exitCode === 0 ? {
                "path": target
            } : _fail(exitCode === 3 ? "EEXIST" : "EACCES"));
        });
    }

    function trash(paths, callback) {
        const script = 'for p; do gio trash -- "$p" 2>/dev/null || printf "%s\\n" "$p"; done';
        Proc.runCommand(null, ["sh", "-c", script, "files"].concat(paths), (output, exitCode) => {
            const failed = (output || "").split("\n").filter(l => l).map(p => ({
                        "path": p,
                        "code": "EACCES",
                        "error": "Couldn't move to the trash"
                    }));
            if (callback)
                callback({
                    "failed": failed
                });
        });
    }
}
