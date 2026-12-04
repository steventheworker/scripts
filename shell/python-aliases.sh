# system default:  mac tahoe 26.1 comes with (only) python3 alias (python3.9.6), uv adds pythonx.x alias
alias system_python="/usr/bin/python3"
alias system_pip="/usr/bin/pip3"
alias python="uv run" # don't use system_python (has annoying warning, see: `import requests`))
alias py="python"
# to global install (i.e. sgpt) use python3 (system default)
# `uv python list` to see all pythons... python3.13 pip3.13 (installed via brew)... installed for Alfred workflow? (or similar i think)... we use for yt-dlp (needs > 3.10, so can't use system, & uv is mostly for local project...)
# notebook_playground = python3.12 (uv)
export PATH="$HOME/Library/Python/3.9/bin:$PATH" # system_python modules (like pip, sgpt, etc.)

# auto-activate notebook-playground venv
GLOBAL_UV_PROJECT="$HOME/proj/py/notebook-playground"
source "$GLOBAL_UV_PROJECT/.venv/bin/activate" # make uv run, uv pip list all point to notebook_playground globally
# ¿¿¿¿ will we need to run 'deactivate' if we visit/open term session to a different uv project????

in_uv_project() {
    pushd "$GLOBAL_UV_PROJECT" > /dev/null || return
    "$@"
    popd > /dev/null
}

pip() {
    case "$1" in
        install) shift; in_uv_project uv add "$@" ;;
        add) shift; in_uv_project uv add "$@" ;;
        uninstall) shift; in_uv_project uv remove "$@" ;;
        remove) shift; in_uv_project uv remove "$@" ;;
        list) in_uv_project uv pip list ;;
        "") uv ;;
        *) uv "$@" ;;
    esac
}

