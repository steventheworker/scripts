## On macOS, ps does not support lstart with -o. Use pgrep -fo to grab the oldest matching llama pid
#kill $(pgrep -fo '[l]lama-server')

    if pgrep -f "llama-server" > /dev/null; then
        echo "⏳ Stopping active llama-server instances..."
        pkill -f "llama-server"
        sleep 1.5
        if pgrep -f "llama-server" > /dev/null; then
            pkill -9 -f "llama-server"
        fi
        echo "✅ Previous llama-server stopped."
    else
        echo "ℹ️ No active llama-server found running."
    fi
