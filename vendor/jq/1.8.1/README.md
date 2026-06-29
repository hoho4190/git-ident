# jq 1.8.1

This directory vendors official jq 1.8.1 release binaries for git-ident.
git-ident executes these files directly and never installs, locates, or invokes
a host `jq` from `PATH`.

Source:

- https://github.com/jqlang/jq/releases/tag/jq-1.8.1
- https://github.com/jqlang/jq/releases/download/jq-1.8.1/sha256sum.txt

Included platforms:

- `macos-arm64/jq` from `jq-macos-arm64`
- `macos-amd64/jq` from `jq-macos-amd64`
- `linux-arm64/jq` from `jq-linux-arm64`
- `linux-amd64/jq` from `jq-linux-amd64`

The upstream license is included in `COPYING`.
