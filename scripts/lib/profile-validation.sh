#!/bin/sh
git_ident_profile_required_string_fields() {
	printf '%s\n' \
		name \
		email \
		signingKey \
		auth.provider \
		auth.host \
		auth.user
}

git_ident_profile_string_field_error() {
	profile_path=$1
	field=$2

	field_type=$(git_ident_jq -r --arg field "$field" "getpath(\$field | split(\".\")) | type" "$profile_path") || {
		printf 'failed to read %s\n' "$field"
		return 0
	}

	if [ "$field_type" != string ]; then
		printf '%s must be a string\n' "$field"
		return 0
	fi

	field_value=$(git_ident_jq -r --arg field "$field" "getpath(\$field | split(\".\"))" "$profile_path") || {
		printf 'failed to read %s\n' "$field"
		return 0
	}
	if [ -z "$field_value" ]; then
		printf '%s must not be empty\n' "$field"
		return 0
	fi

	return 1
}

git_ident_profile_value_error_lines() {
	profile_path=$1

	signing_key=$(git_ident_jq -r '.signingKey' "$profile_path")
	auth_provider=$(git_ident_jq -r '.auth.provider' "$profile_path")
	auth_host=$(git_ident_jq -r '.auth.host' "$profile_path")
	auth_user=$(git_ident_jq -r '.auth.user' "$profile_path")

	if signing_key_error=$(git_ident_signing_key_fingerprint_error "$signing_key"); then
		printf '%s\n' "$signing_key_error"
	fi

	if auth_user_error=$(git_ident_auth_user_error "$auth_user"); then
		printf '%s\n' "$auth_user_error"
	fi

	if [ "$auth_provider" != "${git_ident_auth_provider:-}" ]; then
		printf 'unsupported auth provider: %s\n' "$auth_provider"
	fi

	if [ "$auth_host" != "${git_ident_auth_host:-}" ]; then
		printf 'unsupported auth host: %s\n' "$auth_host"
	fi
}
