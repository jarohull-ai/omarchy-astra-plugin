# ASTRA 2.0 — Omarchy Shell Plugin (`jarohull.astra`)

Native [Omarchy](https://omarchy.org/) shell (`omarchy-shell`) bar widget and slide-out panel for **[ASTRA 2.0](https://github.com/jarohull-ai/ASTRA-2.0)**.

![ASTRA 2.0 Omarchy shell plugin preview](preview.png)

Connects directly to the local `astrad` user daemon over `$XDG_RUNTIME_DIR/astra.sock` (`NDJSON`, mode `0600`) using Quickshell's native `Socket` API — zero background polling subprocesses, live 1 Hz updates, full keyboard navigation, and live EN/PL localization.

## Features

- **Bar widget (`right` section by default):**
  - Color-coded **SEED-SAC Guard** status indicator (`GREEN` / `YELLOW` / `RED` / offline).
  - Live compact **CPU**, **RAM**, and optional **VRAM** telemetry readout (adapts to horizontal and vertical bars).
  - Left-click toggles the panel, right-click launches the full `astra2` console, middle-click reconnects to `astrad`.
- **Native `KeyboardPanel`:**
  - **Telemetry grid:** CPU %, RAM (GiB & %), GPU % + VRAM, CPU thermals, root storage + disk I/O, and network throughput.
  - **SEED-SAC Guard controls:** live state badge, **Auto-Freeze** toggle (`set_auto_freeze`), frozen/pending counters, inline two-step confirmation buttons, **Thaw All** (`thaw_all`), and bounded top-processes table.
  - **JFP Paradox governance:** target, ICMP/TCP latency, packet loss & jitter, dry-run/armed indicator, and one-click **Verify Chain** (`verify_chain`) SHA-256 verification.
  - **Graceful offline mode:** start `astrad.service` or reconnect directly from the panel when the daemon is stopped.
- **Omarchy-native conventions:**
  - Follows active Omarchy theme colors and animation settings (`Style.duration()`).
  - Live language switching via `Commons.Translations` (`i18n/en.json`, `i18n/pl.json`).
  - Plain-text rendering (`PlainText`) and markup neutralization on every external field and tooltip sink.

## Requirements

- [Omarchy](https://omarchy.org/) with `omarchy-shell`
- [ASTRA 2.0](https://github.com/jarohull-ai/ASTRA-2.0) (`astrad` user service running on `$XDG_RUNTIME_DIR/astra.sock`, and optional `astra2` GUI)

## Installation

```bash
omarchy plugin add https://github.com/jarohull-ai/omarchy-astra-plugin.git --enable
```

Or install via the Omarchy menu: **Setup → Plugins → Add Plugin**.

## Removal

```bash
omarchy plugin remove jarohull.astra
```

Or remove via the Omarchy menu: **Setup → Plugins → Remove Plugin**. Removing the plugin leaves your ASTRA 2.0 daemon (`astrad`) and configuration untouched.

## Settings

Customize via `omarchy bar set` or `~/.config/omarchy/shell.json`:

| Key | Type | Default | Description |
| --- | --- | --- | --- |
| `showMetrics` | boolean | `true` | Show CPU/RAM/VRAM text beside the status dot on the bar |
| `showVram` | boolean | `true` | Include GPU VRAM % on the bar when available |
| `compactBar` | boolean | `false` | Omit `CPU`/`RAM`/`VRAM` prefixes on the bar (`18% · 51% · 27%`) |

Example:

```bash
omarchy bar set jarohull.astra compactBar true
```

## IPC / Keybindings

Toggle the panel from a Hyprland binding or terminal:

```bash
omarchy-shell jarohull.astra toggle
```

Available IPC methods: `open`, `close`, `show`, `hide`, `toggle`, `launch`, `verifyChain`, `status`.

## Security

This plugin runs inside `omarchy-shell` without sandboxing (as all Omarchy shell plugins do). It communicates exclusively with the local user-owned Unix socket `$XDG_RUNTIME_DIR/astra.sock` (or `$ASTRA_SOCKET`), makes no outbound network requests, validates and bounds all incoming NDJSON frames, enforces `Text.PlainText`, and neutralizes markup on every dynamic text and tooltip sink.

## Verification & Tests

```bash
node tests/test_plugin.mjs
omarchy plugin validate .
```

## License

MIT — see [LICENSE](LICENSE).
