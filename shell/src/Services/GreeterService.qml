pragma Singleton
pragma ComponentBehavior: Bound

// DMS's own login screen (dms-greeter) isn't used on Archelon: greetd runs tuigreet
// (/etc/greetd/config.toml). This keeps the names the lock-screen and user settings ask
// about, always "not available", so their login-screen extras stay hidden.

import QtQuick
import Quickshell

Singleton {
    id: root

    readonly property bool available: false
    readonly property bool binaryExists: false
    readonly property bool configured: false
    readonly property bool enabled: false
    readonly property string slotState: ""
    readonly property bool syncing: false
    readonly property string syncStatus: ""
    readonly property bool linked: false

    signal syncFinished

    function refresh() {
    }

    function ensureDetected() {
    }

    function sync() {
    }

    function link() {
    }

    function unlink() {
    }
}
