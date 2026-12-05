#!/bin/bash
nohup ~/proj/cpp/llama.cpp/build/bin/llama-server \
  --model ~/proj/cpp/llama.cpp/models/Qwen3.6-27B-Q3_K_S.gguf \
  --alias Qwen3.6-27B-think \
  --host 0.0.0.0 \
  --port 8001 \
  -ngl 1 \
  -fa on \
  -n 1 \
  -np 1 \
  -b 128 \
  -ub 128 \
  -c 90000 \
  -ctk q4_0 \
  -ctv q4_0 \
  -t 4 \
  --jinja \
  --temp 0.7 \
  --top-p 0.9 \
  --repeat-penalty 1.1 \
  --presence-penalty 1.0 \
  --chat-template-kwargs '{"enable_thinking": false}' \
  > ~/llama-server.log 2>&1 &

