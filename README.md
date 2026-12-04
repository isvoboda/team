# Herdr agent setup

This public repository is the portable source for the personal `herdr-agent`
setup. The installer fetches the launcher and prompt directly from GitHub, so
a checkout is not required. Machine-specific paths and credentials do not
belong here.

## Intended layout and runtime locations

| Source in this repository | Installed location | Purpose |
| --- | --- | --- |
| `install.sh` | Run from the repository or pipe from GitHub; no permanent installation | Installs or safely removes the setup for the current Linux user. |
| `shell/herdr-agent.bash` | `~/.config/herdr/shell.bash` (or sourced from it) | Bash entry point. `herdr-agent codex [task...]` starts the coordinator; other harnesses use explicit CLI-specific branches. |
| `codex/coordinator-prompt.md` | `~/.config/herdr/roles/coordinator/codex.md` | Coordinator role loaded by the launcher for this session. It does not change ordinary Codex sessions. |
| Herdr Core's own `hc --skill` output | Supplied/read at runtime, not copied here | Version-matched operating instructions for creating and managing helper sessions through Herdr Core. |

The coordinator prompt should tell Codex to use Herdr Core, choose whether to
delegate, select a suitable helper harness/model when delegation helps, and
own the quality and final synthesis of delegated work. It should ask the user
only when a decision materially affects the result and cannot be made safely
from the available context; when asking, it should explain the decision and
recommend an option.

The shell function stays a thin launcher: validate the requested harness,
default to the `coordinator` role, load its prompt, preserve the optional task
as one prompt, and set a readable terminal title from the task. Harness-specific
model and prompt flags belong in explicit branches because Codex, Claude, and
Pi do not have identical CLIs.

## Codex guidance

Use a session-scoped prompt for the coordinator role. Codex documentation
recommends `AGENTS.md` for durable instructions that should apply whenever
Codex works in a repository, and skills for reusable, task-specific workflows.
This coordinator is launched for a particular Herdr session and may work in
many unrelated repositories, so a repository `AGENTS.md` would be too broad
and placing the role in every project would be repetitive. The launcher adds
`codex/coordinator-prompt.md` to the effective Codex
`developer_instructions` for this launch, preserving any already configured
instructions. An optional task is passed separately as the first user message.
Ordinary Codex sessions and configuration files remain untouched. Codex CLI
must support the app-server `config/read` method; if configuration cannot be
read, the launcher stops rather than silently discarding existing instructions.

The coordinator does not need the Herdr TUI skill. Herdr Core is the helper
control surface: use its `hc` CLI and the installed version's `hc --skill`
instructions. This setup does not use Herdr TUI commands.

## Setup on Linux

Run the following on Linux to install the current `main` branch without
cloning the repository:

```sh
curl -fsSL https://raw.githubusercontent.com/isvoboda/team/main/install.sh | bash
```

The installer refuses to overwrite different files. It records checksums of
the installed files and whether it added the `.bashrc` source line. To remove
the setup later:

```sh
curl -fsSL https://raw.githubusercontent.com/isvoboda/team/main/install.sh | bash -s -- uninstall
```

Uninstall removes only unchanged files recorded by the installer. It leaves
locally modified files and unrelated Herdr configuration in place.

The machine needs Bash, Codex CLI, and Herdr Core (`hc`) installed and
configured. Open a new Bash shell after installation, check `command -v codex hc`,
then read the current Core manual with `hc --skill`. From a Herdr Core
managed shell opened in the target project, start the coordinator with
`herdr-agent codex`; an initial task is optional.

The installer needs `curl` when run from GitHub and `sha256sum` when installing
or uninstalling. Bash is required to run it. The launcher also needs Python 3
for task-title formatting. Codex CLI and Herdr Core (`hc`) are needed to run
the coordinator.

## Current scope

This repository contains the coordinator prompt, the Bash launcher, installer,
and this layout description.
