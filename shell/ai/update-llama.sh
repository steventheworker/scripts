pushd ~/proj/cpp/llama.cpp

# Update llama.cpp
git pull --ff-only

# Reconfigure with your original build settings
cmake -B build \
  -DCMAKE_BUILD_TYPE=Release \
  -DBUILD_SHARED_LIBS=OFF \
  -DGGML_METAL=ON

# Rebuild the server and its dependencies
cmake --build build --config Release --parallel 4 --target llama-server

popd