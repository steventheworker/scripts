#!/bin/bash
# Qwen3.6-14B-A3B-FableVibes-Q6_K — 16GB M1 Air.
# REAP-pruned (256->90 experts) MoE from Qwen3.6-35B-A3B, ~3B active. Meant as the
# "when Ling-3.0-tiny fails" tier: fast, but documented to loop / drop tool calls,
# so a reasoning budget is set to stop runaway thinking. Escalate to Swift when it fails.
# KV is tiny (only 10 of 40 layers are full attention x 2 KV heads), so q8_0 KV is cheap.
# NOTE: -c 65536 + q8_0 KV OOMs the M1 Metal working set at -ngl 99 (Q6_K is ~1.15 GiB
# heavier than Swift's IQ3_XXS). 32768 fits comfortably and covers the 26k harness window.
nohup ~/proj/cpp/llama.cpp/build/bin/llama-server \
  --model ~/proj/cpp/llama.cpp/models/Qwen3.6-14B-A3B-FableVibes-Q6_K.gguf \
  --alias Qwen3.6-14B \
  --host 0.0.0.0 \
  --port 8001 \
  -ngl 99 \
  -fa on \
  -np 1 \
  -b 512 \
  -ub 512 \
  -c 32768 \
  -ctk q8_0 \
  -ctv q8_0 \
  -t 4 \
  --jinja \
  --temp 0.6 \
  --top-p 0.95 \
  --top-k 20 \
  --min-p 0.0 \
  --presence-penalty 0.0 \
  --repeat-penalty 1.05 \
  --reasoning-format deepseek \
  --reasoning-budget 8000 \
  --reasoning-budget-message "I've thought enough. Answering now with what I have." \
  > ~/llama-server.log 2>&1 &
