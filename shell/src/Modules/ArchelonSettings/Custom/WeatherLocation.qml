// System › Weather (when the location isn't found automatically): where the weather is
// for. Type a place and pick it from the results (OpenStreetMap's Nominatim, fetched
// with curl); or give coordinates behind "Coordinates".
// SettingsData.weatherLocation / weatherCoordinates, SettingsData.setWeatherLocation;
// Proc.runCommand (curl) for the search.
import QtQuick
import qs.Common
import "parts"

Column {
    id: list
    property var row: ({})
    property var ui: null
    property var controller: null

    width: parent ? parent.width : 400

    property var results: []
    property bool searching: false
    property string asked: ""
    property bool manual: false
    readonly property var coords: String(SettingsData.weatherCoordinates || "").split(",").map(s => s.trim())

    function canSearch(t) { return t.length > 2 || (t.length >= 2 && /[぀-ヿ㐀-䶿一-鿿豈-﫿가-힯]/.test(t)); }
    function search(text) {
        const t = text.trim();
        asked = t;
        if (!canSearch(t)) { results = []; searching = false; return; }
        searching = true;
        const url = "https://nominatim.openstreetmap.org/search?q=" + encodeURIComponent(t) + "&format=json&limit=5&addressdetails=1";
        Proc.runCommand("archelonWeatherSearch", ["curl", "-4", "-fsSL", "--max-time", "10", "--user-agent", "Archelon Shell weather (+https://github.com/getarchelon/archelon-linux)", url], (output, code) => {
            if (list.asked !== t)
                return;
            list.searching = false;
            const raw = (output || "").trim();
            if (code !== 0 || !raw.startsWith("[")) { list.results = []; return; }
            try {
                list.results = JSON.parse(raw).filter(l => l.display_name && l.lat && l.lon).slice(0, 5).map(l => {
                    const parts = l.display_name.split(", ");
                    const region = parts.length > 1 ? parts[parts.length - 2] : "";
                    return { name: parts[0] + (region && region !== parts[0] ? ", " + region : ""), full: l.display_name, coords: l.lat + "," + l.lon };
                });
            } catch (e) { list.results = []; }
        });
    }
    function pick(name, coordinates) {
        SettingsData.setWeatherLocation(name, coordinates);
        results = [];
        asked = "";
        place.text = "";
    }

    Item {
        width: list.width
        height: 56
        Text {
            x: 18
            anchors.verticalCenter: parent.verticalCenter
            text: "Location"
            font.family: list.ui.font
            font.pixelSize: 14
            color: list.ui.text
        }
        Field {
            id: place
            anchors.right: parent.right
            anchors.rightMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(300, parent.width - 140)
            ui: list.ui
            placeholder: SettingsData.weatherLocation || "Search for a city"
            onEdited: t => debounce.restart()
            onAccepted: t => { if (list.results.length) list.pick(list.results[0].name, list.results[0].coords); else list.search(t); }
        }
        Timer { id: debounce; interval: 500; onTriggered: list.search(place.text) }
    }
    Line {
        visible: list.searching || (list.asked !== "" && list.results.length === 0 && list.canSearch(list.asked))
        ui: list.ui
        icon: list.searching ? "search" : "location_off"
        busy: list.searching
        title: list.searching ? "Searching…" : "No place called “" + list.asked + "”"
    }
    Repeater {
        model: list.results
        Line {
            required property var modelData
            ui: list.ui
            icon: "location_on"
            title: modelData.name
            detail: modelData.full
            onClicked: list.pick(modelData.name, modelData.coords)
        }
    }
    Line {
        ui: list.ui
        icon: list.manual ? "expand_less" : "my_location"
        title: "Coordinates"
        detail: list.coords.length === 2 && list.coords[0] ? list.coords[0] + ", " + list.coords[1] : "Not set"
        onClicked: list.manual = !list.manual
    }
    Item {
        id: manualBox
        visible: list.manual
        width: list.width
        height: 52
        readonly property bool valid: lat.text.trim() !== "" && lon.text.trim() !== ""
                                      && Math.abs(Number(lat.text)) <= 90 && Math.abs(Number(lon.text)) <= 180
                                      && !isNaN(Number(lat.text)) && !isNaN(Number(lon.text))
        Row {
            x: 54
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8
            Field { id: lat; ui: list.ui; width: 120; mono: true; placeholder: "Latitude"; text: list.coords[0] || "" }
            Field { id: lon; ui: list.ui; width: 120; mono: true; placeholder: "Longitude"; text: list.coords[1] || "" }
            Pill {
                ui: list.ui
                primary: true
                label: "Use"
                enabled: manualBox.valid
                onClicked: list.pick("", Number(lat.text) + "," + Number(lon.text))
            }
        }
    }
}
