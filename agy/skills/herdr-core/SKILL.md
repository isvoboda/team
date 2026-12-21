---
name: herdr-core
description: >-
  Activate this skill when the user mentions Herdr, `hc`, or `herdr-app`.
  Also activate it for requests to run or coordinate helpers in Herdr terminals.
  Use `hc` to manage persistent terminals and helpers.
  When the user requests changes to the Herdr window layout, use `herdr-app`.
---

# Herdr Core (`hc`)

Herdr Core runs persistent terminals and interactive coding agents.
The user can inspect a terminal, attach to it, and guide the agent.
Use `hc` to start helpers, inspect their output, send messages, and wait for results.

## Procedure

1. Check that `PATH` includes the directory that contains `hc`.
   Check that the session defines `$HC_TERMINAL_SOCKET` or `$HC_TERMINAL_ID`.
   The CLI uses the local Unix socket `$HC_TERMINAL_SOCKET` and reads
   `~/.config/herdr-core/`. If the session uses the terminal sandbox,
   run each `hc` command separately outside the sandbox (`BypassSandbox: true`).
2. Before the first Herdr Core operation in each session, read and follow the
   installed manual. Its instructions take precedence.

   ```sh
   hc --skill
   ```

   For exact flags, run `hc <command> --help`.
   Before you start helpers, check `hc templates`.
3. Only when the user explicitly requests a layout change, read the window
   manual before you arrange Herdr windows, spaces, tabs, or panes.

   ```sh
   herdr-app --skill
   ```

4. Use `hc` to coordinate helpers. The older `herdr` command controls the
   Herdr TUI multiplexer.
