#!/usr/bin/env bash
set -euo pipefail

# Ampere (sm_80 A100 80GB / sm_86 RTX 3090 24GB) launcher for pico-muse-ampere-next v0.14.1-ampere-next-fix1
BASE_DIR="${MUSE_BASE_DIR:-$(cd "$(dirname "$0")" && pwd)}"
BIN="${MUSE_BIN:-$BASE_DIR/build/pico-muse}"
if [[ ! -x "$BIN" && -x "$BASE_DIR/bin/pico-muse" ]]; then
  BIN="$BASE_DIR/bin/pico-muse"
fi

MODEL_DIR="${MUSE_MODEL_DIR:-/data/models/Muse-Glimmer-1.5-30B-NVFP4}"
DFLASH_DIR="${MUSE_DFLASH_DIR:-/data/models/Muse-Glimmer-1.5-30B-NVFP4-assistant}"
SUBSPACE_PATH="${MUSE_SUBSPACE_PATH:-/data/models/abliteration_edit.safetensors}"

HOST="${MUSE_HOST:-0.0.0.0}"
PORT="${MUSE_PORT:-8080}"
ALIAS="${MUSE_ALIAS:-muse-glimmer-1.5-30b}"
WEB_DIR="${MUSE_WEB_DIR:-$BASE_DIR/web}"
MAX_CTX="${MUSE_MAX_CONTEXT:-1048576}"
MAX_SLOTS="${MUSE_MAX_SLOTS:-1}"
KV_DTYPE="${MUSE_KV_DTYPE:-q4_1}"
EFFORT="${MUSE_DEFAULT_EFFORT:-low}"
VISION_ON_DEMAND="${MUSE_VISION_ON_DEMAND:-1}"

export CUDA_DEVICE_ORDER="${CUDA_DEVICE_ORDER:-PCI_BUS_ID}"
export MUSE_PRECACHE_MLP="${MUSE_PRECACHE_MLP:--1}"

EXTRA_ARGS=(--effort "$EFFORT" --kv-dtype "$KV_DTYPE" --web-dir "$WEB_DIR")
if [[ "$VISION_ON_DEMAND" == "1" ]]; then
  EXTRA_ARGS+=(--vision-on-demand)
fi
if [[ -f "$SUBSPACE_PATH" ]]; then
  EXTRA_ARGS+=(--subspace "$SUBSPACE_PATH" --subspace-alpha "${MUSE_SUBSPACE_ALPHA:-1.0}")
fi
if [[ -n "${PICO_API_KEY_FILE:-}" ]]; then
  EXTRA_ARGS+=(--api-key-file "$PICO_API_KEY_FILE")
elif [[ -n "${PICO_API_KEY:-}" ]]; then
  EXTRA_ARGS+=(--api-key "$PICO_API_KEY")
fi
if [[ -n "${PICO_CORS_ORIGIN:-}" ]]; then
  EXTRA_ARGS+=(--cors-origin "$PICO_CORS_ORIGIN")
fi
if [[ -n "${PICO_EXTRA_ARGS:-}" ]]; then
  # shellcheck disable=SC2206
  EXTRA_ARGS+=(${PICO_EXTRA_ARGS})
fi

exec "$BIN" \
  --model "$MODEL_DIR" \
  --dflash2 "$DFLASH_DIR" \
  --max-slots "$MAX_SLOTS" \
  --max-context "$MAX_CTX" \
  --host "$HOST" \
  --port "$PORT" \
  --alias "$ALIAS" \
  --serve-http \
  "${EXTRA_ARGS[@]}"
