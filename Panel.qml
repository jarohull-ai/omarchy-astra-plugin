import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

Panel {
  id: root
  moduleName: "jarohull.astra"
  ipcTarget: "jarohull.astra"
  manageIpc: false
  property string fixedEdge: "center"

  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color urgent: bar ? bar.urgent : Commons.Color.urgent
  readonly property color accent: Commons.Color.accent
  readonly property color dim: Qt.darker(foreground, 1.48)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property bool vertical: bar ? bar.vertical : false
  readonly property int barSize: bar ? bar.barSize : Style.bar.sizeHorizontal

  // User settings declared in manifest.json.
  readonly property bool showMetrics: setting("showMetrics", true) === true
  readonly property bool showVram: setting("showVram", true) === true
  readonly property bool compactBar: setting("compactBar", false) === true

  // Keyboard navigation state inside KeyboardPanel.
  property bool cursorActive: false
  property int cursorIndex: 0
  property bool centredOnBar: false

  readonly property var snap: service.snapshot
  readonly property bool isOnline: service.connected && snap && snap.available
  readonly property string guardState: isOnline ? snap.guard.state : "offline"

  readonly property color stateGreen: "#31f7a5"
  readonly property color stateYellow: "#f5c542"
  readonly property color stateRed: urgent

  readonly property color guardColor: {
    if (!isOnline) return Qt.darker(barForeground, 1.55)
    if (guardState === "red") return stateRed
    if (guardState === "yellow") return stateYellow
    return stateGreen
  }

  readonly property color panelGuardColor: {
    if (!isOnline) return dim
    if (guardState === "red") return stateRed
    if (guardState === "yellow") return stateYellow
    return stateGreen
  }

  readonly property string guardLabel: {
    if (!isOnline) return "OFFLINE"
    return strings.t("guard.state." + guardState, guardState.toUpperCase())
  }

  readonly property string barMetricsText: {
    if (vertical) {
      if (!showMetrics) return ""
      if (!isOnline) return ""
      return fmtNum(Math.round(snap.system.cpuPct), 0) + "%"
    }
    return Model.barLabel(snap, isOnline, {
      showMetrics: showMetrics,
      showVram: showVram,
      compactBar: compactBar
    }, fmtNum)
  }

  readonly property string barTooltipText: Model.tooltipSummary(snap, isOnline, function(k) {
    return strings.t(k)
  }, fmtNum)

  readonly property var actionStops: isOnline
    ? ["openApp", "autoFreeze", "thawAll", "verifyChain"]
    : ["openApp", "startDaemon", "reconnect"]
  readonly property string focusedAction: cursorActive && actionStops.length > 0
    ? actionStops[Math.max(0, Math.min(cursorIndex, actionStops.length - 1))]
    : ""

  readonly property string liveNoticeText: {
    var c = service.noticeCode
    if (c === "") return ""
    if (c === "autoFreezeOn") return strings.t("notice.autoFreezeOn")
    if (c === "autoFreezeOff") return strings.t("notice.autoFreezeOff")
    if (c === "thawed") {
      var n = Number(service.noticeArg) || 0
      return strings.tn("notice.thawed", n).arg(fmtNum(n, 0))
    }
    if (c === "chainValid") {
      var entries = Number(service.noticeArg) || 0
      return strings.tn("notice.chainValid", entries).arg(fmtNum(entries, 0))
    }
    if (c === "chainInvalid") return strings.t("notice.chainInvalid").arg(Model.neutralizeMarkup(service.noticeArg, 120))
    if (c === "actionConfirmed") return strings.t("notice.actionConfirmed").arg(Model.neutralizeMarkup(service.noticeArg, 120))
    if (c === "daemonStarted") return strings.t("notice.daemonStarted")
    if (c === "daemonStartFailed") return strings.t("notice.daemonStartFailed")
    if (c === "notConnected") return strings.t("notice.notConnected")
    return strings.t("notice.error").arg(Model.neutralizeMarkup(service.noticeArg, 120))
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  function fmtNum(value, decimals) {
    var d = decimals !== undefined ? decimals : 1
    return Commons.I18n.formatNumber(Number(value || 0), d)
  }

  function paradoxStateLabel(state) {
    if (state === "healthy") return strings.t("paradox.healthy")
    if (state === "degraded") return strings.t("paradox.degraded")
    if (state === "warning") return strings.t("paradox.warning")
    if (state === "critical") return strings.t("paradox.critical")
    return Model.neutralizeMarkup(state || "—", 24)
  }

  function paradoxStateColor(state) {
    if (state === "healthy") return stateGreen
    if (state === "degraded" || state === "warning") return stateYellow
    if (state === "critical") return stateRed
    return dim
  }

  function levelColor(pct) {
    if (pct >= 88) return stateRed
    if (pct >= 72) return stateYellow
    return accent
  }

  function inMiddleOfBar() {
    var window = root.QsWindow.window
    if (!window) return false
    var at = root.mapToItem(null, root.width / 2, root.height / 2)
    var span = root.vertical ? window.height : window.width
    var middle = root.vertical ? at.y : at.x
    return span > 0 && middle > span / 3 && middle < span * 2 / 3
  }

  function openPanel() {
    centredOnBar = inMiddleOfBar()
    root.open()
    if (centredOnBar) Qt.callLater(function() {
      if (root.opened && root.bar && typeof root.bar.setCenterHoverRevealSuppressed === "function")
        root.bar.setCenterHoverRevealSuppressed(true)
    })
  }

  function togglePanel() {
    if (root.opened) root.close()
    else root.openPanel()
  }

  function moveCursor(dy) {
    if (actionStops.length === 0) return
    cursorIndex = (cursorIndex + dy + actionStops.length) % actionStops.length
  }

  function activateCursor() {
    var id = focusedAction
    if (id === "openApp") service.launchAstra2()
    else if (id === "autoFreeze") service.setAutoFreeze(!service.autoFreezeDesired)
    else if (id === "thawAll") service.thawAll()
    else if (id === "verifyChain") service.verifyChain()
    else if (id === "startDaemon") service.startDaemon()
    else if (id === "reconnect") service.reconnectNow()
  }

  onOpenedChanged: {
    if (!opened && centredOnBar && bar && typeof bar.setCenterHoverRevealSuppressed === "function") {
      bar.setCenterHoverRevealSuppressed(false)
    } else if (opened) {
      cursorActive = false
      cursorIndex = 0
      panelFlick.contentY = 0
      if (!service.connected) service.reconnectNow()
      Qt.callLater(function() { keyCatcher.forceActiveFocus() })
    }
  }

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  Service {
    id: service
  }

  // Expose service for automated QML harnesses / introspection.
  property alias daemonService: service

  IpcHandler {
    target: root.ipcTarget
    function open(): void { root.openPanel() }
    function close(): void { root.close() }
    function show(): void { root.openPanel() }
    function hide(): void { root.close() }
    function toggle(): void { root.togglePanel() }
    function launch(): string { service.launchAstra2(); return "ok" }
    function verifyChain(): string { service.verifyChain(); return "ok" }
    function status(): string {
      return JSON.stringify({
        connected: service.connected,
        available: root.isOnline,
        guardState: root.guardState,
        barText: root.barMetricsText,
        cpuPct: root.isOnline ? Math.round(root.snap.system.cpuPct) : null,
        ramPct: root.isOnline ? Math.round(root.snap.system.ramPct) : null,
        vramPct: (root.isOnline && root.snap.system.vramAvailable) ? Math.round(root.snap.system.vramPct) : null,
        paradoxState: root.isOnline ? root.snap.paradox.state : "offline"
      })
    }
  }

  // ---- Bar Widget -----------------------------------------------------------
  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    labelVisible: false
    hasVisualContent: true
    tooltipText: root.barTooltipText

    fixedWidth: root.vertical
      ? -1
      : Math.max(Style.bar.iconSlot, barContentRow.implicitWidth + Style.space(14))
    fixedHeight: root.vertical
      ? Math.max(Style.bar.iconSlot, barContentCol.implicitHeight + Style.space(10))
      : -1

    Row {
      id: barContentRow
      visible: !root.vertical
      anchors.centerIn: parent
      spacing: Style.space(6)
      scale: button.pressScale

      Item {
        width: Style.space(12)
        height: Style.space(12)
        anchors.verticalCenter: parent.verticalCenter

        Rectangle {
          anchors.centerIn: parent
          width: Style.space(12)
          height: Style.space(12)
          radius: width / 2
          color: Qt.rgba(root.guardColor.r, root.guardColor.g, root.guardColor.b, root.isOnline ? 0.22 : 0.10)
          Behavior on color { ColorAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
        }

        Rectangle {
          anchors.centerIn: parent
          width: Style.space(7)
          height: Style.space(7)
          radius: width / 2
          color: root.guardColor
          Behavior on color { ColorAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
        }
      }

      PlainText {
        visible: root.barMetricsText !== ""
        anchors.verticalCenter: parent.verticalCenter
        text: root.barMetricsText
        color: root.isOnline ? root.barForeground : Qt.darker(root.barForeground, 1.55)
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
        font.bold: root.guardState === "red"
        renderType: Text.NativeRendering
      }
    }

    Column {
      id: barContentCol
      visible: root.vertical
      anchors.centerIn: parent
      spacing: Style.space(3)
      scale: button.pressScale

      Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        width: Style.space(8)
        height: Style.space(8)
        radius: width / 2
        color: root.guardColor
      }

      PlainText {
        visible: root.barMetricsText !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        text: root.barMetricsText
        color: root.isOnline ? root.barForeground : Qt.darker(root.barForeground, 1.55)
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        renderType: Text.NativeRendering
      }
    }

    onPressed: function(buttonCode) {
      if (buttonCode === Qt.RightButton) service.launchAstra2()
      else if (buttonCode === Qt.MiddleButton) service.reconnectNow()
      else root.togglePanel()
    }
  }

  // ---- Inline Metric Card Component ----------------------------------------
  component MetricCard: BorderSurface {
    property string title: ""
    property string valueText: "—"
    property string detailText: ""
    property real level: 0
    property bool showMeter: true
    property color meterColor: root.accent

    implicitHeight: cardCol.implicitHeight + Style.space(14)
    radius: Style.cornerRadius
    color: Style.normalFillFor(root.foreground, root.accent)
    borderSpec: Border.controlSpec("normal", root.foreground, root.accent)

    Column {
      id: cardCol
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.space(10)
      anchors.rightMargin: Style.space(10)
      spacing: Style.space(4)

      RowLayout {
        width: parent.width
        spacing: Style.space(4)

        PlainText {
          text: title
          color: root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          font.bold: true
          Layout.fillWidth: true
          elide: Text.ElideRight
        }

        PlainText {
          text: valueText
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          font.bold: true
        }
      }

      Rectangle {
        visible: showMeter
        width: parent.width
        height: Style.space(4)
        radius: height / 2
        color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.14)

        Rectangle {
          width: Math.max(0, Math.min(1, level / 100)) * parent.width
          height: parent.height
          radius: height / 2
          color: meterColor

          Behavior on width {
            NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic }
          }
        }
      }

      PlainText {
        width: parent.width
        text: detailText
        color: root.dim
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        elide: Text.ElideRight
      }
    }
  }

  // ---- Slide-Out KeyboardPanel ---------------------------------------------
  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    centerOnBar: root.centredOnBar
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(410))
    contentHeight: panel.fittedContentHeight(column.implicitHeight, Style.space(760))

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onMoveRequested: function(dx, dy) {
        var step = dy !== 0 ? dy : dx
        if (step === 0) return
        if (!root.cursorActive) {
          root.cursorActive = true
          return
        }
        root.moveCursor(step > 0 ? 1 : -1)
      }
      onActivateRequested: if (root.cursorActive) root.activateCursor()
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Flickable {
        id: panelFlick
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
          id: column
          width: panelFlick.width
          spacing: Style.space(10)

          // ---- Hero Header ----
          PanelHero {
            width: parent.width
            title: strings.t("panel.title")
            meta: root.isOnline
              ? strings.t("panel.meta.connected").arg(root.guardLabel)
              : strings.t("panel.meta.offline")
            foreground: root.foreground
            fontFamily: root.fontFamily

            iconComponent: Component {
              Item {
                implicitWidth: Style.space(28)
                implicitHeight: Style.space(28)

                Rectangle {
                  anchors.centerIn: parent
                  width: Style.space(26)
                  height: Style.space(26)
                  radius: width / 2
                  color: Qt.rgba(root.panelGuardColor.r, root.panelGuardColor.g, root.panelGuardColor.b, 0.16)
                  border.width: 1
                  border.color: Qt.rgba(root.panelGuardColor.r, root.panelGuardColor.g, root.panelGuardColor.b, 0.55)
                }

                Rectangle {
                  anchors.centerIn: parent
                  width: Style.space(10)
                  height: Style.space(10)
                  radius: width / 2
                  color: root.panelGuardColor
                }
              }
            }

            trailingControl: Component {
              Button {
                text: Model.neutralizeMarkup(strings.t("panel.openApp"), 32)
                tooltipText: Model.neutralizeMarkup(strings.t("panel.openAppHint"), 96)
                bordered: true
                foreground: root.foreground
                accent: root.accent
                fontFamily: root.fontFamily
                fontSize: Style.font.caption
                hasCursor: root.focusedAction === "openApp"
                onClicked: service.launchAstra2()
              }
            }
          }

          // ---- Live Notice Banner ----
          BorderSurface {
            id: noticeBanner
            visible: root.liveNoticeText !== ""
            width: parent.width
            implicitHeight: visible ? noticeLabel.implicitHeight + Style.space(12) : 0
            radius: Style.cornerRadius
            color: service.noticeError
              ? Qt.rgba(root.urgent.r, root.urgent.g, root.urgent.b, 0.18)
              : Style.selectedFillFor(root.foreground, root.accent)
            borderSpec: Border.controlSpec(service.noticeError ? "focus" : "selected",
              service.noticeError ? root.urgent : root.foreground,
              service.noticeError ? root.urgent : root.accent)

            PlainText {
              id: noticeLabel
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.margins: Style.space(8)
              text: root.liveNoticeText
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              wrapMode: Text.WordWrap
            }
          }

          // ---- Offline State ----
          BorderSurface {
            visible: !root.isOnline
            width: parent.width
            implicitHeight: visible ? offlineCol.implicitHeight + Style.space(20) : 0
            radius: Style.cornerRadius
            color: Style.normalFillFor(root.foreground, root.accent)
            borderSpec: Border.controlSpec("normal", root.foreground, root.accent)

            Column {
              id: offlineCol
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.margins: Style.space(12)
              spacing: Style.space(10)

              PlainText {
                width: parent.width
                text: strings.t("panel.offlineTitle")
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
                font.bold: true
                wrapMode: Text.WordWrap
              }

              PlainText {
                width: parent.width
                text: strings.t("panel.offlineBody")
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                wrapMode: Text.WordWrap
              }

              RowLayout {
                width: parent.width
                spacing: Style.space(8)

                Button {
                  Layout.fillWidth: true
                  text: Model.neutralizeMarkup(strings.t("panel.startDaemon"), 32)
                  bordered: true
                  selected: true
                  enabled: !service.startingDaemon
                  foreground: root.foreground
                  accent: root.accent
                  fontFamily: root.fontFamily
                  hasCursor: root.focusedAction === "startDaemon"
                  onClicked: service.startDaemon()
                }

                Button {
                  Layout.fillWidth: true
                  text: Model.neutralizeMarkup(strings.t("panel.reconnect"), 32)
                  bordered: true
                  foreground: root.foreground
                  accent: root.accent
                  fontFamily: root.fontFamily
                  hasCursor: root.focusedAction === "reconnect"
                  onClicked: service.reconnectNow()
                }
              }
            }
          }

          // ---- Telemetry Section ----
          PanelSeparator {
            visible: root.isOnline
            foreground: root.foreground
          }

          PanelSectionHeader {
            visible: root.isOnline
            text: strings.t("section.telemetry")
            foreground: root.foreground
            fontFamily: root.fontFamily
          }

          GridLayout {
            visible: root.isOnline
            width: parent.width
            columns: 2
            columnSpacing: Style.space(8)
            rowSpacing: Style.space(8)

            MetricCard {
              Layout.fillWidth: true
              title: strings.t("metric.cpu")
              valueText: root.fmtNum(root.snap.system.cpuPct, 1) + "%"
              detailText: strings.tn("metric.cpuDetail", root.snap.system.cpuCores)
                .arg(root.fmtNum(root.snap.system.cpuCores, 0))
              level: root.snap.system.cpuPct
              meterColor: root.levelColor(root.snap.system.cpuPct)
            }

            MetricCard {
              Layout.fillWidth: true
              title: strings.t("metric.ram")
              valueText: root.fmtNum(root.snap.system.ramPct, 0) + "%"
              detailText: strings.t("metric.ramDetail")
                .arg(root.fmtNum(root.snap.system.ramUsedGib, 1))
                .arg(root.fmtNum(root.snap.system.ramTotalGib, 1))
              level: root.snap.system.ramPct
              meterColor: root.levelColor(root.snap.system.ramPct)
            }

            MetricCard {
              Layout.fillWidth: true
              title: strings.t("metric.gpu")
              valueText: root.snap.system.gpuAvailable
                ? root.fmtNum(root.snap.system.gpuBusyPct, 0) + "%"
                : "—"
              detailText: root.snap.system.vramAvailable
                ? strings.t("metric.vramDetail")
                    .arg(root.fmtNum(root.snap.system.vramUsedGib, 1))
                    .arg(root.fmtNum(root.snap.system.vramTotalGib, 1))
                : (root.snap.system.gpuAvailable ? root.snap.system.gpuCard : strings.t("metric.gpuUnavailable"))
              level: root.snap.system.vramAvailable ? root.snap.system.vramPct : root.snap.system.gpuBusyPct
              showMeter: root.snap.system.gpuAvailable
              meterColor: root.levelColor(root.snap.system.vramAvailable ? root.snap.system.vramPct : root.snap.system.gpuBusyPct)
            }

            MetricCard {
              Layout.fillWidth: true
              title: strings.t("metric.thermal")
              valueText: root.snap.system.tempAvailable
                ? root.fmtNum(root.snap.system.tempC, 1) + "°C"
                : "—"
              detailText: root.snap.system.tempAvailable
                ? root.snap.system.tempSensor
                : strings.t("metric.gpuUnavailable")
              level: root.snap.system.tempAvailable ? Math.max(0, Math.min(100, root.snap.system.tempC)) : 0
              showMeter: root.snap.system.tempAvailable
              meterColor: root.levelColor(root.snap.system.tempC)
            }

            MetricCard {
              Layout.fillWidth: true
              title: strings.t("metric.disk")
              valueText: root.fmtNum(root.snap.system.diskPct, 0) + "%"
              detailText: root.snap.system.diskIoReady
                ? strings.t("metric.diskDetail")
                    .arg(root.fmtNum(root.snap.system.diskAvailGib, 0))
                    .arg(root.fmtNum(root.snap.system.diskIoMibs, 1))
                : strings.t("metric.diskDetailNoIo").arg(root.fmtNum(root.snap.system.diskAvailGib, 0))
              level: root.snap.system.diskPct
              meterColor: root.levelColor(root.snap.system.diskPct)
            }

            MetricCard {
              Layout.fillWidth: true
              title: strings.t("metric.network")
              valueText: root.snap.system.netReady
                ? "↓ " + root.fmtNum(root.snap.system.netDownMibs, 2) + " MiB/s"
                : "—"
              detailText: root.snap.system.netInterfaces.length > 0
                ? strings.t("metric.networkDetail").arg(root.fmtNum(root.snap.system.netUpMibs, 2))
                  + " · " + root.snap.system.netInterfaces[0]
                : strings.t("metric.networkOffline")
              showMeter: false
            }
          }

          // ---- SEED-SAC Guard Section ----
          PanelSeparator {
            visible: root.isOnline
            foreground: root.foreground
          }

          RowLayout {
            visible: root.isOnline
            width: parent.width
            spacing: Style.space(6)

            PanelSectionHeader {
              text: strings.t("section.guard")
              foreground: root.foreground
              fontFamily: root.fontFamily
              Layout.fillWidth: true
            }

            BorderSurface {
              implicitWidth: guardBadgeText.implicitWidth + Style.space(12)
              implicitHeight: guardBadgeText.implicitHeight + Style.space(4)
              radius: Style.cornerRadius
              color: Qt.rgba(root.panelGuardColor.r, root.panelGuardColor.g, root.panelGuardColor.b, 0.16)
              borderSpec: Border.controlSpec("normal", root.panelGuardColor, root.panelGuardColor)

              PlainText {
                id: guardBadgeText
                anchors.centerIn: parent
                text: root.guardLabel
                color: root.panelGuardColor
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
              }
            }
          }

          BorderSurface {
            visible: root.isOnline
            width: parent.width
            implicitHeight: visible ? guardCol.implicitHeight + Style.space(16) : 0
            radius: Style.cornerRadius
            color: Style.normalFillFor(root.foreground, root.accent)
            borderSpec: Border.controlSpec("normal", root.foreground, root.accent)

            Column {
              id: guardCol
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.margins: Style.space(10)
              spacing: Style.space(10)

              // Auto-Freeze row
              RowLayout {
                width: parent.width
                spacing: Style.space(8)

                Column {
                  Layout.fillWidth: true
                  spacing: Style.space(2)

                  PlainText {
                    width: parent.width
                    text: strings.t("guard.autoFreeze")
                    color: root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.body
                    font.bold: true
                  }

                  PlainText {
                    width: parent.width
                    text: strings.t("guard.autoFreezeHint")
                    color: root.dim
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                    wrapMode: Text.WordWrap
                  }
                }

                ToggleSwitch {
                  checked: service.autoFreezeDesired
                  busy: service.autoFreezeBusy
                  foreground: root.foreground
                  accent: root.accent
                  hasCursor: root.focusedAction === "autoFreeze"
                  onToggled: service.setAutoFreeze(!service.autoFreezeDesired)
                }
              }

              // Frozen + Pending summary & Thaw All
              RowLayout {
                width: parent.width
                spacing: Style.space(8)

                PlainText {
                  Layout.fillWidth: true
                  text: strings.tn("guard.frozenCount", root.snap.guard.frozenCount)
                      .arg(root.fmtNum(root.snap.guard.frozenCount, 0))
                    + " · "
                    + strings.tn("guard.pendingCount", root.snap.guard.pendingCount)
                      .arg(root.fmtNum(root.snap.guard.pendingCount, 0))
                  color: root.snap.guard.frozenCount > 0 ? root.stateYellow : root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  elide: Text.ElideRight
                }

                Button {
                  text: Model.neutralizeMarkup(strings.t("guard.thawAll"), 32)
                  bordered: true
                  enabled: !service.thawBusy
                  foreground: root.foreground
                  accent: root.accent
                  fontFamily: root.fontFamily
                  fontSize: Style.font.caption
                  hasCursor: root.focusedAction === "thawAll"
                  onClicked: service.thawAll()
                }
              }

              // Pending two-step confirmations (only shown when daemon asks)
              Repeater {
                model: root.snap.guard.pending
                delegate: RowLayout {
                  required property var modelData
                  width: guardCol.width
                  spacing: Style.space(6)

                  PlainText {
                    Layout.fillWidth: true
                    text: modelData.kind + " · " + modelData.name + " (" + modelData.pid + ")"
                    color: root.stateYellow
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                    elide: Text.ElideRight
                  }

                  Button {
                    text: Model.neutralizeMarkup(strings.t("guard.confirm"), 24)
                    bordered: true
                    foreground: root.foreground
                    accent: root.urgent
                    fontFamily: root.fontFamily
                    fontSize: Style.font.caption
                    onClicked: service.confirmAction(modelData.confirmId)
                  }

                  Button {
                    text: Model.neutralizeMarkup(strings.t("guard.cancel"), 24)
                    bordered: true
                    foreground: root.foreground
                    accent: root.accent
                    fontFamily: root.fontFamily
                    fontSize: Style.font.caption
                    onClicked: service.cancelAction(modelData.confirmId)
                  }
                }
              }

              // Top processes compact list
              Column {
                visible: root.snap.guard.topProcesses.length > 0
                width: parent.width
                spacing: Style.space(4)

                PlainText {
                  text: strings.t("guard.topProcesses")
                  color: root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  font.bold: true
                }

                Repeater {
                  model: root.snap.guard.topProcesses
                  delegate: RowLayout {
                    required property var modelData
                    width: guardCol.width
                    spacing: Style.space(6)

                    PlainText {
                      Layout.fillWidth: true
                      text: modelData.name
                      color: modelData.frozen ? root.stateYellow : root.foreground
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption
                      elide: Text.ElideRight
                    }

                    PlainText {
                      visible: modelData.immune || modelData.frozen
                      text: modelData.frozen ? strings.t("guard.frozenTag") : strings.t("guard.immune")
                      color: modelData.frozen ? root.stateYellow : root.dim
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption
                    }

                    PlainText {
                      text: root.fmtNum(modelData.rssMb, 0) + " MiB"
                      color: root.dim
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption
                    }
                  }
                }
              }
            }
          }

          // ---- JFP Paradox Section ----
          PanelSeparator {
            visible: root.isOnline
            foreground: root.foreground
          }

          RowLayout {
            visible: root.isOnline
            width: parent.width
            spacing: Style.space(6)

            PanelSectionHeader {
              text: strings.t("section.paradox")
              foreground: root.foreground
              fontFamily: root.fontFamily
              Layout.fillWidth: true
            }

            PlainText {
              text: root.snap.paradox.armed ? strings.t("paradox.armed") : strings.t("paradox.dryRun")
              color: root.snap.paradox.armed ? root.stateYellow : root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }

            BorderSurface {
              readonly property color pxColor: root.paradoxStateColor(root.snap.paradox.state)
              implicitWidth: pxBadgeText.implicitWidth + Style.space(10)
              implicitHeight: pxBadgeText.implicitHeight + Style.space(4)
              radius: Style.cornerRadius
              color: Qt.rgba(pxColor.r, pxColor.g, pxColor.b, 0.16)
              borderSpec: Border.controlSpec("normal", pxColor, pxColor)

              PlainText {
                id: pxBadgeText
                anchors.centerIn: parent
                text: root.paradoxStateLabel(root.snap.paradox.state)
                color: parent.pxColor
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
              }
            }
          }

          BorderSurface {
            visible: root.isOnline
            width: parent.width
            implicitHeight: visible ? paradoxCol.implicitHeight + Style.space(16) : 0
            radius: Style.cornerRadius
            color: Style.normalFillFor(root.foreground, root.accent)
            borderSpec: Border.controlSpec("normal", root.foreground, root.accent)

            Column {
              id: paradoxCol
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.margins: Style.space(10)
              spacing: Style.space(6)

              PlainText {
                width: parent.width
                text: strings.t("paradox.target")
                  .arg(root.snap.paradox.target || "—")
                  .arg(root.snap.paradox.level)
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
                font.bold: true
                elide: Text.ElideRight
              }

              PlainText {
                width: parent.width
                text: strings.t("paradox.latency")
                  .arg(root.fmtNum(root.snap.paradox.latencyMs, 1))
                  .arg(root.fmtNum(root.snap.paradox.tcpLatencyMs, 1))
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                elide: Text.ElideRight
              }

              PlainText {
                width: parent.width
                text: strings.t("paradox.lossJitter")
                  .arg(root.fmtNum(root.snap.paradox.lossPct, 1))
                  .arg(root.fmtNum(root.snap.paradox.jitterMs, 2))
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                elide: Text.ElideRight
              }

              RowLayout {
                width: parent.width
                spacing: Style.space(8)

                PlainText {
                  Layout.fillWidth: true
                  text: service.chainCheck.checked
                    ? (service.chainCheck.valid
                        ? strings.t("paradox.chainOk").arg(root.fmtNum(service.chainCheck.entries, 0))
                        : strings.t("paradox.chainBad"))
                    : strings.tn("paradox.entries", root.snap.paradox.proofEntries)
                        .arg(root.fmtNum(root.snap.paradox.proofEntries, 0))
                  color: service.chainCheck.checked
                    ? (service.chainCheck.valid ? root.stateGreen : root.stateRed)
                    : root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  elide: Text.ElideRight
                }

                Button {
                  text: Model.neutralizeMarkup(
                    service.chainChecking ? strings.t("paradox.verifying") : strings.t("paradox.verifyChain"),
                    32
                  )
                  bordered: true
                  enabled: !service.chainChecking
                  foreground: root.foreground
                  accent: root.accent
                  fontFamily: root.fontFamily
                  fontSize: Style.font.caption
                  hasCursor: root.focusedAction === "verifyChain"
                  onClicked: service.verifyChain()
                }
              }
            }
          }
        }
      }
    }
  }
}
