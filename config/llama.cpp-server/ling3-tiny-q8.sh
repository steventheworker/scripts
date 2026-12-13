#!/bin/bash
# hf download hf://bloomer010/Ling-3.0-tiny-GGUF/Ling-3.0-tiny-Q8_K_XL.gguf --local-dir ~/proj/cpp/llama.cpp/models
nohup ~/proj/cpp/llama.cpp/build/bin/llama-server \
  --model ~/proj/cpp/llama.cpp/models/Ling-3.0-tiny-Q8_K_XL.gguf \
  --alias ling3-tiny-q8 \
  --host 0.0.0.0 \
  --port 8001 \
  -ngl 99 \
  -fa on \
  -np 1 \
  -b 512 \
  -ub 512 \
  -c 65536 \
  -t 4 \
  -tb 4 \
  -ctk q8_0 \
  -ctv q8_0 \
  --cache-ram 16384 \
  --spec-type ngram-mod \
  --spec-ngram-mod-n-match 24 \
  --spec-ngram-mod-n-min 48 \
  --spec-ngram-mod-n-max 64 \
  --jinja \
  --temp 0.5 \
  --top-p 0.9 \
  --repeat-penalty 1.05 \
  --presence-penalty 0.0 \
  --reasoning-budget 8000 \
  --reasoning-budget-message "I've thought enough. Answering now with what I have." \
  > ~/llama-server.log 2>&1 &
