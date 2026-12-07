#!/bin/bash

nohup ~/proj/cpp/llama.cpp/build/bin/llama-server \
  --model ~/proj/cpp/llama.cpp/models/UD-IQ4_XS/Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf \
  --alias Qwen4-35b-a3b-iq4 \
  --host 0.0.0.0 \
  --port 8001 \
  -ngl 1 \
  -fa on \
  -np 1 \
  -b 512 \
  -c 4000 \
  -t 4 \
  --load-mode mmap \
  --lazy-mode auto \
  --jinja \
  --temp 1.0 \
  --top-p 0.95 \
  --top-k 20 \
  --min-p 0 \
  --repeat-penalty 1.0 \
  --presence-penalty 0.0 \
  > ~/llama-server.log 2>&1 &
