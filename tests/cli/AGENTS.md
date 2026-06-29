# tests/cli Knowledge

## OVERVIEW
CLI regression scripts exercise installed behavior through shell commands, not unit-level function calls.

## WHERE TO LOOK
| Task | Test File |
|------|-----------|
| Top-level help/version/errors | `top-level.sh` |
| Profile create/edit validation | `add-edit.sh` |
| Profile list/show/status/current output | `profile-display.sh` |
| Profile recovery and malformed state | `profile-recovery.sh` |
| Use/unset repository tracking | `use-unset.sh` |
| Remove safeguards | `remove.sh` |
| Reapply and prune behavior | `reapply.sh` |
| GitHub CLI wrapper behavior | `gh-wrapper.sh` |
| Signing key validation | `signing-key.sh` |
| Install/uninstall symlinks | `install-uninstall.sh` |

## CONVENTIONS
- Run all tests with `./scripts/test`; run a focused script directly for narrow checks.
- Each script is executable POSIX `sh` with `set -eu`.
- Tests should drive `bin/git-ident`/installed command behavior rather than sourcing internals.
- Keep expected output exact when behavior is user-facing.
- Use temporary homes/repos inside the test, not the developer's real Git config.

## ANTI-PATTERNS
- Do not rely on ambient `gh` auth or real GitHub network state.
- Do not mutate real profile directories, global Git config, keychains, or SSH agents.
- Do not weaken output assertions when changing command UX; update docs and tests together.
