# Resolve this checkout rather than assuming it lives at ~/scripts.
typeset -g _AI_SHELL_DIR="${${(%):-%x}:A:h}"
alias reclaimRAM="${(q)_AI_SHELL_DIR:h}/macos/reclaimRAM"
alias undo-reclaimRAM="${(q)_AI_SHELL_DIR:h}/macos/undo-reclaimRAM"
alias kill-llama="zsh ${(q)_AI_SHELL_DIR}/kill-llama.sh"
alias update-llama="${(q)_AI_SHELL_DIR}/update-llama.sh"
alias llama-model="${(q)_AI_SHELL_DIR}/llama-model"
alias ai-model="${(q)_AI_SHELL_DIR}/ai-model"
alias "/model"="${(q)_AI_SHELL_DIR}/ai-model"
alias sync-models="ai-model sync-models"
alias models="vi ~/scripts/config/llama.cpp-server"

for _ai_source in a.sh pi-wrapper.sh goto.sh gotomodel.sh sgptr.sh qc.sh qrm.sh qls.sh; do
  [[ -f "$_AI_SHELL_DIR/$_ai_source" ]] && source "$_AI_SHELL_DIR/$_ai_source"
done
unset _ai_source

alias sgpt-model="~/.config/shell_gpt/sgpt-model.sh"
alias sgptr-model="sgpt-model"
alias qmodel="sgpt-model"
alias q="sgpt"
alias ql="qls"
alias qcat="q --show-chat"
