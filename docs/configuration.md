# git-ident Configuration Details

English | [한국어](configuration.ko.md)

This document describes the files `git-ident` writes under the user
configuration directory. Most users do not need to edit these files by hand.

> [!IMPORTANT]
> Prefer `git ident add`, `git ident edit`, `git ident use`, and
> `git ident unset` over manual edits. If you edit these files directly, run
> `git ident check` afterward.

## Profile Files

Profiles are stored as one JSON file per profile:

```text
${XDG_CONFIG_HOME:-$HOME/.config}/git-ident/profiles/<profile>.json
```

The minimum profile shape is:

```json
{
  "name": "Alice Kim",
  "email": "alice@example.com",
  "signingKey": "SHA256:1111111111111111111111111111111111111111111",
  "auth": {
    "provider": "gh",
    "host": "github.com",
    "user": "alice"
  }
}
```

In this JSON, `signingKey` is the SSH public key fingerprint used by
`git-ident` to select a public key from the active SSH agent when a profile is
applied. It is not private key material. The selected public key literal is
written only to the repository-local Git config as `user.signingKey=key::...`.

## Repository Tracking

Repository tracking state is stored in:

```text
${XDG_CONFIG_HOME:-$HOME/.config}/git-ident/projects.json
```

Its public file name and top-level key are still `projects.json` and
`projects` for compatibility, but each entry represents a Git repository root.

`gitConfigBackup` is written by `git ident use` and is used by
`git ident unset` and `scripts/uninstall` to restore previous
repository-local Git configuration.

For signing configuration, the backup includes `gpg.format`,
`user.signingKey`, `commit.gpgSign`, and `tag.gpgSign` so `git ident unset` can
restore whichever local signing setup was present before `git-ident` managed
the repository. `git-ident` does not write or restore
`gpg.ssh.defaultKeyCommand`.

Avoid editing backup data by hand unless you are repairing a broken file.
