---
name: applescript-build
description: Skill for automating the compilation and build process of AppleScript files. It handles iterative compilation, error checking, and targeted fixes to ensure AppleScript code compiles successfully without stale patches.
globs: ["*.scpt", "*.applescript", "*.scptd", "*.osascript"]
alwaysApply: false
---

Compilation loop

1. Edit.

2. Compile.

3. If compilation fails:

   Read the compiler output carefully.

   Identify the underlying cause.

   Fix only that cause.

   Compile again.

4. Repeat until compilation succeeds.

If the same compiler error appears twice,
stop patching.

Re-read the current file from disk.

Then rewrite the affected handler.

Do not continue applying stale patches.

Never report completion unless the final compile succeeds.

# AppleScript Debugging

When osacompile reports

line N

DO NOT GUESS.

Immediately read exactly:

N-5 through N+5

Locate the token that caused the parse error.

Only modify code inside that region.

Do not edit unrelated handlers.

Do not rewrite working code to attempt to fix a parser error.

Parser errors almost always originate on the reported line or immediately before it.

...If the same parser error appears twice:

stop.

Read the entire handler again.

Rewrite ONLY that handler.

Do not continue making one-line speculative edits.


