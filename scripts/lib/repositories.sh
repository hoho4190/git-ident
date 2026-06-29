#!/bin/sh

git_ident_project_root() {
	project_root=$(git rev-parse --show-toplevel 2>/dev/null) || {
		printf '%s\n' 'error: not inside a git repository' >&2
		exit 1
	}

	(
		CDPATH=
		cd -- "$project_root" && pwd -P
	)
}

git_ident_project_status() {
	project_root=$1

	if [ ! -e "$project_root" ]; then
		printf '%s\n' 'missing'
		return 0
	fi

	if [ ! -d "$project_root" ]; then
		printf '%s\n' 'not a git repository'
		return 0
	fi

	git_root=$(
		CDPATH=
		cd -- "$project_root" && git rev-parse --show-toplevel 2>/dev/null
	) || {
		printf '%s\n' 'not a git repository'
		return 0
	}

	canonical_git_root=$(
		CDPATH=
		cd -- "$git_root" && pwd -P
	) || {
		printf '%s\n' 'not a git repository'
		return 0
	}

	if [ "$canonical_git_root" != "$project_root" ]; then
		printf '%s\n' 'repository root mismatch'
		return 0
	fi

	printf '%s\n' 'valid'
}

git_ident_project_status_message() {
	project_root=$1
	project_status=$2

	printf 'repository %s: %s' "$project_root" "$project_status"
}
