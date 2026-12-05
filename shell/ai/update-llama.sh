#!/usr/bin/env zsh
set -euo pipefail

cd "${LLAMA_CPP_DIR:-$HOME/proj/cpp/llama.cpp}"
git pull --ff-only

# Let llama.cpp choose platform defaults (Metal on macOS, not forced on Linux).
# Extra CMake options can be supplied, e.g. update-llama -DGGML_CUDA=ON.
cmake -S . -B build \
  -DCMAKE_BUILD_TYPE=Release \
  -DBUILD_SHARED_LIBS=OFF \
  "$@"
cmake --build build --config Release --parallel "${LLAMA_BUILD_JOBS:-4}" --target llama-server
