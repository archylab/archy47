// The base of every widget in Widgets/: which bar and section it is in, its options, the
// look (`ui`), and how it opens a popout anchored under itself. The bar window makes each
// widget with `bar` and `slot` set (ArchelonBarWindow.qml).
import QtQuick
import qs.Common

Item {
    id: widget

    required property var bar      // the ArchelonBarWindow
    required property var slot     // its place: slot.modelData = {id, key, section, options}

    readonly property string widgetId: slot.modelData.id
    readonly property string section: slot.modelData.section
    readonly property var options: slot.modelData.options
    readonly property var barConfig: bar.barConfig
    readonly property var barScreen: bar.screen
    readonly property var ui: bar.ui

    // False takes the widget off the bar (no battery, nothing playing...).
    property bool shown: true
    // What BarWidgetService and `archelon-shell ipc call widget` read.
    readonly property bool effectiveVisible: shown

    implicitHeight: ui.m.height

    // A per-widget option, with its default (Common/settings/BarWidgetDefaults.js).
    function opt(key) {
        return SettingsData.widgetOption(widgetId, options, key);
    }

    // Open a PopoutService popout under this widget; see ArchelonBarWindow.openPopout.
    function openPopout(spec) {
        return bar.openPopout(Object.assign({
            item: widget,
            section: section
        }, spec));
    }

    // A click; widgets override it. IPC (`widget toggle`) and the bar call it too.
    function activate(button) {
    }
    function triggerPopout() {
        widget.activate(Qt.LeftButton);
    }

    // Whether `popout` is open and was opened from this widget (the pressed look).
    function openFrom(popout) {
        return !!popout && !!popout.shouldBeVisible && popout.sourceRegistration?.item === widget;
    }
}
