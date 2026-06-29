# Automation and Agent Safety

English | [한국어](automation.ko.md)

This document is for agents, scripts, CI jobs, and other automation that run
GitHub or Git commands in repositories managed by `git-ident`.

## GitHub CLI

Plain `gh` commands use the ambient GitHub CLI authentication state. When a
repository is managed by `git-ident` and a GitHub CLI command should use that
repository's selected profile, do not assume plain `gh` is safe. It may use a
different GitHub account than the selected profile.

In that case, use:

```sh
git ident gh <args>
```

For example:

```sh
git ident gh pr create
git ident gh issue create
```

If `git ident gh <args>` fails because the repository, profile, or GitHub
authentication is not ready, stop and report the failure. Do not fall back to
plain `gh`, do not run `gh auth login`, do not change GitHub credentials or
`git-ident` profiles, and do not work around the failure with `GH_TOKEN`,
`GITHUB_TOKEN`, temporary credential helpers, temporary Git config, or
`GIT_ASKPASS`, unless the user explicitly asks you to.

For repositories not managed by `git-ident`, use plain `gh` only when the user
explicitly requested the GitHub CLI action or the intended GitHub account is
already clear.

## Linked Worktrees

Profile files are user configuration, but the selected profile is tracked by
repository path. A linked worktree can therefore have `profile: none` even when
the intended profile already exists.

Before commit, push, pull request, issue, release, or other GitHub work from a
linked worktree, run:

```sh
git ident status
```

If the worktree has a selected profile, use that profile and continue.

If it reports `profile: none`, inspect the source worktree only when that path
is already known:

```sh
git -C <source-worktree> ident status
```

Apply the same existing profile in the linked worktree only when all of these
are true:

- the source worktree path is already known
- the source worktree has a clear selected profile
- the linked worktree is for the same repository
- the requested work is intended to use the same GitHub account
- applying the profile would not switch the repository to a different identity

Then verify the linked worktree again:

```sh
git ident use <profile>
git ident status
```

If the intended profile or GitHub account is unclear, stop and ask the user.

Do not work around `profile: none` with plain `gh`, `GH_TOKEN`,
`GITHUB_TOKEN`, `GIT_ASKPASS`, ad hoc credential helpers, or temporary Git
config.

Do not create, edit, remove, or otherwise change `git-ident` profile files or
GitHub credentials while resolving linked worktree state unless the user
explicitly asks you to. Applying an existing profile selection with
`git ident use <profile>` is appropriate only under the conditions above.

## AGENTS.md Example

If agents work in this repository, add these rules under an existing
Git-related section such as `## Git`, `## GitHub`, or `## Automation`. If the
instruction file does not have one, create a `## Git` section and add the
relevant rules there.

### GitHub CLI Rule

````md
### GitHub CLI

When a repository is managed by `git-ident` and a GitHub CLI command should use
that repository's selected profile, use `git ident gh <args>` instead of plain
`gh`.

Do not assume plain `gh` is safe in that situation. Plain `gh` uses the
ambient GitHub CLI authentication state and may use the wrong GitHub account.

If `git ident gh <args>` fails because the repository, profile, or
authentication is not ready, stop and report the failure. Do not fall back to
plain `gh`, do not run `gh auth login`, and do not change GitHub credentials or
`git-ident` profiles unless explicitly asked.

For repositories not managed by `git-ident`, use plain `gh` only when the user
explicitly requested the GitHub CLI action or the intended GitHub account is
already clear.
````

### Linked Worktrees Rule

````md
### Linked worktrees

Before commit, push, pull request, issue, release, or other GitHub work from a
linked worktree, run:

```sh
git ident status
```

If it reports `profile: none`, inspect the source worktree only when that path
is already known:

```sh
git -C <source-worktree> ident status
```

Apply the same existing profile only when the source worktree path is already
known, the source worktree has a clear selected profile, the linked worktree is
for the same repository, the requested work is intended to use the same GitHub
account, and applying the profile would not switch the repository to a
different identity:

```sh
git ident use <profile>
git ident status
```

Do not work around `profile: none` with `GIT_ASKPASS`, `GH_TOKEN`,
`GITHUB_TOKEN`, plain `gh`, ad hoc credential helpers, or temporary Git config.
If the intended profile or GitHub account is unclear, stop and ask.

Do not create, edit, remove, or otherwise change `git-ident` profile files or
GitHub credentials unless explicitly asked.
````
