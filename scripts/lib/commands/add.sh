#!/bin/sh
# shellcheck disable=SC2016,SC2154

git_ident_add() {
	profile=$1
	profile_path=$(git_ident_profile_path "$profile")

	git_ident_validate_profile_name "$profile"

	if [ -e "$profile_path" ]; then
		printf '%s\n' "error: profile already exists: $profile" >&2
		exit 1
	fi

	name=$(git_ident_prompt_required 'name')
	email=$(git_ident_prompt_required 'email')
	signing_key=$(git_ident_prompt_required 'signing key fingerprint')
	auth_user=$(git_ident_prompt_required 'GitHub auth user')
	git_ident_validate_signing_key_fingerprint "$signing_key"
	git_ident_validate_auth_user "$auth_user"

	git_ident_prepare_profiles_dir

	umask 077
	git_ident_jq -n \
		--arg name "$name" \
		--arg email "$email" \
		--arg signing_key "$signing_key" \
		--arg auth_provider "$git_ident_auth_provider" \
		--arg auth_host "$git_ident_auth_host" \
		--arg auth_user "$auth_user" \
		'{name: $name, email: $email, signingKey: $signing_key, auth: {provider: $auth_provider, host: $auth_host, user: $auth_user}}' >"$profile_path"

	printf '%s\n' "created profile: $profile"
}
