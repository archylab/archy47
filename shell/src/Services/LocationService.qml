pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

// A precise location source (the dms daemon's GeoClue bridge) for the weather. There is
// none now: `valid` stays false and WeatherService finds the place from the IP address
// (or the location set in Settings). Kept so a future source can fill it in.
Singleton {
    id: root

    readonly property bool locationAvailable: false
    readonly property bool valid: latitude !== 0 || longitude !== 0

    property var latitude: 0.0
    property var longitude: 0.0

    signal locationChanged(var data)
}
