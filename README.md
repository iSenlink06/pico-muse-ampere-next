# pico-muse-ampere-next (`sm_80` / `sm_86`)

> ⚠️ **A100 80GB / RTX 3090 24GB 部署硬性护栏（任何手动或 AI 部署前必读）**
> 1. **A100 80GB（`sm_80`）**：推荐 `--kv-dtype q8_0 --vision-on-demand`（`MUSE_PRECACHE_MLP=-1`）+ `--max-slots 2..8`（`2` 槽 `158.07 tok/s` / `4` 槽 `182.65 tok/s` / `8` 槽 `247.41 tok/s`）。多卡主机务必用 `CUDA_DEVICE_ORDER=PCI_BUS_ID` + `CUDA_VISIBLE_DEVICES` 隔离，避免跨卡争抢。
> 2. **RTX 3090 24GB（`sm_86`）**：**必须** `--kv-dtype q4_1 --vision-on-demand --max-slots 1`，否则 `24 GB` 显存不足以挂载 `1M` 上下文（`q8_0` 在 3090 上会 OOM）。`1M Q4_1` 实测 `174.68 tok/s`（`json_greedy`），`1K~64K` Needle `100% HIT`。
> 3. **显存红线**：A100 80GB 满载 `8×1M Q8_0` 实占 `77.37 / 79.28 GiB`（余 `~1.9 GiB`），禁止再叠加其他大显存进程；3090 24GB 满载 `1M Q4_1` 实占 `~22.6 GiB`（余 `~1.4 GiB`），同样禁止叠加。
> 4. **散热与稳定性排查**：持续 8 路并发解码 GPU 计算/功耗很高，确认机箱风扇与散热档充足；若遇 CUDA Graph 卡死，设 `MUSE_CUDA_GRAPH=0` 并检查 `dmesg -T | grep -iE "oom|xid|nvgpu"`。

> ⚠️ **A100 80GB / RTX 3090 24GB Deployment Hard Guardrails (MUST READ before any manual or AI deployment)**
> 1. **A100 80GB (`sm_80`)**: recommended `--kv-dtype q8_0 --vision-on-demand` (`MUSE_PRECACHE_MLP=-1`) + `--max-slots 2..8` (`2` slots `158.07 tok/s` / `4` slots `182.65 tok/s` / `8` slots `247.41 tok/s`). On multi-GPU hosts, always isolate with `CUDA_DEVICE_ORDER=PCI_BUS_ID` + `CUDA_VISIBLE_DEVICES` to avoid cross-GPU contention.
> 2. **RTX 3090 24GB (`sm_86`)**: **must** use `--kv-dtype q4_1 --vision-on-demand --max-slots 1`, otherwise `24 GB` VRAM is insufficient to mount `1M` context (`q8_0` will OOM on 3090). `1M Q4_1` measured `174.68 tok/s` (`json_greedy`), `1K~64K` Needle `100% HIT`.
> 3. **VRAM red lines**: A100 80GB fully loaded `8×1M Q8_0` uses `77.37 / 79.28 GiB` (`~1.9 GiB` free) — do not stack other large-VRAM processes; RTX 3090 24GB fully loaded `1M Q4_1` uses `~22.6 GiB` (`~1.4 GiB` free) — same restriction.
> 4. **Cooling & stability diagnostics**: sustained 8-slot concurrent decoding runs high GPU compute/power; ensure chassis fans / cooling profile are adequate. If CUDA Graph hangs occur, set `MUSE_CUDA_GRAPH=0` and inspect `dmesg -T | grep -iE "oom|xid|nvgpu"`.

Ampere (`sm_80` A100 80GB / `sm_86` RTX 3090 24GB) Three-Knife + **8-Slot Multi-Slot & Batched `DFlash-2`** branch for **Muse-Glimmer-1.5-30B-NVFP4** (`52L` Text + `5L DFlash-2` + `50L ViT-G/14` + `52L` dynamic orthogonal subspace projection).

## v0.14.1-ampere-next-fix1 (2026-12-29) — Disconnect Deadlock & 99% CPU Spin Hotfix

Ports the client-disconnect prefill cancellation, `99.9%` CPU spin guard, single-slot prefill chunk uncap, and graceful `SIGTERM` shutdown fixes from `pico-muse-thor-next` to the Ampere engine.

| Area | Fix |
| :--- | :--- |
| **Prefill Disconnect Cancellation** | Lock-free `SchedReq::cancel_flag` + `admit_request(..., is_cancelled)`; `step_scheduler()` checks `cancel_flag` before every prefill chunk; `PICO_SLOT_IDLE_TIMEOUT_S` (default `120`s) + `PICO_SLOT_MAX_SECONDS` (default `900`s) watchdogs |
| **Piggyback Failure & Zero-Progress Spin Guard** | `finish_slot(s, "error", false)` on piggyback `ensure_writable` failure; `tok_ids.empty()` exit guard; `forward_target(..., slot_idx)` parameterized (CUDA graphs scoped to `slot_idx == 0`), restoring full `prefill_chunk_=4096` for single active `slot != 0` requests |
| **Graceful Shutdown Drain** | `MuseEngine::abort_all_slots` + `MuseHttpScheduler::shutdown()` / `run_loop()` queue drain (`pending_` / `nll_q_`) + `!g_stop` check in `drain_sched_req` — `systemctl stop` now `0.897s` on A100, no `SIGKILL` |
| **WebUI Chat Tab Default Limit** | Default `maxTokens` in `web/chat.js` raised `4096` → `8192` |

Verification: `[0-spill] PASS (0 local spills across 364 kernels)` · `make test-muse` `22,793,613` assertions PASS (ASan+UBSan clean) · `make test-muse-gpu` RTX 3090 `sm_86` `10/10 PASS` · 32K concurrent disconnect stress `AMPERE_DISCONNECT_STRESS_PASS` (`active_slots: 2 -> 0`, `pico:client_disconnect_cancels_total=1`) · `systemctl stop` `0.897s`.

GPU Tier Checklist:

| GPU Tier | Mandatory Flags | Recommended `--max-slots` | KV Pool Capacity | Verified Throughput |
| :--- | :--- | :---: | :---: | :--- |
| **A100 80GB (`sm_80`)** | `--kv-dtype q8_0 --vision-on-demand` (`MUSE_PRECACHE_MLP=-1`) | **`2` ~ `4`** (burst **`8`**) | `4.69M` tok (`2` slots) / `4.45M` (`8` slots) | `C=2` **`158.07`** · `C=4` **`182.65`** · `C=8` **`247.41 tok/s`** |
| **RTX 3090 24GB (`sm_86`)** | `--kv-dtype q4_1 --vision-on-demand` | **`1`** | `0.90M` tok (`13,995` pages) | `174.68 tok/s` (`json_greedy`), `T=1.0` `120.57 tok/s` |

## Key Optimizations

| Optimization Stage | Commit / Kernel | Key Mechanism & Benefit |
| :--- | :--- | :--- |
| **Knife 1 — Tree & Zero-Copy Sampling** | `06cae5a` (`k_topkp_sample_and_child_probs`) | `64-node` tree + `DraftEchoBigram` + GPU Reordered-CDF TopKP (`T=1.0` `120.57 tok/s` on RTX 3090, `3.05×`) |
| **Knife 2A — Layered Full-KV Compression** | `98077cc` (`--kv-dtype bf16\|q8_0\|q4_1`) | Quantizes 13 Full-Attn layers only while keeping 39 SWA-2048 BF16 (`Q8_0`: `4.45M` tok pool on A100 80GB; `Q4_1`: `4.06 GiB/1M` on RTX 3090) |
| **Knife 2B — On-Demand Vision Swap** | `75bcd14` (`--vision-on-demand`) | `0.00 MiB` idle VRAM (~`2.06 GiB` freed); streams `40 MiB/layer` when needed; `0 MiB` leak |
| **Knife 3 — SM-Aware Ampere GEMM** | `7682a28` + `2e20335` (`ampere_splitk_max_m=16`) | `v8_smem` `M<=64` + fused `Wgu`; setting `Split-K max M=16` eliminates A100 `B32` penalty (`59.1ms -> 42.7ms`, `-27.8%`) |
| **Multi-Slot & Batched `DFlash-2`** | `58162fa` + `08cfd6f` (`graph_df_batched_[B]`) | Per-slot `slots_[s].graph_df`, batched 5L `DFlash-2` (`B=2..8`), `MUSE_BATCH_TOK_BUDGET=64`, `M<=64` zero-writeback argmax, `<128` piggyback prefill |
| **Built-in Web Console** | `web/` (chat / bench / monitor / logs / api-hub, i18n zh/en/es/ru) served via `--web-dir` | Zero-dependency browser UI for chat, benchmark, VRAM/KV monitoring |

## Verified A100 80GB (`sm_80`) Multi-Slot Benchmarks (`8 × 1M ctx Q8_0 + --vision-on-demand`)

- Pool Capacity: **`69,520` pages (`4.45M` shared tokens, `29` tips)**, `weights=38.40 GiB`, `KV+Pool=35.90 GiB`, `vram_used=77.37 / 79.28 GiB`.

| Concurrency / Mode | `v0.12.0-opt` Baseline (`4×1M BF16`) | **`v0.12.2-ampere-next` (`8×1M Q8_0`)** | Fast Slot Peak | Speedup vs Baseline |
| :--- | :---: | :---: | :---: | :---: |
| `C=1` (`T=0.0`) | `202.41 tok/s` | **`212.56 tok/s`** | `212.96 tok/s` | `+5.0%` |
| `C=2` (`T=0.0`) | `134.12 tok/s` | **`157.44 tok/s`** | `188.85 tok/s` | **`+17.4%`** |
| `C=4` (`T=0.0`) | `134.02 tok/s` | **`182.65 tok/s`** | `127.80 tok/s` | **`+36.3%`** |
| `C=6` (`T=0.0`) | — | **`217.61 tok/s`** | `71.93 tok/s` | — |
| **`C=8` (`T=0.0`)** | — | **`247.41 tok/s`** | `56.84 tok/s` | **`4.74×` vs bare decode (`52.19`)** |
| **`C=8` (`T=0.7`)** | — | **`212.80 tok/s`** | `33.77 tok/s` | `4.08×` vs bare decode |

## Verified RTX 3090 24GB (`sm_86`) Benchmarks

| Workload / Gate | Configuration | Measured Result | Notes |
| :--- | :--- | :---: | :--- |
| **Compile & Kernel Gates** | `make test-muse` / `make test-muse-gpu` / `cuobjdump` | **22,793,609 PASS / 10/10 PASS / 0-spill** | ASan+UBSan clean; `0` spills across `366` kernels; Test `[10]` Batched `DFlash-2` `0.000000` error |
| **`1M ctx Q4_1 + --vision-on-demand`** | `13,995` pages (`0.90M` tok KV pool) | **`174.68 tok/s`** (`json_greedy`) | `1K~64K` Needle **100% HIT** (`55K` input `133.97 tok/s`) |
| **`T=1.0` Random Sampling (Dijkstra)** | `64-node` tree + GPU Reordered-CDF TopKP | **`120.57 tok/s`** | **`3.05×`** speedup |
| **HTTP Vision End-to-End** | `--vision-on-demand` | **`227.18 tok/s`** (3090) / **`Red` PASS** (A100) | **`0 MiB` leak** after request |

### 11,843-Token NLL / PPL Verification (`POST /v1/nll`)

| Full-Attention KV Dtype | Evaluated Tokens | Mean NLL / PPL | Delta vs `BF16` |
| :--- | :---: | :---: | :---: |
| `BF16` (Baseline) | `11,843` | `2.45457` | `0.00000` |
| `Q8_0` | `11,843` | `2.45200` | `-0.00257` (zero degradation) |
| `Q4_1` | `11,843` | `2.45328` | `-0.00129` (zero degradation) |

## Build

```bash
make -j$(nproc) muse
make test-muse
make test-muse-gpu
```

## Run

```bash
# A100 80GB (8x1M Q8_0 + --vision-on-demand):
MUSE_MAX_SLOTS=8 MUSE_KV_DTYPE=q8_0 MUSE_VISION_ON_DEMAND=1 MUSE_MAX_CONTEXT=1048576 ./serve-muse-ampere-next.sh

# RTX 3090 24GB (1M Q4_1 + --vision-on-demand):
MUSE_MAX_SLOTS=1 MUSE_KV_DTYPE=q4_1 MUSE_VISION_ON_DEMAND=1 MUSE_MAX_CONTEXT=1048576 ./serve-muse-ampere-next.sh
```

## Release Assets

Prebuilt binaries for this tag are attached to the [v0.14.1-ampere-next-fix1 Release](https://github.com/iSenlink06/pico-muse-ampere-next/releases/tag/v0.14.1-ampere-next-fix1):

| File | SHA-256 |
| :--- | :--- |
| `pico-muse` (`sm_80`/`sm_86`, `x86_64`) | `38597a2303cf8fd5c56529ddab3d10796448cb86137aff50c6f5f9d9c4a85856` |
| `pico-muse-ampere-next-v0.14.1-fix1-linux-x86_64.tar.gz` | `3c114d691f74077ffe59a165c3527dba2bfa51bb71ccfd198502415b75262a64` |

## 致谢 / Acknowledgements



本项目结合了多位网友与开源项目的方案，在此致谢（排名不分先后）：



- [tu95/pico-thor](https://github.com/tu95/pico-thor) — 纯 CUDA C++20/PTX 零框架推理引擎，本仓 muse 引擎基线（MIT）。

- [meta-models](https://huggingface.co/meta-models) — Muse-Glimmer-1.5-30B-NVFP4 主模型与 assistant DFlash-2 草稿模型权重。

- [dari-ai](https://huggingface.co/dari-ai) / [incoai/splash](https://github.com/incoai/splash) — DFlash-2 草稿器与 suffix-automaton 查表先验（Apache-2.0）。

- [jesdga95/basalt](https://github.com/jesdga95/basalt) 与 [MiaAI-Lab/sparkDash](https://github.com/MiaAI-Lab/sparkDash) — 内置 Web 控制台改造并启发（MIT）。

- [yhirose/cpp-httplib](https://github.com/yhirose/cpp-httplib)、[nlohmann/json](https://github.com/nlohmann/json)、[nothings/stb](https://github.com/nothings/stb) — 第三方库（MIT / Public Domain）。



网友免费分享，值得我们支持——如果这些方案帮到了你，欢迎给上游仓库点个 Star。