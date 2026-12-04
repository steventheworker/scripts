# On macOS, ps does not support lstart with -o. Use pgrep -fo to grab the oldest matching llama pid
kill $(pgrep -fo '[l]lama-server')
