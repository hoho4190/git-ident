# PROJECT KNOWLEDGE BASE

**Generated:** 2026-06-29
**Commit:** bfa637a
**Branch:** chore/initial-setup

## OVERVIEW
`git-ident` is a POSIX shell CLI for per-repository Git identity profiles. It applies local Git config, SSH signing metadata, selected GitHub auth users, and repository tracking state without changing global Git identity.

## STRUCTURE
```
git-ident/
|-- bin/git-ident              # CLI entrypoint and command dispatcher
|-- scripts/lib/               # sourced POSIX shell libraries
|-- scripts/lib/commands/      # one file per public/internal command
|-- tests/cli/                 # repeatable CLI regression scripts
|-- docs/                      # command, config, automation, dev docs
|-- share/man/man1/git-ident.1 # installed man page
`-- vendor/jq/1.8.1/           # bundled jq binaries and checksums
```

## WHERE TO LOOK
| Task | Location | Notes |
|------|----------|-------|
| Add or rename a CLI command | `bin/git-ident`, `scripts/lib/commands/*.sh` | Dispatcher owns usage/help/options; command file owns behavior. |
| Change command output, options, errors | `docs/commands.md`, `docs/commands.ko.md`, `share/man/man1/git-ident.1` | Keep user-facing docs in sync. |
| Change profile JSON, projects tracking, backups, paths | `docs/configuration.md`, `docs/configuration.ko.md`, `scripts/lib/{profiles,projects,paths,check-*}.sh` | Run `git ident check` scenarios. |
| Change GitHub CLI profile behavior | `scripts/lib/auth-github.sh`, `scripts/lib/commands/gh.sh`, `docs/automation.md` | Never fall back to ambient `gh`. |
| Change signing behavior | `scripts/lib/signing.sh`, `scripts/lib/commands/signing-key.sh` | `signingKey` is an SSH public key fingerprint, not a private key path. |
| Change install/uninstall behavior | `scripts/install`, `scripts/uninstall`, `tests/cli/install-uninstall.sh` | Symlink logic lives in `scripts/lib/symlinks.sh`. |
| Add regression coverage | `tests/cli/*.sh`, `scripts/test` | Tests are command-oriented shell scripts. |
| Shell quality | `.editorconfig`, `scripts/format-*`, `scripts/lint-check`, `docs/dev/shell-quality.md` | POSIX shell, 2-space indent. |

## CODE MAP
LSP is unavailable for Bash in this workspace, and CodeGraph returned unrelated indexed projects. Centrality below is file-flow based.

| Symbol/File | Type | Location | Role |
|-------------|------|----------|------|
| `bin/git-ident` | entrypoint | `bin/git-ident` | Resolves repo root, sources libraries, validates jq, dispatches commands. |
| `git_ident_load_command` | function | `bin/git-ident` | Loads `scripts/lib/commands/<name>.sh` on demand. |
| `git_ident_print_help*` | functions | `bin/git-ident` | Top-level and per-command help text. |
| `git_ident_parse_*_options` | functions | `bin/git-ident` | Command-specific option parsing for multi-option commands. |
| `git_ident_apply_profile_to_current_project` | function | `scripts/lib/profile-application.sh` | Applies the selected profile to the current repository. |
| `git_ident_current_profile` | function | `scripts/lib/projects.sh` | Reads selected profile from repository tracking state. |
| `git_ident_project_root` | function | `scripts/lib/repositories.sh` | Detects Git repository root for repository-scoped commands. |
| `git_ident_gh` | function | `scripts/lib/commands/gh.sh` | Runs GitHub CLI under the selected profile. |
| `git_ident_require_jq` | function | `scripts/lib/jq.sh` | Enforces bundled jq availability/version. |
| `scripts/test` | runner | `scripts/test` | Executes CLI regression scripts in fixed order. |

## CONVENTIONS
- POSIX `sh`, `set -eu`, 2-space indentation, LF, final newline, no trailing whitespace.
- Shell libraries expose `git_ident_*` functions and are sourced by `bin/git-ident`; avoid top-level side effects in `scripts/lib/*.sh`.
- Command implementations live in `scripts/lib/commands/<command>.sh`; public command functions are named `git_ident_<command>`.
- Use compact `printf` output. Usage and help text are mostly in `bin/git-ident`.
- `git ident` command behavior changes require docs updates. Config/state format changes require configuration docs updates.
- Commit messages use Conventional Commits.

## ANTI-PATTERNS (THIS PROJECT)
- Do not use plain `gh` for repository GitHub work managed by `git-ident`; use `git ident gh <args>`.
- Do not work around missing profiles with `GH_TOKEN`, `GITHUB_TOKEN`, `GIT_ASKPASS`, temporary credential helpers, or temporary Git config.
- Do not change global Git config for identity application. This tool manages local repository config.
- Do not store private keys or GitHub tokens in profile files.
- Do not use host `jq` from `PATH`; the project relies on bundled jq under `vendor/jq/1.8.1`.
- Do not treat `signingKey` as a private key path, raw public key, or `MD5:` fingerprint. It must be `SHA256:<fingerprint>`.

## COMMANDS
```sh
./scripts/format-fix
./scripts/format-check
./scripts/lint-check
./scripts/test
tests/cli/<focused-test>.sh
```

## NOTES
- Linked worktrees may report `profile: none`; run `git ident status` before commit, push, PR, issue, release, or GitHub CLI work from a linked worktree.
- If source worktree identity is needed, inspect the source worktree only when its path is already known and it is clearly the same repository/account intent.
- Profile names cannot be `.` or `..`, cannot start with `-`, and cannot contain whitespace or `/`.
- `projects.json` backup state covers Git signing keys and sign flags, but not `gpg.ssh.defaultKeyCommand`.
