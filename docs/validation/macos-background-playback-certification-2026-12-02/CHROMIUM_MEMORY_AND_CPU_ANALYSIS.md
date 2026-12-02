# Chromium Memory and CPU Analysis

**Audit Date:** 2026-12-02  
**Tooling:** `/usr/bin/footprint -p <pid>`, `vmmap -summary`, `ps -eo pid,%cpu,rss,comm`, `du -sh`  
**Build Under Test:** macOS Release `PPPlayer.app` (`ChromiumWebViewHost` + CEF helpers)  
**Phase 2 Verdict:** **PASS**

---

## 1. Executive Finding: Summed `ps` RSS Overstates True Physical Memory by 1.4x–1.8x

Previous diagnostics summed `RSS` across all Chromium multi-process helpers (`1,044.6 MB` visible playing, `991.6 MB` minimized, `540.9 MB` paused), which double-counts read-only shared framework pages mapped into every helper process (`Chromium Embedded Framework.framework`).

Measuring actual unprivileged `/usr/bin/footprint` (`phys_footprint`) on macOS reveals true private/dirty physical RAM impact is **477–483 MB during active video playback** and **270 MB when paused after idle reclamation** (of which only **163 MB** belongs to Chromium processes).

| Captured State | Timestamp | Procs (App + CEF) | Threads | Total CPU | Summed `ps` RSS | True `/usr/bin/footprint` (`phys_footprint`) | `pmset` Assertions |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: | :--- |
| **Settled Idle Launch** (no playback yet) | Pre-playback | 1 + 0 | — | 0.0% | 143.1 MB | **98.0 MB** | 0 |
| **Visible Active YouTube Playback** (`state2_visible_playing`) | `14:11:27` | 1 + 8 = **9** | 175 | **32.6%** | 858.4 MB | **477.0 MB** | `Playing audio` + `Video Wake Lock` |
| **Minimized Active YouTube Playback** (`state3_minimized_playing`) | `14:12:07` | 1 + 8 = **9** | 172 | **7.2%** | 726.4 MB | **483.0 MB** | `Playing audio` + `Video Wake Lock` |
| **Paused + 75s Idle Reclamation** (`state4_paused_reclaimed`) | `14:13:46` | 1 + 6 = **7** | 118 | **0.3%** | 381.3 MB | **270.0 MB** | **0** |

**Key takeaway on OSR CPU savings when minimized:** Minimizing drops total CPU from **`32.6%` to `7.2%` (-78%)**, reduces Flutter UI CPU from `9.5%` to `0.3%`, and drops the Chromium GPU process CPU from `9.1%` to **`0.0%`** because `_shouldRenderSurface` stops off-screen video frame compositing while YouTube audio continues at ~`6.1%` CPU in the OOPIF renderer.

---

## 2. Per-Process Memory Breakdown (`phase2_memory_profile.json`)

### 2.1 Visible Active YouTube Playback (`14:11:27`, `477.0 MB` physical footprint, `858.4 MB` summed RSS)

| PID | Role | CPU | Threads | `ps` RSS | `phys_footprint` | Top Dirty Contributors |
| :---: | :--- | :---: | :---: | :---: | :---: | :--- |
| `20330` | `flutter_app` (`PPPlayer`) | 9.5% | 17 | 101.03 MB | **137.0 MB** | Malloc Small 33 MB, Unmapped Graphics 31 MB, Untagged 28 MB, IOAccelerator 24 MB |
| `20746` | `browser_host` (`ChromiumWebViewHost`) | 3.4% | 46 | 126.91 MB | **43.0 MB** | PartitionAlloc (`Tag 14`) 31 MB, `__DATA` 2.1 MB |
| `20757` | `gpu_process` | 9.1% | 18 | 91.97 MB | **71.0 MB** | IOAccelerator 17 MB, PartitionAlloc (`Tag 14`) 15 MB, `__DATA_CONST` 11 MB, Unmapped Graphics 8.9 MB |
| `20758` | `utility:NetworkService` | 0.1% | 18 | 70.02 MB | **25.0 MB** | `__DATA_CONST` 11 MB, PartitionAlloc (`Tag 14`) 6.4 MB |
| `20760` | `utility:StorageService` | 0.0% | 10 | 54.53 MB | **19.0 MB** | `__DATA_CONST` 11 MB, PartitionAlloc (`Tag 14`) 2.8 MB |
| `20762` | `renderer` (outer host shell `player.html`) | 0.1% | 18 | 105.81 MB | **35.0 MB** | PartitionAlloc (`Tag 14`) 13 MB, `__DATA_CONST` 11 MB, V8 (`Tag 16`) 3.1 MB |
| `20770` | `renderer` (OOPIF YouTube player) | 10.3% | 28 | 187.05 MB | **103.0 MB** | PartitionAlloc (`Tag 14`) 54 MB, V8 (`Tag 16`) 28 MB, `__DATA_CONST` 11 MB |
| `20794` | `utility:AudioService` | 0.1% | 10 | 57.30 MB | **21.0 MB** | `__DATA_CONST` 11 MB, PartitionAlloc (`Tag 14`) 2.9 MB |
| `20795` | `utility:VideoCaptureService` | 0.0% | 10 | 63.73 MB | **23.0 MB** | `__DATA_CONST` 11 MB, PartitionAlloc (`Tag 14`) 4.1 MB |

### 2.2 Minimized Active YouTube Playback (`14:12:07`, `483.0 MB` physical footprint, `726.4 MB` summed RSS)

| Process Subset | Procs | CPU Total | Summed RSS | Physical Footprint | Observed Behavior |
| :--- | :---: | :---: | :---: | :---: | :--- |
| `flutter_app` (`20330`) | 1 | **0.3%** | 93.50 MB | 145.0 MB | UI Ticker/compositor quiesced |
| `gpu_process` (`20757`) | 1 | **0.0%** | 71.70 MB | 70.0 MB | IOAccelerator dropped from 17 MB to 15 MB |
| `renderer` OOPIF YouTube (`20770`) | 1 | **6.1%** | 164.00 MB | 102.0 MB | Steady audio decode/stream (`Tag 14` 54 MB, V8 27 MB) |
| All other CEF processes | 6 | 0.8% | 397.20 MB | 166.0 MB | Steady |

### 2.3 Paused + 75s Idle Reclamation (`14:13:46`, `270.0 MB` physical footprint, `381.3 MB` summed RSS)

| PID | Role | CPU | Threads | `ps` RSS | `phys_footprint` | Reclamation Effect |
| :---: | :--- | :---: | :---: | :---: | :---: | :--- |
| `20330` | `flutter_app` | 0.0% | 14 | 57.22 MB | **107.0 MB** | Released IOAccelerator surfaces (`24 MB -> 5.7 MB`) |
| `20746` | `browser_host` | 0.3% | 42 | 105.58 MB | **38.0 MB** | PartitionAlloc reduced to 27 MB |
| `20757` | `gpu_process` | 0.0% | 17 | 54.61 MB | **38.0 MB** | Released active IOAccelerator / IOSurface textures (-33 MB footprint) |
| `20758..20795` | 4 Utility Services | 0.0% | 45 | 163.85 MB | **87.0 MB** | Network, Storage, Audio, VideoCapture stay warm (`__DATA_CONST` 11 MB each) |
| *Renderers* | *(reclaimed)* | — | — | **0 MB** | **0 MB** | **Both renderer processes (`138 MB` footprint) terminated cleanly on idle pause** |

---

## 3. Root Contributors to Residual Memory & Disk Persistence

1. **Per-process Mach `__DATA_CONST` relocation fixups (~11 MB dirty/process)**: Every spawned Chromium child process pays ~11 MB of copy-on-write `__DATA_CONST` relocation pages for `Chromium Embedded Framework.framework`. Across 6 persistent Chromium processes (host + GPU + 4 utility services), ~66 MB is fixed per-process framework relocation overhead.
2. **Renderer JS/Media footprint (~138 MB combined during active playback)**: The outer shell (`35 MB`) and YouTube OOPIF (`103 MB`: PartitionAlloc `54 MB`, V8 heap `28 MB`) dominate active playback RAM, and both are **already 100% reclaimed** after the 60s idle pause timer, leaving zero leaked renderer processes.
3. **Resumability without Session Loss**: Keeping `ChromiumWebViewHost` (`38 MB`), `gpu_process` (`38 MB`), and the 4 utility services (`87 MB` combined) warm at **0.3% CPU** lets resumed playback recreate a browser in **~80 ms** (`browserCreated id=2`) while preserving cookies/session state and startup responsiveness.
4. **Disk Caches (`~/Library/Application Support/com.ppplayer.app/`)**:
   - `ppplayer_db.sqlite`: 32 MB
   - `profile_ppplayer_youtube_session`: 7.2 MB
   - `GraphiteDawnCache`: 5.7 MB
   - `Default`: 1.1 MB
   - `player_state.hive` (624 KB), `ppPlayerImageCache.db` (456 KB), `settings.hive` (156 KB), `segmentation_platform` (120 KB), `first_party_sets.db` (48 KB), `GPUPersistentCache` (20 KB), plus pre-existing `ppBenchCache_*.db` (9 x 20 KB).

---

## 4. Optimization Recommendation

**No additional aggressive process termination, browser recreation, or cache purging was added.**

- **90-minute soak stability confirmed no leak**: Physical footprint started at `619.0 MB` and ended at `655.0 MB` (`mean=658.21 MB`, `max=701.0 MB`, **slope `-9.01 MB/hr`** across 19 checkpoints and 27 single-browser track cycles).
- Terminating `ChromiumWebViewHost` / utility processes on pause would save ~`163 MB` of dormant RAM at the cost of destroying cold-start responsiveness (~2–3s CEF spin-up penalty), tearing down active TLS/storage pipelines, and risking cookie/playback-state churn. Existing 60s renderer idle reclamation already captures the main dynamic memory (`-213 MB` physical footprint drop, `-78%` minimized CPU, `0.3%` paused CPU).
