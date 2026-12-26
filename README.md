# Agent setup for Herdr App and Herdr Core

Use `herdr-agent` to start an admin in a Herdr Core terminal.
The installer provides admin prompts for Codex and Antigravity CLI (`agy`).

In this guide, Herdr refers to two components.

- Herdr Core (`herdr-core`) is the server that manages persistent terminals and agents.
  Use its command-line client (`hc`) to start and manage agents.
- Herdr App (`herdr-app`) provides the optional graphical interface.
  Use it to arrange windows, spaces, tabs, and panes.

The legacy Herdr TUI (`herdr`) is a separate terminal multiplexer.
This setup does not use it.

## Install on Linux

The installer requires Bash, Python 3, and `sha256sum`.
For downloads from GitHub, install `curl` too.
To run the admin, install Herdr Core with its `hc` client and at least one of
the two CLIs, `codex` or `agy`.

To install the current `main` branch for your Linux account, run this command.

```sh
curl -fsSL https://raw.githubusercontent.com/isvoboda/team/main/install.sh | bash
```

If you have a complete checkout, run `bash install.sh` from its root.
The installer uses the local source files when all required files contain data.

The installer compares each existing target file with the new file and the
checksum from the previous installation. If the file matches neither version,
the installer stops. It also checks the `herdr-role` entry in
`~/.gemini/config/hooks.json`. It preserves other hooks.

If `~/.bashrc` lacks the launcher line, the installer adds it. It records file checksums and the checksum of the `herdr-role`
entry in `~/.config/herdr/team-agent-setup.manifest`. The manifest also records
whether the installer added the line or created `hooks.json`.

## Start the admin

1. Open a Bash terminal in Herdr App or run `hc run --bg bash` and
   `hc attach <id>` with the returned terminal ID. Change to the project directory.
2. Run `command -v hc`. For Codex, run `command -v codex`.
   For Antigravity, run `command -v agy`.
3. Read the installed Herdr Core manual with `hc --skill`.
4. Run `herdr-agent codex` or `herdr-agent agy`.
   To name the agent, add the name after the harness or the role option.

```sh
herdr-agent agy "Deployment"
herdr-agent codex --role admin "API Review"
```

The launcher checks the harness and loads the `admin` role by default.
To select another role, use `--role <role>` after the harness name.
Without a name, the launcher runs the agent in the current terminal.
It sets the initial title to the harness and role.

Inside Herdr Core, the launcher runs the agent in the current terminal.
It uses the supplied name as the initial title. Named Codex sessions keep this title.
Other agents can change it.
Use the existing terminal ID or Core name to reconnect.

Outside Herdr Core, a name tells the launcher to create a Core terminal
in the current directory and attach to it. Named Codex sessions keep the supplied title.
Other agents can change the title without changing the Core name.
For example, `API Review` becomes `api-review`. Press `Ctrl+\` to detach.
Run `hc attach api-review` to reconnect while the parent terminal stays open.

For a new Core terminal, the launcher converts letters to lowercase ASCII where possible and removes
accents. It replaces runs of spaces and punctuation with a single hyphen.
It keeps internal underscores and limits the name to 32 characters.
For names that resemble terminal IDs, it adds the prefix `agent-`.
If the name has no usable letters or digits, or another live terminal uses
the same name, choose a different name.

The launcher sends no initial message. Enter the first task after the agent starts.

The admin uses Herdr Core to manage helpers. It decides when to delegate
and selects a harness and model for each helper. It checks the results and
remains responsible for the final answer. When the admin needs a user
decision, it explains the options and recommends one.

## File locations

| Source | Location | Purpose |
| --- | --- | --- |
| `install.sh` | Checkout or GitHub | Installs or removes the setup for the current user. |
| `shell/herdr-agent.bash` | `~/.config/herdr/shell.bash` | Defines the `herdr-agent` Bash function. |
| `codex/admin-prompt.md` | `~/.config/herdr/roles/admin/codex.md` | Defines the admin role for Codex. |
| `agy/admin-prompt.md` | `~/.config/herdr/roles/admin/agy.md` | Defines the admin role for Antigravity. |
| Optional local file | `~/.config/herdr/roles/<role>/local.md` | Adds private instructions for all harnesses that use this role. |
| Optional profiles | `~/.config/herdr/roles/<role>/profiles/*.md` | Add private environment instructions after `local.md`. |
| `agy/herdr-role-inject.sh` | `~/.gemini/config/hooks/herdr-role-inject.sh` | Supplies role instructions to Antigravity at session start. |
| `codex/skills/herdr-core/SKILL.md` | `~/.codex/skills/herdr-core/SKILL.md` | Directs Codex to the installed Herdr manuals. |
| `agy/skills/herdr-core/SKILL.md` | `~/.gemini/config/skills/herdr-core/SKILL.md` | Directs Antigravity to `hc --skill` and `herdr-app --skill`. |
| `agy/skills/forgejo/SKILL.md` | `~/.gemini/config/skills/forgejo/SKILL.md` | Guides Antigravity when it uses `fj` (`forgejo-cli`). |
| `codex/skills/forgejo/SKILL.md` | `~/.codex/skills/forgejo/SKILL.md` | Guides Codex when it uses `fj` (`forgejo-cli`). |
| `hc --skill` | Installed Herdr Core CLI | Provides the manual for the installed version at runtime. |

## Optional environment profiles

Keep machine paths, host names, container names, and credentials out of this
public repository. Use `local.md` for private notes about machines and helpers.
The installer never overwrites or removes `local.md` or profile files.

To describe how to select and access environments, add Markdown files to
`~/.config/herdr/roles/admin/profiles/`. At the start of each session,
the role instructions come first, followed by any instructions in `local.md`.
The launcher and the Antigravity hook load nonempty `*.md` profiles in filename
order. Profiles provide instructions. They do not switch environments.

## How each harness loads the role

Both harnesses can also use
the global `herdr-core` skill without the launcher.

The launcher looks for `~/.config/herdr/roles/<role>/<harness>.md` first.
If that file is missing, empty, or unreadable, it tries
`~/.config/herdr/roles/<role>.md`. Claude and Pi require a custom role.
Both use `--append-system-prompt`.

Use `hc` to manage helpers. Follow the manual from `hc --skill`.
Use `herdr-app --skill` for window and layout instructions.

### Codex

The admin can work across repositories in one session.
Keep repository instructions in `AGENTS.md` and reusable workflows in skills.
The launcher adds the role only to the current session.

The launcher reads the current `developer_instructions` through the Codex
app-server method `config/read`. If the launcher cannot read the configuration,
it stops. Otherwise, it appends the role instructions. It preserves the Codex configuration files.

For this session, the launcher passes `--no-daemon` and
`--dangerously-bypass-approvals-and-sandbox`. Codex skips approval prompts
and disables its sandbox so `hc` can reach the Herdr Core socket.
When you pass an agent name, the launcher also passes `-c 'tui.terminal_title=[]'`
so Codex keeps the supplied terminal title.

### Antigravity CLI (`agy`)

The installer registers the `herdr-role` hook in `~/.gemini/config/hooks.json`.
Antigravity runs `~/.gemini/config/hooks/herdr-role-inject.sh` on `SessionStart`.

For this session, the launcher sets `HERDR_ROLE_FILE`, `HERDR_ROLE_LOCAL_FILE`,
and `HERDR_ROLE_PROFILE_DIR`. Without a readable, nonempty local file,
the launcher sets `HERDR_ROLE_LOCAL_FILE` to an empty string.
The hook combines the role, local instructions, and profiles into a
`systemMessage`. It preserves the built-in system prompt.
When `HERDR_ROLE_FILE` is unset, the hook returns `{}`.
The admin role already directs Antigravity to `hc --skill`.
The global `herdr-core` skill also points ordinary `agy` sessions to the
installed manuals, even when the launcher does not supply a role.

To let `hc` access `$HC_TERMINAL_SOCKET` and `~/.config/herdr-core/`,
the launcher passes `--settings='{"agentMode":"","enableTerminalSandbox":false}'`.
It also passes `--dangerously-skip-permissions` to skip approval prompts.
These options apply only to this session. The launcher does not edit `settings.json`.

## Uninstall

From a checkout, run `bash install.sh uninstall`.
To use the installer from GitHub, run this command.

```sh
curl -fsSL https://raw.githubusercontent.com/isvoboda/team/main/install.sh | bash -s -- uninstall
```

The installer removes files and the `herdr-role` entry only if they match
the checksums in the manifest. If the launcher line in `~/.bashrc` still matches the line the installer
added, the installer removes it.
It keeps modified files, other hooks, and unrelated Herdr configuration.

## Upgrade from the coordinator launcher

Back up ~/.config/herdr before updating. The default role is now `admin`.
Review old prompts and local notes before moving them. The installer leaves
old role files in place. Move obsolete roles outside the roles directory
after checking the replacement. Start a new shell or source ~/.config/herdr/shell.bash.
