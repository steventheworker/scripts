#!/bin/bash
# Swift 1.5 Qwen3.8-27B (RL-trained to cut overthinking) GSQ-RCO IQ3_XXS — 16GB M1 Air.
# Same size class as Dirk's IQ3_XXS, so -ngl 99 full-offloads at 64k (~3.6 t/s),
# but Swift uses ~58% fewer thinking tokens => faster time-to-answer.
# Sampling per the Swift model card (temp 1.0, no penalties). No MTP (OOMs at 64k, ~0 gain on Mac).
nohup ~/proj/cpp/llama.cpp/build/bin/llama-server \
  --model ~/proj/cpp/llama.cpp/models/Swift-1.5-Qwen3.8-27B-GSQ-RCO-IQ3_XXS.gguf \
  --alias Swift \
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
  --chat-template-file ~/swift-chat-template.jinja \
  --temp 1.0 \
  --top-p 0.95 \
  --top-k 20 \
  --min-p 0.0 \
  --presence-penalty 0.0 \
  --repeat-penalty 1.0 \
  --reasoning-format deepseek \
  > ~/llama-server.log 2>&1 &
