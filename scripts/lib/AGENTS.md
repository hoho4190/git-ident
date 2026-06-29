# scripts/lib Knowledge

## OVERVIEW
Sourced POSIX shell modules for `bin/git-ident`. Keep functions side-effect-light until a command calls them.

## STRUCTURE
```
scripts/lib/
|-- commands/              # command entry functions
|-- auth*.sh               # GitHub auth user and credential-helper behavior
|-- check-*.sh             # validation for profiles/projects/backups
|-- git-config.sh          # local Git config get/set/unset/backup helpers
|-- profile-*.sh           # profile validation, formatting, application
|-- projects.sh            # projects.json repository tracking
|-- signing.sh             # SSH signing fingerprint and config helpers
`-- jq.sh                  # bundled jq resolver/version guard
```

## WHERE TO LOOK
| Task | Location | Notes |
|------|----------|-------|
| New public command | `commands/<name>.sh`, `../../bin/git-ident` | Add dispatcher case, help, usage, focused test. |
| Change profile fields | `profiles.sh`, `profile-validation.sh`, `profile-format.sh`, `commands/add.sh`, `commands/edit.sh` | Update config docs and display tests. |
| Change repository tracking | `projects.sh`, `repositories.sh`, `commands/use.sh`, `commands/unset.sh`, `commands/reapply.sh` | Preserve backup/restore semantics. |
| Change Git config application | `git-config.sh`, `commit-metadata.sh`, `signing.sh`, `profile-application.sh` | Local config only. |
| Change GitHub auth | `auth-github.sh`, `auth.sh`, `commands/gh.sh`, `commands/credential-helper.sh` | No ambient token fallback. |
| Change checks | `check-profiles.sh`, `check-projects.sh`, `check-backups.sh`, `commands/check.sh` | Keep diagnostics stable. |

## CONVENTIONS
- File-scope functions use `git_ident_*`; command files expose one main `git_ident_<command>` function.
- Return data on stdout, diagnostics on stderr, and use exit status for control flow.
- JSON mutation and reads go through bundled jq helpers from `jq.sh`.
- Backup helpers return JSON fragments; restore helpers consume exact keys they own.
- Keep option parsing in `bin/git-ident` unless the option is internal or command-only.

## ANTI-PATTERNS
- No Bash-only syntax. These files run under `/bin/sh`.
- No global Git config writes.
- No top-level command execution in sourced library files.
- No plain `gh`, ambient `GH_TOKEN`, or `GITHUB_TOKEN` reliance in auth paths.
- No duplicated profile validation rules in command files; use shared helpers.
