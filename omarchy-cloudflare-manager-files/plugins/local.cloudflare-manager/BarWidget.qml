import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Cloudflare connection switcher: a bar icon whose dropdown holds the three
// choices (Personal WARP, Fireflies WARP, Off). All state and switching goes
// through ~/.local/bin/cloudflare-manager, which keeps the tunnels mutually
// exclusive, so this file never touches a tunnel directly.
Panel {
  id: root
  moduleName: "local.cloudflare-manager"
  ipcTarget: "local.cloudflare-manager"

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  readonly property string manager: Quickshell.env("HOME") + "/.local/bin/cloudflare-manager"

  property string connectionState: "unknown"
  property string statusLine: "Checking connection…"
  property string serviceState: ""
  property string message: ""
  property bool cursorActive: false
  property int cursorIndex: 0
  readonly property bool busy: actionProc.running

  readonly property var options: [
    { key: "personal",     label: "Personal WARP",         icon: "" },
    { key: "fireflies",    label: "Fireflies WARP",        icon: "" },
    { key: "disconnected", label: "Off — disconnect both", icon: "" }
  ]

  readonly property bool connected: connectionState === "personal" || connectionState === "fireflies"

  function refresh() {
    if (!statusProc.running && !actionProc.running) statusProc.running = true
  }

  function updateStatus(data) {
    var state = String(data.state || "unknown")
    connectionState = state
    serviceState = String(data.warp_service || "")

    if (state === "personal") {
      statusLine = "Personal WARP connected"
    } else if (state === "fireflies") {
      var detail = String((data.fireflies || {}).detail || "")
      statusLine = detail.indexOf("Network: healthy") >= 0
        ? "Fireflies WARP connected · network healthy"
        : "Fireflies WARP connected"
    } else if (state === "disconnected") {
      statusLine = "Off — no tunnel active"
    } else if (state === "conflict") {
      statusLine = "Conflict — both tunnels active"
    } else {
      statusLine = "Status unknown"
    }
  }

  function choose(key) {
    if (busy) return
    if (key === connectionState) return
    message = key === "disconnected" ? "Turning both tunnels off…" : "Switching…"
    actionProc.command = key === "disconnected"
      ? [manager, "disconnect"]
      : [manager, "connect", key]
    actionProc.running = true
  }

  onOpenedChanged: {
    if (opened) {
      message = ""
      cursorActive = false
      refresh()
    }
  }

  Process {
    id: statusProc
    command: [root.manager, "status", "--json"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try { root.updateStatus(JSON.parse(text)) }
        catch (error) { root.connectionState = "unknown"; root.statusLine = "Unable to read status" }
      }
    }
  }

  Process {
    id: actionProc
    stdout: StdioCollector { id: actionOut; waitForEnd: true }
    stderr: StdioCollector { id: actionErr; waitForEnd: true }
    onExited: function(exitCode) {
      if (exitCode === 0) {
        root.message = "Connection updated"
      } else {
        var text = String(actionErr.text || "").trim() || String(actionOut.text || "").trim()
        root.message = "Error: " + (text || "switch failed")
      }
      statusProc.running = true
    }
  }

  Timer {
    interval: 5000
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
    // nf-fa-cloud, written as an escape so editors cannot strip it.
    text: ""
    active: root.connected
    tooltipText: root.opened ? "" : root.statusLine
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
        var step = dy !== 0 ? dy : dx
        root.cursorIndex = Math.max(0, Math.min(root.options.length - 1, root.cursorIndex + step))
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

        // Hero: cloud · title / status
        Item {
          width: parent.width
          implicitHeight: Math.max(heroIcon.implicitHeight, heroLabels.implicitHeight)

          Text {
            id: heroIcon
            textFormat: Text.PlainText
            text: ""
            color: root.connected ? Commons.Color.accent : root.bar.foreground
            opacity: root.connected ? 1.0 : 0.6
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
              text: "Cloudflare"
              textFormat: Text.PlainText
              color: root.bar.foreground
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.title
              font.bold: true
              elide: Text.ElideRight
              width: parent.width
            }

            Text {
              text: root.statusLine
              textFormat: Text.PlainText
              color: root.bar.foreground
              opacity: 0.6
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
              wrapMode: Text.WordWrap
              width: parent.width
            }
          }
        }

        Column {
          width: parent.width
          spacing: Style.space(10)

          PanelSectionHeader {
            text: "Connection"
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
              active: root.connectionState === modelData.key
              hasCursor: root.cursorActive && root.cursorIndex === index
              enabled: !root.busy
              opacity: root.busy && root.connectionState !== modelData.key ? 0.5 : 1.0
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
