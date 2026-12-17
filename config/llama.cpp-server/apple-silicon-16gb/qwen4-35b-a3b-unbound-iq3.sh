#!/bin/bash
# Qwen4-35B-A3B-Unbound v1.3 (nokeep labs) RCO-IQ3_XXS + stock PLE — 16GB M1, headless daemon.
# https://huggingface.co/nokeepai/Qwen4-35B-A3B-Unbound-GGUF  (Apache-2.0 + NOTICE attribution
# for hosted use: "Qwen4-35B-A3B-Unbound by nokeep" — local use needs no credit.)
#
# WHY THIS QUANT (measured 2026-12-12 on this box, solo, -c 32768, q8_0 KV):
#   per_layer_token_embd is a fixed 11.52 GB IQ4_NL blob in EVERY Qwen4 quant, IQ1_S through
#   BF16 — that is the smallest PLE that exists, so it is the floor and nothing smaller helps.
#   16 GB RAM = 11.5 GB of PLE traffic per layer + what is left for expert weights, which means
#   decode is bound by SSD streaming of the active set, NOT by total file size. Measured:
#       Swift GSQ-RCO-IQ2_S   24.55 GB ->  8.8 t/s warm
#       Unbound RCO-IQ3_XXS   27.06 GB -> 12.4 t/s warm   <-- a full extra bit, still faster
#   So 3-bit is free here; 4-bit (Q4_K_M 34.7 GB / IQ4_XS 30.0 GB) leaves no headroom for the
#   active experts and is not worth it. Quality claims are nokeep's own (unboundBench 78.9%,
#   0.2% refused, RP-Bench R4 4.19, BFCL 94.0); we only verified behaviour + speed locally.
#
# WHY -ngl 99 -ncmoe 16 (warm decode, identical prompt, default 10.66 GB wired limit):
#       -ngl 1                     9.05 t/s    (this is what the qwen4-*-iq*.sh scripts use)
#       -ngl 99 --cpu-moe          7.47
#       -ngl 99 -ncmoe 30          9.29
#       -ngl 99 -ncmoe 24          9.57
#       -ngl 99 -ncmoe 20         10.44
#       -ngl 99 -ncmoe 16         12.36  <-- this script (prompt ~20 t/s)
#       -ngl 99 -ncmoe 14         11.64
#       -ngl 99 -ncmoe 12          5.84    cliff — experts start thrashing the wired budget
#       -ngl 99 -ncmoe 6           will not load
#   iogpu.wired_limit_mb=12288 buys headroom over the default; 16 still fits under the DEFAULT
#   limit, so this stays safe if the sysctl is missed after a reboot. -ot per_layer_token_embd=CPU
#   is mandatory: the 11.5 GB PLE must never be buffered into the Metal/wired budget.
#   Caveat: -ngl 99 needs a usable Metal device. Verified logged-in; for a logged-out
#   LaunchDaemon fall back to `-ngl 1` (same flags otherwise) at ~9.05 t/s.
#
# Shard 00002 of every Qwen4 quant is PLE-only (one IQ4_NL tensor, byte-identical to stock), so
# we point --ple at the shared lossless BF16 table in models/engram/ instead of keeping a copy
# per quant. Drop --ple to fall back to the quant's own 00002 shard.
# 00001 sha256 e28d9e7c… verified against the repo MANIFEST.tsv.
#
# Thinking: reasoning_effort=high for REA-style work; --reasoning-budget stops the documented
# "thinks to the token cap and returns empty content" failure. Budget is wall-clock, not
# vanity: at ~12 t/s, 6000 tokens is ~8 minutes. Drop both for chat (low + 5000).
# Sampling per model card; never raise repeat-penalty above 1.05 (loop hygiene is in the weights).
nohup ~/proj/cpp/llama.cpp/build/bin/llama-server \
  --model ~/proj/cpp/llama.cpp/models/Unbound-RCO-IQ3_XXS/RCO-IQ3_XXS/Qwen4-35B-A3B-Unbound-RCO-IQ3_XXS-00001-of-00002.gguf \
  --ple ~/proj/cpp/llama.cpp/models/engram/qwen4-engram-bf16.gguf \
  --alias qwen4-35b-a3b-unbound-iq3 \
  --host 0.0.0.0 \
  --port 8001 \
  -ngl 99 \
  -ncmoe 16 \
  -ot per_layer_token_embd=CPU \
  -fa on \
  -np 1 \
  -b 512 \
  -ub 512 \
  -c 32768 \
  -ctk q8_0 \
  -ctv q8_0 \
  -t 4 \
  --jinja \
  --reasoning-effort high \
  --reasoning-budget 6000 \
  --temp 0.7 \
  --top-p 0.95 \
  --top-k 20 \
  --min-p 0.05 \
  --repeat-penalty 1.05 \
  --presence-penalty 0.0 \
  > ~/llama-server.log 2>&1 &
# Vision is available but costs ~0.9 GB of wired/RAM and runs the tower on CPU here — enable
# only for screenshot work (UI/Electron targets in REA):
#   --mmproj ~/proj/cpp/llama.cpp/models/Unbound-RCO-IQ3_XXS/mmproj-Q8_0.gguf \
