---
name: applescript-ui-scripting
description: Anti-syntax error guardrails and strict pattern reference for AppleScript, specifically targeting iTerm2 object hierarchies, reference loops, and execution execution boundaries.
globs: ["*.applescript", "*.scpt", "*.sh"]
alwaysApply: false
---

# AppleScript & iTerm2 Automation Standards
## UI Scripting Reliability

When interacting with GUI applications via System Events or accessibility APIs:

Never assume a menu item, button, checkbox, window, or control exists.

Before clicking or invoking a UI element:

- Verify the application process exists.
- Verify the target window/menu exists.
- Verify the UI element exists.
- Verify it is enabled when applicable.

If verification fails:

- Return a descriptive error explaining which element was missing.
- Do not silently continue.

## External Automation Boundaries

When invoking BetterTouchTool, Keyboard Maestro, Shortcuts, Hammerspoon, or other automation tools:

Assume the invocation succeeded.

Do not assume the downstream automation completed successfully.

If behavior changes after an application update:

Investigate the downstream automation before rewriting the calling AppleScript.
