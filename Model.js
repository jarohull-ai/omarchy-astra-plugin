.pragma library

var MAX_LINE_LENGTH = 131072
var MAX_PROCESSES = 5
var MAX_INTERFACES = 4
var MAX_BREACHED = 6
var MAX_FROZEN = 16
var MAX_PENDING = 8
var MAX_NAME_LEN = 40
var MAX_HOST_LEN = 64
var MAX_TEXT_LEN = 160
var GIB = 1073741824

function neutralizeMarkup(value, maxLen) {
  var limit = (typeof maxLen === "number" && maxLen > 0) ? maxLen : MAX_TEXT_LEN
  var s = value === null || value === undefined ? "" : String(value)
  // Collapse whitespace / control characters so untrusted data cannot break layout or inject lines.
  s = s.replace(/[\x00-\x1f\x7f]+/g, " ").trim()
  // Replace angle brackets so Qt AutoText sinks can never promote dynamic text to rich text/HTML.
  s = s.replace(/</g, "\u2039").replace(/>/g, "\u203A")
  if (s.length > limit) s = s.slice(0, Math.max(1, limit - 1)) + "\u2026"
  return s
}

function clampNumber(value, min, max, fallback) {
  var fb = fallback !== undefined ? fallback : 0
  if (typeof value !== "number" || !isFinite(value)) return fb
  if (value < min) return min
  if (value > max) return max
  return value
}

function clampInt(value, min, max, fallback) {
  return Math.round(clampNumber(value, min, max, fallback))
}

function emptySnapshot() {
  return {
    available: false,
    version: 0,
    ts: "",
    system: {
      cpuPct: 0,
      cpuCores: 0,
      ramUsedGib: 0,
      ramTotalGib: 0,
      ramAvailGib: 0,
      ramPct: 0,
      gpuAvailable: false,
      gpuCard: "",
      gpuBusyPct: 0,
      vramAvailable: false,
      vramUsedGib: 0,
      vramTotalGib: 0,
      vramPct: 0,
      tempAvailable: false,
      tempC: 0,
      tempSensor: "",
      diskUsedGib: 0,
      diskTotalGib: 0,
      diskAvailGib: 0,
      diskPct: 0,
      diskIoReady: false,
      diskIoMibs: 0,
      netReady: false,
      netDownMibs: 0,
      netUpMibs: 0,
      netInterfaces: []
    },
    guard: {
      state: "green",
      autoFreeze: false,
      frozenCount: 0,
      frozen: [],
      pendingCount: 0,
      pending: [],
      topProcesses: []
    },
    paradox: {
      ready: false,
      target: "",
      score: 0,
      state: "unknown",
      reason: "",
      latencyMs: 0,
      tcpLatencyMs: 0,
      lossPct: 0,
      jitterMs: 0,
      level: "L0",
      action: "",
      actionReason: "",
      governorApproved: false,
      supervisorApproved: false,
      armed: false,
      dryRun: true,
      proofEntries: 0,
      breached: []
    },
    l1: {
      enabled: false,
      model: ""
    }
  }
}

function normalizeGuardState(raw) {
  var s = String(raw || "").toLowerCase().trim()
  if (s === "green" || s === "yellow" || s === "red") return s
  return "green"
}

function normalizeParadoxState(raw) {
  var s = String(raw || "").toLowerCase().trim()
  if (s === "healthy" || s === "degraded" || s === "critical" || s === "warning") return s
  return neutralizeMarkup(s || "unknown", 24)
}

function parseSnapshot(obj) {
  var snap = emptySnapshot()
  snap.available = true
  snap.version = clampInt(obj.version, 0, 100, 2)
  snap.ts = neutralizeMarkup(obj.ts || "", 48)

  var sys = (obj.system && typeof obj.system === "object") ? obj.system : {}
  var ramTotal = clampNumber(sys.ram_total_bytes, 0, 1e15, 0)
  var ramUsed = clampNumber(sys.ram_used_bytes, 0, Math.max(ramTotal, 1e15), 0)
  var ramAvail = clampNumber(sys.ram_avail_bytes, 0, Math.max(ramTotal, 1e15), 0)
  var ramPct = ramTotal > 0 ? clampNumber(100.0 * ramUsed / ramTotal, 0, 100, 0) : 0

  var gpuAvail = sys.gpu_available === true
  var vramTotal = clampNumber(sys.vram_total_bytes, 0, 1e15, 0)
  var vramUsed = clampNumber(sys.vram_used_bytes, 0, Math.max(vramTotal, 1e15), 0)
  var vramAvail = gpuAvail && vramTotal > 0 && sys.vram_used_bytes !== null && sys.vram_used_bytes !== undefined
  var vramPct = vramAvail ? clampNumber(100.0 * vramUsed / vramTotal, 0, 100, 0) : 0

  var tempAvail = typeof sys.temp_c === "number" && isFinite(sys.temp_c)

  var diskTotal = clampNumber(sys.disk_total_bytes, 0, 1e16, 0)
  var diskUsed = clampNumber(sys.disk_used_bytes, 0, Math.max(diskTotal, 1e16), 0)
  var diskAvail = clampNumber(sys.disk_avail_bytes, 0, Math.max(diskTotal, 1e16), 0)
  var diskPct = diskTotal > 0 ? clampNumber(100.0 * diskUsed / diskTotal, 0, 100, 0) : 0

  var ifaces = []
  if (Array.isArray(sys.net_interfaces)) {
    for (var i = 0; i < Math.min(sys.net_interfaces.length, MAX_INTERFACES); i++) {
      var name = neutralizeMarkup(sys.net_interfaces[i], 24)
      if (name !== "") ifaces.push(name)
    }
  }

  snap.system = {
    cpuPct: clampNumber(sys.cpu_pct, 0, 100, 0),
    cpuCores: clampInt(sys.cpu_cores, 0, 4096, 0),
    ramUsedGib: ramUsed / GIB,
    ramTotalGib: ramTotal / GIB,
    ramAvailGib: ramAvail / GIB,
    ramPct: ramPct,
    gpuAvailable: gpuAvail,
    gpuCard: neutralizeMarkup(sys.gpu_card || "", 24),
    gpuBusyPct: gpuAvail ? clampNumber(sys.gpu_busy_pct, 0, 100, 0) : 0,
    vramAvailable: vramAvail,
    vramUsedGib: vramUsed / GIB,
    vramTotalGib: vramTotal / GIB,
    vramPct: vramPct,
    tempAvailable: tempAvail,
    tempC: tempAvail ? clampNumber(sys.temp_c, -50, 200, 0) : 0,
    tempSensor: neutralizeMarkup(sys.temp_sensor || "", 32),
    diskUsedGib: diskUsed / GIB,
    diskTotalGib: diskTotal / GIB,
    diskAvailGib: diskAvail / GIB,
    diskPct: diskPct,
    diskIoReady: sys.disk_io_ready === true,
    diskIoMibs: clampNumber(sys.disk_io_mibs, 0, 100000, 0),
    netReady: sys.net_ready === true,
    netDownMibs: clampNumber(sys.net_down_mibs, 0, 100000, 0),
    netUpMibs: clampNumber(sys.net_up_mibs, 0, 100000, 0),
    netInterfaces: ifaces
  }

  var g = (obj.guard && typeof obj.guard === "object") ? obj.guard : {}
  var frozen = []
  if (Array.isArray(g.frozen)) {
    for (var f = 0; f < Math.min(g.frozen.length, MAX_FROZEN); f++) {
      var item = g.frozen[f]
      if (item && typeof item === "object") {
        frozen.push({
          pid: clampInt(item.pid, 0, 4194304, 0),
          name: neutralizeMarkup(item.name || "", MAX_NAME_LEN)
        })
      }
    }
  }
  var pending = []
  if (Array.isArray(g.pending)) {
    for (var p = 0; p < Math.min(g.pending.length, MAX_PENDING); p++) {
      var pend = g.pending[p]
      if (pend && typeof pend === "object") {
        var cid = neutralizeMarkup(pend.confirm_id || pend.id || "", 64)
        pending.push({
          confirmId: cid,
          kind: neutralizeMarkup(pend.kind || "", 24),
          pid: clampInt(pend.pid, 0, 4194304, 0),
          name: neutralizeMarkup(pend.name || "", MAX_NAME_LEN)
        })
      }
    }
  }
  var procs = []
  if (Array.isArray(g.top_processes)) {
    for (var k = 0; k < Math.min(g.top_processes.length, MAX_PROCESSES); k++) {
      var pr = g.top_processes[k]
      if (!pr || typeof pr !== "object") continue
      procs.push({
        pid: clampInt(pr.pid, 0, 4194304, 0),
        name: neutralizeMarkup(pr.name || "?", MAX_NAME_LEN),
        rssMb: clampNumber(pr.rss_mb, 0, 1e7, 0),
        deltaMbS: clampNumber(pr.delta_mb_s, -1e6, 1e6, 0),
        cpuPct: clampNumber(pr.cpu_pct, 0, 6400, 0),
        immune: pr.immune === true,
        frozen: pr.frozen === true
      })
    }
  }
  snap.guard = {
    state: normalizeGuardState(g.state),
    autoFreeze: g.auto_freeze === true,
    frozenCount: Array.isArray(g.frozen) ? clampInt(g.frozen.length, 0, 10000, 0) : 0,
    frozen: frozen,
    pendingCount: Array.isArray(g.pending) ? clampInt(g.pending.length, 0, 10000, 0) : 0,
    pending: pending,
    topProcesses: procs
  }

  var px = (obj.paradox && typeof obj.paradox === "object") ? obj.paradox : {}
  var breached = []
  if (Array.isArray(px.breached)) {
    for (var b = 0; b < Math.min(px.breached.length, MAX_BREACHED); b++) {
      var br = neutralizeMarkup(px.breached[b], 32)
      if (br !== "") breached.push(br)
    }
  }
  snap.paradox = {
    ready: px.ready === true,
    target: neutralizeMarkup(px.target || "", MAX_HOST_LEN),
    score: clampNumber(px.score, 0, 100, 0),
    state: normalizeParadoxState(px.state),
    reason: neutralizeMarkup(px.reason || "", MAX_TEXT_LEN),
    latencyMs: clampNumber(px.latency_ms, 0, 60000, 0),
    tcpLatencyMs: clampNumber(px.tcp_latency_ms, 0, 60000, 0),
    lossPct: clampNumber(px.loss_pct, 0, 100, 0),
    jitterMs: clampNumber(px.jitter_ms, 0, 60000, 0),
    level: neutralizeMarkup(px.level || "L0", 16),
    action: neutralizeMarkup(px.action || "", 48),
    actionReason: neutralizeMarkup(px.action_reason || "", MAX_TEXT_LEN),
    governorApproved: px.governor_approved === true,
    supervisorApproved: px.supervisor_approved === true,
    armed: px.armed === true,
    dryRun: px.dry_run !== false,
    proofEntries: clampInt(px.proof_entries, 0, 1e9, 0),
    breached: breached
  }

  var l1 = (obj.l1 && typeof obj.l1 === "object") ? obj.l1 : {}
  snap.l1 = {
    enabled: l1.enabled === true,
    model: neutralizeMarkup(l1.model || "", 64)
  }

  return snap
}

function parseResponse(obj) {
  var res = (obj.result && typeof obj.result === "object") ? obj.result : {}
  return {
    id: clampInt(obj.id, -1, 1e9, -1),
    ok: obj.ok === true,
    error: neutralizeMarkup(obj.error || "", MAX_TEXT_LEN),
    result: {
      subscribed: res.subscribed === true,
      autoFreeze: res.auto_freeze === true,
      thawed: clampInt(res.thawed, 0, 10000, 0),
      valid: res.valid === true,
      entries: clampInt(res.entries, 0, 1e9, 0),
      error: neutralizeMarkup(res.error || "", MAX_TEXT_LEN),
      message: neutralizeMarkup(res.message || "", MAX_TEXT_LEN)
    }
  }
}

function parseLine(rawLine) {
  if (typeof rawLine !== "string") return { ok: false, reason: "type" }
  if (rawLine.length === 0) return { ok: false, reason: "empty" }
  if (rawLine.length > MAX_LINE_LENGTH) return { ok: false, reason: "too_large" }

  var obj
  try {
    obj = JSON.parse(rawLine)
  } catch (e) {
    return { ok: false, reason: "json" }
  }
  if (!obj || typeof obj !== "object" || Array.isArray(obj)) return { ok: false, reason: "shape" }

  if (obj.type === "snapshot") {
    return { ok: true, kind: "snapshot", snapshot: parseSnapshot(obj) }
  }
  if (obj.type === "response") {
    return { ok: true, kind: "response", response: parseResponse(obj) }
  }
  return { ok: false, reason: "unknown_type" }
}

function defaultFormatNumber(value, decimals) {
  var d = (typeof decimals === "number" && decimals >= 0) ? decimals : 0
  return Number(value || 0).toFixed(d)
}

function barLabel(snapshot, connected, opts, formatNumber) {
  var fmt = typeof formatNumber === "function" ? formatNumber : defaultFormatNumber
  var options = opts || {}
  var showMetrics = options.showMetrics !== false
  var showVram = options.showVram !== false
  var compact = options.compactBar === true

  if (!showMetrics) return ""
  if (!connected || !snapshot || !snapshot.available) return compact ? "" : "ASTRA"

  var sys = snapshot.system
  var cpu = fmt(Math.round(sys.cpuPct), 0) + "%"
  var ram = fmt(Math.round(sys.ramPct), 0) + "%"
  var parts = compact
    ? [cpu, ram]
    : ["CPU " + cpu, "RAM " + ram]

  if (showVram && sys.vramAvailable) {
    var vram = fmt(Math.round(sys.vramPct), 0) + "%"
    parts.push(compact ? vram : "VRAM " + vram)
  }
  return neutralizeMarkup(parts.join(" \u00B7 "), 64)
}

function tooltipSummary(snapshot, connected, t, formatNumber) {
  var fmt = typeof formatNumber === "function" ? formatNumber : defaultFormatNumber
  var tr = typeof t === "function" ? t : function(k) { return k }

  if (!connected || !snapshot || !snapshot.available) {
    return neutralizeMarkup(tr("tooltip.offline"), 160)
  }
  var sys = snapshot.system
  var guardState = String(snapshot.guard.state || "green").toUpperCase()
  var text = tr("tooltip.online")
    .replace("%1", guardState)
    .replace("%2", fmt(Math.round(sys.cpuPct), 0))
    .replace("%3", fmt(Math.round(sys.ramPct), 0))
  if (sys.vramAvailable) {
    text += " \u00B7 VRAM " + fmt(Math.round(sys.vramPct), 0) + "%"
  }
  return neutralizeMarkup(text, 160)
}
