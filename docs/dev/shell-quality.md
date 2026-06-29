# Shell Formatting and Linting

The dev container installs `shfmt` and `shellcheck`. On macOS or Linux outside
the dev container, install those tools before running the scripts. VS Code
formats shell scripts on save with `shfmt`.

Run formatting fixes and checks from the terminal with:

```sh
./scripts/format-fix
./scripts/format-check
./scripts/lint-check
```

Run repeatable CLI regression tests with:

```sh
./scripts/test
```
