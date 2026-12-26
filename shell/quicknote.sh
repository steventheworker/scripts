quicknote() {
    local timestamp="$(date '+%Y-%m-%d_%H-%M-%S')"
    local file_name="$(basename "$PWD")-${timestamp}.md"
    local containing_folder="$HOME/Documents/.vi"
    local file_path="$containing_folder/$file_name"
    cd $(printf '%q' "$containing_folder") && vi $(printf '%q' "$file_name")
}

alias quicknote-prepend="~/scripts/py/quicknote-prepend.py"
alias qa="quicknote-prepend" # quicknote (add)
