// colorPicker: the colour picker popout.
import QtQuick
import qs.Services
import ".."

ArchelonBarWidget {
    id: root
    implicitWidth: cell.implicitWidth

    BarCell {
        id: cell
        ui: root.ui
        icon: "colorize"
        open: root.openFrom(PopoutService.colorPickerPopoutLoader?.item)
        onClicked: button => root.activate(button)
    }

    function activate(button) {
        root.openPopout({
            loader: PopoutService.colorPickerPopoutLoader,
            triggerSource: "colorPicker"
        });
    }
}
