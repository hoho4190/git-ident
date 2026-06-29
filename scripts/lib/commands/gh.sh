#!/bin/sh

git_ident_gh() {
	project_root=$(git_ident_project_root)
	profile=$(git_ident_current_profile "$project_root")

	if [ -z "$profile" ]; then
		printf '%s\n' 'error: no git-ident profile configured for this repository' >&2
		printf '%s\n' 'hint: run git ident use <profile>' >&2
		exit 1
	fi

	profile_path=$(git_ident_profile_path "$profile")
	git_ident_require_profile "$profile" "$profile_path"

	if ! git_ident_require_profile_auth "$profile" "$profile_path"; then
		exit 1
	fi

	auth_host=$(git_ident_jq -r '.auth.host' "$profile_path")
	auth_user=$(git_ident_jq -r '.auth.user' "$profile_path")

	unset GH_TOKEN
	unset GITHUB_TOKEN
	unset GH_ENTERPRISE_TOKEN
	unset GITHUB_ENTERPRISE_TOKEN

	if ! auth_token=$(gh auth token --hostname "$auth_host" --user "$auth_user" 2>/dev/null); then
		printf '%s\n' "error: GitHub account is not authenticated with gh: $auth_host/$auth_user" >&2
		printf '%s\n' "hint: run gh auth login --hostname $auth_host, then authenticate as $auth_user" >&2
		exit 1
	fi

	GH_TOKEN=$auth_token gh "$@"
}
