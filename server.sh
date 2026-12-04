#!/bin/bash
set -euo pipefail

# Llama server launcher
# All configurations are set in /root/.env or in the .env file in the same directory as this script.

# Load environment variables if .env exists
if [ -f "/root/.env" ]; then
    set -a
    source "/root/.env"
    set +a
elif [ -f "$(dirname "$0")/.env" ]; then
    set -a
    source "$(dirname "$0")/.env"
    set +a
fi

# 1. Kill any existing llama-server processes and free up ports 8080 and 7600
pkill -9 -t tty llama-server || true
lsof -ti :8080,7600 | xargs -r kill -9 2>/dev/null || true

LOGFILE=/root/logs/llama
mkdir -p "$LOGFILE"

# 2. Gracefully stop multilog so it flushes buffers and releases /root/logs/llama/lock
pkill -TERM -f "multilog.*$LOGFILE" 2>/dev/null || true

# 3. Wait up to 3 seconds for old processes and locks to exit
for i in {1..30}; do
  if ! pgrep -f "multilog.*$LOGFILE" >/dev/null && ! pgrep -f "llama-server" >/dev/null; then
    break
  fi
  sleep 0.1
done

# 4. Force-kill only if still stuck after 3 seconds
pkill -9 -f "multilog.*$LOGFILE" 2>/dev/null || true


export CUDA_VISIBLE_DEVICES="${LLAMA_GPU:-0}"
export LLAMA_ARG_PORT="${LLAMA_PORT:-7600}"
export LLAMA_ARG_HOST="${LLAMA_HOST:-0.0.0.0}"

#LLAMA_TEMP="${LLAMA_TEMP:-0.7}"
#LLAMA_TOP_P="${LLAMA_TOP_P:-0.80}"
#LLAMA_TOP_K="${LLAMA_TOP_K:-20}"
#LLAMA_MIN_P="${LLAMA_MIN_P:-0.0}"
#LLAMA_PRESENCE_PENALTY="${LLAMA_PRESENCE_PENALTY:-1.5}"
#LLAMA_REPEAT_PENALTY="${LLAMA_REPEAT_PENALTY:-1.0}"
#LLAMA_CTX_SIZE="${LLAMA_CTX_SIZE:-32768}"
#LLAMA_REASONING="${LLAMA_REASONING:-off}"

LLAMA_SERVER_BIN="/root/llama.cpp/build/bin/llama-server"
if [ ! -f "$LLAMA_SERVER_BIN" ]; then
    LLAMA_SERVER_BIN="/root/llama.cpp/llama-server"
fi

API_KEY_ARG=""
if [ -n "${LLAMA_KEY:-}" ]; then
    API_KEY_ARG="--api-key $LLAMA_KEY"
fi

#nohup sh -c '
"$LLAMA_SERVER_BIN" \
  -m /root/unsloth/Qwen4-35B-A3B-GGUF/UD-Q4_K_XL/Qwen4-35B-A3B-UD-Q4_K_XL-00001-of-00002.gguf \
  --mmproj /root/unsloth/Qwen4-35B-A3B-GGUF/mmproj-BF16.gguf \
  # --spec-type draft-mtp --spec-draft-n-max 2 \
  --load-mode mmap --lazy-mode on -ot per_layer_token_embd=CPU \
-ngl 999 \
  -c 131072 \
  -n 16384 \
  -np 1 \
  -b 2048 \
  -ub 2048 \
  -fa on \
  -ctk q8_0 \
  -ctv q8_0 \
  --spec-type draft-mtp \
  --spec-draft-n-max 2 \
  --spec-draft-p-min 0.8 \
  --lazy-mode off \
  -ot per_layer_token_embd=CPU \
  -t 8 \
  --timeout 300 \
  --temp 1.0 \
  --top-p 0.95 \
  --top-k 20 \
  --min-p 0.0 \
  --presence-penalty 0.0 \
  --repeat-penalty 1.0 \
  --reasoning auto \
  --reasoning-budget 512 \
  --reasoning-effort low \
  --chat-template-kwargs '{"reasoning_effort": "low"}' \
  --jinja \
  $API_KEY_ARG \
   2>&1 | multilog t s5000000 n3 "$LOGFILE" &
#' >/dev/null 2>&1 &

 #mkdir -p /root/logs/gost83 && gost -L tcp://:8384/:7600 2>&1 | multilog t s500000 n3 /root/logs/gost83 &

#echo "Server started. Checking log for GPU offload:"
#sleep 2
#grep -E "CUDA|offload|vram" server.log || tail -n 25 server.log
