# pico-muse-ampere-next (`sm_80` / `sm_86`)

Ampere (`sm_80` A100 80GB / `sm_86` RTX 3090 24GB) Three-Knife + **8-Slot Multi-Slot & Batched `DFlash-2`** branch for **Muse-Glimmer-1.5-30B-NVFP4** (`52L` Text + `5L DFlash-2` + `50L ViT-G/14` + `52L` dynamic orthogonal subspace projection).

## Key Optimizations

| Optimization Stage | Commit / Kernel | Key Mechanism & Benefit |
| :--- | :--- | :--- |
| **Knife 1 — Tree & Zero-Copy Sampling** | `06cae5a` (`k_topkp_sample_and_child_probs`) | `64-node` tree + `DraftEchoBigram` + GPU Reordered-CDF TopKP (`T=1.0` `120.57 tok/s` on RTX 3090, `3.05×`) |
| **Knife 2A — Layered Full-KV Compression** | `98077cc` (`--kv-dtype bf16\|q8_0\|q4_1`) | Quantizes 13 Full-Attn layers only while keeping 39 SWA-2048 BF16 (`Q8_0`: `4.45M` tok pool on A100 80GB; `Q4_1`: `4.06 GiB/1M` on RTX 3090) |
| **Knife 2B — On-Demand Vision Swap** | `75bcd14` (`--vision-on-demand`) | `0.00 MiB` idle VRAM (~`2.06 GiB` freed); streams `40 MiB/layer` when needed; `0 MiB` leak |
| **Knife 3 — SM-Aware Ampere GEMM** | `7682a28` + `2e20335` (`ampere_splitk_max_m=16`) | `v8_smem` `M<=64` + fused `Wgu`; setting `Split-K max M=16` eliminates A100 `B32` penalty (`59.1ms -> 42.7ms`, `-27.8%`) |
| **Multi-Slot & Batched `DFlash-2`** | `58162fa` + `08cfd6f` (`graph_df_batched_[B]`) | Per-slot `slots_[s].graph_df`, batched 5L `DFlash-2` (`B=2..8`), `MUSE_BATCH_TOK_BUDGET=64`, `M<=64` zero-writeback argmax, `<128` piggyback prefill |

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
