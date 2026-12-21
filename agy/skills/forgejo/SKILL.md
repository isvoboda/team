---
name: forgejo
description: >-
  Activate this skill only when the user asks to interact with Forgejo.
  Use `fj` (`forgejo-cli`) to inspect and manage repositories, issues,
  pull requests, reviews, releases, and actions.
---

# Forgejo (`fj`)

Use `fj` with the credentials that the user configured locally.

## Procedure

1. If you are unsure whether `fj` is available, run `fj version`.
   If `fj` is missing, ask the user to install `forgejo-cli`.
   On Arch Linux, the installation command is `sudo pacman -S forgejo-cli`.
2. Do not guess subcommands or flags. Check the installed CLI.

   ```sh
   fj --help
   fj <command> --help
   ```

3. Prefer a Git checkout. Run `fj` there or specify the checkout with `-C <dir>`.
   The CLI reads the host and repository from the Git remotes.
   Without a checkout, specify `-H <host>`. Use `-R <remote>` or the repository
   flags that `--help` lists for the subcommand.
4. Run each `fj` command separately. Do not chain commands with `&&` or `;`.
   Do not expand variables. These restrictions let the approval system match
   command prefixes.
   The CLI needs network access and uses `~/.local/share/forgejo-cli/`.
   If the terminal sandbox blocks `fj`, run the same command separately
   outside the sandbox (`BypassSandbox: true`).

## Security and safety

- Never read, print, or inspect `~/.local/share/forgejo-cli/keys.json` or
  other credential files. Never ask the user to paste a personal access
  token (PAT) into chat.
- If the user has not authenticated with the host, ask them to run this command
  in their own terminal.

  ```sh
  fj auth add-token -H <host>
  ```

  The command reads the token from standard input.
  Verify authentication with `fj auth list` or `fj whoami -H <host>`.
  If the credentials file exists, set its permissions with
  `chmod 600 ~/.local/share/forgejo-cli/keys.json`.
- Only perform actions that modify data at the user's explicit request.
  This rule covers issues, pull requests, comments, releases, and repositories.
