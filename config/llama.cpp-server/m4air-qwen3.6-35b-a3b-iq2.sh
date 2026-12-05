#!/bin/bash
nohup ~/proj/cpp/llama.cpp/build/bin/llama-server \
  --model ~/proj/cpp/llama.cpp/models/Qwen3.6-35B-A3B-UD-IQ2_M.gguf \
  --alias Qwen3.6-35B-A3B-iq2 \
  --host 0.0.0.0 \
  --port 8001 \
  -ngl 99 \
  -fa on \
  -np 1 \
  -b 512 \
  -ub 512 \
  -c 39000 \
  -ctk q4_0 \
  -ctv q4_0 \
  -t 4 \
  --jinja \
  --temp 0.7 \
  --top-p 0.9 \
  --repeat-penalty 1.1 \
  --presence-penalty 1.0 \
  --reasoning off \
  --reasoning-budget 0 \
  > ~/llama-server.log 2>&1 &

