#!/bin/sh
# shellcheck disable=SC2016,SC2154

git_ident_edit() {
	profile=$1
	profile_path=$(git_ident_profile_path "$profile")

	git_ident_validate_profile_name "$profile"
	git_ident_require_profile "$profile" "$profile_path"

	existing_name=$(git_ident_jq -r '.name' "$profile_path")
	existing_email=$(git_ident_jq -r '.email' "$profile_path")
	existing_signing_key=$(git_ident_jq -r '.signingKey' "$profile_path")
	existing_auth_user=$(git_ident_profile_auth_user "$profile_path")

	name=$(git_ident_prompt_with_default 'name' "$existing_name")
	email=$(git_ident_prompt_with_default 'email' "$existing_email")
	signing_key=$(git_ident_prompt_with_default 'signing key fingerprint' "$existing_signing_key")
	auth_user=$(git_ident_prompt_with_default 'GitHub auth user' "$existing_auth_user")
	git_ident_validate_signing_key_fingerprint "$signing_key"
	git_ident_validate_auth_user "$auth_user"

	profile_tmp=${profile_path}.$$.tmp
	profile_backup=${profile_path}.$$.backup
	trap 'rm -f "$profile_tmp" "$profile_backup"' EXIT HUP INT TERM

	if ! cp "$profile_path" "$profile_backup"; then
		printf '%s\n' "error: failed to prepare profile backup: $profile" >&2
		return 1
	fi

	umask 077
	git_ident_jq -n \
		--arg name "$name" \
		--arg email "$email" \
		--arg signing_key "$signing_key" \
		--arg auth_provider "$git_ident_auth_provider" \
		--arg auth_host "$git_ident_auth_host" \
		--arg auth_user "$auth_user" \
		'{name: $name, email: $email, signingKey: $signing_key, auth: {provider: $auth_provider, host: $auth_host, user: $auth_user}}' >"$profile_tmp"

	mv -- "$profile_tmp" "$profile_path"
	printf '%s\n' "updated profile file: $profile"

	if ! git_ident_edit_apply_profile_to_projects "$profile" "$profile_path"; then
		if cp "$profile_backup" "$profile_path"; then
			printf '%s\n' 'error: restored previous profile after apply failure' >&2
			if ! git_ident_edit_apply_profile_to_projects "$profile" "$profile_path"; then
				printf '%s\n' 'warning: failed to reapply restored profile to one or more projects' >&2
			fi
		else
			printf '%s\n' 'error: failed to restore previous profile after apply failure' >&2
		fi
		rm -f "$profile_tmp" "$profile_backup"
		trap - EXIT HUP INT TERM
		return 1
	fi

	rm -f "$profile_backup"
	trap - EXIT HUP INT TERM
	printf '%s\n' "updated profile: $profile"
}

git_ident_edit_apply_profile_to_projects() {
	profile=$1
	profile_path=$2
	apply_failed=false
	project_roots=$(git_ident_projects_roots_for_profile "$profile")

	if [ -z "$project_roots" ]; then
		return 0
	fi

	printf '%s\n' "reapplying profile to tracked repositories: $profile"

	while IFS= read -r project_root; do
		if ! git_ident_edit_apply_profile_to_project "$project_root" "$profile_path"; then
			apply_failed=true
		fi
	done <<EOF
$project_roots
EOF

	if [ "$apply_failed" = true ]; then
		return 1
	fi

	return 0
}

git_ident_edit_apply_profile_to_project() {
	project_root=$1
	profile_path=$2
	project_status=$(git_ident_project_status "$project_root")

	if [ "$project_status" != valid ]; then
		printf 'warning: %s\n' "$(git_ident_project_status_message "$project_root" "$project_status")" >&2
		return 0
	fi

	if (
		CDPATH=
		cd -- "$project_root"
		git_ident_apply_profile_to_current_project "$profile" "$profile_path"
	); then
		printf '%s\n' "applied profile: $project_root"
		return 0
	fi

	printf '%s\n' "error: failed to apply profile: $project_root" >&2
	return 1
}
