# git-ident

[한국어](README.ko.md) | English

`git-ident` is a Git subcommand for safely switching commit identities and
GitHub accounts across multiple Git repositories. A profile stores commit
metadata (name and email), the SSH signing key fingerprint, and a GitHub
authentication user. Run `git ident use <profile>` to apply it only to the
current repository's local Git configuration.

It does not change global Git configuration. It tracks repository selections so
you can reapply them later or restore the original local configuration.

Use `git-ident` when you need different identities for different repositories,
such as work and personal projects that use different commit authors, signing
keys, or GitHub accounts.

> [!IMPORTANT]
> - `git-ident` does not change global Git configuration.
> - SSH signing uses the key currently available through your SSH agent.
> - `git-ident` never stores private keys or GitHub tokens.
> - Plain `gh` commands do not use the selected profile; use
>   `git ident gh <args>` for that.

## Contents

- [Quick Start](#quick-start)
- [Authentication and Safety](#authentication-and-safety)
- [Requirements](#requirements)
- [Try Without Installing](#try-without-installing)
- [Install](#install)
- [Core Workflow](#core-workflow)
- [More Details](#more-details)
- [Troubleshooting](#troubleshooting)
- [Uninstall](#uninstall)
- [Development](#development)

## Quick Start

Before creating a profile, load your signing key in your SSH agent and copy the
`SHA256:...` fingerprint value:

```sh
ssh-add -l -E sha256
```

```sh
git ident add alice
cd /path/to/repository
git ident use alice
git ident status
git commit -S -m "Your commit message"
git ident unset
```

`git ident use` configures only the current repository. `git ident unset`
restores the local Git configuration values that were present before
`git-ident` first managed that repository.

For detailed command behavior, options, output examples, and failure cases, see
[Command Reference](docs/commands.md). After installation, you can also read
the local manual page with:

```sh
man git-ident
```

## Authentication and Safety

**Repository-local settings:** `git ident use <profile>` changes only the
current repository's local Git configuration.

**SSH signing:** Profiles store SSH signing key fingerprints, not private keys.
When you run `git ident use <profile>`, the matching key must be available
through your SSH agent. `git-ident` records the public key in repository-local
Git config, but it never manages `ssh-agent`, keychains, or credential stores.

**Remote authentication:** For repositories with a GitHub HTTPS remote,
`git-ident` can make `git push`, `git fetch`, and `git pull` use the GitHub
account from the selected profile. With SSH remotes or non-GitHub remotes,
remote authentication stays managed by your normal SSH or Git setup; commit
author and SSH signing settings still apply per repository.

**GitHub CLI and automation:** Plain `gh` commands use your normal GitHub CLI
state. To run GitHub CLI with the profile selected for the current repository,
use:

```sh
git ident gh pr create
```

> [!WARNING]
> For repository GitHub operations in automation, use `git ident gh <args>`.
> Plain `gh` can use a different GitHub account and create irreversible changes
> such as pull requests, issues, or releases under the wrong identity. If
> `git ident gh <args>` fails, stop and fix the selected profile or GitHub
> authentication instead of falling back to plain `gh`. For details, see
> [Automation and Agent Safety](docs/automation.md).

**Linked worktrees:** A linked worktree may not have a selected profile even
when the profile files already exist. For agent and automation guidance, see
[Automation and Agent Safety](docs/automation.md).

## Requirements

- Git
- macOS or Linux on one of the supported platforms below
- `gh`, when a repository has an HTTPS GitHub `origin.url` or `origin.pushurl`,
  or when using `git ident gh <args>`

Supported macOS and Linux platforms use the jq 1.8.1 binary bundled in this
repository. `git ident` never installs, locates, or invokes a host `jq` from
`PATH`.

Supported platforms:

- macOS arm64 and amd64
- Linux arm64 and amd64

## Try Without Installing

```sh
PATH="$PWD/bin:$PATH" git-ident --help
```

This skips installation only; commands such as `git ident add` and
`git ident use` are available the same way.

Running `git ident` without a command prints usage plus a help hint and exits
with status 1:

```text
usage: git ident <command> [profile]
hint: run git ident --help
```

## Install

```sh
./scripts/install
```

The install script creates these symlinks by default:

```text
~/.local/bin/git-ident -> <repo>/bin/git-ident
~/.local/share/man/man1/git-ident.1 -> <repo>/share/man/man1/git-ident.1
```

Optional: If `~/.local/bin` is not already on your shell `PATH`, add this to
your shell profile:

```sh
export PATH="$HOME/.local/bin:$PATH"
```

`git-ident --help` prints built-in command help. When invoked through Git,
`git ident --help` may be routed to the manual page instead.

Optional: If `man git-ident` cannot find the installed manual page, add the
installed man directory to your shell profile:

```sh
export MANPATH="$HOME/.local/share/man:${MANPATH:-}"
```

Optional: If you prefer other user-owned directories, use `BINDIR` for the
executable and `MANDIR` for the manual page:

```sh
BINDIR="$HOME/bin" MANDIR="$HOME/share/man" ./scripts/install
BINDIR="$HOME/bin" MANDIR="$HOME/share/man" ./scripts/uninstall
```

## Core Workflow

Create a profile:

```sh
git ident add alice
```

Apply it inside a repository:

```sh
cd /path/to/repository
git ident use alice
```

Check what is selected:

```sh
git ident current
git ident status
```

Restore the previous repository-local Git configuration:

```sh
git ident unset
```

Reapply tracked repositories after editing profile files or moving between
machines:

```sh
git ident reapply
git ident check
```

## More Details

- [Command Reference](docs/commands.md): detailed command behavior, options,
  output examples, and failure cases.
- [Configuration Details](docs/configuration.md): where profile files and
  repository backups are stored, and what is safe to edit by hand.

## Troubleshooting

- `git ident use` fails with `HTTPS origin uses a different GitHub user`: the
  HTTPS remote URL contains a username such as
  `https://bob@github.com/owner/repo.git`. Remove the username from the remote
  URL or use a profile whose GitHub auth user is `bob`.
- SSH remotes such as `git@github.com:owner/repo.git` still get commit author
  and SSH signing settings from the selected profile, but SSH authentication
  remains managed by your normal SSH setup.
- If `git ident use` fails because the SSH agent is unavailable or the signing
  key fingerprint is not found, confirm that an SSH agent is running, that the
  key is loaded with `ssh-add -l -E sha256`, and that the agent is available in
  the environment where you run Git.
- If `git ident check` reports stale repositories, run
  `git ident reapply --prune` and confirm the prompt to remove stale repository
  entries from `projects.json`.
- If `git ident check` reports a missing profile after `remove --force`, either
  recreate the profile, run `git ident use <profile>` with a different profile
  in that repository, or run `git ident unset` inside that repository to
  restore its backed-up local Git config.

## Uninstall

```sh
./scripts/uninstall
```

The uninstall script removes the installed symlinks, restores backed-up
repository-local Git configuration from `projects.json`, and removes the
configuration directory at
`${XDG_CONFIG_HOME:-$HOME/.config}/git-ident`.

It does not remove shared parent directories such as `~/.local/bin` or
`~/.local/share`, and it does not remove bundled jq binaries from this
repository.

## Development

Development documents are available under [docs/dev](docs/dev).
