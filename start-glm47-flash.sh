#!/bin/bash
# GLM 4.7 Flash - RTX 5090 ONLY with 128k context
# Based on: https://unsloth.ai/docs/models/glm-4.7-flash

MODEL_PATH="$HOME/models/GLM-4.7-Flash-GGUF/GLM-4.7-Flash-UD-Q4_K_XL.gguf"
LLAMA_SERVER="$HOME/dev/ai/llama.cpp/build-5090/build/bin/llama-server"

# CRITICAL: Hide the 3090 - split-mode none is BROKEN for MoE
export CUDA_VISIBLE_DEVICES=0

exec "$LLAMA_SERVER" \
  --model "$MODEL_PATH" \
  --alias "glm-4.7-flash" \
  --host 0.0.0.0 \
  --port 52080 \
  --ctx-size 131072 \
  --jinja \
  --fit on \
  --seed 3407 \
  --temp 0.7 \
  --top-p 1.0 \
  --min-p 0.01 \
  --repeat-penalty 1.0
