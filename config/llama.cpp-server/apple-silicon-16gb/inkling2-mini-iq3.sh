#!/bin/bash
# hf download hf://unsloth/Inkling-2-Mini-GGUF/Inkling-2-Mini-UD-IQ3_XXS.gguf --local-dir /Volumes/Portable/models
# hf download hf://unsloth/Inkling-2-Mini-GGUF/mmproj-F16.gguf --local-dir /Volumes/Portable/models/mmproj
# Inkling-2-Mini: 26.4B MoE (5.4B active), 24 layers with a looped core (6-17 run 3 times).
# 20 layers use a 1024-token sliding window and only layers 5, 11, 17, 23 are full attention,
# so KV is ~16 KiB/token f16 (q8_0 ~8 KiB/token) plus a fixed ~80 MiB for the window layers.
# Sampling per the model card: temp 1.0, top-p 1.0, top-k 0, min-p 0.
# The template takes reasoning_effort as none/minimal/low/medium/high/xhigh/max, so every
# Pi thinking level passes through; high (0.9) is the model default.
# Both cards recommend a thinking cap: --reasoning-budget 4096 is the tested value.
# Needs a llama.cpp build with inkling2_loop support and PR #32704 (shared loop KV slots).
# mmproj is the F16 vision tower shared with the Unbound build (one projector, not two).
nohup ~/proj/cpp/llama.cpp/build/bin/llama-server \
  --model /Volumes/Portable/models/Inkling-2-Mini-UD-IQ3_XXS.gguf \
  --mmproj /Volumes/Portable/models/mmproj/mmproj-Inkling-2-Mini-F16.gguf \
  --alias inkling2-mini-iq3 \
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
  --temp 1.0 \
  --top-p 1.0 \
  --top-k 0 \
  --min-p 0 \
  --repeat-penalty 1.0 \
  --presence-penalty 0.0 \
  -ctk q8_0 \
  -ctv q8_0 \
  > ~/llama-server.log 2>&1 &
