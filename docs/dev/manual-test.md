# Dev Container Manual Test

This repository includes an Ubuntu 24.04 dev container for manual testing. It
uses the existing `mcr.microsoft.com/devcontainers/base:ubuntu-24.04` image, so
there is no project-specific Dockerfile to build.

Open the repository in VS Code or another devcontainer-compatible tool, then
run:

```sh
./scripts/install
git ident
./scripts/uninstall
```

To test without installing:

```sh
PATH="$PWD/bin:$PATH" git ident
```

To run repeatable CLI regression tests:

```sh
./scripts/test
```

To manually test SSH signing with the active SSH agent:

```sh
tmpdir=$(mktemp -d)
repo_root=$PWD
repo="$tmpdir/repo"
configdir="$tmpdir/config"
key="$tmpdir/id_ed25519"

git init -q "$repo"
ssh-keygen -q -t ed25519 -N '' -C test@example.com -f "$key"
eval "$(ssh-agent -s)"
ssh-add "$key"
fingerprint=$(ssh-add -l -E sha256 | awk 'NR == 1 {print $2}')

printf '%s\n%s\n%s\n%s\n' 'Test User' 'test@example.com' "$fingerprint" 'test-user' \
  | PATH="$PWD/bin:$PATH" XDG_CONFIG_HOME="$configdir" git ident add test-user

cd "$repo"
PATH="$repo_root/bin:$PATH" XDG_CONFIG_HOME="$configdir" git ident use test-user
git config --local --get user.signingKey
printf '%s\n' test >README.md
git add README.md
git commit -S -m test
git cat-file -p HEAD | grep 'BEGIN SSH SIGNATURE'

ssh-agent -k
rm -rf "$tmpdir"
```

To confirm host `jq` is ignored, put a failing fake `jq` first on `PATH` and
run a command that reads JSON:

```sh
tmpdir=$(mktemp -d)
configdir="$tmpdir/config"
printf '%s\n' '#!/bin/sh' 'exit 99' >"$tmpdir/jq"
chmod +x "$tmpdir/jq"
fingerprint='SHA256:1111111111111111111111111111111111111111111'
printf '%s\n%s\n%s\n%s\n' 'Test User' 'test@example.com' "$fingerprint" 'test-user' \
  | PATH="$tmpdir:$PWD/bin:$PATH" XDG_CONFIG_HOME="$configdir" git ident add test-user
PATH="$tmpdir:$PWD/bin:$PATH" XDG_CONFIG_HOME="$configdir" git ident remove test-user
rm -rf "$tmpdir"
```

To run the same check through the devcontainer CLI:

```sh
devcontainer up --workspace-folder .
devcontainer exec --workspace-folder . bash -lc './scripts/install && git ident && ./scripts/uninstall'
```
