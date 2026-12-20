#!/bin/bash
# hf download hf://unsloth/Qwen3.8-27B-GGUF/Qwen3.8-27B-UD-IQ3_XXS.gguf --local-dir ~/proj/cpp/llama.cpp/models
# hf download hf://unsloth/Qwen3.8-27B-GGUF/mmproj-F16.gguf --local-dir ~/proj/cpp/llama.cpp/models
# Qwen3.8-27B: 27B dense, 48 linear-attn + 16 full-attn layers. No per-layer n-gram table, so no --ple.
# KV is 64 KiB/token f16 (4 KV heads x 256 dim on 16 full-attn layers), q4_0 makes 30k ctx ~0.5 GiB.
# Template accepts reasoning_effort xhigh/medium/low only (high raises).
# pi-thinking-levels: minimal=low medium=medium high=xhigh xhigh=xhigh
nohup ~/proj/cpp/llama.cpp/build/bin/llama-server \
  --model ~/proj/cpp/llama.cpp/models/Qwen3.8-27B-UD-IQ3_XXS.gguf \
  --mmproj ~/proj/cpp/llama.cpp/models/mmproj-F16.gguf \
  --alias qwen3.8-27b-iq3 \
  --host 0.0.0.0 \
  --port 8001 \
  -ngl 99 \
  -fa on \
  -np 1 \
  -b 512 \
  -c 30000 \
  -t 4 \
  --load-mode mmap \
  --lazy-mode auto \
  --jinja \
  --reasoning-effort xhigh \
  --temp 1.0 \
  --top-p 0.95 \
  --top-k 20 \
  --min-p 0 \
  --repeat-penalty 1.0 \
  --presence-penalty 0.0 \
  -ctk q4_0 \
  -ctv q4_0 \
  > ~/llama-server.log 2>&1 &
