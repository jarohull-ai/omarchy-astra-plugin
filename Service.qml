import QtQuick
import Quickshell
import Quickshell.Io
import "Model.js" as Model

Item {
  id: root

  readonly property string socketPath: {
    var envSock = String(Quickshell.env("ASTRA_SOCKET") || "").trim()
    if (envSock !== "") return envSock
    var runtime = String(Quickshell.env("XDG_RUNTIME_DIR") || "").trim()
    if (runtime !== "") return runtime + "/astra.sock"
    return ""
  }

  property bool connected: false
  property var snapshot: Model.emptySnapshot()
  property bool autoFreezeBusy: false
  property bool autoFreezeDesired: false
  property bool thawBusy: false
  property bool chainChecking: false
  property var chainCheck: ({ checked: false, valid: true, entries: 0, error: "" })
  property bool startingDaemon: false

  // Structured notice so language switches re-translate live without stale strings.
  // code: "", "autoFreezeOn", "autoFreezeOff", "thawed", "chainValid", "chainInvalid",
  //       "actionConfirmed", "daemonStarted", "daemonStartFailed", "notConnected", "error"
  property string noticeCode: ""
  property var noticeArg: ""
  property bool noticeError: false

  property int _nextCmdId: 1
  property var _pendingTags: ({})
  property int _reconnectDelayMs: 1500

  function _clearNotice() {
    noticeCode = ""
    noticeArg = ""
    noticeError = false
  }

  function _setNotice(code, arg, isError) {
    noticeCode = String(code || "")
    noticeArg = arg !== undefined && arg !== null ? arg : ""
    noticeError = isError === true
    noticeTimer.restart()
  }

  function _scheduleReconnect() {
    if (socketPath === "") return
    if (reconnectTimer.running) return
    reconnectTimer.interval = _reconnectDelayMs
    _reconnectDelayMs = Math.min(10000, Math.round(_reconnectDelayMs * 1.6))
    reconnectTimer.start()
  }

  function reconnectNow() {
    if (socketPath === "") return
    reconnectTimer.stop()
    _reconnectDelayMs = 1500
    if (sock.connected) return
    sock.connected = false
    Qt.callLater(function() {
      if (root.socketPath !== "") sock.connected = true
    })
  }

  function _sendCommand(tag, payload) {
    if (!sock.connected) {
      _setNotice("notConnected", "", true)
      return -1
    }
    var id = _nextCmdId++
    var msg = Object.assign({}, payload, { id: id })
    _pendingTags[id] = tag
    sock.write(JSON.stringify(msg) + "\n")
    sock.flush()
    return id
  }

  function setAutoFreeze(enabled) {
    var want = enabled === true
    autoFreezeDesired = want
    autoFreezeBusy = true
    if (_sendCommand("set_auto_freeze", { cmd: "set_auto_freeze", enabled: want }) < 0) {
      autoFreezeBusy = false
    }
  }

  function thawAll() {
    thawBusy = true
    if (_sendCommand("thaw_all", { cmd: "thaw_all" }) < 0) {
      thawBusy = false
    }
  }

  function verifyChain() {
    chainChecking = true
    if (_sendCommand("verify_chain", { cmd: "verify_chain" }) < 0) {
      chainChecking = false
    }
  }

  function confirmAction(confirmId) {
    var cid = String(confirmId || "").trim()
    if (cid === "") return
    _sendCommand("confirm_action", { cmd: "confirm_action", confirm_id: cid })
  }

  function cancelAction(confirmId) {
    var cid = String(confirmId || "").trim()
    if (cid === "") return
    _sendCommand("cancel_action", { cmd: "cancel_action", confirm_id: cid })
  }

  function launchAstra2() {
    if (launchProc.running) return
    launchProc.running = true
  }

  function startDaemon() {
    if (startDaemonProc.running) return
    startingDaemon = true
    startDaemonProc.running = true
  }

  function handleLine(rawLine) {
    var parsed = Model.parseLine(String(rawLine || ""))
    if (!parsed.ok) return

    if (parsed.kind === "snapshot") {
      snapshot = parsed.snapshot
      if (!autoFreezeBusy) {
        autoFreezeDesired = snapshot.guard.autoFreeze
      } else if (snapshot.guard.autoFreeze === autoFreezeDesired) {
        autoFreezeBusy = false
      }
      return
    }

    if (parsed.kind === "response") {
      var r = parsed.response
      var tag = _pendingTags[r.id] || ""
      delete _pendingTags[r.id]

      if (!r.ok) {
        if (tag === "set_auto_freeze") {
          autoFreezeBusy = false
          autoFreezeDesired = snapshot.guard.autoFreeze
        } else if (tag === "thaw_all") {
          thawBusy = false
        } else if (tag === "verify_chain") {
          chainChecking = false
        }
        _setNotice("error", r.error, true)
        return
      }

      if (tag === "set_auto_freeze") {
        autoFreezeBusy = false
        autoFreezeDesired = r.result.autoFreeze
        _setNotice(r.result.autoFreeze ? "autoFreezeOn" : "autoFreezeOff", "", false)
      } else if (tag === "thaw_all") {
        thawBusy = false
        _setNotice("thawed", r.result.thawed, false)
      } else if (tag === "verify_chain") {
        chainChecking = false
        chainCheck = {
          checked: true,
          valid: r.result.valid,
          entries: r.result.entries,
          error: r.result.error
        }
        if (r.result.valid) {
          _setNotice("chainValid", r.result.entries, false)
        } else {
          _setNotice("chainInvalid", r.result.error, true)
        }
      } else if (tag === "confirm_action") {
        _setNotice("actionConfirmed", r.result.message, false)
      }
    }
  }

  Socket {
    id: sock
    path: root.socketPath
    connected: false

    parser: SplitParser {
      splitMarker: "\n"
      onRead: function(line) {
        root.handleLine(line)
      }
    }

    onConnectionStateChanged: {
      if (sock.connected) {
        root.connected = true
        root._reconnectDelayMs = 1500
        reconnectTimer.stop()
        root._pendingTags = ({})
        root._sendCommand("subscribe", { cmd: "subscribe" })
      } else {
        root.connected = false
        root.autoFreezeBusy = false
        root.thawBusy = false
        root.chainChecking = false
        root._pendingTags = ({})
        root._scheduleReconnect()
      }
    }

    onError: function() {
      root.connected = false
      root._scheduleReconnect()
    }
  }

  Timer {
    id: reconnectTimer
    repeat: false
    interval: 1500
    onTriggered: {
      if (root.socketPath === "" || sock.connected) return
      sock.connected = false
      Qt.callLater(function() {
        if (root.socketPath !== "") sock.connected = true
      })
    }
  }

  Timer {
    id: noticeTimer
    repeat: false
    interval: 5500
    onTriggered: root._clearNotice()
  }

  Process {
    id: launchProc
    command: [Quickshell.env("HOME") + "/.local/bin/astra2"]
    onExited: function(code) {
      if (code !== 0 && !launchFallbackProc.running) {
        launchFallbackProc.running = true
      }
    }
  }

  Process {
    id: launchFallbackProc
    command: ["astra2"]
  }

  Process {
    id: startDaemonProc
    command: ["systemctl", "--user", "start", "astrad"]
    onExited: function(code) {
      root.startingDaemon = false
      if (code === 0) {
        root._setNotice("daemonStarted", "", false)
        reconnectSoonTimer.restart()
      } else {
        root._setNotice("daemonStartFailed", "", true)
      }
    }
  }

  Timer {
    id: reconnectSoonTimer
    repeat: false
    interval: 400
    onTriggered: root.reconnectNow()
  }

  Component.onCompleted: {
    if (root.socketPath !== "") sock.connected = true
  }
}
