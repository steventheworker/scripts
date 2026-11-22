---
name: applescript-runtime
description: This skill provides best practices and runtime guardrails for AppleScript code to prevent common runtime errors, compile errors, and logic errors. It emphasizes canonical AppleScript syntax, safe list handling, and compiler-first debugging to improve script robustness.
globs: ["*.applescript", "*.scpt", "*.sh"]
alwaysApply: true
---

# Write AppleScript like this

Treat the template below as executable style guidance. If the code you're
about to generate doesn't resemble this template, rewrite it until it
does. Prefer copying its patterns over inventing new ones.

```applescript
-- Canonical AppleScript reference.
-- Demonstrates: on run, property, record literals, list insertion and
-- removal, bounds-checked list access, reading a file, string building
-- with `return`, try/on error, and the Standard Additions file-write idiom.

property defaultName : "World"

on run
    set homeDir to POSIX path of (path to home folder)
    set configPath to homeDir & "config.txt"
    set outputPath to homeDir & "report.txt"

    set currentUserName to getCurrentUserName()

    set peopleList to {}
    set end of peopleList to {personName:"Ada", role:"Engineer"}
    set end of peopleList to {personName:"Grace", role:"Admiral"}
    set end of peopleList to {personName:currentUserName, role:"Guest"}

    -- AppleScript has no built-in "remove item" — rebuild the list,
    -- keeping everything that doesn't match.
    set peopleList to removeByName(peopleList, "Grace")

    set configText to readConfig(configPath)
    set reportText to buildReport(peopleList, configText)

    try
        writeTextToFile(reportText, outputPath)
        display dialog "Wrote report to " & outputPath
    on error errMsg
        display alert "Failed to write file" message errMsg
    end try
end run

on getCurrentUserName()
    -- "current user" only exists through System Events. This is the one
    -- case where reaching past Standard Additions is correct.
    tell application "System Events"
        set currentUserName to name of current user
    end tell
    return currentUserName
end getCurrentUserName

on removeByName(theList, nameToRemove)
    set filteredList to {}
    repeat with thisPerson in theList
        if personName of thisPerson is not nameToRemove then
            set end of filteredList to thisPerson
        end if
    end repeat
    return filteredList
end removeByName

on readConfig(filePath)
    try
        return read POSIX file filePath as «class utf8»
    on error
        return "(no config found)"
    end try
end readConfig

on buildReport(peopleList, configText)
    set reportText to "Report:" & return
    set peopleCount to count of peopleList

    if peopleCount is 0 then
        set reportText to reportText & "(no people)" & return
    else
        repeat with i from 1 to peopleCount
            set thisPerson to item i of peopleList
            set reportText to reportText & (personName of thisPerson) & " — " & (role of thisPerson) & return
        end repeat
    end if

    set reportText to reportText & return & "Config:" & return & configText
    return reportText
end buildReport

on writeTextToFile(theText, filePath)
    do shell script "printf %s " & quoted form of theText & " > " & quoted form of filePath
end writeTextToFile
```

Notice what this template already shows you, so you don't have to guess:

- Common top-level declarations include `property`, `on run`,
  `on handlerName(...)`, `use framework`, `use scripting additions`,
  `script`, and `global`. Do not invent any others.
- Variables are introduced by assigning them with `set name to value`.
  AppleScript has no variable declarations (`local`, `let`, `var`, `const`).
- Records are written as `{key:value, key:value}` and read with
  `keyName of theRecord` — they're not JavaScript-style objects.
- Lists are built with `set end of theList to ...`. There's no built-in
  removal — rebuild the list with `repeat with item in theList` and an
  `if` that keeps everything you want to retain.
- When an index may be invalid, check the bounds before accessing
  `item i of theList` — but don't wrap every access in a guard reflexively;
  only guard where the index genuinely might be out of range.
- File contents are read with `read POSIX file filePath as «class utf8»`,
  wrapped in `try` since a missing file throws.
- Newlines are `return`, concatenation is always `&`, and strings are rebuilt
  (never mutated) with `set text to text & more`.
- `if` blocks are always multi-line and always close with `end if`.
- File I/O and dialogs use Standard Additions directly, with no unnecessary
  `tell` block — except `current user`, which only exists via
  `tell application "System Events"`.
- Errors are caught with `try` / `on error errMsg`, not assumed away.

If you're about to write something that doesn't look like this template —
a one-liner `if`, a `switch`, a `record.property`, a `local` declaration —
stop. That construct doesn't exist in AppleScript. Rewrite it in the style
above instead.

AppleScript's grammar is small. These are the statements commonly used in
this project — treat this as a closed vocabulary rather than reaching for
something unfamiliar:

    set
    if ... then
    else
    else if
    end if

    repeat
    repeat with
    repeat while
    repeat until
    exit repeat

    try
    on error
    end try

    return

    display dialog
    display alert
    choose folder
    do shell script
    read

---

# Non-negotiable constraints

A short list of things the template above deliberately avoids. If you find
yourself about to do one of these, rewrite using the template's idioms
instead.

- **No borrowed syntax.** `switch`/`case`, ternaries, `+=`/`++`/`--`,
  one-line `if`, `do...while`, `break`/`continue` don't exist. Full
  `if ... end if` and `repeat` blocks only.
- **No variable declarations.** `local`/`var`/`let`/`const` are invalid
  everywhere, including at the top level. Only `set name to value`.
- **No escape sequences.** `\n`, `\t`, `\r` don't work in AppleScript
  strings. Use `return` for newlines. Strings are immutable — rebuild them
  with `&`, never `set end of someString to ...`.
- **Records are not dictionaries.** No `record.property`, no
  `set end of record to ...`. Read fields with `keyName of theRecord`;
  for collections of structured data use lists of records, as in the
  template's `peopleList`.
- **Bounds-check when an index might be invalid.** Before `item i of someList`
  in those cases, confirm `i ≥ 1` and `i ≤ (count of someList)` rather than
  letting AppleScript throw. Treat `{}` as a normal, valid state — zero
  items must work. Don't add guards where the index is already known-safe.
- **Don't invent handlers, syntax, or APIs.** If you're not sure a
  construct exists, assume it doesn't, and rewrite with documented
  constructs. Don't call a handler that isn't defined in the current
  source; inline single-use helpers instead.
- **Compiler-first debugging.** When a compiler is available, compile
  early, fix one error at a time, and trust its output over speculation
  about syntax.
- **Standard Additions over System Events/Finder — with one exception.**
  Use `POSIX path of (path to home folder)`, `choose folder`,
  `display dialog` directly, and reserve `tell` blocks for actually
  addressing an application's scripting dictionary. `current user` is the
  exception: it only exists inside `tell application "System Events"`, as
  shown in `getCurrentUserName()`.
- **`¬` continues a line; `&` concatenates strings.** These are unrelated
  — don't swap one for the other.

---

# Think in compiler passes

AppleScript has an unusually strict parser. Before writing a large handler:

1. Write the simplest valid AppleScript first.
2. Prefer intermediate variables over nested expressions.
3. When a statement spans multiple lines, verify every continued line ends
   with `¬` except the last.
4. Parenthesize handler calls used inside larger expressions.

For example, prefer

    set selectedCount to count of (getSelectedSection(theList))

over

    set selectedCount to count of getSelectedSection(theList)

Prefer

    set dialogText to dialogText & return & ¬
        "Next line"

over attempting long one-line expressions.

AppleScript favors simple statements over compact ones. When a handler
starts to feel dense, split it: introduce a named variable for each
intermediate result rather than chaining calls and operators together.

---

# Valid top-level declarations

At file scope, only these are valid:

    property name : value
    global variableName
    use scripting additions
    use framework "..."
    script Name
        ...
    end script
    on handlerName(...)
        ...
    end handlerName
    on run
        ...
    end run

Variables are never declared. Inside handlers, create variables by
assigning them with `set`.
