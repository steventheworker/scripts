---
name: applescript-runtime
description: This skill provides best practices and runtime guardrails for AppleScript code to prevent common runtime errors, compile errors, and logic errors. It emphasizes canonical AppleScript syntax, safe list handling, and compiler-first debugging to improve script robustness.
globs: ["*.applescript", "*.scpt", "*.sh"]
alwaysApply: true
---

# Rule 0: Line continuation

AppleScript uses

    ¬

to continue a statement onto the next line.

Example:

    set dialogText to "Line 1" & return & ¬
        "Line 2"

This is unrelated to string concatenation.

String concatenation always uses

    &

Example:

    set msg to "Hello" & return & "World"

Do not replace one with the other.

---

# Rule 1: Safe list access

Never assume list slices are valid.

Before writing

    items 1 thru n

verify

    n > 0

Never assume

    items a thru b

when

    a > b

Before accessing

    item i of someList

verify

    i is greater than or equal to 1

and

    i is less than or equal to (count of someList)

Treat

    {}

as a first-class state.

Zero selected items must work.

Zero available items must work.

One item must work.

Do not rely on AppleScript throwing errors for normal control flow.

---

# Rule 2: AppleScript has a very small grammar

Do not invent syntax.

If you are unsure whether a construct exists,
assume it does NOT exist.

Rewrite using documented AppleScript constructs only:

    set
    if ... then
    else if
    end if
    repeat
    repeat with
    repeat while
    repeat until
    try
    on error
    exit repeat
    return

Prefer verbose AppleScript over concise code.

AppleScript does NOT have:

    switch
    case
    default
    continue
    break
    done
    for (;;)
    do...while
    ternary operators
    inline if expressions
    +=
    ++
    --
    local
    let
    const
    var

Never generate these constructs.

---

# Rule 3: If statements only

AppleScript only supports if statements.

Wrong:

    set x to (if a then b else c)

Correct:

    if a then
        set x to b
    else
        set x to c
    end if

AppleScript does not support one-line if statements.

Wrong:

    if condition then set x to 1 else set x to 2

Correct:

    if condition then
        set x to 1
    else
        set x to 2
    end if

Every if statement must end with

    end if

Prefer AppleScript comparison operators:

    is
    is not
    contains
    does not contain
    comes before
    comes after
    is greater than
    is less than
    is greater than or equal to
    is less than or equal to

Avoid C-style operators whenever practical.

---

# Rule 4: Strings

AppleScript strings do not understand

    \n
    \t
    \r

Always use

    return

Example:

    "A" & return & "B"

Never write

    "A\nB"

Strings are immutable.

Never write

    set end of someString to ...

Instead write

    set someString to someString & moreText

---

# Rule 5: Standard Additions

Prefer Standard Additions over System Events or Finder.

Home directory:

    POSIX path of (path to home folder)

Do NOT use

    tell application "System Events"
        path to current user
    end tell

Do NOT use Finder solely to locate files.

For this project, filesystem paths should be derived from

    POSIX path of (path to home folder)

Do not wrap Standard Additions commands inside unnecessary tell blocks.

Correct:

    choose folder

    display dialog ...

    POSIX path of (path to home folder)

Only use tell blocks when communicating with an application's scripting dictionary.

---

# Rule 6: Canonical AppleScript idioms

Home folder

    set homeDir to POSIX path of (path to home folder)

Enumerate files

    do shell script "find ..."

Read UTF-8 file

    read POSIX file filePath as «class utf8»

Write UTF-8 file

    do shell script "printf %s " & quoted form of text & " > " & quoted form of path

Newline

    return

String concatenation

    "A" & "B"

Multi-line text

    "A" & return & "B"

Prefer documented Standard Additions syntax over obscure alternatives.

---

# Rule 7: Handlers

Do not invent handlers.

Before calling a handler,
verify it has been implemented in the current source.

Do not generate calls such as

    someHelper(...)

unless the handler exists.

If a helper is used only once,
prefer inlining the code.

---

# Rule 8: Records

Do not treat records like JavaScript objects.

Never write

    record.property = value

    set end of record to ...

    items of record

Do not assume records behave like mutable dictionaries.

Prefer

    lists

    parallel lists

or

    lists of records

when representing structured data.

---

# Rule 9: Compiler-first debugging

When a compiler is available:

1. Compile early.
2. Read the compiler error.
3. Fix one error.
4. Compile again.

Compiler errors are authoritative.

Do not speculate about AppleScript syntax when compiler feedback is available.

When a compiler is not available,
prefer documented AppleScript syntax over guessing.

---

# Rule 10: Do not guess

AppleScript is intentionally small.

When uncertain:

Do not invent syntax.

Do not invent APIs.

Do not invent handlers.

Do not explain hypothetical syntax.

Prefer rewriting the solution using simpler,
well-documented AppleScript constructs.

Correct AppleScript is more important than concise AppleScript.

---

# Rule 11: Top-level declarations

At the top level of an AppleScript file, only these declarations are valid:

property name : value

global variableName

use scripting additions

use framework "..."

script Name

on handlerName(...)
    ...
end handlerName

on run
    ...
end run

Statements such as

    local ...
    var ...
    let ...
    const ...

are NEVER valid outside a handler.

Inside a handler, variables are introduced only with

    set variableName to value

Never declare local variables.

---

# Rule 12: Variables

AppleScript variables are created implicitly.

Correct:

    set countItems to 0

    set homeDir to POSIX path of (path to home folder)

Incorrect:

    local countItems

    var countItems

    let countItems

    const countItems

Never declare variables.

Always create them with:

    set variableName to value
