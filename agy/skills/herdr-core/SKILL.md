---
name: herdr-core
description: >-
  Use for Herdr Core terminals, agents and helpers (`hc`) or Herdr App
  windows and layouts (`herdr-app`), including requests that mention Herdr.
---

# Herdr Core and Herdr App

- Use `hc` to manage persistent terminals and coordinate agents on the Herdr Core server.
  Before the first Core operation in a session, read and follow `hc --skill`.
  Check `hc <command> --help` for exact options.
- For Herdr App windows, spaces, tabs or panes, read `herdr-app --skill` first.
  Change the layout only when the user requests it.
- If the terminal sandbox blocks `hc` or `herdr-app`, request permission to run
  that command separately outside the sandbox (`BypassSandbox: true`).
- Exclude the legacy Herdr TUI (`herdr`) from this workflow.
