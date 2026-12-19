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
  // Last live temperature; re-applied if hyprsunset restarts, because a fresh
  // hyprsunset boots in identity mode and drops the warmth.
  property int wanted: 0
  property string lastPid: ""
  property bool reapply: false
  property string message: ""
  property bool cursorActive: false
  property int cursorIndex: 0
  readonly property bool busy: applyProc.running
  // Slider position while dragging; the real temperature changes on release.
  property int pending: 6500
  readonly property bool warm: temperature < 6000  // Omarchy: 6000 K is identity, i.e. off

  readonly property var options: [
    { key: "night",  label: "Night  4000 K",  icon: "" },
    { key: "day",    label: "Day  6500 K",    icon: "" }
  ]

  function refresh() {
    if (!readProc.running && !applyProc.running) readProc.running = true
  }

  function apply(value, quiet) {
    if (busy) return
    var target = Math.max(minTemp, Math.min(maxTemp, value))
    if (!quiet) message = "Setting " + target + " K…"
    wanted = target
    applyProc.command = [
      "sh", "-c",
      "pgrep -x hyprsunset >/dev/null || { setsid uwsm-app -- hyprsunset >/dev/null 2>&1 & sleep 1; }; " +
      // A just-booted hyprsunset applies its identity profile late; wait it out.
      (quiet ? "sleep 1; " : "") +
      "hyprctl hyprsunset temperature " + target +
      // 6000 K and above is identity (off): reset the matrix too, like omarchy-toggle-nightlight
      (target >= 6000 ? " && hyprctl hyprsunset identity" : "")
    ]
    applyProc.targetTemp = target
    pending = target
    applyProc.running = true
  }

  function choose(key) {
    if (key === "night") apply(nightTemp)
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
    command: ["sh", "-c", "echo \"$(pgrep -nx hyprsunset) $(hyprctl hyprsunset temperature 2>/dev/null)\""]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var m = String(text || "").trim().match(/^(\d*)\s*(\d+)?/)
        var pid = m ? m[1] : ""
        var temp = (m && m[2]) ? parseInt(m[2], 10) : 0
        var restarted = root.lastPid !== "" && pid !== "" && pid !== root.lastPid
        root.lastPid = pid
        if (!temp) {
          // hyprsunset is not running: the screen is neutral. Relaunch it and
          // restore the warmth if it was on, otherwise show "off" honestly.
          if (root.wanted > 0 && root.wanted < 6000 && !applyProc.running) root.apply(root.wanted, true)
          else if (!applyProc.running) { root.temperature = 6500; root.pending = 6500 }
          return
        }
        // hyprsunset restarted: it boots in identity mode, so put the warmth back.
        if (restarted && root.wanted > 0 && root.wanted < 6000 && !applyProc.running) {
          root.apply(root.wanted, true)
          return
        }
        // Otherwise follow whatever is live (this widget, CLI toggle, keybind).
        root.wanted = temp
        root.temperature = temp
        if (!applyProc.running) root.pending = temp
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
    interval: 3000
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
              text: root.shown + " K" + (root.warm ? " · night light on" : " · day")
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

          PanelSlider {
            id: tempSlider
            bar: root.bar
            width: parent.width
            minimum: root.minTemp
            maximum: root.maxTemp
            step: 50
            integer: true
            value: root.temperature
            enabled: !root.busy
            opacity: root.busy ? 0.5 : 1.0
            onMoved: function(v) { root.pending = Math.round(v) }
            onReleased: function(v) { root.apply(Math.round(v)) }
          }

          Text {
            id: readout
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: root.shown + " K"
            textFormat: Text.PlainText
            color: root.bar.foreground
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.bodySmall
            font.bold: true
          }

          Item {
            width: parent.width
            implicitHeight: warmLabel.implicitHeight

            Text {
              id: warmLabel
              anchors.left: parent.left
              text: "Warm  " + root.minTemp + " K"
              textFormat: Text.PlainText
              color: root.bar.foreground
              opacity: 0.6
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }

            Text {
              anchors.right: parent.right
              text: root.maxTemp + " K  Cool"
              textFormat: Text.PlainText
              color: root.bar.foreground
              opacity: 0.6
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }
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
