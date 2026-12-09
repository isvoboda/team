# Herdr agent setup

This public repository is the portable source for the personal `herdr-agent`
setup. The installer fetches the launcher, prompts, and Antigravity hook/skill
directly from GitHub, so a checkout is not required. Machine-specific paths and
credentials do not belong here.

## Intended layout and runtime locations

| Source in this repository | Installed location | Purpose |
| --- | --- | --- |
| `install.sh` | Run from the repository or pipe from GitHub; no permanent installation | Installs or safely removes the setup for the current Linux user. |
| `shell/herdr-agent.bash` | `~/.config/herdr/shell.bash` (or sourced from it) | Bash entry point. `herdr-agent <codex\|agy> [task...]` starts the coordinator; other harnesses use explicit CLI-specific branches. |
| `codex/coordinator-prompt.md` | `~/.config/herdr/roles/coordinator/codex.md` | Coordinator role loaded by the launcher for a Codex session. It does not change ordinary Codex sessions. |
| `agy/coordinator-prompt.md` | `~/.config/herdr/roles/coordinator/agy.md` | Coordinator role injected into an Antigravity CLI (`agy`) session started via `herdr-agent agy`. |
| *(unmanaged, optional)* | `~/.config/herdr/roles/<role>/local.md` | Optional machine-local addendum appended to the role prompt for all harnesses (never overwritten or removed by `install.sh`). Suitable for private machine/helper notes. |
| `agy/herdr-role-inject.sh` | `~/.gemini/config/hooks/herdr-role-inject.sh` (registered in `~/.gemini/config/hooks.json`) | `SessionStart` hook for Antigravity CLI. Injects `$HERDR_ROLE_FILE` as a `systemMessage` only when launched via `herdr-agent agy`. |
| `agy/skills/herdr-core/SKILL.md` | `~/.gemini/config/skills/herdr-core/SKILL.md` | Global Antigravity skill that points ordinary `agy` sessions at live `hc --skill` / `herdr-app --skill` docs when working with Herdr Core. |
| `agy/skills/forgejo/SKILL.md` | `~/.gemini/config/skills/forgejo/SKILL.md` | Global Antigravity skill for interacting with Forgejo via `fj` (`forgejo-cli`) on demand. |
| `codex/skills/forgejo/SKILL.md` | `~/.codex/skills/forgejo/SKILL.md` | Global Codex skill for interacting with Forgejo via `fj` (`forgejo-cli`) on demand. |
| Herdr Core's own `hc --skill` output | Supplied/read at runtime, not copied here | Version-matched operating instructions for creating and managing helper sessions through Herdr Core. |

The coordinator prompt should tell the agent to use Herdr Core, choose whether
to delegate, select a suitable helper harness/model when delegation helps, and
own the quality and final synthesis of delegated work. It should ask the user
only when a decision materially affects the result and cannot be made safely
from the available context; when asking, it should explain the decision and
recommend an option.

The shell function stays a thin launcher: validate the requested harness,
default to the `coordinator` role, load its prompt, preserve the optional task
as one prompt, and set a readable terminal title from the task. Harness-specific
model and prompt flags belong in explicit branches because Codex, Claude, Pi,
and Antigravity CLI (`agy`) do not have identical CLIs.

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

## Antigravity CLI (`agy`) guidance

Antigravity CLI does not have a `--append-system-prompt` flag, so `herdr-agent agy`
uses a session-scoped `SessionStart` hook (`herdr-role` in
`~/.gemini/config/hooks.json` running `~/.gemini/config/hooks/herdr-role-inject.sh`):

- `herdr-agent agy` passes `HERDR_ROLE_FILE=<path>` (and `HERDR_ROLE_LOCAL_FILE=<path>` when `~/.config/herdr/roles/<role>/local.md` exists) for that invocation only.
- When `HERDR_ROLE_FILE` is set, the `SessionStart` hook injects the role file
  (plus any optional local addendum) as a `systemMessage`, preserving
  Antigravity's built-in system prompt.
- Ordinary `agy` sessions started without `herdr-agent` do not set
  `HERDR_ROLE_FILE`, so the hook emits `{}` and leaves them untouched.
- Because Antigravity's default terminal sandbox isolates `$HC_TERMINAL_SOCKET`
  and `~/.config/herdr-core/`, `herdr-agent agy` passes
  `--settings='{"agentMode":"","enableTerminalSandbox":false}'` for that session
  only (never saved to `settings.json`) together with
  `--dangerously-skip-permissions` so coordinator tool calls do not prompt for
  interactive approval.
- For the same reason, `herdr-agent codex` starts Codex with
  `--dangerously-bypass-approvals-and-sandbox` (this session only), so `hc` can
  reach the Herdr Core socket and coordinator tool calls do not prompt.
- A lightweight global skill (`~/.gemini/config/skills/herdr-core/SKILL.md`)
  also lets ordinary `agy` sessions discover and follow `hc --skill` on demand.

The coordinator does not need the Herdr TUI skill. Herdr Core is the helper
control surface: use its `hc` CLI and the installed version's `hc --skill`
instructions. This setup does not use Herdr TUI commands.

## Setup on Linux

Run the following on Linux to install the current `main` branch without
cloning the repository:

```sh
curl -fsSL https://raw.githubusercontent.com/isvoboda/team/main/install.sh | bash
```

The installer refuses to overwrite different files and merges only the
`herdr-role` entry into `~/.gemini/config/hooks.json` without disturbing other
hooks. It records checksums of the installed files and whether it added the
`.bashrc` source line. To remove the setup later:

```sh
curl -fsSL https://raw.githubusercontent.com/isvoboda/team/main/install.sh | bash -s -- uninstall
```

Uninstall removes only unchanged files and hook entries recorded by the
installer. It leaves locally modified files, other Antigravity hooks, and
unrelated Herdr configuration in place.

The machine needs Bash, Python 3, Herdr Core (`hc`), and at least one supported
agent CLI (`codex` or `agy`). Open a new Bash shell after installation, check
`command -v codex agy hc`, then read the current Core manual with `hc --skill`.
From a Herdr Core managed shell opened in the target project, start the
coordinator with `herdr-agent codex` or `herdr-agent agy`; an initial task is
optional.

The installer needs `curl` when run from GitHub, `sha256sum`, and Python 3.
Bash is required to run it.

## Current scope

This repository contains the Codex and Antigravity CLI coordinator prompts,
the Antigravity `SessionStart` hook, the `herdr-core` and `forgejo` (`fj`) skills,
the Bash launcher, installer, and this layout description.
