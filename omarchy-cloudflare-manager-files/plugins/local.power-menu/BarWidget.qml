import QtQuick
import Quickshell
import qs.Commons
import qs.Ui

// Power button for the bar. It opens the Omarchy System menu (the same one
// SUPER + ESCAPE opens) rather than carrying its own list, so the actions
// stay in step with whatever Omarchy offers.
BarWidget {
  id: root
  moduleName: "local.power-menu"

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    slotSize: Style.bar.statusSlot
    // nf-fa-power_off, written as an escape so editors cannot strip it.
    text: ""
    tooltipText: "Power menu"

    onPressed: function(b) {
      if (root.bar)
        root.bar.run("omarchy-shell shell toggle omarchy.menu '{\"menu\":\"system\"}'")
    }
  }
}
