---
name: forgejo
description: >-
  Use `fj` (`forgejo-cli`) to inspect and manage Forgejo repositories, issues,
  pull requests, reviews, releases, and actions. Activate only when the user
  asks to interact with Forgejo.
---

# Forgejo (`fj`)

Use the `fj` CLI (`forgejo-cli`) to interact with Forgejo instances using the
user's locally configured credentials.

## Procedure

1. Check availability if unsure (`fj version`). If `fj` is missing, ask the
   user to install `forgejo-cli` (`sudo pacman -S forgejo-cli` on Arch Linux).
2. Never guess subcommands or flags — check the installed CLI directly:
   ```sh
   fj --help
   fj <command> --help
   ```
3. Prefer running `fj` inside a git checkout (or pass `-C <dir>`) so it infers
   the host and repository from git remotes automatically; otherwise pass
   `-H <host>` (and `-R <remote>` or subcommand repo flags shown by `--help`).
4. Run `fj` as a clean standalone command without shell chaining (`&&`, `;`)
   or variable expansion so command approvals stay prefix-matchable.
   - Because `fj` accesses the network and `~/.local/share/forgejo-cli/`, if
     the terminal sandbox blocks it, re-run the standalone `fj` command outside
     the sandbox (`BypassSandbox: true`).

## Security and Safety

- **Never** read, print, or inspect `~/.local/share/forgejo-cli/keys.json` (or
  other credential files), and never ask the user to paste a PAT into chat.
- If authentication is missing for a host, instruct the user to authenticate
  directly in their own terminal:
  ```sh
  fj auth add-token -H <host>
  ```
  (reads the token from stdin; check `fj auth list` / `fj whoami -H <host>` to
  verify, and ensure `chmod 600 ~/.local/share/forgejo-cli/keys.json` if the
  file exists).
- Keep mutating or destructive actions (opening/editing/merging/closing PRs or
  issues, posting comments, creating/deleting releases or repos) strictly to
  what the user explicitly requested.
