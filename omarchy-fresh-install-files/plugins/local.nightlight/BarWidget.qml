import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Night light tuner: a bar icon whose dropdown warms or cools the screen by
// setting hyprsunset's live temperature. Changes last until hyprsunset restarts;
// the persistent schedule lives in ~/.config/hypr/hyprsunset.conf.
Panel {
  id: root
  moduleName: "local.nightlight"
  ipcTarget: "local.nightlight"

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  readonly property int dayTemp: 6500
  readonly property int nightTemp: 4000
  readonly property int step: 250
  readonly property int minTemp: 2500
  readonly property int maxTemp: 6500

  property int temperature: 6500
  property string message: ""
  property bool cursorActive: false
  property int cursorIndex: 0
  readonly property bool busy: applyProc.running
  readonly property bool warm: temperature < 6000  // Omarchy: 6000 K is identity, i.e. off

  readonly property var options: [
    { key: "warmer", label: "Warmer  −250 K", icon: "" },
    { key: "cooler", label: "Cooler  +250 K", icon: "" },
    { key: "night",  label: "Night  4000 K",  icon: "" },
    { key: "day",    label: "Day  6500 K",    icon: "" }
  ]

  function refresh() {
    if (!readProc.running && !applyProc.running) readProc.running = true
  }

  function apply(value) {
    if (busy) return
    var target = Math.max(minTemp, Math.min(maxTemp, value))
    message = "Setting " + target + " K…"
    applyProc.command = [
      "sh", "-c",
      "pgrep -x hyprsunset >/dev/null || { setsid uwsm-app -- hyprsunset >/dev/null 2>&1 & sleep 1; }; " +
      "hyprctl hyprsunset temperature " + target
    ]
    applyProc.targetTemp = target
    applyProc.running = true
  }

  function choose(key) {
    if (key === "warmer") apply(temperature - step)
    else if (key === "cooler") apply(temperature + step)
    else if (key === "night") apply(nightTemp)
    else if (key === "day") apply(dayTemp)
  }

  onOpenedChanged: {
    if (opened) {
      message = ""
      cursorActive = false
      refresh()
    }
  }

  Process {
    id: readProc
    command: ["hyprctl", "hyprsunset", "temperature"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var match = String(text || "").match(/\d+/)
        if (match) root.temperature = parseInt(match[0], 10)
      }
    }
  }

  Process {
    id: applyProc
    property int targetTemp: 6500
    stdout: StdioCollector { id: applyOut; waitForEnd: true }
    stderr: StdioCollector { id: applyErr; waitForEnd: true }
    onExited: function(exitCode) {
      if (exitCode === 0) {
        root.temperature = applyProc.targetTemp
        root.message = "Set to " + applyProc.targetTemp + " K"
      } else {
        var text = String(applyErr.text || "").trim() || String(applyOut.text || "").trim()
        root.message = "Error: " + (text || "could not set temperature")
      }
      readProc.running = true
    }
  }

  Timer {
    interval: 10000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    slotSize: Style.bar.statusSlot
    // nf-fa-sun () when at or above day temperature, nf-fa-moon () when warmer.
    text: root.warm ? "" : ""
    active: root.warm
    tooltipText: root.opened ? "" : "Night light " + root.temperature + " K"
    onPressed: function(b) {
      if (b === Qt.MiddleButton) root.refresh()
      else root.toggle()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(300))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

    content: PanelKeyCatcher {
      anchors.fill: parent
      implicitHeight: column.implicitHeight
      onMoveRequested: function(dx, dy) {
        if (!root.cursorActive) { root.cursorActive = true; return }
        var move = dy !== 0 ? dy : dx
        root.cursorIndex = Math.max(0, Math.min(root.options.length - 1, root.cursorIndex + move))
      }
      onActivateRequested: if (root.cursorActive) root.choose(root.options[root.cursorIndex].key)
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Column {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Style.space(14)

        Item {
          width: parent.width
          implicitHeight: Math.max(heroIcon.implicitHeight, heroLabels.implicitHeight)

          Text {
            id: heroIcon
            textFormat: Text.PlainText
            text: root.warm ? "" : ""
            color: root.warm ? Commons.Color.accent : root.bar.foreground
            opacity: root.warm ? 1.0 : 0.6
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.display
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
          }

          Column {
            id: heroLabels
            anchors.left: heroIcon.right
            anchors.leftMargin: Style.space(14)
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(2)

            Text {
              text: "Night Light"
              textFormat: Text.PlainText
              color: root.bar.foreground
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.title
              font.bold: true
              elide: Text.ElideRight
              width: parent.width
            }

            Text {
              text: root.temperature + " K" + (root.warm ? " · warm" : " · day")
              textFormat: Text.PlainText
              color: root.bar.foreground
              opacity: 0.6
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
              width: parent.width
            }
          }
        }

        Column {
          width: parent.width
          spacing: Style.space(10)

          PanelSectionHeader {
            text: "Temperature"
            foreground: root.bar.foreground
            fontFamily: root.bar.fontFamily
          }

          Repeater {
            model: root.options

            Button {
              required property var modelData
              required property int index
              width: column.width
              iconText: modelData.icon
              iconSize: Style.font.title
              text: modelData.label
              leftAlign: true
              fontSize: Style.font.bodySmall
              foreground: root.bar.foreground
              fontFamily: root.bar.fontFamily
              horizontalPadding: Style.spacing.controlPaddingX
              verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
              bordered: true
              hasCursor: root.cursorActive && root.cursorIndex === index
              enabled: !root.busy
              opacity: root.busy ? 0.5 : 1.0
              onClicked: root.choose(modelData.key)
              onHovered: function(h) {
                if (h) { root.cursorActive = true; root.cursorIndex = index }
              }
            }
          }
        }

        Text {
          visible: root.message !== ""
          width: parent.width
          text: root.message
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          color: root.bar.foreground
          opacity: 0.7
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.bodySmall
        }
      }
    }
  }
}
