#!/bin/bash
# Qwen3.8-27B (Dirk = ISTA GSQ-RCO IQ3_XXS + Sharp template + MTP head) on the 16GB M1 Air.
#
# WHY THIS QUANT (measured 2026-09-24):
#   - M1 Metal working set = 11.84 GiB. IQ3_S (12.12 GB) is too big and OOMs on full
#     offload at any context -> CPU-only ~1.55 t/s (i-quant CPU decode is slow).
#   - IQ3_XXS (10.44 GB) FITS: -ngl 99 fully offloads at 64k -> ~3.6 t/s gen, ~23 t/s prompt.
#     Same speed as the 2-bit K-quant, better quality (3-bit GSQ-RCO).
#   - MTP is left off: it OOMs at 64k and gives ~0-6% on Apple Silicon anyway.
nohup ~/proj/cpp/llama.cpp/build/bin/llama-server \
  --model ~/proj/cpp/llama.cpp/models/Dirk-Qwen3.8-27B-GSQ-RCO-IQ3_XXS.gguf \
  --alias Dirk \
  --host 0.0.0.0 \
  --port 8001 \
  -ngl 99 \
  -fa on \
  -np 1 \
  -b 512 \
  -ub 512 \
  -c 65536 \
  -ctk q4_0 \
  -ctv q4_0 \
  -t 4 \
  --jinja \
  --temp 0.7 \
  --top-p 0.9 \
  --repeat-penalty 1.1 \
  --presence-penalty 1.0 \
  --reasoning-effort medium \
  --reasoning-format deepseek \
  > ~/llama-server.log 2>&1 &
