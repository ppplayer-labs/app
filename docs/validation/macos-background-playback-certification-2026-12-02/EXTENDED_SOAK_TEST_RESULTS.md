# Extended Soak Test Results

**Audit Date:** 2026-12-02  
**Build Tested:** macOS Release `PPPlayer.app`  
**Verdict:** **CONDITIONAL PASS** *(90.0-minute continuous minimized YouTube soak + earlier 32.0-minute soak both **PASS** with 0 glitches, full auto-advance & Repeat-All wraparound, and negative memory slope; overall 120-minute target truncated cleanly at **90.0 minutes** per explicit user instruction: "i think is working now we can skip this 125 mninut trest for now the main issue was when finish a soing dont plays the next one when minimized")*

---

## 1. Run B — 90.0-Minute Pure-YouTube Minimized Release Soak (`soak_2h_metrics.jsonl`)

- **Playlist:** *Today's Top Hits* (`20` online YouTube tracks, `repeatMode: 2` / Repeat All)
- **Window State:** `true, true` (`AXMinimized = true`) across **91 / 91 samples** (`0.0s -> 5400.0s`, `2026-12-02T15:26:29 -> 16:56:29`)
- **Automatic Minimized Transitions:** **26 automatic transitions across 27 track segments**, covering the full 20-track playlist (`idx 0 -> 19`), executing **Repeat-All wraparound** (`idx 19 'expectations'` -> `idx 0 'Babydoll'` at minute `69.0`), and continuing smoothly through `idx 6` (*Stop The Wedding!* at minute `90.0`).
- **Browser Lifecycle:** `browser_created: 1 -> 27`, `create_called: 1 -> 27` (strict 1:1 browser creation per track, clean teardown between tracks; **0 reloads on unminimize** when restored at minute `90.0`: `browserCreated` remained `27 -> 27`, emitting only `ResizeBrowser 160x90`).
- **CoreAudio Glitches:** **`0`** non-zero glitch lines across all 91 samples (`glitches=[duration (ms): 0, count: 0]`).
- **Power Assertions:** Active in `89 / 91` samples (`Playing audio` + `Video Wake Lock`). The 2 empty samples (`sample 19` at `idx 6`, `sample 45` at `idx 13`) occurred precisely at `position_s: 0.0` during millisecond inter-track switches (`AOC::StopStream` -> next track load).

### Resource & Memory Trajectory (90 Minutes, Minimized)

| Metric | Start (`0m`) | End (`90m`) | Min | Mean | Max | Linear Slope (`per hr`) |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| **`pp_cpu` (%)** | 4.4 | 1.1 | 0.1 | **0.72** | 4.4 | `+0.17 %/hr` |
| **`chromium_cpu` (%)** | 26.7 | 8.1 | 3.5 | **9.85** | 74.4 | `-7.37 %/hr` |
| **`total_cpu` (%)** | 31.1 | 9.2 | 3.6 | **10.57** | 77.7 | `-7.19 %/hr` |
| **`pp_rss_mb`** | 145.3 | 129.0 | 93.3 | **124.00** | 165.6 | `-16.33 MB/hr` |
| **`chromium_rss_mb`** | 747.2 | 777.1 | 733.0 | **794.98** | 913.2 | `-30.91 MB/hr` |
| **`renderer_rss_mb`** | 296.3 | 328.6 | 288.5 | **334.61** | 435.0 | `-21.92 MB/hr` |
| **`total_rss_mb`** | 892.5 | 906.1 | 829.3 | **918.99** | 1059.6 | **`-47.23 MB/hr`** |
| **`total_footprint_mb` (19 `/usr/bin/footprint` checkpoints)** | **619.0** | **655.0** | 619.0 | **658.21** | 701.0 | **`-9.01 MB/hr`** |

### Verified `/usr/bin/footprint` 5-Minute Checkpoints (`total_footprint_mb`, `total_rss_mb`, `trackIndex`, `renderer_procs`)

| Min | Footprint (MB) | Summed RSS (MB) | Track Index | Renderers |
| :---: | :---: | :---: | :---: | :---: |
| 0.0 | 619.0 | 892.5 | 0 | 2 |
| 5.0 | 649.0 | 883.3 | 1 | 2 |
| 10.0 | 690.0 | 984.8 | 3 | 2 |
| 15.0 | 701.0 | 941.3 | 4 | 2 |
| 20.0 | 692.0 | 1003.4 | 6 | 2 |
| 25.0 | 672.0 | 942.2 | 7 | 2 |
| 30.0 | 667.0 | 918.0 | 8 | 2 |
| 35.0 | 649.0 | 947.2 | 10 | 2 |
| 40.0 | 636.0 | 875.6 | 11 | 2 |
| 45.0 | 653.0 | 944.8 | 13 | 2 |
| 50.0 | 663.0 | 904.9 | 14 | 2 |
| 55.0 | 643.0 | 914.9 | 15 | 2 |
| 60.0 | 655.0 | 905.3 | 17 | 2 |
| 65.0 | 639.0 | 831.1 | 19 | 2 |
| 70.0 | 644.0 | 921.1 | 0 *(Repeat-All)* | 2 |
| 75.0 | 651.0 | 874.0 | 1 | 2 |
| 80.0 | 661.0 | 904.7 | 3 | 2 |
| 85.0 | 667.0 | 863.5 | 4 | 2 |
| 90.0 | 655.0 | 906.1 | 6 | 2 |

**Stability Conclusion:** Physical memory plateaus cleanly around **636–701 MB** (`mean 658.21 MB`) with negative long-run slope (`-9.01 MB/hr`) across 27 sequential YouTube browser lifetimes. Progressive memory growth does **not** occur.

---

## 2. Run A — Prior 32.0-Minute Release Soak (`soak_metrics_v2.jsonl`)

- **Duration & Samples:** `0.0s -> 1920.0s` (`32.0m`, `65` samples, `2026-12-01T09:45:18 -> 10:17:18`)
- **Window State:** `true, true` across all 65 samples
- **Track Progression:** `10` segments / `9` auto-transitions (`idx 13 'Neon Star (Country Boy Lullaby)' -> idx 22 'Whiskey Friends'`, `browser_created: 1 -> 10`) including live Error 152 failover (`7tJ9ZiXnJkM -> 0zNFnT20iUs`).
- **Glitches:** **`0`** non-zero audio glitch lines.
- **Resource Averages:** `pp_cpu mean=0.63%`, `chromium_cpu mean=12.79%`, `total_cpu mean=13.42%`, `total_rss_mb mean=991.60 MB` (`954.0 -> 975.9 MB`).

---

## 3. Clean Post-Soak Restore & Shutdown

After concluding Run B at 90.0 minutes:
- Restored window (`AXMinimized: true -> false`): `browserCreated` held at `27 -> 27`, no reload.
- Quit application: `[CEFHost] CefShutdown complete` in `185ms`, **0 remaining processes**, **0 remaining `pmset` assertions**.
