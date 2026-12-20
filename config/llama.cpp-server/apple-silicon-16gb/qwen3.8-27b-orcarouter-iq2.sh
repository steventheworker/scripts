#!/bin/bash
# hf download hf://bartowski/orcarouter_Qwen3.8-27B-Uncensored-GGUF/orcarouter_Qwen3.8-27B-Uncensored-IQ2_M.gguf --local-dir ~/proj/cpp/llama.cpp/models
# hf download hf://bartowski/orcarouter_Qwen3.8-27B-Uncensored-GGUF/mmproj-orcarouter_Qwen3.8-27B-Uncensored-f16.gguf --local-dir ~/proj/cpp/llama.cpp/models
# OrcaRouter Qwen3.8-27B-Uncensored: abliterated base, same arch as Qwen3.8-27B, so no --ple.
# Vision tower is byte-identical to base, so its mmproj works with the clean quants too.
# pi-thinking-levels: minimal=low medium=medium high=xhigh xhigh=xhigh
nohup ~/proj/cpp/llama.cpp/build/bin/llama-server \
  --model ~/proj/cpp/llama.cpp/models/orcarouter_Qwen3.8-27B-Uncensored-IQ2_M.gguf \
  --mmproj ~/proj/cpp/llama.cpp/models/mmproj-orcarouter_Qwen3.8-27B-Uncensored-f16.gguf \
  --alias qwen3.8-27b-orcarouter-iq2 \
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
