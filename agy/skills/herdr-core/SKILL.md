---
name: herdr-core
description: >-
  Use Herdr Core (`hc`) to launch, inspect, message, wait on, or manage
  persistent terminals and helper coding agents, or `herdr-app` when asked to
  arrange the Herdr window. Activate when the user mentions Herdr, `hc`,
  `herdr-app`, or asks to run or coordinate helper agents in Herdr terminals.
---

# Herdr Core (`hc`)

Herdr Core (`hc`) runs persistent terminals and interactive helper coding agents
that the user can inspect, attach to, and steer.

## Procedure

1. Verify Herdr Core connectivity:
   - Check that `$HC_TERMINAL_SOCKET` or `$HC_TERMINAL_ID` is available and that
     `hc` is in `PATH`.
   - Note: `hc` communicates over the local Unix socket `$HC_TERMINAL_SOCKET`
     and reads `~/.config/herdr-core/`. If the terminal sandbox is enabled in
     this session, run `hc` commands outside the sandbox (`BypassSandbox: true`)
     as clean standalone commands.
2. Before the first `hc` operation in a session, read the live manual from the
   installed binary and follow it as authoritative:
   ```sh
   hc --skill
   ```
   Use `hc <command> --help` for exact flags and check `hc templates` before
   launching helper agents.
3. Only if the user explicitly asks to arrange Herdr desktop windows, spaces,
   tabs, or panes, read the window manual first:
   ```sh
   herdr-app --skill
   ```
4. Do not confuse `hc` (Herdr Core) with the older `herdr` TUI multiplexer.
   Always prefer `hc` for helper agent orchestration.
