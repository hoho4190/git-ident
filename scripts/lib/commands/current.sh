#!/bin/sh

git_ident_current() {
	project_root=$(git_ident_project_root)
	profile=$(git_ident_current_profile "$project_root")

	if [ -z "$profile" ]; then
		return 0
	fi

	printf '%s\n' "$profile"
}
