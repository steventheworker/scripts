#!/bin/bash
# hf download hf://ukisai/Swift-Qwen4-35B-A3B-GSQ-RCO-GGUF/Swift-Qwen4-35B-A3B-GSQ-RCO-IQ2_S-00001-of-00002.gguf --local-dir ~/proj/cpp/llama.cpp/models
# The Swift team explicitly recommends xhigh reasoning effort.
# The template rejects minimal, medium and max, so Pi sends these instead.
# pi-thinking-levels: minimal=low medium=high xhigh=xhigh
# pi-thinking-default: xhigh
nohup ~/proj/cpp/llama.cpp/build/bin/llama-server \
  --model ~/proj/cpp/llama.cpp/models/Swift-Qwen4-35B-A3B-GSQ-RCO-IQ2_S-00001-of-00002.gguf \
  --ple ~/proj/cpp/llama.cpp/models/engram/qwen4-engram-bf16.gguf \
  --alias qwen4-35b-a3b-swift-iq2-ngl1 \
  --host 0.0.0.0 \
  --port 8001 \
  -ngl 1 \
  -fa on \
  -np 1 \
  -b 512 \
  -c 64000 \
  -t 4 \
  --load-mode mmap \
  --lazy-mode auto \
  --jinja \
  --reasoning-effort xhigh \
  --temp 1.0 \
  --top-p 0.95 \
  --top-k 20 \
  --min-p 0 \
  --repeat-penalty 1.05 \
  --presence-penalty 0.0 \
  -ctk q4_0 \
  -ctv q4_0 \
  > ~/llama-server.log 2>&1 &
