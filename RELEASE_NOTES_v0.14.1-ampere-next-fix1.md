## `pico-muse-ampere-next` `v0.14.1-ampere-next-fix1` Hotfix Release Notes

Hotfix release porting the client-disconnect prefill cancellation, `99.9%` CPU spin guard, single-slot prefill chunk uncap, and graceful `SIGTERM` shutdown fixes to the Ampere (`sm_80/sm_86`, A100 80GB / RTX 3090) `pico-muse` engine.

### Bug Root Causes & Fixes

| Area | Fix | Problem Resolved |
| :--- | :--- | :--- |
| **Prefill Disconnect Cancellation** | Added lock-free `SchedReq::cancel_flag` and `admit_request(..., is_cancelled)`; `step_scheduler()` now checks `cancel_flag` before every prefill chunk alongside `PICO_SLOT_IDLE_TIMEOUT_S` (default `120`s) and `PICO_SLOT_MAX_SECONDS` (default `900`s) watchdogs | Prevents cancelled long-context requests from hogging slots during multi-chunk prefill |
| **Piggyback Failure & Zero-Progress Spin Guard** | Call `finish_slot(s, "error", false)` when piggyback `ensure_writable` fails; added `tok_ids.empty()` exit guard; parameterized `forward_target(..., slot_idx)` & `forward_target_body(..., slot_idx)` (CUDA graphs scoped to `slot_idx == 0`) | Fixes KV/slot leaks, eliminates `99.9%` CPU infinite spin on zero-progress `pf_slots`, and restores full `prefill_chunk_=4096` for single active `slot != 0` requests instead of `512` |
| **Graceful Shutdown Drain** | Added `MuseEngine::abort_all_slots`, `MuseHttpScheduler::shutdown()` / `run_loop()` queue drain (`pending_` and `nll_q_`), and `!g_stop` check in `drain_sched_req` | Eliminates `SIGTERM` shutdown stalls (verified `0.897s` clean shutdown on A100) |
| **WebUI Chat Tab Default Limit** | Raised default `maxTokens` in `web/chat.js` from `4096` to `8192` | Avoids premature truncation on long responses |

### Build Gates & Verification

| Check | Result |
| :--- | :--- |
| **Target Architecture** | NVIDIA Ampere `SM80 + SM86` (`x86_64`) |
| **Register Spill Gate** | `[0-spill] PASS (0 local spills across 364 kernels)` |
| **Host Unit Tests (`make test-muse`)** | `22,793,613` assertions PASS (ASan + UBSan Clean) |
| **GPU Kernel Parity (`make test-muse-gpu`)** | RTX 3090 (`sm_86`) `10/10 PASS` |
| **A100 80GB Live Stress Test** | 32K concurrent disconnect immediately aborted `slot=0` (`pico:client_disconnect_cancels_total=1`), `AMPERE_DISCONNECT_STRESS_PASS` (`active_slots: 2 -> 0`, concurrent & follow-up requests passed); `systemctl stop` took `0.897s` |

### Release Assets (`SHA256SUMS.txt`)

| File | Size | SHA-256 |
| :--- | ---: | :--- |
| `pico-muse` | 11,715,256 B | `38597a2303cf8fd5c56529ddab3d10796448cb86137aff50c6f5f9d9c4a85856` |
| `pico-muse-ampere-next-v0.14.1-fix1-linux-x86_64.tar.gz` | 4,168,051 B | `3c114d691f74077ffe59a165c3527dba2bfa51bb71ccfd198502415b75262a64` |
| `SHA256SUMS.txt` | — | Checksums for all release binaries |
