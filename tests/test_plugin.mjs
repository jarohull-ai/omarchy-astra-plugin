#!/usr/bin/env node
import assert from "node:assert/strict"
import fs from "node:fs"
import path from "node:path"
import vm from "node:vm"
import { fileURLToPath } from "node:url"

const __dirname = path.dirname(fileURLToPath(import.meta.url))
const rootDir = path.resolve(__dirname, "..")

function loadModel() {
  const src = fs.readFileSync(path.join(rootDir, "Model.js"), "utf8")
    .replace(/^\s*\.pragma\s+library\s*/m, "")
  const sandbox = {}
  vm.createContext(sandbox)
  vm.runInContext(src, sandbox, { filename: "Model.js" })
  return sandbox
}

const Model = loadModel()
let passed = 0

function test(name, fn) {
  fn()
  passed++
  console.log(`PASS: ${name}`)
}

// 1. Markup neutralization & UI safety across every dynamic sink
test("neutralizeMarkup strips HTML/tracker tags and control characters", () => {
  const payload = '<img src="https://example.invalid/tracker">\n<b>evil</b>\t\x00ok'
  const out = Model.neutralizeMarkup(payload, 160)
  assert.equal(out.includes("<"), false, "must not contain <")
  assert.equal(out.includes(">"), false, "must not contain >")
  assert.equal(/[\x00-\x1f\x7f]/.test(out), false, "must not contain control chars")
  assert.ok(out.includes("ok"))
})

test("parseLine neutralizes markup in process names, target, sensor, card, and responses", () => {
  const tracker = '<img src="https://example.invalid/tracker">'
  const snapLine = JSON.stringify({
    type: "snapshot",
    version: 2,
    ts: tracker,
    system: {
      cpu_pct: 42.5,
      cpu_cores: 12,
      ram_used_bytes: 8 * 1073741824,
      ram_total_bytes: 16 * 1073741824,
      ram_avail_bytes: 8 * 1073741824,
      gpu_available: true,
      gpu_card: tracker,
      gpu_busy_pct: 30,
      vram_used_bytes: 2 * 1073741824,
      vram_total_bytes: 8 * 1073741824,
      temp_c: 55.2,
      temp_sensor: tracker,
      disk_total_bytes: 100 * 1073741824,
      disk_used_bytes: 40 * 1073741824,
      disk_avail_bytes: 60 * 1073741824,
      disk_io_ready: true,
      disk_io_mibs: 12.3,
      net_ready: true,
      net_down_mibs: 1.5,
      net_up_mibs: 0.4,
      net_interfaces: [tracker]
    },
    guard: {
      state: "yellow",
      auto_freeze: true,
      frozen: [{ pid: 123, name: tracker }],
      pending: [{ confirm_id: "c1", kind: tracker, pid: 456, name: tracker }],
      top_processes: [{ pid: 789, name: tracker, rss_mb: 500, delta_mb_s: 1.2, cpu_pct: 5, immune: false, frozen: false }]
    },
    paradox: {
      ready: true,
      target: tracker,
      score: 95,
      state: tracker,
      reason: tracker,
      latency_ms: 11.4,
      tcp_latency_ms: 12.1,
      loss_pct: 0,
      jitter_ms: 0.5,
      level: tracker,
      action: tracker,
      action_reason: tracker,
      proof_entries: 42,
      breached: [tracker]
    }
  })

  const parsed = Model.parseLine(snapLine)
  assert.equal(parsed.ok, true)
  assert.equal(parsed.kind, "snapshot")
  const s = parsed.snapshot
  const fieldsToCheck = [
    s.ts,
    s.system.gpuCard,
    s.system.tempSensor,
    s.system.netInterfaces[0],
    s.guard.frozen[0].name,
    s.guard.pending[0].kind,
    s.guard.pending[0].name,
    s.guard.topProcesses[0].name,
    s.paradox.target,
    s.paradox.state,
    s.paradox.reason,
    s.paradox.level,
    s.paradox.action,
    s.paradox.actionReason,
    s.paradox.breached[0]
  ]
  for (const val of fieldsToCheck) {
    assert.equal(String(val).includes("<"), false, `unneutralized < in ${val}`)
    assert.equal(String(val).includes(">"), false, `unneutralized > in ${val}`)
  }

  // Shared tooltip sink must also neutralize markup even if translation string has markup
  const tip = Model.tooltipSummary(s, true, () => "<b>ASTRA</b> %1 %2 %3")
  assert.equal(tip.includes("<"), false)
  assert.equal(tip.includes(">"), false)

  // Response error sink
  const respLine = JSON.stringify({
    type: "response",
    id: 7,
    ok: false,
    error: tracker,
    result: { error: tracker, message: tracker }
  })
  const resp = Model.parseLine(respLine)
  assert.equal(resp.ok, true)
  assert.equal(resp.response.error.includes("<"), false)
  assert.equal(resp.response.result.error.includes("<"), false)
  assert.equal(resp.response.result.message.includes("<"), false)
})

// 2. Bounding and validation
test("parseLine rejects oversized lines, invalid JSON, arrays, and unknown types", () => {
  const huge = "x".repeat(Model.MAX_LINE_LENGTH + 1)
  assert.equal(Model.parseLine(huge).ok, false)
  assert.equal(Model.parseLine("").ok, false)
  assert.equal(Model.parseLine("{broken").ok, false)
  assert.equal(Model.parseLine("[]").ok, false)
  assert.equal(Model.parseLine(JSON.stringify({ type: "other" })).ok, false)
})

test("parseLine clamps extreme numbers and caps collection sizes", () => {
  const manyProcs = Array.from({ length: 50 }, (_, i) => ({
    pid: i + 1,
    name: "p".repeat(200),
    rss_mb: -5,
    delta_mb_s: 0,
    cpu_pct: 99999
  }))
  const line = JSON.stringify({
    type: "snapshot",
    system: {
      cpu_pct: 500,
      cpu_cores: -4,
      ram_used_bytes: 999,
      ram_total_bytes: 100,
      net_interfaces: Array.from({ length: 20 }, (_, i) => `eth${i}`)
    },
    guard: {
      state: "PURPLE_INVALID",
      top_processes: manyProcs
    },
    paradox: {
      score: -20,
      loss_pct: 999,
      breached: Array.from({ length: 20 }, (_, i) => `b${i}`)
    }
  })
  const parsed = Model.parseLine(line)
  assert.equal(parsed.ok, true)
  const s = parsed.snapshot
  assert.equal(s.system.cpuPct, 100)
  assert.equal(s.system.cpuCores, 0)
  assert.equal(s.system.ramPct, 100)
  assert.equal(s.system.netInterfaces.length, Model.MAX_INTERFACES)
  assert.equal(s.guard.state, "green")
  assert.equal(s.guard.topProcesses.length, Model.MAX_PROCESSES)
  assert.ok(s.guard.topProcesses[0].name.length <= Model.MAX_NAME_LEN)
  assert.equal(s.guard.topProcesses[0].rssMb, 0)
  assert.equal(s.paradox.score, 0)
  assert.equal(s.paradox.lossPct, 100)
  assert.equal(s.paradox.breached.length, Model.MAX_BREACHED)
})

// 3. Bar label formatting modes
test("barLabel supports labeled, compact, hidden VRAM, and offline modes", () => {
  const snap = Model.parseLine(JSON.stringify({
    type: "snapshot",
    system: {
      cpu_pct: 18.4,
      ram_used_bytes: 16 * 1073741824,
      ram_total_bytes: 32 * 1073741824,
      gpu_available: true,
      vram_used_bytes: 2 * 1073741824,
      vram_total_bytes: 8 * 1073741824
    }
  })).snapshot

  assert.equal(Model.barLabel(snap, true, { showMetrics: true, showVram: true, compactBar: false }), "CPU 18% · RAM 50% · VRAM 25%")
  assert.equal(Model.barLabel(snap, true, { showMetrics: true, showVram: false, compactBar: false }), "CPU 18% · RAM 50%")
  assert.equal(Model.barLabel(snap, true, { showMetrics: true, showVram: true, compactBar: true }), "18% · 50% · 25%")
  assert.equal(Model.barLabel(snap, true, { showMetrics: false }), "")
  assert.equal(Model.barLabel(snap, false, { showMetrics: true, compactBar: false }), "ASTRA")
  assert.equal(Model.barLabel(snap, false, { showMetrics: true, compactBar: true }), "")
})

// 4. i18n catalog parity & CLDR plural rules
test("i18n/en.json and i18n/pl.json have matching keys, placeholders, and CLDR plurals", () => {
  const en = JSON.parse(fs.readFileSync(path.join(rootDir, "i18n/en.json"), "utf8"))
  const pl = JSON.parse(fs.readFileSync(path.join(rootDir, "i18n/pl.json"), "utf8"))
  const enKeys = Object.keys(en).sort()
  const plKeys = Object.keys(pl).sort()
  assert.deepEqual(plKeys, enKeys, "EN and PL catalogs must have identical keys")

  const placeholders = (str) => (String(str).match(/%\d+/g) || []).sort()
  for (const key of enKeys) {
    const ev = en[key]
    const pv = pl[key]
    assert.equal(typeof ev, typeof pv, `type mismatch for key ${key}`)
    if (typeof ev === "object") {
      assert.ok(typeof ev.one === "string" && typeof ev.other === "string", `EN plural missing one/other: ${key}`)
      for (const cat of ["one", "few", "many", "other"]) {
        assert.ok(typeof pv[cat] === "string", `PL plural missing ${cat}: ${key}`)
        assert.deepEqual(placeholders(pv[cat]), placeholders(ev.other), `placeholder mismatch in ${key}.${cat}`)
      }
    } else {
      assert.deepEqual(placeholders(pv), placeholders(ev), `placeholder mismatch in ${key}`)
    }
  }
})

// 5. Static QML safety & motion checks
test("QML files enforce PlainText, Style.duration(), and no shell command interpolation", () => {
  const panelSrc = fs.readFileSync(path.join(rootDir, "Panel.qml"), "utf8")
  const serviceSrc = fs.readFileSync(path.join(rootDir, "Service.qml"), "utf8")

  // No bare Text { elements in Panel.qml (must use PlainText)
  assert.equal(/(^|[^A-Za-z])Text\s*\{/m.test(panelSrc), false, "Panel.qml must use PlainText instead of bare Text")

  // Every duration: in Panel.qml must wrap in Style.duration(...)
  const durations = panelSrc.match(/duration\s*:\s*[^\n;]+/g) || []
  for (const d of durations) {
    assert.ok(d.includes("Style.duration("), `Animation duration must use Style.duration(): ${d}`)
  }

  // No sh -c / bash -c in Service.qml
  assert.equal(/["'](sh|bash)["']/.test(serviceSrc), false, "Service.qml must not shell out via sh/bash")
})

console.log(`\nAll ${passed} tests passed.`)
