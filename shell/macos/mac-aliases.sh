[[ -f "$HOME/scripts/shell/macos/it2.sh" ]] && source "$HOME/scripts/shell/macos/it2.sh"
[[ -f "$HOME/scripts/shell/macos/brew-steep.sh" ]] && source "$HOME/scripts/shell/macos/brew-steep.sh"
[[ -f "$HOME/scripts/shell/macos/goop.sh" ]] && source "$HOME/scripts/shell/macos/goop.sh"
[[ -f "$HOME/scripts/shell/macos/clam.sh" ]] && source "$HOME/scripts/shell/macos/clam.sh"
alias sidecar="~/scripts/swift/sidecar"
alias pwa="~/scripts/shell/macos/pwa/pwa"

# machine-sync scripts
alias house-install="~/scripts/shell/macos/sync/house-install"
alias house-clone='ssh fedora "~/scripts/shell/macos/sync/house-clone"'
alias house-sync="~/scripts/shell/macos/sync/house-sync"
alias fedora-sync="~/scripts/shell/macos/sync/fedora-sync"
alias purp-sync="~/scripts/shell/macos/sync/purp-sync"
alias git-sync="~/scripts/shell/macos/sync/git-sync"
alias gitsync="git-sync" # gitea/obsidian

# apps
alias code="codium"
alias xcode="open -a Xcode"
alias storm="open -a $HOME/Applications/JetBrains\ Toolbox/WebStorm.app/Contents/MacOS/webstorm"
alias charm="open -a $HOME/Applications/JetBrains\ Toolbox/PyCharm.app/Contents/MacOS/pycharm"
alias idea="open -a $HOME/Applications/JetBrains\ Toolbox/Intellij\ IDEA.app/Contents/MacOS/idea"
alias osastorm="open -a /System/Applications/Utilities/Script\ Editor.app/Contents/MacOS/Script\ Editor"
alias osa="osascript"
alias vlc="open -a '$HOME/Library/Developer/Xcode/DerivedData/vlcwrapper-dhdnggkvgrudmlfiinnergwixcxw/Build/Products/Debug/vlcwrapper.app'"

# utilities
alias restore-clamshell="~/scripts/swift/restore-clamshell"
alias mouse-pairing='exec "$HOME/scripts/swift/bluetooth/_logi-pairing.sh" mouse "$@"'
alias keyboard-pairing='exec "$HOME/scripts/swift/bluetooth/_logi-pairing.sh" keyboard "$@"'

   # Resolve a macOS alias/bookmark file to its real path (needs Xcode CLT for `swift`).
resolve-alias() {
  local f=${~1:?usage: resolve-alias <path-to-alias-file>}
  swift - "$f" <<'SWIFT'
    import Foundation
    let p = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ""
    func fail(_ m: String) -> Never {
      FileHandle.standardError.write(Data((m + "\n").utf8))
      exit(1)
    }
    guard let url = try? URL(resolvingAliasFileAt: URL(fileURLWithPath: p), options: [.withoutUI]) else {
      fail("not a bookmark: \(p)")
    }
    let target = url.resolvingSymlinksInPath().path
    guard FileManager.default.fileExists(atPath: target) else {
      fail("target no longer exists: \(target)")
    }
    print(target)
SWIFT
}

# equivalent:
# objc 'NSLog(@"hello world");'
# objc -e 'NSLog(@"hello world");'
# objc '@import Foundation; int main(void) { @autoreleasepool { NSLog(@"hello world"); } return 0; }'
# objc -e '@import Foundation; int main(void) { @autoreleasepool { NSLog(@"hello world"); } return 0; }'
objc() {
  local code
  if [[ "$1" == "-e" ]]; then
    shift
    code="$1"
  elif [[ -n "$1" && "$1" != -* ]]; then
    code="$1"
  else
    command objc "$@"
    return $?
  fi

  local first_line=""
  local in_block_comment=0
  local line trimmed

  while IFS= read -r line; do
    trimmed="${line#"${line%%[![:space:]]*}"}"

    if (( in_block_comment )); then
      if [[ "$trimmed" == *"*/"* ]]; then
        trimmed="${trimmed#*\*/}"
        trimmed="${trimmed#"${trimmed%%[![:space:]]*}"}"
        in_block_comment=0
      else
        continue
      fi
    fi

    while [[ -n "$trimmed" ]]; do
      if [[ "$trimmed" == "//"* ]]; then
        trimmed=""
      elif [[ "$trimmed" == "/*"* ]]; then
        if [[ "$trimmed" == *"*/"* ]]; then
          trimmed="${trimmed#*\*/}"
          trimmed="${trimmed#"${trimmed%%[![:space:]]*}"}"
        else
          in_block_comment=1
          trimmed=""
        fi
      else
        first_line="$trimmed"
        break 2
      fi
    done
  done <<< "$code"

  local src
  if [[ "$first_line" == @* ]]; then
    src="$code"
  else
    src="@import Foundation; int main(void) { @autoreleasepool { $code } return 0; }"
  fi

  local bin
  bin=$(mktemp /tmp/objc_eval.XXXXXX)
  printf '%s\n' "$src" | clang -x objective-c -fobjc-arc -fmodules -framework Foundation - -o "$bin" && "$bin"
  local status=$?
  rm -f "$bin"
  return $status
}
obj-c() {
  if (( $# == 0 )); then
    cd obj-c || return $?
    return 0
  fi
  objc -e "$@"
}
