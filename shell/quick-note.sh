quick_note() {
    local timestamp="$(date '+%Y-%m-%d_%H-%M-%S')"
    local file_name=".vi/$(basename "$PWD")-${timestamp}.md"
    local containing_folder="$HOME/Documents"
    local file_path="$containing_folder/$file_name"
    cd $(printf '%q' "$containing_folder") && vi $(printf '%q' "$file_name")
}

