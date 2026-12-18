#!/bin/bash
# hf download hf://nokeepai/Inkling-2-Mini-Unbound-GGUF/Inkling-2-Mini-Unbound-v3.1-IQ2_M.gguf --local-dir /Volumes/Portable/models
# hf download hf://unsloth/Inkling-2-Mini-GGUF/mmproj-F16.gguf --local-dir /Volumes/Portable/models/mmproj
# Inkling-2-Mini-Unbound v3.1 (nokeep): abliterated base + Prime add-on, same arch as Inkling-2-Mini.
# v3.1 is the loop fix over v3; IQ2_M is the only Unbound quant that fits the 12.7 GiB budget.
# Sampling per the card: temp 0.6 for agents/coding tools (1.0 for chat), top-p 1.0,
# reasoning_effort 0.9 (high), thinking cap 4096 tokens. No DRY sampling.
# KV: only layers 5, 11, 17, 23 are full attention (~16 KiB/token f16), the rest use a
# 1024-token sliding window, so 32k context is cheap.
# Needs a llama.cpp build with inkling2_loop support and PR #32704 (shared loop KV slots).
nohup ~/proj/cpp/llama.cpp/build/bin/llama-server \
  --model /Volumes/Portable/models/Inkling-2-Mini-Unbound-v3.1-IQ2_M.gguf \
  --mmproj /Volumes/Portable/models/mmproj/mmproj-Inkling-2-Mini-F16.gguf \
  --alias inkling2-mini-unbound-iq2 \
  --host 0.0.0.0 \
  --port 8001 \
  -ngl 99 \
  -fa on \
  -np 1 \
  -b 512 \
  -ub 512 \
  -c 32768 \
  -t 4 \
  --load-mode mmap \
  --lazy-mode auto \
  --jinja \
  --reasoning-effort high \
  --reasoning-budget 4096 \
  --temp 0.6 \
  --top-p 1.0 \
  --top-k 0 \
  --min-p 0 \
  --repeat-penalty 1.0 \
  --presence-penalty 0.0 \
  -ctk q8_0 \
  -ctv q8_0 \
  > ~/llama-server.log 2>&1 &
