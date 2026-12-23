# value can be sgpt or llm
DEFAULT_LLM_QUERY_CLI="${DEFAULT_LLM_QUERY_CLI:-llm}"
export DEFAULT_LLM_QUERY_CLI

function q() {
  "${DEFAULT_LLM_QUERY_CLI}" "$@"
}
function qr() {
  "${DEFAULT_LLM_QUERY_CLI}m"
}
alias ql="qls"
function qcat() {
  case "${DEFAULT_LLM_QUERY_CLI:-llm}" in
    sgpt)
      sgpt --show-chat "$@"
      ;;
    llm)
      llm logs --cid "$@"
      ;;
  esac
}
function qr() {
  "${DEFAULT_LLM_QUERY_CLI}r"
}

function qc() {
  "${DEFAULT_LLM_QUERY_CLI}c"
}

function qls() {
  "${DEFAULT_LLM_QUERY_CLI}l"
}
alias ql="qls"

function llmrm() {
  "${DEFAULT_LLM_QUERY_CLI}rm"
}
