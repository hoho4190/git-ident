#!/bin/sh
set -eu

repo_dir=$(
  CDPATH=
  cd -- "$(dirname -- "$0")/.." && pwd
)

# Restore man support when the base image uses Ubuntu's minimized wrapper.
if [ -x /usr/bin/unminimize ] \
  && [ -x /usr/bin/man.REAL ] \
  && grep -q 'This system has been minimized' /usr/bin/man 2> /dev/null; then
  printf '%s\n' 'restoring minimized Ubuntu manual support'
  yes | sudo unminimize
fi

cd "$repo_dir"
git config --local core.hooksPath .githooks
printf '%s\n' 'configured: git core.hooksPath .githooks'
