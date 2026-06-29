# git-ident Command Reference

English | [한국어](commands.ko.md)

This document describes `git ident` commands in detail. For the quick start and
installation flow, see the main [README](../README.md).

## Contents

- [Usage Summary](#usage-summary)
- [Top-Level Usage](#top-level-usage)
- [Profile Commands](#profile-commands)
  - [`list`, `ls`](#list-ls)
  - [`add`](#add)
  - [`show`](#show)
  - [`edit`](#edit)
  - [`remove`, `rm`](#remove-rm)
- [Repository Commands](#repository-commands)
  - [`use`](#use)
  - [`current`](#current)
  - [`status`](#status)
  - [`gh`](#gh)
  - [`unset`](#unset)
  - [`check`](#check)
  - [`reapply`](#reapply)

## Usage Summary

The command sections are ordered by workflow: manage profiles first, then apply
and maintain repository selections.

```text
git ident list
git ident ls
git ident add <profile>
git ident show [--json] <profile>
git ident edit <profile>
git ident remove [--force] <profile>
git ident rm [--force] <profile>
git ident use <profile>
git ident current
git ident status [--json]
git ident gh <gh-args>
git ident unset
git ident check
git ident reapply [--prune]
```

## Top-Level Usage

Top-level options:

```sh
git ident --version
# or
git ident -V
```

Both commands print the current version:

```text
git-ident 1.0.0
```

For the short built-in top-level help, run `git-ident --help`. When invoked as
`git ident --help`, Git may route the request to the installed manual page.

Commands other than `gh` support `-h` and `--help` for command-specific help.
Arguments that start with `-` are treated as options; unsupported options exit
with an error before running the command. `git ident gh <args>` passes its
arguments to GitHub CLI instead.

Running `git ident` without a command prints usage plus a help hint and exits
with status 1:

```text
usage: git ident <command> [profile]
hint: run git ident --help
```

## Profile Commands

### `list`, `ls`

List configured profile names:

```sh
git ident list
# or
git ident ls
```

The command prints one profile name per line. If no profiles are configured, it
exits successfully without printing anything.

### `add`

Create a profile:

```sh
git ident add alice
```

The command prompts for a name, email address, signing key fingerprint, and
GitHub auth user, then writes the profile to:

```text
${XDG_CONFIG_HOME:-$HOME/.config}/git-ident/profiles/alice.json
```

The `signingKey` field stores the SSH public key fingerprint, not key
material. It must use the `SHA256:<fingerprint>` form printed by OpenSSH tools.
Paths such as `~/.ssh/id_ed25519.pub`, raw public keys, and `MD5:` fingerprints
are rejected.

`git-ident` only validates and stores the fingerprint. To create signed commits
or tags, the matching private key must be available through your SSH agent.

The GitHub auth user is required. It is stored as profile authentication
metadata with provider `gh` and host `github.com`; it is the GitHub username
used when `git-ident` asks `gh` for an HTTPS Git authentication token.

Profile names cannot start with `-`, cannot be `.` or `..`, and cannot contain
whitespace or `/`.

### `show`

Show profile details:

```sh
git ident show alice
```

The command prints profile fields as `key: value` lines:

```text
profile: alice
name: Alice Kim
email: alice@example.com
signingKey: SHA256:1111111111111111111111111111111111111111111
authProvider: gh
authHost: github.com
authUser: alice
```

Use `--json` to print compact JSON:

```sh
git ident show --json alice
# or
git ident show alice --json
```

```json
{"profile":"alice","name":"Alice Kim","email":"alice@example.com","signingKey":"SHA256:1111111111111111111111111111111111111111111","auth":{"provider":"gh","host":"github.com","user":"alice"}}
```

Showing a profile that does not exist exits with an error.

### `edit`

Edit a profile:

```sh
git ident edit alice
```

The command prompts for a name, email address, signing key fingerprint, and
GitHub auth user, showing the current value for each field. Press Enter to keep
the current value:

```text
name [Alice Kim]:
email [alice@example.com]:
signing key fingerprint [SHA256:1111111111111111111111111111111111111111111]:
GitHub auth user [alice]:
```

The `signingKey` fingerprint and GitHub auth user are validated the same way as
`git ident add`. Editing a profile that does not exist exits with an error.

After updating the profile file, the command reapplies the profile to every
tracked repository in `projects.json` that uses the profile. If any reapply
fails, the previous profile file is restored and the command exits with an
error. Each updated repository is printed:

```text
updated profile file: alice
reapplying profile to tracked repositories: alice
applied profile: /path/to/repository
updated profile: alice
```

If a tracked path is missing, is not a Git repository, or no longer resolves to
the recorded repository root, the command prints a warning and leaves the
`projects.json` entry unchanged:

```text
warning: repository /old/path/repository: missing
warning: repository /path/to/not-repository: not a git repository
warning: repository /path/to/repository/subdir: repository root mismatch
```

### `remove`, `rm`

Remove a profile:

```sh
git ident remove alice
# or
git ident rm alice
```

Both commands delete the profile file at:

```text
${XDG_CONFIG_HOME:-$HOME/.config}/git-ident/profiles/alice.json
```

If tracked repositories still use the profile, the command exits with an error
and leaves the profile file unchanged:

```text
error: profile is used by tracked repositories: alice
  /path/to/repository
hint: use --force to remove the profile file anyway
```

Use `--force` to remove only the profile file anyway:

```sh
git ident remove --force alice
```

Forced removal does not restore any repository's local Git configuration and
does not remove `projects.json` entries. A later `git ident check`,
`git ident status`, or `git ident reapply` can report missing profile errors
for those tracked repositories.

Removing a profile that does not exist exits with an error.

## Repository Commands

### `use`

Use a profile for the current Git repository:

```sh
git ident use alice
```

The command can be run from any subdirectory inside the repository. It stores
the selected profile by the repository root path in:

```text
${XDG_CONFIG_HOME:-$HOME/.config}/git-ident/projects.json
```

It also configures the current repository's local Git commit metadata:

```sh
git config --local user.name "<profile name>"
git config --local user.email "<profile email>"
git config --local user.useConfigOnly true
```

It configures SSH signing for commits and tags:

```sh
git config --local gpg.format ssh
git config --local user.signingKey "key::<SSH public key from agent>"
git config --local commit.gpgSign true
git config --local tag.gpgSign true
```

`git ident use` looks up the profile fingerprint in the current SSH agent. If
the matching public key is not available, the command fails before applying the
profile to the repository.

If `origin.url` or any `origin.pushurl` has an HTTPS GitHub URL, it verifies
that the profile's GitHub auth user is already authenticated with `gh`:

```sh
gh auth token --hostname github.com --user "<GitHub auth user>"
```

It then configures repository-local HTTPS credentials:

```sh
git config --local credential.https://github.com.username "<GitHub auth user>"
git config --local --add credential.https://github.com.helper ""
git config --local --add credential.https://github.com.helper "!git-ident credential-helper"
```

The empty helper entry resets lower-priority helpers for this credential
context, so the repository uses the profile-selected GitHub account for Git
HTTPS operations. Plain `gh` commands such as `gh pr create` are not affected by
this setting. Use `git ident gh <args>` to run GitHub CLI with the profile
selected for the current repository.

If every configured `origin.url` and `origin.pushurl` is an SSH remote, the
command does not configure remote authentication and prints:

```text
note: SSH remote authentication is handled by your SSH setup
```

The first time `git ident use` manages a repository, it backs up the previous
local values for those keys in `projects.json` so `git ident unset` can restore
them. Credential helpers are backed up as multi-value config and restored in
their original order.

Using a profile that does not exist exits with an error. Using a profile that
does not contain a GitHub auth user also exits with an error.

### `current`

Show the profile selected for the current Git repository:

```sh
git ident current
```

The command prints only the profile name. If the current repository does not
have a selected profile, it exits successfully without printing anything.

### `status`

Show the profile details selected for the current Git repository:

```sh
git ident status
```

The command prints the repository root, `origin` remote URL details, and
selected profile fields:

```text
repository: /path/to/repository
remoteUrl: https://github.com/owner/repo.git
remotePushUrl: https://github.com/owner/repo-push.git
profile: alice
name: Alice Kim
email: alice@example.com
signingKey: SHA256:1111111111111111111111111111111111111111111
authProvider: gh
authHost: github.com
authUser: alice
```

Use `--json` to print compact JSON:

```sh
git ident status --json
```

```json
{"repository":"/path/to/repository","remote":{"url":"https://github.com/owner/repo.git","pushUrls":["https://github.com/owner/repo-push.git"]},"profile":"alice","name":"Alice Kim","email":"alice@example.com","signingKey":"SHA256:1111111111111111111111111111111111111111111","auth":{"provider":"gh","host":"github.com","user":"alice"}}
```

If the current repository does not have a selected profile, the command exits
successfully and still prints remote details:

```text
repository: /path/to/repository
remoteUrl: none
profile: none
```

With `--json`, the same state prints:

```json
{"repository":"/path/to/repository","remote":{"url":null,"pushUrls":[]},"profile":null}
```

### `gh`

Run GitHub CLI with the profile selected for the current repository:

```sh
git ident gh pr list
```

The command can be run from any subdirectory inside a managed repository. It
reads the repository's selected profile from `projects.json`, verifies the
profile's GitHub auth metadata, gets the selected user's token with:

```sh
gh auth token --hostname github.com --user "<GitHub auth user>"
```

It then runs one child `gh` command with that token in `GH_TOKEN`. The token is
not exported to your shell. Ambient `GH_TOKEN`, `GITHUB_TOKEN`,
`GH_ENTERPRISE_TOKEN`, and `GITHUB_ENTERPRISE_TOKEN` values are unset before
token lookup and before the child command runs, so they do not override the
repository profile.

After the repository profile and token are resolved, `git ident gh --help` is
passed to GitHub CLI as `gh --help`; it does not print `git-ident` command
help.

The command fails without running the requested `gh` command when the current
path is not inside a Git repository, the repository has no selected
`git-ident` profile, the profile file is missing or has invalid GitHub auth
metadata, or the selected GitHub user is not authenticated with `gh`. It never
falls back to plain `gh`.

### `unset`

Unset the profile selected for the current Git repository:

```sh
git ident unset
```

The command restores the local Git commit metadata, signing configuration, and
HTTPS credential configuration backed up by `git ident use`, then removes the
current repository's profile selection from:

```text
${XDG_CONFIG_HOME:-$HOME/.config}/git-ident/projects.json
```

It does not remove the profile file. If the current repository does not have a
selected profile, the command exits successfully and does not change local Git
configuration.

```text
no profile configured for this repository
```

### `check`

Check `projects.json` and configured profile files without changing any
configuration:

```sh
git ident check
```

The command validates profile file shape, signing key fingerprints, GitHub auth
metadata, tracked repository paths, repository profile references, and the
minimum backup metadata shape needed by restore operations. It can be run
outside a Git repository.

Useful times to run `check`:

- after manually editing a profile JSON file
- after moving or deleting repositories that were managed by `git ident`
- before uninstalling, to see which repositories will be restored from backup

Valid profiles are printed as:

```text
profile: alice (ok)
```

Missing tracked repositories, paths that are no longer Git repositories, and
repository root mismatches are reported as warnings:

```text
warning: repository /old/path/repository: missing
warning: repository /path/to/not-repository: not a git repository
warning: repository /path/to/repository/subdir: repository root mismatch
```

Warnings do not make the command fail. Invalid JSON, invalid profile files,
unsupported `projects.json` versions, malformed repository entries, and missing
or invalid referenced profiles are reported as errors and make the command exit
with a non-zero status.

### `reapply`

Reapply profiles to repositories tracked in `projects.json`:

```sh
git ident reapply
```

The command reads each repository entry and applies its recorded profile again
from that repository:

```text
applied profile: /path/to/repository (alice)
```

If `projects.json` does not exist or has no repository entries, the command
exits successfully:

```text
no repositories to reapply
```

If a tracked path is missing, is not a Git repository, or no longer resolves to
the recorded repository root, the command prints a warning and leaves the
`projects.json` entry unchanged:

```text
warning: repository /old/path/repository: missing
warning: repository /path/to/not-repository: not a git repository
warning: repository /path/to/repository/subdir: repository root mismatch
```

Invalid JSON, unsupported `projects.json` versions, malformed repository
entries, missing profile files, invalid profile files, and apply failures are
reported as errors and make the command exit with a non-zero status. Other
repository entries are still processed after an error.

Use `--prune` to remove stale repository entries after reapplying valid
repositories:

```sh
git ident reapply --prune
```

Pruning can still run when other repository entries report errors, as long as
stale entries were found and `projects.json` is valid enough to update.

When stale entries exist, the command asks for confirmation:

```text
Remove stale repositories from projects.json? [y/N]:
```

Only `y` or `yes` removes the stale entries. Any other answer or EOF prints
`prune cancelled` and leaves `projects.json` unchanged. The command does not
remove profile files.
