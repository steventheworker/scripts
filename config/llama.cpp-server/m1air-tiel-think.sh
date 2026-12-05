#!/bin/bash
nohup ~/proj/cpp/llama.cpp/build/bin/llama-server \
  --model ~/proj/cpp/llama.cpp/models/Tiel-Coder-35B-A3B-MTP-UD-IQ4_XS.gguf \
  --alias Tiel \
  --host 0.0.0.0 \
  --port 8001 \
  -ngl 2 \
  -fa on \
  -np 1 \
  -b 512 \
  -c 128000 \
  -ctk q4_0 \
  -ctv q4_0 \
  -t 4 \
  --jinja \
  --temp 0.7 \
  --top-p 0.9 \
  --repeat-penalty 1.1 \
  --presence-penalty 1.0 \
  > ~/llama-server.log 2>&1 &

